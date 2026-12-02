`timescale 1ns/1ps

module aes_ctrl_verify_tb;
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
    reg          allow_fault;
    reg          mon_en;
    integer      err_cnt;
    integer      pass_cnt;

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

    // 模拟 regfile 寄存器更新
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

    // 连续协议不变量监视器
    reg prev_core_start, prev_gh_start, prev_ccf_set, prev_en_clr, prev_s_en;
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            prev_core_start <= 1'b0;
            prev_gh_start   <= 1'b0;
            prev_ccf_set    <= 1'b0;
            prev_en_clr     <= 1'b0;
            prev_s_en       <= 1'b0;
        end else begin
            prev_core_start <= core_start;
            prev_gh_start   <= gh_start;
            prev_ccf_set    <= m_ccf_set;
            prev_en_clr     <= m_en_clr;
            prev_s_en       <= s_en;
            if (mon_en) begin
                if (m_in_phase && m_out_phase) begin
                    $display("[FAIL] time=%0t m_in_phase and m_out_phase both high", $time);
                    err_cnt = err_cnt + 1;
                end
                if (!s_en && (m_in_phase || m_out_phase)) begin
                    $display("[FAIL] time=%0t phase active while s_en=0 (in=%b out=%b)",
                             $time, m_in_phase, m_out_phase);
                    err_cnt = err_cnt + 1;
                end
                if (!s_en && !prev_s_en && (m_dma_in_req || m_dma_out_req)) begin
                    $display("[FAIL] time=%0t dma req still active 1 cycle after s_en=0 (din_req=%b dout_req=%b)",
                             $time, m_dma_in_req, m_dma_out_req);
                    err_cnt = err_cnt + 1;
                end
                if (m_ccf_set && m_busy) begin
                    $display("[FAIL] time=%0t m_ccf_set asserted while m_busy=1", $time);
                    err_cnt = err_cnt + 1;
                end
                if (core_start && prev_core_start) begin
                    $display("[FAIL] time=%0t m_core_start high for >1 cycle", $time);
                    err_cnt = err_cnt + 1;
                end
                if (gh_start && prev_gh_start) begin
                    $display("[FAIL] time=%0t m_gh_start high for >1 cycle", $time);
                    err_cnt = err_cnt + 1;
                end
                if (m_ccf_set && prev_ccf_set) begin
                    $display("[FAIL] time=%0t m_ccf_set high for >1 cycle", $time);
                    err_cnt = err_cnt + 1;
                end
                if (m_en_clr && prev_en_clr) begin
                    $display("[FAIL] time=%0t m_en_clr high for >1 cycle", $time);
                    err_cnt = err_cnt + 1;
                end
                if (m_fault && !allow_fault) begin
                    $display("[FAIL] time=%0t unexpected m_fault pulse", $time);
                    err_cnt = err_cnt + 1;
                end
                if (m_din_noswap !== ((s_chmod == 3'd3) && (s_gcmph == 2'd3))) begin
                    $display("[FAIL] time=%0t m_din_noswap mismatch", $time);
                    err_cnt = err_cnt + 1;
                end
            end
        end
    end

    task check128;
        input [127:0] got;
        input [127:0] exp;
        input [8*32-1:0] label;
        begin
            if (got !== exp) begin
                $display("[FAIL] time=%0t %0s got=%032h exp=%032h", $time, label, got, exp);
                err_cnt = err_cnt + 1;
            end else begin
                pass_cnt = pass_cnt + 1;
            end
        end
    endtask

    task check_mask_eq;
        input [127:0] got;
        input [127:0] exp;
        input [127:0] mask;
        input [8*32-1:0] label;
        begin
            if ((got & mask) !== (exp & mask)) begin
                $display("[FAIL] time=%0t %0s masked got=%032h exp=%032h mask=%032h",
                         $time, label, got & mask, exp & mask, mask);
                err_cnt = err_cnt + 1;
            end else begin
                pass_cnt = pass_cnt + 1;
            end
        end
    endtask

    function [127:0] npblb_valid_mask;
        input [3:0] npblb;
        integer b;
        begin
            npblb_valid_mask = 128'h0;
            for (b = 0; b < 16; b = b + 1) begin
                if (b >= npblb)
                    npblb_valid_mask[8*b +: 8] = 8'hFF;
            end
        end
    endfunction

    task wait_ccf;
        input [8*32-1:0] label;
        integer cyc;
        begin
            cyc = 0;
            while (!ccf_latch && cyc < 150) begin
                @(posedge aes_hclk);
                #1;
                cyc = cyc + 1;
            end
            if (!ccf_latch) begin
                $display("[FAIL] time=%0t %0s CCF timeout", $time, label);
                err_cnt = err_cnt + 1;
            end
            @(negedge aes_hclk);
            ccf_latch = 1'b0;
        end
    endtask

    task wait_in_phase;
        input [8*32-1:0] label;
        integer cyc;
        begin
            cyc = 0;
            while (!m_in_phase && cyc < 50) begin
                @(posedge aes_hclk);
                #1;
                cyc = cyc + 1;
            end
            if (!m_in_phase) begin
                $display("[FAIL] time=%0t %0s m_in_phase timeout", $time, label);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    task feed_block_and_check;
        input [127:0] din;
        input         has_out;
        input [127:0] exp_out;
        input [127:0] out_mask;
        input [8*32-1:0] label;
        begin
            wait_in_phase(label);
            @(negedge aes_hclk);
            s_din_block = din;
            s_din_valid = 1'b1;
            @(posedge aes_hclk);
            @(negedge aes_hclk);
            s_din_valid = 1'b0;
            wait_ccf(label);
            if (has_out) begin
                if (!m_out_phase) begin
                    $display("[FAIL] time=%0t %0s expected m_out_phase=1", $time, label);
                    err_cnt = err_cnt + 1;
                end
                check_mask_eq(dout_latch, exp_out, out_mask, label);
                @(negedge aes_hclk);
                s_dout_done = 1'b1;
                @(posedge aes_hclk);
                @(negedge aes_hclk);
                s_dout_done = 1'b0;
            end else begin
                if (m_out_phase) begin
                    $display("[FAIL] time=%0t %0s unexpected m_out_phase=1", $time, label);
                    err_cnt = err_cnt + 1;
                end
            end
        end
    endtask

    task stop_en;
        begin
            @(negedge aes_hclk);
            s_en = 1'b0;
            @(posedge aes_hclk);
            #1;
        end
    endtask

    // 常用 256-bit 与 128-bit 密钥及数据
    localparam [255:0] K256 = 256'h603deb10_15ca71be_2b73aef0_857d7781_1f352c07_3b6108d7_2d9810a3_0914dff4;
    localparam [255:0] K128 = {128'h0, 128'h40414243_44454647_48494a4b_4c4d4e4f};
    localparam [127:0] P1   = 128'h6bc1bee2_2e409f96_e93d7e11_7393172a;
    localparam [127:0] P2   = 128'hae2d8a57_1e03ac9c_9eb76fac_45af8e51;
    localparam [127:0] P3   = 128'h30c81c46_a35ce411_e5fbc119_1a0a52ef;

    integer i, req_cnt, cyc;
    reg [127:0] saved_iv;
    reg [255:0] saved_susp;

    initial begin
        err_cnt          = 0;
        pass_cnt         = 0;
        allow_fault      = 1'b0;
        mon_en           = 1'b0;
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
        #1;
        rst_n  = 1'b1;
        mon_en = 1'b1;

        //======================================================================
        // 1. ECB-256 多块加密 + 密钥派生 + 多块解密
        //======================================================================
        $display("=== [TEST 1] ECB-256 Enc + Deriv + Dec ===");
        @(negedge aes_hclk);
        tb_key    = K256;
        s_keysize = 1'b1;
        s_chmod   = 3'd0;
        s_mode    = 2'd0;
        s_iv      = 128'hdeadbeef_cafebabe_12345678_9abcdef0;
        s_en      = 1'b1;
        feed_block_and_check(P1, 1'b1, 128'hf3eed1bd_b5d2a03c_064b5a7e_3db181f8, {128{1'b1}}, "ECB256_E1");
        feed_block_and_check(P2, 1'b1, 128'h591ccb10_d410ed26_dc5ba74a_31362870, {128{1'b1}}, "ECB256_E2");
        feed_block_and_check(P3, 1'b1, 128'hb6ed21b9_9ca6f4f9_f153e7b1_beafed1d, {128{1'b1}}, "ECB256_E3");
        check128(s_iv, 128'hdeadbeef_cafebabe_12345678_9abcdef0, "ECB256_IV_UNCHANGED");
        stop_en();

        @(negedge aes_hclk);
        s_mode = 2'd1; s_en = 1'b1;
        wait_ccf("ECB256_DRV");
        if (s_en !== 1'b0) begin
            $display("[FAIL] ECB256_DRV did not clear s_en via m_en_clr");
            err_cnt = err_cnt + 1;
        end
        @(negedge aes_hclk);
        s_mode = 2'd2; s_en = 1'b1;
        feed_block_and_check(128'hf3eed1bd_b5d2a03c_064b5a7e_3db181f8, 1'b1, P1, {128{1'b1}}, "ECB256_D1");
        feed_block_and_check(128'h591ccb10_d410ed26_dc5ba74a_31362870, 1'b1, P2, {128{1'b1}}, "ECB256_D2");
        feed_block_and_check(128'hb6ed21b9_9ca6f4f9_f153e7b1_beafed1d, 1'b1, P3, {128{1'b1}}, "ECB256_D3");
        stop_en();

        //======================================================================
        // 2. CBC-256 多块加密 + 密钥派生 + 多块解密
        //======================================================================
        $display("=== [TEST 2] CBC-256 Enc + Deriv + Dec ===");
        @(negedge aes_hclk);
        s_chmod = 3'd1; s_mode = 2'd0;
        s_iv    = 128'h00010203_04050607_08090a0b_0c0d0e0f;
        s_en    = 1'b1;
        feed_block_and_check(P1, 1'b1, 128'hf58c4c04_d6e5f1ba_779eabfb_5f7bfbd6, {128{1'b1}}, "CBC256_E1");
        check128(s_iv, 128'hf58c4c04_d6e5f1ba_779eabfb_5f7bfbd6, "CBC256_IV_E1");
        feed_block_and_check(P2, 1'b1, 128'h9cfc4e96_7edb808d_679f777b_c6702c7d, {128{1'b1}}, "CBC256_E2");
        feed_block_and_check(P3, 1'b1, 128'h39f23369_a9d9bacf_a530e263_04231461, {128{1'b1}}, "CBC256_E3");
        stop_en();

        @(negedge aes_hclk);
        s_mode = 2'd1; s_en = 1'b1;
        wait_ccf("CBC256_DRV");
        @(negedge aes_hclk);
        s_mode = 2'd2;
        s_iv   = 128'h00010203_04050607_08090a0b_0c0d0e0f;
        s_en   = 1'b1;
        feed_block_and_check(128'hf58c4c04_d6e5f1ba_779eabfb_5f7bfbd6, 1'b1, P1, {128{1'b1}}, "CBC256_D1");
        check128(s_iv, 128'hf58c4c04_d6e5f1ba_779eabfb_5f7bfbd6, "CBC256_IV_D1");
        feed_block_and_check(128'h9cfc4e96_7edb808d_679f777b_c6702c7d, 1'b1, P2, {128{1'b1}}, "CBC256_D2");
        feed_block_and_check(128'h39f23369_a9d9bacf_a530e263_04231461, 1'b1, P3, {128{1'b1}}, "CBC256_D3");
        stop_en();

        //======================================================================
        // 3. CTR-256 含 32-bit 计数器 0xFFFFFFFF -> 0 回绕 (加密 + 解密)
        //======================================================================
        $display("=== [TEST 3] CTR-256 32-bit Wraparound ===");
        @(negedge aes_hclk);
        s_chmod = 3'd2; s_mode = 2'd0;
        s_iv    = 128'hf0f1f2f3_f4f5f6f7_f8f9fafb_fffffffe;
        s_en    = 1'b1;
        feed_block_and_check(P1, 1'b1, 128'h17ac89ea_66059daf_e15850cf_b34c83ed, {128{1'b1}}, "CTR256_E1");
        check128(s_iv, 128'hf0f1f2f3_f4f5f6f7_f8f9fafb_ffffffff, "CTR256_IV1");
        feed_block_and_check(P2, 1'b1, 128'haae5a572_166cf2c6_63efe8d4_915c547a, {128{1'b1}}, "CTR256_E2");
        check128(s_iv, 128'hf0f1f2f3_f4f5f6f7_f8f9fafb_00000000, "CTR256_IV_WRAP");
        feed_block_and_check(P3, 1'b1, 128'h9230d0e7_13e302e7_4aae9644_579b040b, {128{1'b1}}, "CTR256_E3");
        check128(s_iv, 128'hf0f1f2f3_f4f5f6f7_f8f9fafb_00000001, "CTR256_IV3");
        stop_en();

        // CTR-256 解密 (MODE=2) 验证同样走 MD_ENC 并回绕
        @(negedge aes_hclk);
        s_mode = 2'd2;
        s_iv   = 128'hf0f1f2f3_f4f5f6f7_f8f9fafb_fffffffe;
        s_en   = 1'b1;
        feed_block_and_check(128'h17ac89ea_66059daf_e15850cf_b34c83ed, 1'b1, P1, {128{1'b1}}, "CTR256_D1");
        feed_block_and_check(128'haae5a572_166cf2c6_63efe8d4_915c547a, 1'b1, P2, {128{1'b1}}, "CTR256_D2");
        feed_block_and_check(128'h9230d0e7_13e302e7_4aae9644_579b040b, 1'b1, P3, {128{1'b1}}, "CTR256_D3");
        stop_en();

        //======================================================================
        // 4. GCM-256 多场景
        //======================================================================
        $display("=== [TEST 4a] GCM-256 Zero AAD (Skip Header) Enc & Dec ===");
        @(negedge aes_hclk);
        s_chmod = 3'd3; s_mode = 2'd0; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv    = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en    = 1'b1;
        wait_ccf("GCM_NOA_INIT");
        // 直接跳过 Header，进入 Payload (GCMPH=2)
        @(negedge aes_hclk); s_gcmph = 2'd2; s_en = 1'b1;
        feed_block_and_check(P1, 1'b1, 128'hcce65692_c1064eed_7fa3046a_a46bd8ea, {128{1'b1}}, "GCM_NOA_EP1");
        feed_block_and_check(P2, 1'b1, 128'ha9c7aa99_0b4f968b_ae83cae7_28c04f8c, {128{1'b1}}, "GCM_NOA_EP2");
        @(negedge aes_hclk); s_gcmph = 2'd3;
        feed_block_and_check(128'h00000000_00000000_00000000_00000100, 1'b1,
                             128'h2b20200e_a73feb1c_19810c0c_d8fd13d2, {128{1'b1}}, "GCM_NOA_ETAG");
        stop_en();

        // GCM-256 Zero AAD 解密校验
        @(negedge aes_hclk);
        s_mode = 2'd2; s_gcmph = 2'd0;
        s_iv   = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en   = 1'b1;
        wait_ccf("GCM_NOA_DINIT");
        @(negedge aes_hclk); s_gcmph = 2'd2; s_en = 1'b1;
        feed_block_and_check(128'hcce65692_c1064eed_7fa3046a_a46bd8ea, 1'b1, P1, {128{1'b1}}, "GCM_NOA_DP1");
        feed_block_and_check(128'ha9c7aa99_0b4f968b_ae83cae7_28c04f8c, 1'b1, P2, {128{1'b1}}, "GCM_NOA_DP2");
        @(negedge aes_hclk); s_gcmph = 2'd3;
        feed_block_and_check(128'h00000000_00000000_00000000_00000100, 1'b1,
                             128'h2b20200e_a73feb1c_19810c0c_d8fd13d2, {128{1'b1}}, "GCM_NOA_DTAG");
        stop_en();

        $display("=== [TEST 4b] GCM-256 GMAC (Skip Payload) & Empty GCM ===");
        @(negedge aes_hclk);
        s_mode = 2'd0; s_gcmph = 2'd0;
        s_iv   = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en   = 1'b1;
        wait_ccf("GMAC256_INIT");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'hfeedface_deadbeef_feedface_deadbeef, 1'b0, 128'h0, {128{1'b1}}, "GMAC256_H1");
        feed_block_and_check(128'h11223344_55000000_00000000_00000000, 1'b0, 128'h0, {128{1'b1}}, "GMAC256_H2");
        @(negedge aes_hclk); s_gcmph = 2'd3;
        feed_block_and_check(128'h00000000_000000a8_00000000_00000000, 1'b1,
                             128'h5edb5b80_ec2b2a53_f0be78f3_523496a0, {128{1'b1}}, "GMAC256_TAG");
        stop_en();

        // 零 AAD + 零 Payload (直接 Init -> Final)
        @(negedge aes_hclk);
        s_mode = 2'd0; s_gcmph = 2'd0;
        s_iv   = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en   = 1'b1;
        wait_ccf("GCM_EMP_INIT");
        @(negedge aes_hclk); s_gcmph = 2'd3; s_en = 1'b1;
        feed_block_and_check(128'h0, 1'b1, 128'hbaf97f01_8b097202_9bf15b41_956729c3, {128{1'b1}}, "GCM_EMP_TAG");
        stop_en();

        $display("=== [TEST 4c] GCM-256 NPBLB = 1, 7, 15 Enc & Dec ===");
        // NPBLB = 1 (16B AAD + 16B P1 + 15B P2)
        @(negedge aes_hclk);
        s_mode = 2'd0; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en   = 1'b1;
        wait_ccf("GCM_N1_EI");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'hfeedface_deadbeef_feedface_deadbeef, 1'b0, 128'h0, {128{1'b1}}, "GCM_N1_EH");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        feed_block_and_check(P1, 1'b1, 128'hcce65692_c1064eed_7fa3046a_a46bd8ea, {128{1'b1}}, "GCM_N1_EP1");
        @(negedge aes_hclk); s_npblb = 4'd1;
        feed_block_and_check(P2 & npblb_valid_mask(4'd1), 1'b1,
                             128'ha9c7aa99_0b4f968b_ae83cae7_28c04f00, npblb_valid_mask(4'd1), "GCM_N1_EP2");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3;
        feed_block_and_check(128'h00000000_00000080_00000000_000000f8, 1'b1,
                             128'hb8bbb48b_794b70e0_968a896a_d8a85e02, {128{1'b1}}, "GCM_N1_ETAG");
        stop_en();

        // NPBLB = 1 解密 + Tag 校验
        @(negedge aes_hclk);
        s_mode = 2'd2; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en   = 1'b1;
        wait_ccf("GCM_N1_DI");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'hfeedface_deadbeef_feedface_deadbeef, 1'b0, 128'h0, {128{1'b1}}, "GCM_N1_DH");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        feed_block_and_check(128'hcce65692_c1064eed_7fa3046a_a46bd8ea, 1'b1, P1, {128{1'b1}}, "GCM_N1_DP1");
        @(negedge aes_hclk); s_npblb = 4'd1;
        feed_block_and_check(128'ha9c7aa99_0b4f968b_ae83cae7_28c04f00, 1'b1, P2, npblb_valid_mask(4'd1), "GCM_N1_DP2");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3;
        feed_block_and_check(128'h00000000_00000080_00000000_000000f8, 1'b1,
                             128'hb8bbb48b_794b70e0_968a896a_d8a85e02, {128{1'b1}}, "GCM_N1_DTAG");
        stop_en();

        // NPBLB = 7 (16B AAD + 16B P1 + 9B P2) Enc & Dec
        @(negedge aes_hclk);
        s_mode = 2'd0; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en   = 1'b1;
        wait_ccf("GCM_N7_EI");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'hfeedface_deadbeef_feedface_deadbeef, 1'b0, 128'h0, {128{1'b1}}, "GCM_N7_EH");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        feed_block_and_check(P1, 1'b1, 128'hcce65692_c1064eed_7fa3046a_a46bd8ea, {128{1'b1}}, "GCM_N7_EP1");
        @(negedge aes_hclk); s_npblb = 4'd7;
        feed_block_and_check(P2 & npblb_valid_mask(4'd7), 1'b1,
                             128'ha9c7aa99_0b4f968b_ae000000_00000000, npblb_valid_mask(4'd7), "GCM_N7_EP2");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3;
        feed_block_and_check(128'h00000000_00000080_00000000_000000c8, 1'b1,
                             128'h6caf12c3_b678fa5f_59aca900_eea112d3, {128{1'b1}}, "GCM_N7_ETAG");
        stop_en();

        @(negedge aes_hclk);
        s_mode = 2'd2; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en   = 1'b1;
        wait_ccf("GCM_N7_DI");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'hfeedface_deadbeef_feedface_deadbeef, 1'b0, 128'h0, {128{1'b1}}, "GCM_N7_DH");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        feed_block_and_check(128'hcce65692_c1064eed_7fa3046a_a46bd8ea, 1'b1, P1, {128{1'b1}}, "GCM_N7_DP1");
        @(negedge aes_hclk); s_npblb = 4'd7;
        feed_block_and_check(128'ha9c7aa99_0b4f968b_ae000000_00000000, 1'b1, P2, npblb_valid_mask(4'd7), "GCM_N7_DP2");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3;
        feed_block_and_check(128'h00000000_00000080_00000000_000000c8, 1'b1,
                             128'h6caf12c3_b678fa5f_59aca900_eea112d3, {128{1'b1}}, "GCM_N7_DTAG");
        stop_en();

        // NPBLB = 15 (16B AAD + 16B P1 + 1B P2) Enc & Dec
        @(negedge aes_hclk);
        s_mode = 2'd0; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en   = 1'b1;
        wait_ccf("GCM_N15_EI");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'hfeedface_deadbeef_feedface_deadbeef, 1'b0, 128'h0, {128{1'b1}}, "GCM_N15_EH");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        feed_block_and_check(P1, 1'b1, 128'hcce65692_c1064eed_7fa3046a_a46bd8ea, {128{1'b1}}, "GCM_N15_EP1");
        @(negedge aes_hclk); s_npblb = 4'd15;
        feed_block_and_check(P2 & npblb_valid_mask(4'd15), 1'b1,
                             128'ha9000000_00000000_00000000_00000000, npblb_valid_mask(4'd15), "GCM_N15_EP2");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3;
        feed_block_and_check(128'h00000000_00000080_00000000_00000088, 1'b1,
                             128'h352e614e_3b694d8d_247cbb93_541beed2, {128{1'b1}}, "GCM_N15_ETAG");
        stop_en();

        @(negedge aes_hclk);
        s_mode = 2'd2; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en   = 1'b1;
        wait_ccf("GCM_N15_DI");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'hfeedface_deadbeef_feedface_deadbeef, 1'b0, 128'h0, {128{1'b1}}, "GCM_N15_DH");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        feed_block_and_check(128'hcce65692_c1064eed_7fa3046a_a46bd8ea, 1'b1, P1, {128{1'b1}}, "GCM_N15_DP1");
        @(negedge aes_hclk); s_npblb = 4'd15;
        feed_block_and_check(128'ha9000000_00000000_00000000_00000000, 1'b1, P2, npblb_valid_mask(4'd15), "GCM_N15_DP2");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3;
        feed_block_and_check(128'h00000000_00000080_00000000_00000088, 1'b1,
                             128'h352e614e_3b694d8d_247cbb93_541beed2, {128{1'b1}}, "GCM_N15_DTAG");
        stop_en();

        $display("=== [TEST 4d] GCM-256 Suspend / Resume Across CBC Interruption ===");
        @(negedge aes_hclk);
        s_mode = 2'd0; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en   = 1'b1;
        wait_ccf("GCM_SR_INIT");
        @(negedge aes_hclk); s_gcmph = 2'd2; s_en = 1'b1;
        feed_block_and_check(P1, 1'b1, 128'hcce65692_c1064eed_7fa3046a_a46bd8ea, {128{1'b1}}, "GCM_SR_P1");
        stop_en();
        // 挂起：保存 IV 与 SUSPR，插入高优先级 CBC-256
        saved_iv   = s_iv;
        saved_susp = s_susp;
        @(negedge aes_hclk);
        s_chmod = 3'd1; s_mode = 2'd0;
        s_iv    = 128'h00010203_04050607_08090a0b_0c0d0e0f;
        s_en    = 1'b1;
        feed_block_and_check(P1, 1'b1, 128'hf58c4c04_d6e5f1ba_779eabfb_5f7bfbd6, {128{1'b1}}, "GCM_SR_INTR_CBC");
        stop_en();
        // 恢复：写回 IV 与 SUSPR，继续 GCM Payload 第2块与 Final Tag
        @(negedge aes_hclk);
        s_chmod = 3'd3; s_mode = 2'd0; s_gcmph = 2'd2;
        s_iv    = saved_iv;
        s_susp  = saved_susp;
        s_en    = 1'b1;
        feed_block_and_check(P2, 1'b1, 128'ha9c7aa99_0b4f968b_ae83cae7_28c04f8c, {128{1'b1}}, "GCM_SR_P2");
        @(negedge aes_hclk); s_gcmph = 2'd3;
        feed_block_and_check(128'h00000000_00000000_00000000_00000100, 1'b1,
                             128'h2b20200e_a73feb1c_19810c0c_d8fd13d2, {128{1'b1}}, "GCM_SR_TAG");
        stop_en();

        //======================================================================
        // 5. CCM 多场景
        //======================================================================
        $display("=== [TEST 5a] CCM-128 Skip Header (Len(A)=0), q=2 ===");
        @(negedge aes_hclk);
        tb_key = K128; s_keysize = 1'b0;
        s_chmod = 3'd4; s_mode = 2'd0; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv    = 128'h39101112_13141516_1718191a_1b1c0014;
        s_en    = 1'b1;
        wait_ccf("CCM_NOA_INIT");
        check128(s_iv, 128'h01101112_13141516_1718191a_1b1c0001, "CCM_NOA_CTR1");
        // 跳过 Header 直接进 Payload
        @(negedge aes_hclk); s_gcmph = 2'd2; s_en = 1'b1;
        feed_block_and_check(128'h20212223_24252627_28292a2b_2c2d2e2f, 1'b1,
                             128'h69915dad_1e84c637_6a68c296_7e4dab61, {128{1'b1}}, "CCM_NOA_P1");
        @(negedge aes_hclk); s_npblb = 4'd12;
        feed_block_and_check(128'h30313233_00000000_00000000_00000000, 1'b1,
                             128'h5ae0fd1f_00000000_00000000_00000000, npblb_valid_mask(4'd12), "CCM_NOA_P2");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3; s_gcmph_wr_pulse = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_gcmph_wr_pulse = 1'b0;
        wait_ccf("CCM_NOA_FIN");
        check128(dout_latch, 128'h606db444_2e4b9ee3_e53f0032_1fad282b, "CCM_NOA_TAG");
        @(negedge aes_hclk); s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        stop_en();

        $display("=== [TEST 5b] CCM-256 Skip Payload (Only AAD) & Empty CCM ===");
        @(negedge aes_hclk);
        tb_key = K256; s_keysize = 1'b1;
        s_chmod = 3'd4; s_mode = 2'd0; s_gcmph = 2'd0;
        s_iv    = 128'h79101112_13141516_1718191a_1b1c0000;
        s_en    = 1'b1;
        wait_ccf("CCM_AAD_INIT");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'h000e0001_02030405_06070809_0a0b0c0d, 1'b0, 128'h0, {128{1'b1}}, "CCM_AAD_H1");
        @(negedge aes_hclk); s_gcmph = 2'd3; s_gcmph_wr_pulse = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_gcmph_wr_pulse = 1'b0;
        wait_ccf("CCM_AAD_FIN");
        check128(dout_latch, 128'ha4b4ff31_bf59af34_e8421bcb_b58d9626, "CCM_AAD_TAG");
        @(negedge aes_hclk); s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        stop_en();

        // Empty CCM: Init -> direct ST_IDLE -> Final
        @(negedge aes_hclk);
        s_gcmph = 2'd0;
        s_iv    = 128'h39101112_13141516_1718191a_1b1c0000;
        s_en    = 1'b1;
        wait_ccf("CCM_EMP_INIT");
        @(negedge aes_hclk); s_gcmph = 2'd3; s_en = 1'b1;
        wait_ccf("CCM_EMP_FIN");
        check128(dout_latch, 128'hd040a167_c0105004_015e6c55_45f68945, "CCM_EMP_TAG");
        @(negedge aes_hclk); s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        stop_en();

        $display("=== [TEST 5c] CCM-256 q=2 Multi-block (NPBLB=7) Enc & Dec + Nonce Safe ===");
        @(negedge aes_hclk);
        s_mode = 2'd0; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'h79101112_13141516_1718191a_1b1c0029;
        s_en   = 1'b1;
        wait_ccf("CCM_Q2_EI");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'h000e0001_02030405_06070809_0a0b0c0d, 1'b0, 128'h0, {128{1'b1}}, "CCM_Q2_EH");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        feed_block_and_check(P1, 1'b1, 128'h5b441913_cd9bfac9_df293065_0010b493, {128{1'b1}}, "CCM_Q2_EP1");
        check128(s_iv, 128'h01101112_13141516_1718191a_1b1c0002, "CCM_Q2_CTR2");
        feed_block_and_check(P2, 1'b1, 128'hee1a1f82_59ca1b1f_f23c3700_5fbda237, {128{1'b1}}, "CCM_Q2_EP2");
        check128(s_iv, 128'h01101112_13141516_1718191a_1b1c0003, "CCM_Q2_CTR3");
        @(negedge aes_hclk); s_npblb = 4'd7;
        feed_block_and_check(P3 & npblb_valid_mask(4'd7), 1'b1,
                             128'h53b79fe4_c101ff31_1e000000_00000000, npblb_valid_mask(4'd7), "CCM_Q2_EP3");
        check128(s_iv, 128'h01101112_13141516_1718191a_1b1c0004, "CCM_Q2_CTR4");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3; s_gcmph_wr_pulse = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_gcmph_wr_pulse = 1'b0;
        wait_ccf("CCM_Q2_EF");
        check128(dout_latch, 128'h25d350cc_3b1f6af9_d139c818_54117c0f, "CCM_Q2_ETAG");
        @(negedge aes_hclk); s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        stop_en();

        // q=2 解密 (NPBLB=7)
        @(negedge aes_hclk);
        s_mode = 2'd2; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'h79101112_13141516_1718191a_1b1c0029;
        s_en   = 1'b1;
        wait_ccf("CCM_Q2_DI");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'h000e0001_02030405_06070809_0a0b0c0d, 1'b0, 128'h0, {128{1'b1}}, "CCM_Q2_DH");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        feed_block_and_check(128'h5b441913_cd9bfac9_df293065_0010b493, 1'b1, P1, {128{1'b1}}, "CCM_Q2_DP1");
        feed_block_and_check(128'hee1a1f82_59ca1b1f_f23c3700_5fbda237, 1'b1, P2, {128{1'b1}}, "CCM_Q2_DP2");
        @(negedge aes_hclk); s_npblb = 4'd7;
        feed_block_and_check(128'h53b79fe4_c101ff31_1e000000_00000000, 1'b1, P3, npblb_valid_mask(4'd7), "CCM_Q2_DP3");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3; s_gcmph_wr_pulse = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_gcmph_wr_pulse = 1'b0;
        wait_ccf("CCM_Q2_DF");
        check128(dout_latch, 128'h25d350cc_3b1f6af9_d139c818_54117c0f, "CCM_Q2_DTAG");
        @(negedge aes_hclk); s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        stop_en();

        $display("=== [TEST 5d] CCM-256 q=8 Multi-block (NPBLB=15) Enc & Dec + Nonce Safe ===");
        @(negedge aes_hclk);
        s_mode = 2'd0; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'h7f101112_13141516_00000000_00000021;
        s_en   = 1'b1;
        wait_ccf("CCM_Q8_EI");
        check128(s_susp[255:128], 128'h07101112_13141516_00000000_00000000, "CCM_Q8_CTR0");
        check128(s_iv, 128'h07101112_13141516_00000000_00000001, "CCM_Q8_CTR1");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'h0008a0a1_a2a3a4a5_a6a70000_00000000, 1'b0, 128'h0, {128{1'b1}}, "CCM_Q8_EH");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        feed_block_and_check(P1, 1'b1, 128'he32735ab_1a731817_76693c19_bd913a53, {128{1'b1}}, "CCM_Q8_EP1");
        feed_block_and_check(P2, 1'b1, 128'h0a26b935_4e35f892_b8abea6f_f54fd8db, {128{1'b1}}, "CCM_Q8_EP2");
        @(negedge aes_hclk); s_npblb = 4'd15;
        feed_block_and_check(P3 & npblb_valid_mask(4'd15), 1'b1,
                             128'hcd000000_00000000_00000000_00000000, npblb_valid_mask(4'd15), "CCM_Q8_EP3");
        check128(s_iv, 128'h07101112_13141516_00000000_00000004, "CCM_Q8_CTR4");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3; s_gcmph_wr_pulse = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_gcmph_wr_pulse = 1'b0;
        wait_ccf("CCM_Q8_EF");
        check128(dout_latch, 128'hd44db7b9_0a125266_e0803189_bac53998, "CCM_Q8_ETAG");
        @(negedge aes_hclk); s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        stop_en();

        // q=8 解密 (NPBLB=15)
        @(negedge aes_hclk);
        s_mode = 2'd2; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'h7f101112_13141516_00000000_00000021;
        s_en   = 1'b1;
        wait_ccf("CCM_Q8_DI");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'h0008a0a1_a2a3a4a5_a6a70000_00000000, 1'b0, 128'h0, {128{1'b1}}, "CCM_Q8_DH");
        @(negedge aes_hclk); s_gcmph = 2'd2;
        feed_block_and_check(128'he32735ab_1a731817_76693c19_bd913a53, 1'b1, P1, {128{1'b1}}, "CCM_Q8_DP1");
        feed_block_and_check(128'h0a26b935_4e35f892_b8abea6f_f54fd8db, 1'b1, P2, {128{1'b1}}, "CCM_Q8_DP2");
        @(negedge aes_hclk); s_npblb = 4'd15;
        feed_block_and_check(128'hcd000000_00000000_00000000_00000000, 1'b1, P3, npblb_valid_mask(4'd15), "CCM_Q8_DP3");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3; s_gcmph_wr_pulse = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_gcmph_wr_pulse = 1'b0;
        wait_ccf("CCM_Q8_DF");
        check128(dout_latch, 128'hd44db7b9_0a125266_e0803189_bac53998, "CCM_Q8_DTAG");
        @(negedge aes_hclk); s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        stop_en();

        $display("=== [TEST 5e] CCM-128 NPBLB=1 Dec & q=2 Counter Overflow Isolation ===");
        @(negedge aes_hclk);
        tb_key = K128; s_keysize = 1'b0;
        s_mode = 2'd2; s_gcmph = 2'd0; s_npblb = 4'd0;
        s_iv   = 128'h59101112_13141516_1718191a_1b1c000f;
        s_en   = 1'b1;
        wait_ccf("CCM128_N1_DI");
        @(negedge aes_hclk); s_gcmph = 2'd1; s_en = 1'b1;
        feed_block_and_check(128'h00080001_02030405_06070000_00000000, 1'b0, 128'h0, {128{1'b1}}, "CCM128_N1_DH");
        @(negedge aes_hclk); s_gcmph = 2'd2; s_npblb = 4'd1;
        feed_block_and_check(128'h2271c16c_14e17f86_ab7c96ac_21f39200, 1'b1, P1, npblb_valid_mask(4'd1), "CCM128_N1_DP");
        @(negedge aes_hclk); s_npblb = 4'd0; s_gcmph = 2'd3; s_gcmph_wr_pulse = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_gcmph_wr_pulse = 1'b0;
        wait_ccf("CCM128_N1_DF");
        check_mask_eq(dout_latch, 128'h69612566_a3ac0234_00000000_00000000,
                      128'hffffffff_ffffffff_00000000_00000000, "CCM128_N1_DTAG");
        @(negedge aes_hclk); s_dout_done = 1'b1; @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        stop_en();

        // q=2 计数器 0xFFFF -> 0x0000 回绕不污染 Nonce
        @(negedge aes_hclk);
        s_mode = 2'd0; s_gcmph = 2'd2; s_npblb = 4'd0;
        s_iv   = 128'h01101112_13141516_1718191a_1b1cffff;
        s_en   = 1'b1;
        feed_block_and_check(P1, 1'b1, 128'h0, 128'h0, "CCM_Q2_WRAP_RUN");
        check128(s_iv, 128'h01101112_13141516_1718191a_1b1c0000, "CCM_Q2_WRAP_IV");
        stop_en();

        //======================================================================
        // 6. 非法配置组合触发单周期 m_fault=1 并安全回 ST_IDLE
        //======================================================================
        $display("=== [TEST 6] Illegal Config Fault Injection ===");
        allow_fault = 1'b1;
        for (i = 0; i < 6; i = i + 1) begin
            @(negedge aes_hclk);
            case (i)
                0: begin s_mode = 2'b11; s_chmod = 3'd0; s_gcmph = 2'd0; end // MODE=3
                1: begin s_mode = 2'b00; s_chmod = 3'd5; s_gcmph = 2'd0; end // CHMOD=5
                2: begin s_mode = 2'b01; s_chmod = 3'd3; s_gcmph = 2'd0; end // GCM + MODE=1
                3: begin s_mode = 2'b01; s_chmod = 3'd4; s_gcmph = 2'd0; end // CCM + MODE=1
                4: begin s_mode = 2'b01; s_chmod = 3'd2; s_gcmph = 2'd0; end // CTR + MODE=1
                5: begin s_mode = 2'b00; s_chmod = 3'd7; s_gcmph = 2'd0; end // CHMOD=7
            endcase
            s_en = 1'b1;
            @(posedge aes_hclk); #1;
            if (m_fault !== 1'b1 || m_busy !== 1'b0 || m_in_phase !== 1'b0 || core_start !== 1'b0 || gh_start !== 1'b0) begin
                $display("[FAIL] Fault case %0d m_fault=%b busy=%b in=%b", i, m_fault, m_busy, m_in_phase);
                err_cnt = err_cnt + 1;
            end else begin
                pass_cnt = pass_cnt + 1;
            end
            @(negedge aes_hclk);
            s_en = 1'b0;
            @(posedge aes_hclk); #1;
            if (m_fault !== 1'b0 || m_busy !== 1'b0) begin
                $display("[FAIL] Fault case %0d did not clear cleanly", i);
                err_cnt = err_cnt + 1;
            end
        end
        allow_fault = 1'b0;

        // 故障后恢复正常 ECB-128 运算
        @(negedge aes_hclk);
        tb_key = {128'h0, 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c};
        s_keysize = 1'b0; s_chmod = 3'd0; s_mode = 2'd0; s_en = 1'b1;
        feed_block_and_check(P1, 1'b1, 128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97, {128{1'b1}}, "POST_FAULT_ECB128");
        stop_en();

        //======================================================================
        // 7. 运算中途拉低 s_en 与拉高 s_sw_rst 安全复位
        //======================================================================
        $display("=== [TEST 7] Mid-op s_en=0 Abort & s_sw_rst Reset ===");
        // 7a: ST_CORE_RUN 中途拉低 s_en=0
        @(negedge aes_hclk);
        s_chmod = 3'd1; s_mode = 2'd0;
        s_iv    = 128'h11111111_22222222_33333333_44444444;
        s_en    = 1'b1;
        wait_in_phase("ABORT_EN_IN");
        @(negedge aes_hclk); s_din_block = P1; s_din_valid = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_din_valid = 1'b0;
        repeat (4) @(posedge aes_hclk);
        @(negedge aes_hclk); s_en = 1'b0;
        // 确认在剩余周期内不产生 ccf_set / dout_load / iv_we / out_phase
        for (cyc = 0; cyc < 20; cyc = cyc + 1) begin
            @(posedge aes_hclk); #1;
            if (m_ccf_set || m_dout_load || m_iv_we || m_out_phase || m_in_phase) begin
                $display("[FAIL] Mid-op s_en=0 leaked output/state cyc=%0d", cyc);
                err_cnt = err_cnt + 1;
            end
        end
        if (m_busy !== 1'b0) begin
            $display("[FAIL] m_busy stayed high after core drained on s_en=0");
            err_cnt = err_cnt + 1;
        end else begin
            pass_cnt = pass_cnt + 1;
        end

        // 7b: ST_GCM_PAY_GH 中途拉高 s_sw_rst=1
        @(negedge aes_hclk);
        s_chmod = 3'd3; s_mode = 2'd0; s_gcmph = 2'd0;
        s_iv    = 128'hcafebabe_facedbad_decaf888_00000002;
        s_en    = 1'b1;
        wait_ccf("SWRST_GCM_INIT");
        @(negedge aes_hclk); s_gcmph = 2'd2; s_en = 1'b1;
        wait_in_phase("SWRST_GCM_IN");
        @(negedge aes_hclk); s_din_block = P1; s_din_valid = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_din_valid = 1'b0;
        while (!gh_start) @(posedge aes_hclk);
        repeat (3) @(posedge aes_hclk);
        @(negedge aes_hclk); s_sw_rst = 1'b1;
        @(posedge aes_hclk); #1;
        if (m_busy !== 1'b0 || m_in_phase !== 1'b0 || m_out_phase !== 1'b0 || m_ccf_set !== 1'b0) begin
            $display("[FAIL] s_sw_rst did not immediately clear busy/phase");
            err_cnt = err_cnt + 1;
        end else begin
            pass_cnt = pass_cnt + 1;
        end
        @(negedge aes_hclk); s_sw_rst = 1'b0; s_en = 1'b0;
        @(posedge aes_hclk);

        // 确认 s_sw_rst 后立即正常运算
        @(negedge aes_hclk);
        s_chmod = 3'd0; s_mode = 2'd0; s_en = 1'b1;
        feed_block_and_check(P1, 1'b1, 128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97, {128{1'b1}}, "POST_SWRST_ECB128");
        stop_en();

        //======================================================================
        // 8. DMA 多拍持续 ack 防重计 & 清使能/清 DMAEN 立即撤销 DMA 请求
        //======================================================================
        $display("=== [TEST 8] DMA Multi-cycle Ack & Immediate Cancel ===");
        // 8a: MODE=1 (DRV) 时即使 s_dmainen=1 也不能发 DMA 请求
        @(negedge aes_hclk);
        s_chmod = 3'd0; s_mode = 2'd1; s_dmainen = 1'b1; s_en = 1'b1;
        @(posedge aes_hclk); #1;
        if (m_dma_in_req !== 1'b0) begin
            $display("[FAIL] DMA in req asserted during MODE=1");
            err_cnt = err_cnt + 1;
        end else begin
            pass_cnt = pass_cnt + 1;
        end
        wait_ccf("DMA_DRV_CHK");

        // 8b: 3拍持续 ack 验证只计1次 (输入与输出各4词)
        @(negedge aes_hclk);
        s_mode = 2'd0; s_dmainen = 1'b1; s_dmaouten = 1'b1; s_en = 1'b1;
        req_cnt = 0;
        for (i = 0; i < 4; i = i + 1) begin
            cyc = 0;
            while (!m_dma_in_req && cyc < 20) begin
                @(posedge aes_hclk); #1; cyc = cyc + 1;
            end
            if (!m_dma_in_req) begin
                $display("[FAIL] DMA_IN req %0d missing", i);
                err_cnt = err_cnt + 1;
            end else begin
                req_cnt = req_cnt + 1;
            end
            // 维持 s_dma_in_ack 高电平 3 拍
            @(negedge aes_hclk); s_dma_in_ack = 1'b1;
            @(posedge aes_hclk); #1;
            if (m_dma_in_req !== 1'b0) begin
                $display("[FAIL] DMA_IN req did not drop after ack edge");
                err_cnt = err_cnt + 1;
            end
            repeat (2) begin
                @(posedge aes_hclk); #1;
                if (m_dma_in_req !== 1'b0) begin
                    $display("[FAIL] DMA_IN req re-asserted while ack still high!");
                    err_cnt = err_cnt + 1;
                end
            end
            @(negedge aes_hclk); s_dma_in_ack = 1'b0;
        end
        // 确认第 4 次 ack 后不会再发第 5 次 req
        repeat (3) begin
            @(posedge aes_hclk); #1;
            if (m_dma_in_req !== 1'b0) begin
                $display("[FAIL] DMA_IN issued 5th request!");
                err_cnt = err_cnt + 1;
            end
        end
        if (req_cnt == 4) pass_cnt = pass_cnt + 1;

        @(negedge aes_hclk); s_din_block = P1; s_din_valid = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_din_valid = 1'b0;
        wait_ccf("DMA_MULTI_ACK_ECB");

        req_cnt = 0;
        for (i = 0; i < 4; i = i + 1) begin
            cyc = 0;
            while (!m_dma_out_req && cyc < 20) begin
                @(posedge aes_hclk); #1; cyc = cyc + 1;
            end
            if (!m_dma_out_req) begin
                $display("[FAIL] DMA_OUT req %0d missing", i);
                err_cnt = err_cnt + 1;
            end else begin
                req_cnt = req_cnt + 1;
            end
            @(negedge aes_hclk); s_dma_out_ack = 1'b1;
            @(posedge aes_hclk); #1;
            if (m_dma_out_req !== 1'b0) begin
                $display("[FAIL] DMA_OUT req did not drop after ack edge");
                err_cnt = err_cnt + 1;
            end
            repeat (2) begin
                @(posedge aes_hclk); #1;
                if (m_dma_out_req !== 1'b0) begin
                    $display("[FAIL] DMA_OUT req re-asserted while ack still high!");
                    err_cnt = err_cnt + 1;
                end
            end
            @(negedge aes_hclk); s_dma_out_ack = 1'b0;
        end
        repeat (3) begin
            @(posedge aes_hclk); #1;
            if (m_dma_out_req !== 1'b0) begin
                $display("[FAIL] DMA_OUT issued 5th request!");
                err_cnt = err_cnt + 1;
            end
        end
        if (req_cnt == 4) pass_cnt = pass_cnt + 1;

        // 8c: 撤销 s_dmaouten / s_dmainen / s_en 立即撤销 DMA 请求
        @(negedge aes_hclk); s_dout_done = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_dout_done = 1'b0;
        // 回到 ST_WAIT_IN 后等待 m_dma_in_req=1，然后清 s_dmainen
        while (!m_dma_in_req) @(posedge aes_hclk);
        @(negedge aes_hclk); s_dmainen = 1'b0;
        @(posedge aes_hclk); #1;
        if (m_dma_in_req !== 1'b0) begin
            $display("[FAIL] m_dma_in_req not immediately cancelled when s_dmainen=0");
            err_cnt = err_cnt + 1;
        end else begin
            pass_cnt = pass_cnt + 1;
        end
        // 重新打开 s_dmainen，等 m_dma_in_req=1，然后清 s_en
        @(negedge aes_hclk); s_dmainen = 1'b1;
        while (!m_dma_in_req) @(posedge aes_hclk);
        @(negedge aes_hclk); s_en = 1'b0;
        @(posedge aes_hclk); #1;
        if (m_dma_in_req !== 1'b0 || m_in_phase !== 1'b0) begin
            $display("[FAIL] m_dma_in_req not immediately cancelled when s_en=0");
            err_cnt = err_cnt + 1;
        end else begin
            pass_cnt = pass_cnt + 1;
        end

        // 测试输出阶段清 s_dmaouten 立即撤销 m_dma_out_req
        @(negedge aes_hclk); s_dmainen = 1'b0; s_dmaouten = 1'b1; s_en = 1'b1;
        wait_in_phase("DMA_OUT_CANCEL_IN");
        @(negedge aes_hclk); s_din_block = P1; s_din_valid = 1'b1;
        @(posedge aes_hclk); @(negedge aes_hclk); s_din_valid = 1'b0;
        wait_ccf("DMA_OUT_CANCEL_CCF");
        while (!m_dma_out_req) @(posedge aes_hclk);
        @(negedge aes_hclk); s_dmaouten = 1'b0;
        @(posedge aes_hclk); #1;
        if (m_dma_out_req !== 1'b0) begin
            $display("[FAIL] m_dma_out_req not immediately cancelled when s_dmaouten=0");
            err_cnt = err_cnt + 1;
        end else begin
            pass_cnt = pass_cnt + 1;
        end
        stop_en();

        $display("Verification Summary: pass_cnt=%0d, err_cnt=%0d", pass_cnt, err_cnt);
        if (err_cnt == 0)
            $display("[FINISH] PASS");
        else
            $display("[FINISH] FAIL");
        $finish;
    end
endmodule
