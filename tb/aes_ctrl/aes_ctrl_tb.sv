`timescale 1ns/1ps

module aes_ctrl_tb;
    reg          aes_hclk;
    reg          rst_n;
    reg          s_sw_rst;
    reg          s_keysize;
    wire         m_dma_in_req;
    reg          s_dma_in_ack;
    wire         m_dma_out_req;
    reg          s_dma_out_ack;
    reg          s_en;
    reg  [1:0]   s_mode;
    reg  [2:0]   s_chmod;
    reg  [1:0]   s_gcmph;
    reg          s_gcmph_wr_pulse;
    reg  [3:0]   s_npblb;
    reg          s_dmainen;
    reg          s_dmaouten;
    reg  [127:0] s_din_block;
    reg          s_din_valid;
    reg          s_dout_done;
    reg  [127:0] s_iv;
    reg  [255:0] s_susp;
    wire         m_busy;
    wire         m_ccf_set;
    wire         m_en_clr;
    wire         m_in_phase;
    wire         m_out_phase;
    wire         m_din_noswap;
    wire [127:0] m_dout_block;
    wire         m_dout_load;
    wire         m_iv_we;
    wire [127:0] m_iv_wdata;
    wire         m_susp_we;
    wire [255:0] m_susp_wdata;
    wire         m_fault;

    wire         core_start;
    wire [1:0]   core_op;
    wire [127:0] core_din;
    wire [127:0] core_dout;
    wire         core_done;
    wire         core_busy;
    wire         ke_init;
    wire [1:0]   ke_mode;
    wire         ke_next;
    wire [3:0]   ke_round;
    wire [127:0] ke_rkey;
    wire         gh_start;
    wire [127:0] gh_x;
    wire [127:0] gh_h;
    wire [127:0] gh_z;
    wire         gh_done;
    wire         gh_busy;

    reg [255:0]  tb_key;
    reg          tb_key_clr;
    reg          ccf_latch;
    reg [127:0]  dout_latch;
    integer      err_cnt;

    aes_key_exp u_ke (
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

    aes_core u_core (
        .aes_hclk   (aes_hclk),
        .rst_n      (rst_n),
        .s_sw_rst   (s_sw_rst),
        .s_keysize  (s_keysize),
        .s_start    (core_start),
        .s_op       (core_op),
        .s_data_in  (core_din),
        .m_data_out (core_dout),
        .m_done     (core_done),
        .m_busy     (core_busy),
        .m_ke_init  (ke_init),
        .m_ke_mode  (ke_mode),
        .m_ke_next  (ke_next),
        .m_ke_round (ke_round),
        .s_rkey     (ke_rkey)
    );

    aes_ghash u_gh (
        .aes_hclk (aes_hclk),
        .rst_n    (rst_n),
        .s_sw_rst (s_sw_rst),
        .s_start  (gh_start),
        .s_x      (gh_x),
        .s_h      (gh_h),
        .m_z      (gh_z),
        .m_done   (gh_done),
        .m_busy   (gh_busy)
    );

    aes_ctrl u_dut (
        .aes_hclk         (aes_hclk),
        .rst_n            (rst_n),
        .s_sw_rst         (s_sw_rst),
        .s_keysize        (s_keysize),
        .m_dma_in_req     (m_dma_in_req),
        .s_dma_in_ack     (s_dma_in_ack),
        .m_dma_out_req    (m_dma_out_req),
        .s_dma_out_ack    (s_dma_out_ack),
        .s_en             (s_en),
        .s_mode           (s_mode),
        .s_chmod          (s_chmod),
        .s_gcmph          (s_gcmph),
        .s_gcmph_wr_pulse (s_gcmph_wr_pulse),
        .s_npblb          (s_npblb),
        .s_dmainen        (s_dmainen),
        .s_dmaouten       (s_dmaouten),
        .s_din_block      (s_din_block),
        .s_din_valid      (s_din_valid),
        .s_dout_done      (s_dout_done),
        .s_iv             (s_iv),
        .s_susp           (s_susp),
        .m_busy           (m_busy),
        .m_ccf_set        (m_ccf_set),
        .m_en_clr         (m_en_clr),
        .m_in_phase       (m_in_phase),
        .m_out_phase      (m_out_phase),
        .m_din_noswap     (m_din_noswap),
        .m_dout_block     (m_dout_block),
        .m_dout_load      (m_dout_load),
        .m_iv_we          (m_iv_we),
        .m_iv_wdata       (m_iv_wdata),
        .m_susp_we        (m_susp_we),
        .m_susp_wdata     (m_susp_wdata),
        .m_fault          (m_fault),
        .m_core_start     (core_start),
        .m_core_op        (core_op),
        .m_core_din       (core_din),
        .s_core_dout      (core_dout),
        .s_core_done      (core_done),
        .s_core_busy      (core_busy),
        .m_gh_start       (gh_start),
        .m_gh_x           (gh_x),
        .m_gh_h           (gh_h),
        .s_gh_z           (gh_z),
        .s_gh_done        (gh_done),
        .s_gh_busy        (gh_busy)
    );

    initial aes_hclk = 1'b0;
    always #5 aes_hclk = ~aes_hclk;

    // 模拟 regfile 的 IV / SUSPR / EN_CLR / CCF / DOUT 行为
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            s_iv       <= 128'h0;
            s_susp     <= 256'h0;
            ccf_latch  <= 1'b0;
            dout_latch <= 128'h0;
        end else begin
            if (m_iv_we)     s_iv   <= m_iv_wdata;
            if (m_susp_we)   s_susp <= m_susp_wdata;
            if (m_en_clr)    s_en   <= 1'b0;
            if (m_ccf_set)   ccf_latch <= 1'b1;
            if (m_dout_load) dout_latch <= m_dout_block;
        end
    end

    task wait_ccf;
        input [8*24-1:0] label;
        integer cyc;
        begin
            cyc = 0;
            while (!ccf_latch && cyc < 100) begin
                @(posedge aes_hclk);
                #1;
                cyc = cyc + 1;
            end
            if (!ccf_latch) begin
                $display("[ERROR] time=%0t %0s CCF timeout", $time, label);
                err_cnt = err_cnt + 1;
            end
            @(negedge aes_hclk);
            ccf_latch = 1'b0;
        end
    endtask

    task feed_block_and_read;
        input [127:0] din;
        input         has_out;
        input [127:0] exp_out;
        input [8*24-1:0] label;
        begin
            @(negedge aes_hclk);
            s_din_block = din;
            s_din_valid = 1'b1;
            @(posedge aes_hclk);
            @(negedge aes_hclk);
            s_din_valid = 1'b0;
            wait_ccf(label);
            if (has_out) begin
                if (dout_latch !== exp_out) begin
                    $display("[ERROR] time=%0t %0s mismatch got=%032h exp=%032h",
                             $time, label, dout_latch, exp_out);
                    err_cnt = err_cnt + 1;
                end
                @(negedge aes_hclk);
                s_dout_done = 1'b1;
                @(posedge aes_hclk);
                @(negedge aes_hclk);
                s_dout_done = 1'b0;
            end
        end
    endtask

    integer dma_i;
    initial begin
        err_cnt          = 0;
        rst_n            = 1'b0;
        s_sw_rst         = 1'b0;
        s_keysize        = 1'b0;
        s_dma_in_ack     = 1'b0;
        s_dma_out_ack    = 1'b0;
        s_en             = 1'b0;
        s_mode           = 2'd0;
        s_chmod          = 3'd0;
        s_gcmph          = 2'd0;
        s_gcmph_wr_pulse = 1'b0;
        s_npblb          = 4'd0;
        s_dmainen        = 1'b0;
        s_dmaouten       = 1'b0;
        s_din_block      = 128'h0;
        s_din_valid      = 1'b0;
        s_dout_done      = 1'b0;
        tb_key           = 256'h0;
        tb_key_clr       = 1'b0;

        repeat (4) @(posedge aes_hclk);
        #(1);
        rst_n = 1'b1;

        // 1. CBC-128 加密 + 密钥派生 + CBC-128 解密 (2块)
        @(negedge aes_hclk);
        tb_key    = {128'h0, 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c};
        s_keysize = 1'b0;
        s_chmod   = 3'd1;
        s_mode    = 2'd0;
        s_iv      = 128'h00010203_04050607_08090a0b_0c0d0e0f;
        s_en      = 1'b1;
        feed_block_and_read(128'h6bc1bee2_2e409f96_e93d7e11_7393172a, 1'b1,
                            128'h7649abac_8119b246_cee98e9b_12e9197d, "CBC128_E1");
        feed_block_and_read(128'hae2d8a57_1e03ac9c_9eb76fac_45af8e51, 1'b1,
                            128'h5086cb9b_507219ee_95db113a_917678b2, "CBC128_E2");
        @(negedge aes_hclk); s_en = 1'b0; @(posedge aes_hclk);

        // 密钥派生 -> 解密还原
        @(negedge aes_hclk);
        s_mode = 2'd1; s_en = 1'b1;
        wait_ccf("CBC_DRV");
        @(negedge aes_hclk);
        s_mode = 2'd2;
        s_iv   = 128'h00010203_04050607_08090a0b_0c0d0e0f;
        s_en   = 1'b1;
        feed_block_and_read(128'h7649abac_8119b246_cee98e9b_12e9197d, 1'b1,
                            128'h6bc1bee2_2e409f96_e93d7e11_7393172a, "CBC128_D1");
        @(negedge aes_hclk); s_en = 1'b0; @(posedge aes_hclk);

        // 2. CTR-128 加密 (2块)
        @(negedge aes_hclk);
        s_chmod = 3'd2; s_mode = 2'd0;
        s_iv    = 128'hf0f1f2f3_f4f5f6f7_f8f9fafb_00000001;
        s_en    = 1'b1;
        feed_block_and_read(128'h6bc1bee2_2e409f96_e93d7e11_7393172a, 1'b1,
                            128'h288028c7_1599c5a8_dd53c267_1b86b813, "CTR128_E1");
        feed_block_and_read(128'hae2d8a57_1e03ac9c_9eb76fac_45af8e51, 1'b1,
                            128'hab25397a_d21f8b4b_94892b65_cf891edd, "CTR128_E2");
        @(negedge aes_hclk); s_en = 1'b0; @(posedge aes_hclk);

        // 3. GCM-128 加密 (16B AAD + 20B Payload -> 第2块 NPBLB=12 -> Tag)
        @(negedge aes_hclk);
        tb_key  = {128'h0, 128'hfeffe992_8665731c_6d6a8f94_67308308};
        s_chmod = 3'd3; s_mode = 2'd0; s_gcmph = 2'd0;
        s_iv    = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en    = 1'b1;
        wait_ccf("GCM_INIT");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_read(128'hfeedface_deadbeef_feedface_deadbeef, 1'b0, 128'h0, "GCM_HDR");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        feed_block_and_read(128'hd9313225_f88406e5_a55909c5_aff5269a, 1'b1,
                            128'h42831ec2_21777424_4b7221b7_84d0d49c, "GCM_PAY1");
        @(negedge aes_hclk); s_npblb = 4'd12;
        s_din_block = 128'h86a7a953_00000000_00000000_00000000;
        s_din_valid = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_din_valid = 1'b0;
        wait_ccf("GCM_PAY2");
        if (dout_latch[127:96] !== 32'he3aa212f) begin
            $display("[ERROR] time=%0t GCM_PAY2 ct mismatch got=%08h exp=e3aa212f", $time, dout_latch[127:96]);
            err_cnt = err_cnt + 1;
        end
        @(negedge aes_hclk); s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3;
        feed_block_and_read(128'h00000000_00000080_00000000_000000a0, 1'b1,
                            128'h9614fc12_2951aa34_f4d844ea_e2b103d3, "GCM_TAG");
        @(negedge aes_hclk); s_en = 1'b0; @(posedge aes_hclk);

        // 4. GMAC-128 (跳过 Payload 直接 Final)
        @(negedge aes_hclk);
        s_chmod = 3'd3; s_mode = 2'd0; s_gcmph = 2'd0;
        s_iv    = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en    = 1'b1;
        wait_ccf("GMAC_INIT");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_read(128'hfeedface_deadbeef_feedface_deadbeef, 1'b0, 128'h0, "GMAC_HDR");
        @(negedge aes_hclk); s_gcmph = 2'd3;
        feed_block_and_read(128'h00000000_00000080_00000000_00000000, 1'b1,
                            128'h54df474f_4e71a9ef_8a09bf30_da7b1a92, "GMAC_TAG");
        @(negedge aes_hclk); s_en = 1'b0; @(posedge aes_hclk);

        // 5. CCM-128 C.1 示例 (RM0481 Page 21) + 加密与解密(NPBLB=12)
        @(negedge aes_hclk);
        tb_key  = {128'h0, 128'h40414243_44454647_48494a4b_4c4d4e4f};
        s_chmod = 3'd4; s_mode = 2'd0; s_gcmph = 2'd0;
        // B0 = 4F101112 13141516 00000000 00000004 (写入 IVR3..0)
        s_iv    = 128'h4f101112_13141516_00000000_00000004;
        s_en    = 1'b1;
        wait_ccf("CCM_INIT");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_read(128'h00080001_02030405_06070000_00000000, 1'b0, 128'h0, "CCM_HDR");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        s_din_block = 128'h20212223_00000000_00000000_00000000;
        s_din_valid = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_din_valid = 1'b0;
        wait_ccf("CCM_PAY");
        if (dout_latch[127:96] !== 32'h7162015b) begin
            $display("[ERROR] time=%0t CCM_PAY ct mismatch got=%08h exp=7162015b", $time, dout_latch[127:96]);
            err_cnt = err_cnt + 1;
        end
        @(negedge aes_hclk); s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        // 切换至 CCM Final (无需写入 DINR)
        @(negedge aes_hclk); s_gcmph = 2'd3; s_gcmph_wr_pulse = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_gcmph_wr_pulse = 1'b0;
        wait_ccf("CCM_FIN");
        if (dout_latch[127:96] !== 32'h4dac255d) begin
            $display("[ERROR] time=%0t CCM_TAG mismatch got=%08h exp=4dac255d", $time, dout_latch[127:96]);
            err_cnt = err_cnt + 1;
        end
        @(negedge aes_hclk); s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        @(negedge aes_hclk); s_en = 1'b0; @(posedge aes_hclk);

        // 6. DMA 双通道单次请求握手测试
        @(negedge aes_hclk);
        s_chmod = 3'd0; s_mode = 2'd0; s_dmainen = 1'b1; s_dmaouten = 1'b1; s_en = 1'b1;
        for (dma_i = 0; dma_i < 4; dma_i = dma_i + 1) begin
            while (!m_dma_in_req) @(posedge aes_hclk);
            @(negedge aes_hclk); s_dma_in_ack = 1'b1;
            @(posedge aes_hclk); @(negedge aes_hclk); s_dma_in_ack = 1'b0;
        end
        s_din_block = 128'h0; s_din_valid = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_din_valid = 1'b0;
        wait_ccf("DMA_ECB");
        for (dma_i = 0; dma_i < 4; dma_i = dma_i + 1) begin
            while (!m_dma_out_req) @(posedge aes_hclk);
            @(negedge aes_hclk); s_dma_out_ack = 1'b1;
            @(posedge aes_hclk); @(negedge aes_hclk); s_dma_out_ack = 1'b0;
        end
        s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;

        if (err_cnt == 0)
            $display("[FINISH] PASS");
        else
            $display("[FINISH] FAIL");
        $finish;
    end
endmodule
