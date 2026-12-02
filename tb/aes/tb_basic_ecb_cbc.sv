`timescale 1ns/1ps

module tb_basic_ecb_cbc;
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
    localparam [255:0] K256 = 256'h00010203_04050607_08090a0b_0c0d0e0f_10111213_14151617_18191a1b_1c1d1e1f;
    localparam [127:0] P1   = 128'h6bc1bee2_2e409f96_e93d7e11_7393172a;
    localparam [127:0] P2   = 128'hae2d8a57_1e03ac9c_9eb76fac_45af8e51;
    localparam [127:0] IV_C = 128'h00010203_04050607_08090a0b_0c0d0e0f;

    initial begin
        cpu_bus_init();
        @(posedge rst_n);
        repeat (2) @(posedge aes_hclk);

        // 1. ECB-128 加密 -> 密钥派生 -> 解密
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K128, 1'b0); // 升序
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(P1);
        aes_wait_ccf();
        aes_check_block(128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97);
        aes_clear_ccf();
        cpu_write(REG_AES_CR, 32'h0);

        // 密钥派生
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd1, 2'd0, 1'b1));
        aes_wait_ccf();
        aes_clear_ccf();
        cpu_read_check(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd1, 2'd0, 1'b0)); // EN 自动清零

        // 解密
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_feed_block(128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97);
        aes_wait_ccf();
        aes_check_block(P1);
        aes_clear_ccf();
        cpu_write(REG_AES_CR, 32'h0);

        // 2. ECB-256 加密 -> 密钥派生 -> 解密
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key256(K256, 1'b1); // 降序
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(128'h00112233_44556677_8899aabb_ccddeeff);
        aes_wait_ccf();
        aes_check_block(128'h8ea2b7ca_516745bf_eafc4990_4b496089);
        aes_clear_ccf();
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd0, 2'd0, 1'b0, 1'b0, 2'd1, 2'd0, 1'b0));
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd0, 2'd0, 1'b0, 1'b0, 2'd1, 2'd0, 1'b1));
        aes_wait_ccf();
        aes_clear_ccf();
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd0, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_feed_block(128'h8ea2b7ca_516745bf_eafc4990_4b496089);
        aes_wait_ccf();
        aes_check_block(128'h00112233_44556677_8899aabb_ccddeeff);
        aes_clear_ccf();
        cpu_write(REG_AES_CR, 32'h0);

        // 3. CBC-128 2 块加密 -> 降序载密钥派生 -> 解密
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K128, 1'b1);
        aes_load_iv(IV_C);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(P1);
        aes_wait_ccf();
        aes_check_block(128'h7649abac_8119b246_cee98e9b_12e9197d);
        aes_clear_ccf();
        aes_feed_block(P2);
        aes_wait_ccf();
        aes_check_block(128'h5086cb9b_507219ee_95db113a_917678b2);
        aes_clear_ccf();
        cpu_write(REG_AES_CR, 32'h0);

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd1, 2'd0, 1'b1));
        aes_wait_ccf();
        aes_clear_ccf();
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b0));
        aes_load_iv(IV_C);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_feed_block(128'h7649abac_8119b246_cee98e9b_12e9197d);
        aes_wait_ccf();
        aes_check_block(P1);
        aes_clear_ccf();
        aes_feed_block(128'h5086cb9b_507219ee_95db113a_917678b2);
        aes_wait_ccf();
        aes_check_block(P2);
        aes_clear_ccf();

        $display("[FINISH] PASS");
        $finish;
    end
endmodule
