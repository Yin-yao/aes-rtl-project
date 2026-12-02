`timescale 1ns/1ps

module aes_core_tb;
    reg          aes_hclk;
    reg          rst_n;
    reg          s_sw_rst;
    reg          s_keysize;
    reg          s_start;
    reg  [1:0]   s_op;
    reg  [127:0] s_data_in;
    wire [127:0] m_data_out;
    wire         m_done;
    wire         m_busy;

    reg  [255:0] tb_key;
    reg          tb_key_clr;
    wire         ke_init;
    wire [1:0]   ke_mode;
    wire         ke_next;
    wire [3:0]   ke_round;
    wire [127:0] ke_rkey;

    integer err_cnt;

    aes_key_exp u_key_exp (
        .aes_hclk  (aes_hclk),
        .rst_n     (rst_n),
        .s_sw_rst  (s_sw_rst),
        .s_keysize (s_keysize),
        .s_key     (tb_key),
        .s_key_clr (tb_key_clr),
        .s_init    (ke_init),
        .s_mode    (ke_mode),
        .s_next    (ke_next),
        .s_round   (ke_round),
        .m_rkey    (ke_rkey)
    );

    aes_core u_dut (
        .aes_hclk   (aes_hclk),
        .rst_n      (rst_n),
        .s_sw_rst   (s_sw_rst),
        .s_keysize  (s_keysize),
        .s_start    (s_start),
        .s_op       (s_op),
        .s_data_in  (s_data_in),
        .m_data_out (m_data_out),
        .m_done     (m_done),
        .m_busy     (m_busy),
        .m_ke_init  (ke_init),
        .m_ke_mode  (ke_mode),
        .m_ke_next  (ke_next),
        .m_ke_round (ke_round),
        .s_rkey     (ke_rkey)
    );

    initial aes_hclk = 1'b0;
    always #5 aes_hclk = ~aes_hclk;

    task run_core;
        input [1:0]   op;
        input         ksize;
        input [255:0] key;
        input [127:0] din;
        input [127:0] exp_dout;
        input [8*24-1:0] label;
        integer cyc;
        begin
            @(negedge aes_hclk);
            s_op      = op;
            s_keysize = ksize;
            tb_key    = key;
            s_data_in = din;
            s_start   = 1'b1;
            @(negedge aes_hclk);
            s_start   = 1'b0;
            cyc = 0;
            while (!m_done && cyc < 30) begin
                @(posedge aes_hclk);
                #1;
                cyc = cyc + 1;
            end
            if (!m_done) begin
                $display("[ERROR] time=%0t %0s timeout", $time, label);
                err_cnt = err_cnt + 1;
            end else if (m_data_out !== exp_dout) begin
                $display("[ERROR] time=%0t %0s mismatch: got=%032h exp=%032h", $time, label, m_data_out, exp_dout);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    initial begin
        err_cnt    = 0;
        rst_n      = 1'b0;
        s_sw_rst   = 1'b0;
        s_keysize  = 1'b0;
        s_start    = 1'b0;
        s_op       = 2'd0;
        s_data_in  = 128'h0;
        tb_key     = 256'h0;
        tb_key_clr = 1'b0;

        repeat (4) @(posedge aes_hclk);
        #(1);
        rst_n = 1'b1;

        // 1. FIPS 197 AES-128 加密 / 派生 / 解密
        run_core(2'd0, 1'b0, {128'h0, 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c},
                 128'h6bc1bee2_2e409f96_e93d7e11_7393172a,
                 128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97, "AES128_ENC");

        run_core(2'd1, 1'b0, {128'h0, 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c},
                 128'h0, 128'h0, "AES128_DRV");

        run_core(2'd2, 1'b0, {128'h0, 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c},
                 128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97,
                 128'h6bc1bee2_2e409f96_e93d7e11_7393172a, "AES128_DEC");

        // 2. FIPS 197 C.3 AES-256 加密 / 派生 / 解密
        run_core(2'd0, 1'b1, 256'h00010203_04050607_08090a0b_0c0d0e0f_10111213_14151617_18191a1b_1c1d1e1f,
                 128'h00112233_44556677_8899aabb_ccddeeff,
                 128'h8ea2b7ca_516745bf_eafc4990_4b496089, "AES256_ENC");

        run_core(2'd1, 1'b1, 256'h00010203_04050607_08090a0b_0c0d0e0f_10111213_14151617_18191a1b_1c1d1e1f,
                 128'h0, 128'h0, "AES256_DRV");

        run_core(2'd2, 1'b1, 256'h00010203_04050607_08090a0b_0c0d0e0f_10111213_14151617_18191a1b_1c1d1e1f,
                 128'h8ea2b7ca_516745bf_eafc4990_4b496089,
                 128'h00112233_44556677_8899aabb_ccddeeff, "AES256_DEC");

        if (err_cnt == 0)
            $display("[FINISH] PASS");
        else
            $display("[FINISH] FAIL");
        $finish;
    end
endmodule
