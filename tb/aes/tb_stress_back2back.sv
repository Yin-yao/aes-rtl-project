`timescale 1ns/1ps

module tb_stress_back2back;
    localparam integer T_AES_HCLK = 10;
    localparam integer AHB_ADDR_W = 12;
    localparam integer NUM_BLOCKS = 64;

    reg aes_hclk;
    reg rst_n;

`include "clock.vh"
`include "dut.vh"

    initial begin
        #1000000;
        $display("[ERROR] time= %0t, watchdog timeout", $time);
        $display("[FINISH] FAIL");
        $finish;
    end

    localparam [127:0] K128   = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;
    localparam [127:0] IV_CBC = 128'h00010203_04050607_08090a0b_0c0d0e0f;

    reg [127:0] pt_arr [0:NUM_BLOCKS-1];
    reg [127:0] ct_arr [0:NUM_BLOCKS-1];
    reg [31:0]  w0, w1, w2, w3;
    reg [31:0]  u0, u1, u2, u3;
    integer     idx;

    initial begin
        cpu_bus_init();
        for (idx = 0; idx < NUM_BLOCKS; idx = idx + 1) begin
            u0 = 32'h1000_0000 + idx[31:0];
            u1 = 32'h2000_0000 ^ (idx[31:0] * 32'h0101_0101);
            u2 = 32'hA5A5_0000 + (idx[31:0] * 32'd17);
            u3 = 32'h55AA_FFFF - (idx[31:0] * 32'd31);
            pt_arr[idx] = {u0, u1, u2, u3};
        end

        @(posedge rst_n);
        repeat (2) @(posedge aes_hclk);

        // 1. 连续 64 块背靠背 CBC-128 加密
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K128, 1'b0);
        aes_load_iv(IV_CBC);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));

        for (idx = 0; idx < NUM_BLOCKS; idx = idx + 1) begin
            aes_feed_block(pt_arr[idx]);
            aes_wait_ccf();
            cpu_read(REG_AES_DOUTR, w0);
            cpu_read(REG_AES_DOUTR, w1);
            cpu_read(REG_AES_DOUTR, w2);
            cpu_read(REG_AES_DOUTR, w3);
            ct_arr[idx] = {w0, w1, w2, w3};
            aes_clear_ccf();
        end
        cpu_write(REG_AES_CR, 32'h0);

        // 2. 密钥派生 + 连续 64 块背靠背 CBC-128 解密还原校验
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd1, 2'd0, 1'b1));
        aes_wait_ccf();
        aes_clear_ccf();

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b0));
        aes_load_iv(IV_CBC);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd1, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));

        for (idx = 0; idx < NUM_BLOCKS; idx = idx + 1) begin
            aes_feed_block(ct_arr[idx]);
            aes_wait_ccf();
            aes_check_block(pt_arr[idx]);
            aes_clear_ccf();
        end

        if ($time < 10000) begin
            $display("[ERROR] time= %0t, stress duration < 1000 cycles", $time);
            $display("[FINISH] FAIL");
            $finish;
        end

        $display("[FINISH] PASS");
        $finish;
    end
endmodule
