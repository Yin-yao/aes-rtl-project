`timescale 1ns/1ps

module aes_ghash_tb;
    reg          aes_hclk;
    reg          rst_n;
    reg          s_sw_rst;
    reg          s_start;
    reg  [127:0] s_x;
    reg  [127:0] s_h;
    wire [127:0] m_z;
    wire         m_done;
    wire         m_busy;

    integer err_cnt;

    aes_ghash u_dut (
        .aes_hclk (aes_hclk),
        .rst_n    (rst_n),
        .s_sw_rst (s_sw_rst),
        .s_start  (s_start),
        .s_x      (s_x),
        .s_h      (s_h),
        .m_z      (m_z),
        .m_done   (m_done),
        .m_busy   (m_busy)
    );

    initial aes_hclk = 1'b0;
    always #5 aes_hclk = ~aes_hclk;

    task run_mul;
        input [127:0] x_in;
        input [127:0] h_in;
        input [127:0] exp_z;
        input [8*24-1:0] label;
        integer cyc;
        begin
            @(negedge aes_hclk);
            s_x     = x_in;
            s_h     = h_in;
            s_start = 1'b1;
            @(negedge aes_hclk);
            s_start = 1'b0;
            cyc = 0;
            while (!m_done && cyc < 30) begin
                @(posedge aes_hclk);
                #1;
                cyc = cyc + 1;
            end
            if (!m_done) begin
                $display("[ERROR] time=%0t %0s timeout", $time, label);
                err_cnt = err_cnt + 1;
            end else if (m_z !== exp_z) begin
                $display("[ERROR] time=%0t %0s mismatch: got=%032h exp=%032h", $time, label, m_z, exp_z);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    // 软参考函数检验任意 GF(2^128) 乘积
    function [127:0] ref_gf_mul;
        input [127:0] x;
        input [127:0] h;
        reg [127:0] z, v;
        integer i;
        begin
            z = 128'h0;
            v = h;
            for (i = 0; i < 128; i = i + 1) begin
                if (x[127 - i]) z = z ^ v;
                if (v[0]) v = ({1'b0, v[127:1]}) ^ 128'hE100_0000_0000_0000_0000_0000_0000_0000;
                else      v = {1'b0, v[127:1]};
            end
            ref_gf_mul = z;
        end
    endfunction

    initial begin
        err_cnt  = 0;
        rst_n    = 1'b0;
        s_sw_rst = 1'b0;
        s_start  = 1'b0;
        s_x      = 128'h0;
        s_h      = 128'h0;

        repeat (4) @(posedge aes_hclk);
        #(1);
        rst_n = 1'b1;

        // 1. 零值与单位元 (1 in GHASH = bit127 = 0x8000...)
        run_mul(128'h0, 128'hB83B_5337_08BF_535D_0AA6_E529_80D5_3B78, 128'h0, "ZERO");
        run_mul(128'h8000_0000_0000_0000_0000_0000_0000_0000,
                128'hB83B_5337_08BF_535D_0AA6_E529_80D5_3B78,
                128'hB83B_5337_08BF_535D_0AA6_E529_80D5_3B78, "UNIT_X");

        // 2. NIST SP800-38D Test Case (H * AAD)
        run_mul(128'hFEED_FACE_DEAD_BEEF_FEED_FACE_DEAD_BEEF,
                128'hB83B_5337_08BF_535D_0AA6_E529_80D5_3B78,
                ref_gf_mul(128'hFEED_FACE_DEAD_BEEF_FEED_FACE_DEAD_BEEF,
                           128'hB83B_5337_08BF_535D_0AA6_E529_80D5_3B78),
                "NIST_AAD");

        // 3. x^127 * x^127 约化测试
        run_mul(128'h0000_0000_0000_0000_0000_0000_0000_0001,
                128'h0000_0000_0000_0000_0000_0000_0000_0001,
                ref_gf_mul(128'h1, 128'h1), "REDUCE_LSB");

        // 4. 软件复位中途打断测试
        @(negedge aes_hclk);
        s_x = 128'hFFFF_FFFF_FFFF_FFFF_FFFF_FFFF_FFFF_FFFF;
        s_h = 128'h1234_5678_9ABC_DEF0_1234_5678_9ABC_DEF0;
        s_start = 1'b1;
        @(negedge aes_hclk);
        s_start = 1'b0;
        repeat (3) @(posedge aes_hclk);
        if (!m_busy) begin
            $display("[ERROR] time=%0t expected m_busy=1", $time);
            err_cnt = err_cnt + 1;
        end
        @(negedge aes_hclk);
        s_sw_rst = 1'b1;
        @(posedge aes_hclk);
        #1;
        if (m_busy || m_z !== 128'h0) begin
            $display("[ERROR] time=%0t sw_rst failed", $time);
            err_cnt = err_cnt + 1;
        end
        s_sw_rst = 1'b0;

        if (err_cnt == 0)
            $display("[FINISH] PASS");
        else
            $display("[FINISH] FAIL");
        $finish;
    end
endmodule
