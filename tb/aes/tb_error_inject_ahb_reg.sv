`timescale 1ns/1ps

module tb_error_inject_ahb_reg;
    localparam integer T_AES_HCLK = 10;
    localparam integer AHB_ADDR_W = 12;

    reg aes_hclk;
    reg rst_n;

`include "clock.vh"
`include "dut.vh"

    initial begin
        #200000;
        $display("[ERROR] time= %0t, watchdog timeout", $time);
        $display("[FINISH] FAIL");
        $finish;
    end

    localparam [127:0] K128 = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;

    reg [31:0] tmp;
    integer i;
    initial begin
        cpu_bus_init();
        @(posedge rst_n);
        repeat (2) @(posedge aes_hclk);

        // 1. AHB 非法访问测试 (16-bit, 8-bit, INCR4 突发, 非对齐) 须返回 ERROR 且不改写 CR
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd0, 2'd2, 1'b0));
        cpu_ahb_err_check(REG_AES_CR, 2'b10, 1'b1, 3'b001, 3'b000, 32'hFFFF_FFFF); // 16-bit
        cpu_ahb_err_check(REG_AES_CR, 2'b10, 1'b1, 3'b000, 3'b000, 32'hFFFF_FFFF); // 8-bit
        cpu_ahb_err_check(REG_AES_CR, 2'b10, 1'b1, 3'b010, 3'b011, 32'hFFFF_FFFF); // INCR4
        cpu_ahb_err_check(20'h00001,  2'b10, 1'b0, 3'b010, 3'b000, 32'h0);         // 非对齐
        cpu_read_check(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd0, 2'd2, 1'b0));

        // 2. 密钥写序错误 + 中断屏蔽与使能联动 + KEIF 期间阻塞 KEYVALID
        cpu_write(REG_AES_IER, 32'h0000_0007); // 使能 KEIE/RWEIE/CCFIE
        cpu_write(REG_AES_KEYR0, 32'h1111_1111);
        cpu_write(REG_AES_KEYR2, 32'h2222_2222); // 跳字错误 -> KEIF=1, KEYVALID=0, aes_it=1
        cpu_read_check(REG_AES_ISR, 32'h0000_0004);
        cpu_read_check(STI_MON_BASE + MON_OFF_PINS, 32'h0000_0001); // m_aes_it=1

        // 在 KEIF=1 时重装完整密钥，KEYVALID 仍被阻止，直到清 KEIF
        aes_load_key128(K128, 1'b0);
        cpu_read_check(REG_AES_SR, 32'h0000_0000);
        cpu_write(REG_AES_ICR, 32'h0000_0004);
        cpu_read_check(STI_MON_BASE + MON_OFF_PINS, 32'h0000_0000);

        // 3. SAES 错误注入触发 KEIF，按 RM0481 §39.4.18 通过 IPRST 复位恢复
        cpu_write(STI_SAES_BASE + SAES_OFF_CTRL, 32'h0000_0203); // ENA=1, ERR_INJ=1
        cpu_write(REG_AES_CR, make_cr(2'd2, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        for (i = 0; i < 30; i = i + 1) @(posedge aes_hclk);
        cpu_read_check(REG_AES_ISR, 32'h0000_0004); // KEIF=1
        cpu_write(STI_SAES_BASE + SAES_OFF_CTRL, 32'h0000_0000);
        cpu_write(REG_AES_ICR, 32'h0000_0004);
        cpu_write(REG_AES_CR, 32'h8000_0000);
        cpu_write(REG_AES_CR, 32'h0000_0000);
        cpu_write(REG_AES_IER, 32'h0000_0007);

        // 4. 正常加载密钥并触发 WRERRF & RDERRF (且验证不禁用 AES)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K128, 1'b0);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        // 在输入阶段意外读 DOUTR -> 返回0，置 RDERRF & RWEIF，aes_it=1
        cpu_read_check(REG_AES_DOUTR, 32'h0000_0000);
        cpu_read_check(REG_AES_SR, 32'h0000_0082);
        cpu_read_check(REG_AES_ISR, 32'h0000_0002);
        cpu_write(REG_AES_ICR, 32'h0000_0002);

        // EN=1 期间尝试改写 CHMOD/DATATYPE 应被写保护忽略
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd2, 2'd0, 1'b0, 1'b0, 2'd0, 2'd3, 1'b1));
        cpu_read_check(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));

        // 喂完块并进入输出阶段后意外写 DINR -> WRERRF=1
        aes_feed_block(128'h6bc1bee2_2e409f96_e93d7e11_7393172a);
        aes_wait_ccf();
        cpu_write(REG_AES_DINR, 32'hDEAD_BEEF);
        cpu_read_check(REG_AES_SR, 32'h0000_0084);
        aes_check_block(128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97);
        cpu_write(REG_AES_ICR, 32'h0000_0003);
        cpu_write(REG_AES_CR, 32'h0);

        // 4b. 验证 MODE=1（密钥派生）下 CHMOD[2:0] 无关，不触发故障（RM0481 §39.4.9）
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd0, 1'b0, 1'b0, 2'd1, 2'd0, 1'b1));
        aes_wait_ccf();
        aes_clear_ccf();
        cpu_read_check(STI_MON_BASE + MON_OFF_ITAMP, 32'h0000_0000);
        cpu_read_check(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd0, 1'b0, 1'b0, 2'd1, 2'd0, 1'b0));

        // 5. 非法 MODE=3 启动应触发防篡改锁定 m_aes_itamp_out=1 并清空密钥
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd3, 2'd0, 1'b1));
        repeat (5) @(posedge aes_hclk);
        cpu_read_check(STI_MON_BASE + MON_OFF_ITAMP, 32'h0000_0001);
        cpu_read_check(REG_AES_SR, 32'h0000_0000); // KEYVALID 清零

        $display("[FINISH] PASS");
        $finish;
    end
endmodule
