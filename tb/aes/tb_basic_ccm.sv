`timescale 1ns/1ps

module tb_basic_ccm;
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

    localparam [127:0] K_CCM = 128'h40414243_44454647_48494a4b_4c4d4e4f;
    localparam [127:0] B0    = 128'h4f101112_13141516_00000000_00000004;
    localparam [127:0] B1    = 128'h00080001_02030405_06070000_00000000;
    localparam [127:0] B2    = 128'h20212223_00000000_00000000_00000000;

    reg [31:0] tmp;
    initial begin
        cpu_bus_init();
        @(posedge rst_n);
        repeat (2) @(posedge aes_hclk);

        // 1. CCM-128 加密 (RM0481 C.1 示例)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd4, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K_CCM, 1'b0);
        aes_load_iv(B0);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd4, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_wait_ccf(); aes_clear_ccf();

        // Header
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd4, 2'd1, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(B1); aes_wait_ccf(); aes_clear_ccf();

        // Payload (4B)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd4, 2'd2, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(B2); aes_wait_ccf();
        cpu_read_check(REG_AES_DOUTR, 32'h7162015b);
        cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp);
        aes_clear_ccf();

        // Final (写 GCMPH=3 无需写 DINR)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd4, 2'd3, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_wait_ccf();
        cpu_read_check(REG_AES_DOUTR, 32'h4dac255d);
        cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp);
        aes_clear_ccf();
        cpu_write(REG_AES_CR, 32'h0);

        // 2. CCM-128 认证解密验证 (需设置 NPBLB=12 清零低 12 字节后再送入 CBC-MAC！)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd4, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b0));
        aes_load_iv(B0);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd4, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_wait_ccf(); aes_clear_ccf();

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd4, 2'd1, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_feed_block(B1); aes_wait_ccf(); aes_clear_ccf();

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd12, 1'b0, 3'd4, 2'd2, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_feed_block(128'h7162015b_00000000_00000000_00000000);
        aes_wait_ccf();
        cpu_read_check(REG_AES_DOUTR, 32'h20212223);
        cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp);
        aes_clear_ccf();

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd4, 2'd3, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_wait_ccf();
        cpu_read_check(REG_AES_DOUTR, 32'h4dac255d);
        cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp);
        aes_clear_ccf();

        $display("[FINISH] PASS");
        $finish;
    end
endmodule
