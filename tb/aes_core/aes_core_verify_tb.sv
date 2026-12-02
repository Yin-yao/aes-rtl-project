`timescale 1ns/1ps

module aes_core_verify_tb;
    localparam [1:0] OP_ENC = 2'd0;
    localparam [1:0] OP_DRV = 2'd1;
    localparam [1:0] OP_DEC = 2'd2;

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
    integer test_cnt;

    // 10 组 AES-128 与 10 组 AES-256 标准向量存储
    reg [127:0] vec128_key [0:9];
    reg [127:0] vec128_pt  [0:9];
    reg [127:0] vec128_ct  [0:9];

    reg [255:0] vec256_key [0:9];
    reg [127:0] vec256_pt  [0:9];
    reg [127:0] vec256_ct  [0:9];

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

    task fail_msg;
        input [8*64-1:0] msg;
        begin
            $display("[FAIL] time=%0t %0s", $time, msg);
            err_cnt = err_cnt + 1;
        end
    endtask

    // 精确执行单次 AES 操作并校验：
    // 1) T0 组合输出 m_ke_init / m_ke_mode / m_busy
    // 2) 精确延迟：128-bit = 12 拍，256-bit = 16 拍
    // 3) m_busy 在前 (exp_lat-1) 个上升沿后持续为 1，在第 exp_lat 个上升沿后清零
    // 4) m_ke_round 与 m_ke_next 按 0..Nr 递进
    // 5) m_done 在第 exp_lat 个上升沿后拉高且严格仅持续 1 拍
    // 6) m_data_out 与期望值一致（OP_DRV 必须为 128'h0）
    task run_exact_op;
        input [1:0]      op;
        input            ksize;
        input [255:0]    key;
        input [127:0]    din;
        input [127:0]    exp_dout;
        input            b2b_hold_idle; // 0: 测完多等一拍确认 m_done 归零; 1: 在 m_done 当拍立即返回以测背靠背
        input [8*32-1:0] label;
        integer exp_lat;
        integer exp_nr;
        integer k;
        begin
            test_cnt = test_cnt + 1;
            exp_lat  = ksize ? 16 : 12;
            exp_nr   = ksize ? 14 : 10;

            @(negedge aes_hclk);
            s_op      = op;
            s_keysize = ksize;
            tb_key    = key;
            s_data_in = din;
            s_start   = 1'b1;
            #1;

            // T0 周期（上升沿采样 s_start 前）：检查组合握手信号
            if (m_busy !== 1'b0) begin
                $display("[FAIL] %0s T0 m_busy=%b exp=0", label, m_busy);
                err_cnt = err_cnt + 1;
            end
            if (ke_init !== 1'b1) begin
                $display("[FAIL] %0s T0 m_ke_init=%b exp=1", label, ke_init);
                err_cnt = err_cnt + 1;
            end
            if (ke_mode !== op) begin
                $display("[FAIL] %0s T0 m_ke_mode=%0d exp=%0d", label, ke_mode, op);
                err_cnt = err_cnt + 1;
            end

            // 第 1 个上升沿采样 s_start=1，进入 ST_RUN
            @(posedge aes_hclk);
            #1;
            // 在 T1 下降沿前撤去 s_start（使用非阻塞或负沿前准备，保证 T1 上升沿后 s_start=0）
            // 注意：先检查第 1 个上升沿后的输出状态，再于 negedge 拉低 s_start
            if (m_busy !== 1'b1 || m_done !== 1'b0 || ke_init !== 1'b0) begin
                $display("[FAIL] %0s T1 busy=%b done=%b init=%b", label, m_busy, m_done, ke_init);
                err_cnt = err_cnt + 1;
            end
            if (ke_round !== 4'd0 || ke_next !== 1'b1) begin
                $display("[FAIL] %0s T1 round=%0d next=%b (exp 0, 1)", label, ke_round, ke_next);
                err_cnt = err_cnt + 1;
            end

            @(negedge aes_hclk);
            s_start = 1'b0;

            // 第 2 .. (exp_lat-1) 个上升沿（对应 T2 .. T(exp_lat-1)）
            for (k = 2; k <= exp_lat - 1; k = k + 1) begin
                @(posedge aes_hclk);
                #1;
                if (m_busy !== 1'b1) begin
                    $display("[FAIL] %0s T%0d m_busy=%b exp=1", label, k, m_busy);
                    err_cnt = err_cnt + 1;
                end
                if (m_done !== 1'b0) begin
                    $display("[FAIL] %0s T%0d early m_done=1", label, k);
                    err_cnt = err_cnt + 1;
                end
                if (ke_round !== (k - 1)) begin
                    $display("[FAIL] %0s T%0d m_ke_round=%0d exp=%0d", label, k, ke_round, k - 1);
                    err_cnt = err_cnt + 1;
                end
                if (k == exp_lat - 1) begin
                    // 末轮阶段 round_ff == Nr，m_ke_next 应为 0
                    if (ke_next !== 1'b0) begin
                        $display("[FAIL] %0s T%0d (last round) m_ke_next=%b exp=0", label, k, ke_next);
                        err_cnt = err_cnt + 1;
                    end
                end else begin
                    if (ke_next !== 1'b1) begin
                        $display("[FAIL] %0s T%0d m_ke_next=%b exp=1", label, k, ke_next);
                        err_cnt = err_cnt + 1;
                    end
                end
            end

            // 第 exp_lat 个上升沿：应输出 m_done=1, m_busy=0 与最终结果
            @(posedge aes_hclk);
            #1;
            if (m_done !== 1'b1 || m_busy !== 1'b0) begin
                $display("[FAIL] %0s T%0d (done cycle) m_done=%b m_busy=%b exp=(1,0)",
                         label, exp_lat, m_done, m_busy);
                err_cnt = err_cnt + 1;
            end
            if (ke_round !== 4'd0 || ke_next !== 1'b0) begin
                $display("[FAIL] %0s T%0d round=%0d next=%b exp=(0,0)",
                         label, exp_lat, ke_round, ke_next);
                err_cnt = err_cnt + 1;
            end
            if (m_data_out !== exp_dout) begin
                $display("[FAIL] %0s data mismatch: got=%032h exp=%032h",
                         label, m_data_out, exp_dout);
                err_cnt = err_cnt + 1;
            end

            // 检查 m_done 严格仅拉高 1 拍（若非背靠背模式则下一拍确认归零）
            if (!b2b_hold_idle) begin
                @(posedge aes_hclk);
                #1;
                if (m_done !== 1'b0 || m_busy !== 1'b0) begin
                    $display("[FAIL] %0s post-done m_done=%b m_busy=%b exp=(0,0)",
                             label, m_done, m_busy);
                    err_cnt = err_cnt + 1;
                end
            end
        end
    endtask

    // 注入 busy 期间干扰的专项任务
    // 注意：保持 s_keysize 稳定（符合模块第 10 节使用约束），但在 busy=1 期间恶意注入：
    //   - s_start = 1
    //   - s_data_in 反转/垃圾值
    //   - s_op 篡改（测试对 core 自身状态机及配对 key_exp 的影响）
    task test_busy_interference;
        input            ksize;
        input [1:0]      op;
        input [255:0]    key;
        input [127:0]    din;
        input [127:0]    exp_dout;
        input            perturb_sop;
        input [8*32-1:0] label;
        integer exp_lat;
        integer k;
        begin
            test_cnt = test_cnt + 1;
            exp_lat  = ksize ? 16 : 12;

            @(negedge aes_hclk);
            s_op      = op;
            s_keysize = ksize;
            tb_key    = key;
            s_data_in = din;
            s_start   = 1'b1;

            @(posedge aes_hclk); // T1
            #1;
            if (m_busy !== 1'b1) begin
                $display("[FAIL] %0s T1 m_busy=%b exp=1", label, m_busy);
                err_cnt = err_cnt + 1;
            end

            for (k = 2; k <= exp_lat - 1; k = k + 1) begin
                @(negedge aes_hclk);
                // 在 busy 期间持续注入 s_start=1 与干扰输入
                s_start   = (k <= 6) ? 1'b1 : 1'b0;
                s_data_in = din ^ {4{32'hA5A5_5A5A}} ^ {{96{1'b0}}, k};
                if (perturb_sop) begin
                    s_op = (op == OP_ENC) ? OP_DEC : OP_ENC;
                end
                #1;
                // busy 期间 m_ke_init 必须被屏蔽为 0
                if (ke_init !== 1'b0) begin
                    $display("[FAIL] %0s T%0d busy期间 m_ke_init=%b exp=0", label, k, ke_init);
                    err_cnt = err_cnt + 1;
                end

                @(posedge aes_hclk);
                #1;
                if (m_busy !== 1'b1 || m_done !== 1'b0) begin
                    $display("[FAIL] %0s T%0d busy=%b done=%b exp=(1,0)", label, k, m_busy, m_done);
                    err_cnt = err_cnt + 1;
                end
            end

            // 末轮后释放干扰，准备第 exp_lat 个上升沿
            @(negedge aes_hclk);
            s_start   = 1'b0;
            s_op      = op;
            s_data_in = 128'hDEAD_BEEF_CAFE_BABE_0123_4567_89AB_CDEF;

            @(posedge aes_hclk);
            #1;
            if (m_done !== 1'b1 || m_busy !== 1'b0) begin
                $display("[FAIL] %0s done cycle m_done=%b m_busy=%b exp=(1,0)", label, m_done, m_busy);
                err_cnt = err_cnt + 1;
            end
            if (m_data_out !== exp_dout) begin
                $display("[FAIL] %0s interference affected output: got=%032h exp=%032h",
                         label, m_data_out, exp_dout);
                err_cnt = err_cnt + 1;
            end

            @(posedge aes_hclk);
            #1;
            if (m_done !== 1'b0) begin
                $display("[FAIL] %0s m_done > 1 cycle", label);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    integer idx;

    initial begin
        // 初始化 10 组 AES-128 向量（含全0、全F、单比特翻转、FIPS 197 及随机向量）
        vec128_key[0] = 128'h00000000_00000000_00000000_00000000;
        vec128_pt[0]  = 128'h00000000_00000000_00000000_00000000;
        vec128_ct[0]  = 128'h66e94bd4_ef8a2c3b_884cfa59_ca342b2e;

        vec128_key[1] = 128'hffffffff_ffffffff_ffffffff_ffffffff;
        vec128_pt[1]  = 128'hffffffff_ffffffff_ffffffff_ffffffff;
        vec128_ct[1]  = 128'hbcbf217c_b280cf30_b2517052_193ab979;

        vec128_key[2] = 128'h00000000_00000000_00000000_00000000;
        vec128_pt[2]  = 128'hffffffff_ffffffff_ffffffff_ffffffff;
        vec128_ct[2]  = 128'h3f5b8cc9_ea855a0a_fa7347d2_3e8d664e;

        vec128_key[3] = 128'hffffffff_ffffffff_ffffffff_ffffffff;
        vec128_pt[3]  = 128'h00000000_00000000_00000000_00000000;
        vec128_ct[3]  = 128'ha1f6258c_877d5fcd_89644845_38bfc92c;

        vec128_key[4] = 128'h80000000_00000000_00000000_00000000;
        vec128_pt[4]  = 128'h00000000_00000000_00000000_00000000;
        vec128_ct[4]  = 128'h0edd33d3_c621e546_455bd8ba_1418bec8;

        vec128_key[5] = 128'h00000000_00000000_00000000_00000001;
        vec128_pt[5]  = 128'h80000000_00000000_00000000_00000000;
        vec128_ct[5]  = 128'h54eb233c_69c5c5f1_ab248ee1_c8ccf31e;

        vec128_key[6] = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;
        vec128_pt[6]  = 128'h6bc1bee2_2e409f96_e93d7e11_7393172a;
        vec128_ct[6]  = 128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97;

        vec128_key[7] = 128'h9efbf0f8_ab72f1b1_deb480f1_68e33632;
        vec128_pt[7]  = 128'hed10ad71_f76ef566_26d30a01_bf0320e8;
        vec128_ct[7]  = 128'h5b22760f_110c995a_5a3b393e_ee3a3030;

        vec128_key[8] = 128'hdf7b9dcf_7c795879_497ffddd_4daecee8;
        vec128_pt[8]  = 128'hfad4d110_5b0fbb5e_ff48d84d_86522a01;
        vec128_ct[8]  = 128'h05d1300e_cc085fa3_2ff515fc_e86e0135;

        vec128_key[9] = 128'h8d73b631_ab3e25e1_08d2375e_0c8fbee4;
        vec128_pt[9]  = 128'hb0d78658_bb13be53_7bcbaeb8_af10e301;
        vec128_ct[9]  = 128'h3acb01a2_c8965642_98e30f75_f0f3e473;

        // 初始化 10 组 AES-256 向量（含全0、全F、单比特翻转、FIPS 197 C.3 及随机向量）
        vec256_key[0] = 256'h00000000_00000000_00000000_00000000_00000000_00000000_00000000_00000000;
        vec256_pt[0]  = 128'h00000000_00000000_00000000_00000000;
        vec256_ct[0]  = 128'hdc95c078_a2408989_ad48a214_92842087;

        vec256_key[1] = 256'hffffffff_ffffffff_ffffffff_ffffffff_ffffffff_ffffffff_ffffffff_ffffffff;
        vec256_pt[1]  = 128'hffffffff_ffffffff_ffffffff_ffffffff;
        vec256_ct[1]  = 128'hd5f93d6d_3311cb30_9f23621b_02fbd5e2;

        vec256_key[2] = 256'h00000000_00000000_00000000_00000000_00000000_00000000_00000000_00000000;
        vec256_pt[2]  = 128'hffffffff_ffffffff_ffffffff_ffffffff;
        vec256_ct[2]  = 128'hacdace80_78a32b1a_182bfa49_87ca1347;

        vec256_key[3] = 256'hffffffff_ffffffff_ffffffff_ffffffff_ffffffff_ffffffff_ffffffff_ffffffff;
        vec256_pt[3]  = 128'h00000000_00000000_00000000_00000000;
        vec256_ct[3]  = 128'h4bf85f1b_5d54adbc_307b0a04_8389adcb;

        vec256_key[4] = 256'h80000000_00000000_00000000_00000000_00000000_00000000_00000000_00000000;
        vec256_pt[4]  = 128'h00000000_00000000_00000000_00000000;
        vec256_ct[4]  = 128'he35a6dcb_19b201a0_1ebcfa8a_a22b5759;

        vec256_key[5] = 256'h00000000_00000000_00000000_00000000_00000000_00000000_00000000_00000001;
        vec256_pt[5]  = 128'h00000000_00000000_00000000_00000001;
        vec256_ct[5]  = 128'hc9d2b5db_15fd8902_a6ebf478_c3b78014;

        vec256_key[6] = 256'h00010203_04050607_08090a0b_0c0d0e0f_10111213_14151617_18191a1b_1c1d1e1f;
        vec256_pt[6]  = 128'h00112233_44556677_8899aabb_ccddeeff;
        vec256_ct[6]  = 128'h8ea2b7ca_516745bf_eafc4990_4b496089;

        vec256_key[7] = 256'hfaa87666_5da35593_95ae9285_81b22eb6_fdbf80df_1d55d35c_f9bfe532_4b266779;
        vec256_pt[7]  = 128'h738977d7_81eaa3f5_a6bb9cd7_256da60d;
        vec256_ct[7]  = 128'h336feec7_cd9f44f1_1ed3dc4c_ec050f5a;

        vec256_key[8] = 256'hb725972a_0964e158_d7b9a194_25a6a337_9f4936dc_80c9d12b_46f3a383_05abfe37;
        vec256_pt[8]  = 128'h0aad38f1_5faf78da_c9c696f5_89bc3014;
        vec256_ct[8]  = 128'h3b6a2b14_9f32ea38_2c6d6b74_253e0eac;

        vec256_key[9] = 256'hbad91f36_7db41341_6104406a_b7a95ae9_d6a4055e_b0de8389_2bcdbf66_52335742;
        vec256_pt[9]  = 128'h09edb35e_e059b674_7b7fdf11_4f6b04da;
        vec256_ct[9]  = 128'h95ebbcc2_f434c6a5_e412fb45_1fc8c8ad;

        err_cnt    = 0;
        test_cnt   = 0;
        rst_n      = 1'b0;
        s_sw_rst   = 1'b0;
        s_keysize  = 1'b0;
        s_start    = 1'b0;
        s_op       = OP_ENC;
        s_data_in  = 128'h0;
        tb_key     = 256'h0;
        tb_key_clr = 1'b0;

        // 1. 异步复位状态检查
        #3;
        if (m_data_out !== 128'h0 || m_done !== 1'b0 || m_busy !== 1'b0 ||
            ke_init !== 1'b0 || ke_next !== 1'b0 || ke_round !== 4'd0) begin
            $display("[FAIL] async reset outputs not zero");
            err_cnt = err_cnt + 1;
        end

        repeat (4) @(posedge aes_hclk);
        #(1);
        rst_n = 1'b1;

        // 2. 全部 10 组 AES-128 向量：加密 -> 派生(含非零明文防泄密检查) -> 解密
        $display("[INFO] Running 10 AES-128 vectors (ENC/DRV/DEC + exact 12-cycle check)...");
        for (idx = 0; idx < 10; idx = idx + 1) begin
            run_exact_op(OP_ENC, 1'b0, {128'h0, vec128_key[idx]}, vec128_pt[idx], vec128_ct[idx], 1'b0, "AES128_ENC");
            // 故意向 s_data_in 注入敏感非零值，验证 OP_DRV 完成后 m_data_out 归零不泄密
            run_exact_op(OP_DRV, 1'b0, {128'h0, vec128_key[idx]}, 128'hCAFE_BABE_DEAD_BEEF_1122_3344_5566_7788, 128'h0, 1'b0, "AES128_DRV");
            run_exact_op(OP_DEC, 1'b0, {128'h0, vec128_key[idx]}, vec128_ct[idx], vec128_pt[idx], 1'b0, "AES128_DEC");
        end

        // 3. 全部 10 组 AES-256 向量：加密 -> 派生(含非零明文防泄密检查) -> 解密
        $display("[INFO] Running 10 AES-256 vectors (ENC/DRV/DEC + exact 16-cycle check)...");
        for (idx = 0; idx < 10; idx = idx + 1) begin
            run_exact_op(OP_ENC, 1'b1, vec256_key[idx], vec256_pt[idx], vec256_ct[idx], 1'b0, "AES256_ENC");
            run_exact_op(OP_DRV, 1'b1, vec256_key[idx], 128'hFEED_FACE_0123_4567_89AB_CDEF_F0E1_D2C3, 128'h0, 1'b0, "AES256_DRV");
            run_exact_op(OP_DEC, 1'b1, vec256_key[idx], vec256_ct[idx], vec256_pt[idx], 1'b0, "AES256_DEC");
        end

        // 4. 背靠背零间隙启动（在上一笔 m_done=1 当拍立即启动下一笔）
        $display("[INFO] Running back-to-back zero-gap transactions...");
        run_exact_op(OP_ENC, 1'b0, {128'h0, vec128_key[6]}, vec128_pt[6], vec128_ct[6], 1'b1, "B2B_128_ENC");
        run_exact_op(OP_ENC, 1'b1, vec256_key[6], vec256_pt[6], vec256_ct[6], 1'b1, "B2B_256_ENC");
        run_exact_op(OP_DRV, 1'b1, vec256_key[6], 128'hAAAA_BBBB_CCCC_DDDD_EEEE_FFFF_1111_2222, 128'h0, 1'b1, "B2B_256_DRV");
        run_exact_op(OP_DEC, 1'b1, vec256_key[6], vec256_ct[6], vec256_pt[6], 1'b0, "B2B_256_DEC");

        // 5. m_busy=1 期间注入 s_start=1 与变更 s_data_in（保持 s_op 与 s_keysize 稳定）
        $display("[INFO] Running busy=1 s_start/s_data_in interference tests...");
        test_busy_interference(1'b0, OP_ENC, {128'h0, vec128_key[6]}, vec128_pt[6], vec128_ct[6], 1'b0, "BUSY_128_ENC_DIN");
        run_exact_op(OP_DRV, 1'b1, vec256_key[7], 128'h0, 128'h0, 1'b0, "PREP_256_DRV");
        test_busy_interference(1'b1, OP_DEC, vec256_key[7], vec256_ct[7], vec256_pt[7], 1'b0, "BUSY_256_DEC_DIN");

        // 6. m_busy=1 期间变更 s_op（探测 m_ke_mode 组合透传 s_op 是否存在干扰隐患）
        $display("[INFO] Probing busy=1 s_op perturbation (checking m_ke_mode latch behavior)...");
        test_busy_interference(1'b0, OP_ENC, {128'h0, vec128_key[8]}, vec128_pt[8], vec128_ct[8], 1'b1, "BUSY_128_ENC_SOP");

        // 7. s_sw_rst=1 边界与中途打断后立即启动下一笔新运算
        $display("[INFO] Running s_sw_rst=1 abort & immediate restart tests...");

        // 7a) 空闲态 s_sw_rst=1 与 s_start=1 同拍，应屏蔽 m_ke_init 且不启动
        test_cnt = test_cnt + 1;
        @(negedge aes_hclk);
        s_sw_rst  = 1'b1;
        s_start   = 1'b1;
        s_op      = OP_ENC;
        s_keysize = 1'b0;
        tb_key    = {128'h0, vec128_key[6]};
        s_data_in = vec128_pt[6];
        #1;
        if (ke_init !== 1'b0) begin
            $display("[FAIL] sw_rst+start m_ke_init=%b exp=0", ke_init);
            err_cnt = err_cnt + 1;
        end
        @(posedge aes_hclk);
        #1;
        if (m_busy !== 1'b0 || m_done !== 1'b0 || m_data_out !== 128'h0) begin
            $display("[FAIL] sw_rst+start did not stay idle");
            err_cnt = err_cnt + 1;
        end
        @(negedge aes_hclk);
        s_sw_rst = 1'b0;
        s_start  = 1'b0;

        // 7b) 先完成一笔加密使 m_data_out 非零，随后启动 AES-128 加密并在第 5 轮打断，紧接着立即启动 AES-256 加密
        run_exact_op(OP_ENC, 1'b0, {128'h0, vec128_key[6]}, vec128_pt[6], vec128_ct[6], 1'b0, "PRE_ABORT_ENC");

        test_cnt = test_cnt + 1;
        @(negedge aes_hclk);
        s_op      = OP_ENC;
        s_keysize = 1'b0;
        tb_key    = {128'h0, vec128_key[9]};
        s_data_in = vec128_pt[9];
        s_start   = 1'b1;
        @(posedge aes_hclk); // T1
        @(negedge aes_hclk);
        s_start   = 1'b0;
        repeat (5) @(posedge aes_hclk); // 运行到第 5 轮
        @(negedge aes_hclk);
        s_sw_rst = 1'b1;
        @(posedge aes_hclk);
        #1;
        if (m_busy !== 1'b0 || m_done !== 1'b0 || m_data_out !== 128'h0 || ke_round !== 4'd0 || ke_next !== 1'b0) begin
            $display("[FAIL] mid-run sw_rst failed to clear state: busy=%b done=%b dout=%032h rnd=%0d next=%b",
                     m_busy, m_done, m_data_out, ke_round, ke_next);
            err_cnt = err_cnt + 1;
        end
        // 撤除 s_sw_rst 的当拍立即启动 AES-256 加密（零等待重启）
        @(negedge aes_hclk);
        s_sw_rst = 1'b0;
        run_exact_op(OP_ENC, 1'b1, vec256_key[9], vec256_pt[9], vec256_ct[9], 1'b0, "POST_ABORT_256_ENC");

        // 7c) 在 AES-256 末轮（round_ff == 14）拉高 s_sw_rst=1，检查不输出 m_done 且立即启动 AES-128 派生与解密
        test_cnt = test_cnt + 1;
        run_exact_op(OP_DRV, 1'b1, vec256_key[8], 128'h0, 128'h0, 1'b0, "PREP_ABORT_DEC_DRV");
        @(negedge aes_hclk);
        s_op      = OP_DEC;
        s_keysize = 1'b1;
        tb_key    = vec256_key[8];
        s_data_in = vec256_ct[8];
        s_start   = 1'b1;
        @(posedge aes_hclk); // T1
        @(negedge aes_hclk);
        s_start   = 1'b0;
        repeat (14) @(posedge aes_hclk); // T15 (round_ff == 14 末轮阶段)
        #1;
        if (ke_round !== 4'd14) begin
            $display("[FAIL] expected ke_round=14 before last-round abort, got=%0d", ke_round);
            err_cnt = err_cnt + 1;
        end
        @(negedge aes_hclk);
        s_sw_rst = 1'b1;
        @(posedge aes_hclk);
        #1;
        if (m_busy !== 1'b0 || m_done !== 1'b0 || m_data_out !== 128'h0) begin
            $display("[FAIL] last-round sw_rst failed: busy=%b done=%b dout=%032h", m_busy, m_done, m_data_out);
            err_cnt = err_cnt + 1;
        end
        @(negedge aes_hclk);
        s_sw_rst = 1'b0;
        run_exact_op(OP_ENC, 1'b0, {128'h0, vec128_key[7]}, vec128_pt[7], vec128_ct[7], 1'b0, "POST_LASTRND_128_ENC");
        run_exact_op(OP_DRV, 1'b0, {128'h0, vec128_key[7]}, 128'h1234_5678_9ABC_DEF0_0FED_CBA9_8765_4321, 128'h0, 1'b0, "POST_LASTRND_128_DRV");
        run_exact_op(OP_DEC, 1'b0, {128'h0, vec128_key[7]}, vec128_ct[7], vec128_pt[7], 1'b0, "POST_LASTRND_128_DEC");

        // 8. 异步复位 rst_n=0 中途打断测试（检查无需时钟沿即刻清零，释放后立即恢复运算）
        $display("[INFO] Running async rst_n=0 mid-run abort & recovery test...");
        test_cnt = test_cnt + 1;
        run_exact_op(OP_ENC, 1'b0, {128'h0, vec128_key[6]}, vec128_pt[6], vec128_ct[6], 1'b0, "PRE_ARST_ENC");
        @(negedge aes_hclk);
        s_op      = OP_ENC;
        s_keysize = 1'b1;
        tb_key    = vec256_key[6];
        s_data_in = vec256_pt[6];
        s_start   = 1'b1;
        @(posedge aes_hclk);
        @(negedge aes_hclk);
        s_start   = 1'b0;
        repeat (4) @(posedge aes_hclk);
        #2;
        // 异步拉低 rst_n，不等待时钟上升沿立即校验异步复位
        rst_n = 1'b0;
        #1;
        if (m_busy !== 1'b0 || m_done !== 1'b0 || m_data_out !== 128'h0 || ke_round !== 4'd0 || ke_next !== 1'b0) begin
            $display("[FAIL] async rst_n did not immediately clear outputs: busy=%b done=%b dout=%032h rnd=%0d next=%b",
                     m_busy, m_done, m_data_out, ke_round, ke_next);
            err_cnt = err_cnt + 1;
        end
        repeat (2) @(posedge aes_hclk);
        #1;
        rst_n = 1'b1;
        run_exact_op(OP_ENC, 1'b1, vec256_key[6], vec256_pt[6], vec256_ct[6], 1'b0, "POST_ARST_256_ENC");

        $display("[SUMMARY] Total test operations: %0d, Errors: %0d", test_cnt, err_cnt);
        if (err_cnt == 0)
            $display("[FINISH] PASS");
        else
            $display("[FINISH] FAIL");
        $finish;
    end
endmodule
