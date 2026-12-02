`timescale 1ns/1ps

module tb_basic_ctr_swap;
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

    localparam [127:0] K128   = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;
    localparam [127:0] P1     = 128'h6bc1bee2_2e409f96_e93d7e11_7393172a;
    localparam [127:0] P2     = 128'hae2d8a57_1e03ac9c_9eb76fac_45af8e51;
    localparam [127:0] C1_CTR = 128'h288028c7_1599c5a8_dd53c267_1b86b813;
    localparam [127:0] C2_CTR = 128'hab25397a_d21f8b4b_94892b65_cf891edd;
    localparam [127:0] IV_CTR = 128'hf0f1f2f3_f4f5f6f7_f8f9fafb_00000001;

    // 表格 390 示例值: 0x4E6F7720 0x69732074
    function [31:0] sw_swap;
        input [31:0] w;
        input [1:0]  dt;
        integer bi;
        begin
            case (dt)
                2'd0: sw_swap = w;
                2'd1: sw_swap = {w[15:0], w[31:16]};
                2'd2: sw_swap = {w[7:0], w[15:8], w[23:16], w[31:24]};
                2'd3: for (bi = 0; bi < 32; bi = bi + 1) sw_swap[bi] = w[31 - bi];
                default: sw_swap = w;
            endcase
        end
    endfunction

    integer d;
    reg [127:0] p_sw, c_exp_sw;

    initial begin
        cpu_bus_init();
        @(posedge rst_n);
        repeat (2) @(posedge aes_hclk);

        // 1. CTR-128 加密 + 解密 (2块，验证无需密钥派生)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd2, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K128, 1'b0);
        aes_load_iv(IV_CTR);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd2, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(P1); aes_wait_ccf(); aes_check_block(C1_CTR); aes_clear_ccf();
        aes_feed_block(P2); aes_wait_ccf(); aes_check_block(C2_CTR); aes_clear_ccf();
        cpu_read_check(REG_AES_IVR0, 32'h0000_0003); // 计数器已递增到 3
        cpu_write(REG_AES_CR, 32'h0);

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd2, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b0));
        aes_load_iv(IV_CTR);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd2, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_feed_block(C1_CTR); aes_wait_ccf(); aes_check_block(P1); aes_clear_ccf();
        aes_feed_block(C2_CTR); aes_wait_ccf(); aes_check_block(P2); aes_clear_ccf();
        cpu_write(REG_AES_CR, 32'h0);

        // 2. 全部 4 种 DATATYPE 数据交换测试 (0=无, 1=半字, 2=字节, 3=比特)
        for (d = 0; d < 4; d = d + 1) begin
            p_sw     = { sw_swap(P1[127:96], d[1:0]), sw_swap(P1[95:64], d[1:0]),
                         sw_swap(P1[63:32],  d[1:0]), sw_swap(P1[31:0],  d[1:0]) };
            c_exp_sw = { sw_swap(C1_CTR[127:96], d[1:0]), sw_swap(C1_CTR[95:64], d[1:0]),
                         sw_swap(C1_CTR[63:32],  d[1:0]), sw_swap(C1_CTR[31:0],  d[1:0]) };
            cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd2, 2'd0, 1'b0, 1'b0, 2'd0, d[1:0], 1'b0));
            aes_load_iv(IV_CTR);
            cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd2, 2'd0, 1'b0, 1'b0, 2'd0, d[1:0], 1'b1));
            aes_feed_block(p_sw);
            aes_wait_ccf();
            aes_check_block(c_exp_sw);
            aes_clear_ccf();
            cpu_write(REG_AES_CR, 32'h0);
        end

        $display("[FINISH] PASS");
        $finish;
    end
endmodule
