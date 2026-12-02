`timescale 1ns/1ps

module tb_basic_gcm_gmac;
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

    localparam [127:0] K_GCM   = 128'hfeffe992_8665731c_6d6a8f94_67308308;
    localparam [127:0] IV_GCM  = 128'hcafebabe_facedbad_decaf888_00000002;
    localparam [127:0] AAD_GCM = 128'hfeedface_deadbeef_feedface_deadbeef;
    localparam [127:0] P1_GCM  = 128'hd9313225_f88406e5_a55909c5_aff5269a;
    localparam [127:0] P2_GCM  = 128'h86a7a953_00000000_00000000_00000000;
    localparam [127:0] C1_GCM  = 128'h42831ec2_21777424_4b7221b7_84d0d49c;
    localparam [127:0] TAG_GCM = 128'h9614fc12_2951aa34_f4d844ea_e2b103d3;
    localparam [127:0] TAG_GMAC = 128'h54df474f_4e71a9ef_8a09bf30_da7b1a92;

    reg [31:0] tmp;
    initial begin
        cpu_bus_init();
        @(posedge rst_n);
        repeat (2) @(posedge aes_hclk);

        // 1. GCM-128 加密 (同时启用 DATATYPE=2 测试 Final 长度块不交换而 Tag 交换！)
        // 先用 DATATYPE=0 跑完整加密与解密
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K_GCM, 1'b0);
        aes_load_iv(IV_GCM);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_wait_ccf(); aes_clear_ccf();

        // Header
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd1, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(AAD_GCM);
        aes_wait_ccf(); aes_clear_ccf();

        // Payload (16B + 4B with NPBLB=12)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd2, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(P1_GCM); aes_wait_ccf(); aes_check_block(C1_GCM); aes_clear_ccf();
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd12, 1'b0, 3'd3, 2'd2, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(P2_GCM); aes_wait_ccf();
        cpu_read_check(REG_AES_DOUTR, 32'he3aa212f);
        cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp);
        aes_clear_ccf();

        // Final (保持 EN=1)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd3, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(128'h00000000_00000080_00000000_000000a0);
        aes_wait_ccf(); aes_check_block(TAG_GCM); aes_clear_ccf();
        cpu_write(REG_AES_CR, 32'h0);

        // 2. GCM-128 认证解密验证 (校验明文还原及相同 TAG)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b0));
        aes_load_iv(IV_GCM);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd0, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_wait_ccf(); aes_clear_ccf();

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd1, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_feed_block(AAD_GCM); aes_wait_ccf(); aes_clear_ccf();

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd2, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_feed_block(C1_GCM); aes_wait_ccf(); aes_check_block(P1_GCM); aes_clear_ccf();
        aes_feed_block(128'he3aa212f_00000000_00000000_00000000); aes_wait_ccf();
        cpu_read_check(REG_AES_DOUTR, 32'h86a7a953);
        cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp); cpu_read(REG_AES_DOUTR, tmp);
        aes_clear_ccf();

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd3, 1'b0, 1'b0, 2'd2, 2'd0, 1'b1));
        aes_feed_block(128'h00000000_00000080_00000000_000000a0);
        aes_wait_ccf(); aes_check_block(TAG_GCM); aes_clear_ccf();
        cpu_write(REG_AES_CR, 32'h0);

        // 3. GMAC-128 (跳过 Payload，且验证 DATATYPE=2 下 Final 长度块不交换而 Tag 执行字节交换)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd0, 1'b0, 1'b0, 2'd0, 2'd2, 1'b0));
        aes_load_iv(IV_GCM);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd0, 1'b0, 1'b0, 2'd0, 2'd2, 1'b1));
        aes_wait_ccf(); aes_clear_ccf();

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd1, 1'b0, 1'b0, 2'd0, 2'd2, 1'b1));
        // AAD 按字节交换传入: feedface -> ce fa ed fe
        aes_feed_block(128'hcefaedfe_efbeadde_cefaedfe_efbeadde);
        aes_wait_ccf(); aes_clear_ccf();

        // Final 阶段输入长度不交换，输出 Tag 按字节交换
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd3, 1'b0, 1'b0, 2'd0, 2'd2, 1'b1));
        aes_feed_block(128'h00000000_00000080_00000000_00000000);
        aes_wait_ccf();
        aes_check_block(128'h4f47df54_efa9714e_30bf098a_921a7bda);
        aes_clear_ccf();

        $display("[FINISH] PASS");
        $finish;
    end
endmodule
