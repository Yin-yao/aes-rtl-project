`timescale 1ns/1ps

module tb_reset_basic;
    localparam integer T_AES_HCLK = 10;
    localparam integer AHB_ADDR_W = 12;

    reg aes_hclk;
    reg rst_n;

`include "clock.vh"
`include "dut.vh"

    initial begin
        #100000;
        $display("[ERROR] time= %0t, watchdog timeout", $time);
        $display("[FINISH] FAIL");
        $finish;
    end

    integer i;
    initial begin
        cpu_bus_init();
        @(posedge rst_n);
        repeat (2) @(posedge aes_hclk);

        // 1. 核对全部可读寄存器上电复位值
        cpu_read_check(REG_AES_CR,  32'h0000_0000);
        cpu_read_check(REG_AES_SR,  32'h0000_0000);
        cpu_read_check(REG_AES_IER, 32'h0000_0000);
        cpu_read_check(REG_AES_ISR, 32'h0000_0000);
        for (i = 0; i < 4; i = i + 1)
            cpu_read_check(REG_AES_IVR0 + i*4, 32'h0000_0000);
        for (i = 0; i < 8; i = i + 1)
            cpu_read_check(REG_AES_SUSPR0 + i*4, 32'h0000_0000);
        cpu_read_check(STI_MON_BASE + MON_OFF_PINS, 32'h0000_0000);

        // 2. 配置 CR/KEY/IV/SUSPR/IER 后触发 IPRST 软件复位，验证除 IPRST 外全清零
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd3, 1'b1, 3'd1, 2'd0, 1'b0, 1'b0, 2'd0, 2'd2, 1'b0));
        aes_load_key256(256'h00010203_04050607_08090a0b_0c0d0e0f_10111213_14151617_18191a1b_1c1d1e1f, 1'b0);
        aes_load_iv(128'h11223344_55667788_99aabbcc_ddeeff00);
        cpu_write(REG_AES_SUSPR0, 32'hA5A5_5A5A);
        cpu_write(REG_AES_IER, 32'h0000_0007);
        cpu_read_check(REG_AES_SR, 32'h0000_0080); // KEYVALID=1

        // 置位 IPRST (bit31)
        cpu_write(REG_AES_CR, 32'h8000_0000);
        cpu_read_check(REG_AES_CR, 32'h8000_0000);
        cpu_read_check(REG_AES_SR, 32'h0000_0000);
        cpu_read_check(REG_AES_IER, 32'h0000_0000);
        cpu_read_check(REG_AES_IVR0, 32'h0000_0000);
        cpu_read_check(REG_AES_SUSPR0, 32'h0000_0000);

        // 释放 IPRST
        cpu_write(REG_AES_CR, 32'h0000_0000);
        cpu_read_check(REG_AES_CR, 32'h0000_0000);

        $display("[FINISH] PASS");
        $finish;
    end
endmodule
