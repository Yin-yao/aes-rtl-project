`timescale 1ns/1ps

module tb_edge_gcm256_empty;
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

    localparam [255:0] K256    = 256'h00010203_04050607_08090a0b_0c0d0e0f_10111213_14151617_18191a1b_1c1d1e1f;
    localparam [127:0] IV_G256 = 128'h11223344_55667788_99aabbcc_00000002;
    localparam [127:0] K128    = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;
    localparam [127:0] IV_WRAP = 128'haabbccdd_11223344_55667788_ffffffff;
    localparam [127:0] PB1     = 128'hd9313225_f88406e5_a55909c5_aff5269a;
    localparam [127:0] PB2     = 128'h86a7a953_1534f7da_2e4c303d_8a318a72;

    initial begin
        cpu_bus_init();
        @(posedge rst_n);
        repeat (2) @(posedge aes_hclk);

        // 1. AES-256 GCM (跳过 Header 零 AAD，全0与全1块)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd3, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key256(K256, 1'b0);
        aes_load_iv(IV_G256);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd3, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_wait_ccf(); aes_clear_ccf();

        // 直接进入 Payload (跳过 Header)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd3, 2'd2, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(128'h0);
        aes_wait_ccf();
        aes_check_block(128'h61c9e933_fc3fc474_52b5827a_59af663b);
        aes_clear_ccf();

        aes_feed_block(128'hffffffff_ffffffff_ffffffff_ffffffff);
        aes_wait_ccf();
        aes_check_block(128'h08c5e282_d5f89c7c_1f655192_960b63e9);
        aes_clear_ccf();

        // Final (AAD=0, Pay=256b = 0x100)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd3, 2'd3, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(128'h00000000_00000000_00000000_00000100);
        aes_wait_ccf();
        aes_check_block(128'h6a635c93_d1f5dc60_c82a05e1_157460c6);
        aes_clear_ccf();
        cpu_write(REG_AES_CR, 32'h0);

        // 2. CTR-128 32-bit 计数器 0xFFFFFFFF -> 0x00000000 回绕（高 96-bit Nonce 绝不受进位影响）
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd2, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K128, 1'b0);
        aes_load_iv(IV_WRAP);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd2, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(PB1); aes_wait_ccf(); aes_check_block(128'hfc32fa66_b1f767ef_644c0731_32d3bd43); aes_clear_ccf();
        aes_feed_block(PB2); aes_wait_ccf(); aes_check_block(128'h29d932c4_7d7d9896_4fdcbeef_79016980); aes_clear_ccf();
        cpu_read_check(REG_AES_IVR0, 32'h0000_0001);
        cpu_read_check(REG_AES_IVR1, 32'h5566_7788);

        $display("[FINISH] PASS");
        $finish;
    end
endmodule
