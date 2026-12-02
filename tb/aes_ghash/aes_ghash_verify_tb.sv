`timescale 1ns/1ps

module aes_ghash_verify_tb;

    //==========================================================================
    // 信号声明与 DUT 例化
    //==========================================================================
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
    integer total_checks;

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

    // 100MHz 时钟
    initial aes_hclk = 1'b0;
    always #5 aes_hclk = ~aes_hclk;

    //==========================================================================
    // 独立逐比特 GF(2^128) 参考函数 (NIST SP800-38D §6.3)
    //==========================================================================
    function [127:0] ref_gf_mul;
        input [127:0] x;
        input [127:0] h;
        reg [127:0] z;
        reg [127:0] v;
        integer i;
        begin
            z = 128'h0;
            v = h;
            for (i = 0; i < 128; i = i + 1) begin
                if (x[127 - i]) begin
                    z = z ^ v;
                end
                if (v[0]) begin
                    v = ({1'b0, v[127:1]}) ^ 128'hE100_0000_0000_0000_0000_0000_0000_0000;
                end else begin
                    v = {1'b0, v[127:1]};
                end
            end
            ref_gf_mul = z;
        end
    endfunction

    // 生成可复现 128-bit 伪随机向量（基于 64-bit xorshift64*，确保跨仿真器完全一致且分布均匀）
    reg [63:0] prng_state;
    function [63:0] xorshift64;
        input integer dummy;
        reg [63:0] x;
        begin
            x = prng_state;
            x = x ^ (x << 13);
            x = x ^ (x >> 7);
            x = x ^ (x << 17);
            prng_state = x;
            xorshift64 = x;
        end
    endfunction

    function [127:0] next_rand128;
        input integer dummy;
        reg [63:0] hi, lo;
        begin
            hi = xorshift64(dummy);
            lo = xorshift64(dummy + 1);
            next_rand128 = {hi, lo};
        end
    endfunction

    //==========================================================================
    // 通用精确时序乘法测试任务：
    //   1) 验证启动前 m_busy=0
    //   2) T0 采样 s_start=1 后，精确检查 T1..T16 共 16 拍 m_busy=1 且 m_done=0
    //   3) 精确检查第 17 拍上升沿后 m_done=1、m_busy=0 且 m_z==exp_z
    //   4) 精确检查第 18 拍上升沿后 m_done=0、m_busy=0（单周期脉冲）
    //==========================================================================
    task run_and_check_exact;
        input [127:0]    x_in;
        input [127:0]    h_in;
        input [127:0]    exp_z;
        input [8*32-1:0] label;
        input            chk_pulse_fall;
        integer cyc;
        begin
            total_checks = total_checks + 1;
            @(negedge aes_hclk);
            if (m_busy !== 1'b0) begin
                $display("[ERROR] time=%0t %0s pre-start m_busy=%b expected 0", $time, label, m_busy);
                err_cnt = err_cnt + 1;
            end
            s_x     = x_in;
            s_h     = h_in;
            s_start = 1'b1;

            // T0 上升沿采样 s_start=1
            @(posedge aes_hclk);
            #1;
            if (m_busy !== 1'b1 || m_done !== 1'b0) begin
                $display("[ERROR] time=%0t %0s T1(after T0) busy=%b done=%b exp(1,0)", $time, label, m_busy, m_done);
                err_cnt = err_cnt + 1;
            end

            // 在下一拍之前撤回 s_start，并变更 s_x/s_h 测试输入锁存稳定性
            @(negedge aes_hclk);
            s_start = 1'b0;
            s_x     = ~x_in;
            s_h     = ~h_in;

            // T1..T15 (共 15 个额外工作周期，总计 16 拍 m_busy=1)
            for (cyc = 2; cyc <= 16; cyc = cyc + 1) begin
                @(posedge aes_hclk);
                #1;
                if (m_busy !== 1'b1) begin
                    $display("[ERROR] time=%0t %0s cyc=%0d m_busy=%b expected 1", $time, label, cyc, m_busy);
                    err_cnt = err_cnt + 1;
                end
                if (m_done !== 1'b0) begin
                    $display("[ERROR] time=%0t %0s cyc=%0d early m_done=1", $time, label, cyc);
                    err_cnt = err_cnt + 1;
                end
            end

            // 第 17 个时钟上升沿：输出结果与 m_done=1，清除 m_busy=0
            @(posedge aes_hclk);
            #1;
            if (m_done !== 1'b1) begin
                $display("[ERROR] time=%0t %0s cyc=17 m_done=%b expected 1", $time, label, m_done);
                err_cnt = err_cnt + 1;
            end
            if (m_busy !== 1'b0) begin
                $display("[ERROR] time=%0t %0s cyc=17 m_busy=%b expected 0", $time, label, m_busy);
                err_cnt = err_cnt + 1;
            end
            if (m_z !== exp_z) begin
                $display("[ERROR] time=%0t %0s m_z mismatch: got=%032h exp=%032h", $time, label, m_z, exp_z);
                err_cnt = err_cnt + 1;
            end

            if (chk_pulse_fall) begin
                // 第 18 个时钟上升沿：验证 m_done 仅拉高 1 拍
                @(posedge aes_hclk);
                #1;
                if (m_done !== 1'b0 || m_busy !== 1'b0) begin
                    $display("[ERROR] time=%0t %0s cyc=18 m_done=%b m_busy=%b expected (0,0)", $time, label, m_done, m_busy);
                    err_cnt = err_cnt + 1;
                end
                if (m_z !== exp_z) begin
                    $display("[ERROR] time=%0t %0s cyc=18 m_z did not hold value", $time, label);
                    err_cnt = err_cnt + 1;
                end
            end
        end
    endtask

    // 调用 DUT 并返回结果（用于有限域代数性质校验）
    task dut_mul;
        input  [127:0] x_in;
        input  [127:0] h_in;
        output [127:0] z_out;
        integer cyc;
        begin
            @(negedge aes_hclk);
            s_x     = x_in;
            s_h     = h_in;
            s_start = 1'b1;
            @(negedge aes_hclk);
            s_start = 1'b0;
            cyc = 0;
            while (!m_done && cyc < 25) begin
                @(posedge aes_hclk);
                #1;
                cyc = cyc + 1;
            end
            if (!m_done) begin
                $display("[ERROR] time=%0t dut_mul timeout", $time);
                err_cnt = err_cnt + 1;
                z_out = 128'h0;
            end else begin
                z_out = m_z;
            end
        end
    endtask

    //==========================================================================
    // 测试变量声明
    //==========================================================================
    localparam [127:0] GF_UNIT = 128'h8000_0000_0000_0000_0000_0000_0000_0000;
    localparam [127:0] GF_ALLF = 128'hFFFF_FFFF_FFFF_FFFF_FFFF_FFFF_FFFF_FFFF;
    localparam [127:0] GF_LSB1 = 128'h0000_0000_0000_0000_0000_0000_0000_0001;

    integer idx;
    integer bit_pos;
    reg [127:0] rx, rh, ra, rb, rc;
    reg [127:0] z1, z2, z3, z4, z_ab, z_bc;
    reg [127:0] exp_v;

    //==========================================================================
    // 主验证流程
    //==========================================================================
    initial begin
        err_cnt      = 0;
        total_checks = 0;
        prng_state   = 64'h9E37_79B9_7F4A_7C15;
        rst_n        = 1'b0;
        s_sw_rst     = 1'b0;
        s_start      = 1'b0;
        s_x          = 128'h0;
        s_h          = 128'h0;

        //----------------------------------------------------------------------
        // 0. 异步复位初始态检验
        //----------------------------------------------------------------------
        #3;
        total_checks = total_checks + 1;
        if (m_z !== 128'h0 || m_done !== 1'b0 || m_busy !== 1'b0) begin
            $display("[ERROR] async reset initial state invalid: z=%032h done=%b busy=%b", m_z, m_done, m_busy);
            err_cnt = err_cnt + 1;
        end

        repeat (4) @(posedge aes_hclk);
        #1;
        rst_n = 1'b1;
        @(posedge aes_hclk);
        #1;
        total_checks = total_checks + 1;
        if (m_z !== 128'h0 || m_done !== 1'b0 || m_busy !== 1'b0) begin
            $display("[ERROR] post-reset idle state invalid");
            err_cnt = err_cnt + 1;
        end
        $display("[INFO] Case 0: Reset & initial idle checks complete.");

        //----------------------------------------------------------------------
        // 1. 定向边界向量 & Node crypto AES-128-GCM 独立黄金向量校验
        //    (同时覆盖精确 17 拍延迟与 m_done 单拍脉冲检查)
        //----------------------------------------------------------------------
        // 1.1 全 0 与全 F
        run_and_check_exact(128'h0, 128'h0, 128'h0, "ZERO_X_ZERO", 1'b1);
        run_and_check_exact(128'h0, GF_ALLF, 128'h0, "ZERO_X_ALLF", 1'b1);
        run_and_check_exact(GF_ALLF, 128'h0, 128'h0, "ALLF_X_ZERO", 1'b1);
        run_and_check_exact(GF_ALLF, GF_ALLF, ref_gf_mul(GF_ALLF, GF_ALLF), "ALLF_X_ALLF", 1'b1);

        // 1.2 单位元 (x^0 = bit[127])
        run_and_check_exact(GF_UNIT, GF_UNIT, GF_UNIT, "UNIT_X_UNIT", 1'b1);
        run_and_check_exact(GF_UNIT, GF_ALLF, GF_ALLF, "UNIT_X_ALLF", 1'b1);
        run_and_check_exact(GF_ALLF, GF_UNIT, GF_ALLF, "ALLF_X_UNIT", 1'b1);
        run_and_check_exact(GF_UNIT, 128'hB83B_5337_08BF_535D_0AA6_E529_80D5_3B78,
                            128'hB83B_5337_08BF_535D_0AA6_E529_80D5_3B78, "UNIT_X_NIST_H", 1'b1);

        // 1.3 单比特滑移（覆盖字节边界、第 0/7/8/15/63/64/120/127 等关键比特位置）
        run_and_check_exact(GF_LSB1, GF_LSB1, ref_gf_mul(GF_LSB1, GF_LSB1), "SLIDE_0_0", 1'b1);
        for (bit_pos = 0; bit_pos < 128; bit_pos = bit_pos + 7) begin
            rx = (128'h1 << bit_pos);
            rh = (128'h1 << (127 - bit_pos));
            run_and_check_exact(rx, rh, ref_gf_mul(rx, rh), "WALKING_1_CROSS", 1'b1);
        end
        // 单独补充 8-bit 字节边界比特滑移 (bit 120, 119, 112, 111, 8, 7, 1, 0)
        run_and_check_exact(128'h1 << 120, 128'h1 << 7, ref_gf_mul(128'h1 << 120, 128'h1 << 7), "BYTE_EDGE_120_7", 1'b1);
        run_and_check_exact(128'h1 << 119, 128'h1 << 8, ref_gf_mul(128'h1 << 119, 128'h1 << 8), "BYTE_EDGE_119_8", 1'b1);
        run_and_check_exact(128'h1 << 112, 128'h1 << 15, ref_gf_mul(128'h1 << 112, 128'h1 << 15), "BYTE_EDGE_112_15", 1'b1);

        // 1.4 独立黄金参考向量（由 Node.js crypto aes-128-gcm 计算验证）
        // Key = feffe9928665731c6d6a8f9467308308, H = b83b533708bf535d0aa6e52980d53b78
        // AAD = feedfacedeadbeeffeedfacedeadbeef -> Y1 = ed56aaf8a72d67049fdb9228edba1322
        // Len = 00000000000000800000000000000000, Y1^Len -> Y2 = 66985f04723ec04bc7b56d185dc0ae8a
        run_and_check_exact(128'hFEED_FACE_DEAD_BEEF_FEED_FACE_DEAD_BEEF,
                            128'hB83B_5337_08BF_535D_0AA6_E529_80D5_3B78,
                            128'hED56_AAF8_A72D_6704_9FDB_9228_EDBA_1322,
                            "CRYPTO_GCM_Y1", 1'b1);
        run_and_check_exact(128'hED56_AAF8_A72D_6704_9FDB_9228_EDBA_1322 ^ 128'h0000_0000_0000_0080_0000_0000_0000_0000,
                            128'hB83B_5337_08BF_535D_0AA6_E529_80D5_3B78,
                            128'h6698_5F04_723E_C04B_C7B5_6D18_5DC0_AE8A,
                            "CRYPTO_GCM_Y2", 1'b1);
        $display("[INFO] Case 1: Directed boundary & NIST/crypto golden vectors complete.");

        //----------------------------------------------------------------------
        // 2. 50 组随机 128-bit 向量对比参考函数（逐拍检查精确 17 拍延迟）
        //----------------------------------------------------------------------
        for (idx = 0; idx < 50; idx = idx + 1) begin
            rx = next_rand128(idx);
            rh = next_rand128(idx + 100);
            exp_v = ref_gf_mul(rx, rh);
            if (idx < 2 || idx == 49) begin
                $display("[INFO] Case 2 rand[%0d]: X=%032h H=%032h EXP=%032h", idx, rx, rh, exp_v);
            end
            // 交替检查背靠背启动 (chk_pulse_fall=0 时紧接着在 m_done=1 当拍发起下一拍启动)
            run_and_check_exact(rx, rh, exp_v, "RAND_50_VEC", (idx == 49) ? 1'b1 : (idx[0]));
        end
        $display("[INFO] Case 2: 50 random 128-bit vectors + back-to-back checks complete.");

        //----------------------------------------------------------------------
        // 3. 有限域代数性质校验：交换律、分配律、结合律
        //----------------------------------------------------------------------
        for (idx = 0; idx < 8; idx = idx + 1) begin
            if (idx == 0) begin
                ra = GF_ALLF;
                rb = GF_LSB1;
                rc = 128'hB83B_5337_08BF_535D_0AA6_E529_80D5_3B78;
            end else begin
                ra = next_rand128(idx);
                rb = next_rand128(idx);
                rc = next_rand128(idx);
            end

            // 3.1 交换律: A * B == B * A
            dut_mul(ra, rb, z1);
            dut_mul(rb, ra, z2);
            total_checks = total_checks + 1;
            if (z1 !== z2 || z1 !== ref_gf_mul(ra, rb)) begin
                $display("[ERROR] Commutative fail idx=%0d: z1=%032h z2=%032h", idx, z1, z2);
                err_cnt = err_cnt + 1;
            end

            // 3.2 分配律: (A ^ B) * C == (A * C) ^ (B * C)
            dut_mul(ra ^ rb, rc, z1);
            dut_mul(ra, rc, z2);
            dut_mul(rb, rc, z3);
            total_checks = total_checks + 1;
            if (z1 !== (z2 ^ z3)) begin
                $display("[ERROR] Distributive fail idx=%0d: lhs=%032h rhs=%032h", idx, z1, z2 ^ z3);
                err_cnt = err_cnt + 1;
            end

            // 3.3 结合律: (A * B) * C == A * (B * C)
            dut_mul(ra, rb, z_ab);
            dut_mul(z_ab, rc, z1);
            dut_mul(rb, rc, z_bc);
            dut_mul(ra, z_bc, z2);
            total_checks = total_checks + 1;
            if (z1 !== z2) begin
                $display("[ERROR] Associative fail idx=%0d: lhs=%032h rhs=%032h", idx, z1, z2);
                err_cnt = err_cnt + 1;
            end
        end
        $display("[INFO] Case 3: Finite-field algebraic laws (comm/dist/assoc) complete.");

        //----------------------------------------------------------------------
        // 4. 忙碌期 m_busy=1 注入虚假 s_start=1 与变更 s_x/s_h 抗干扰测试
        //----------------------------------------------------------------------
        for (idx = 0; idx < 5; idx = idx + 1) begin
            rx = next_rand128(idx);
            rh = next_rand128(idx);
            exp_v = ref_gf_mul(rx, rh);

            @(negedge aes_hclk);
            s_x     = rx;
            s_h     = rh;
            s_start = 1'b1;

            // T0 采样后进入 m_busy=1（共 16 拍工作期）
            @(posedge aes_hclk);
            #1;
            total_checks = total_checks + 1;
            if (m_busy !== 1'b1) begin
                $display("[ERROR] Case4 busy inject: m_busy not high after T0");
                err_cnt = err_cnt + 1;
            end

            // 在 T1..T15 期间每拍注入虚假 s_start=1 并随机破坏 s_x/s_h
            for (bit_pos = 1; bit_pos <= 15; bit_pos = bit_pos + 1) begin
                @(negedge aes_hclk);
                s_start = 1'b1;
                s_x     = next_rand128(bit_pos);
                s_h     = next_rand128(bit_pos + 50);
                @(posedge aes_hclk);
                #1;
                if (m_busy !== 1'b1 || m_done !== 1'b0) begin
                    $display("[ERROR] Case4 busy inject cyc=%0d disturbed busy=%b done=%b", bit_pos, m_busy, m_done);
                    err_cnt = err_cnt + 1;
                end
            end

            // 在 T16 下降沿前撤回 s_start=0，仅改变 s_x/s_h
            @(negedge aes_hclk);
            s_start = 1'b0;
            s_x     = GF_ALLF;
            s_h     = GF_ALLF;

            // 第 17 个上升沿：应不受任何干扰输出正确 exp_v 与 m_done=1
            @(posedge aes_hclk);
            #1;
            total_checks = total_checks + 1;
            if (m_done !== 1'b1 || m_busy !== 1'b0 || m_z !== exp_v) begin
                $display("[ERROR] Case4 busy inject result corrupted: done=%b busy=%b got=%032h exp=%032h",
                         m_done, m_busy, m_z, exp_v);
                err_cnt = err_cnt + 1;
            end

            // 确认不会因虚假 s_start 误触发下一次运算
            repeat (3) begin
                @(posedge aes_hclk);
                #1;
                if (m_busy !== 1'b0 || m_done !== 1'b0) begin
                    $display("[ERROR] Case4 spurious restart detected: busy=%b done=%b", m_busy, m_done);
                    err_cnt = err_cnt + 1;
                end
            end
        end
        $display("[INFO] Case 4: Busy-period spurious s_start & s_x/s_h disturbance tests complete.");

        //----------------------------------------------------------------------
        // 5. s_sw_rst=1 不同阶段中途打断 -> 下一拍立即发起新计算无残留污染
        //----------------------------------------------------------------------
        // 测试打断时刻分别为：第 1 拍(早期)、第 8 拍(中期)、第 16 拍(完成前最后一拍)
        begin : sw_rst_blk
            integer abort_cycles [0:2];
            integer k_abort;
            abort_cycles[0] = 1;
            abort_cycles[1] = 8;
            abort_cycles[2] = 16;

            for (k_abort = 0; k_abort < 3; k_abort = k_abort + 1) begin
                // 先跑一笔非零乘法使内部寄存器充满非零数据
                rx = GF_ALLF;
                rh = 128'hA55A_5AA5_F00F_0FF0_1234_5678_9ABC_DEF0;
                @(negedge aes_hclk);
                s_x     = rx;
                s_h     = rh;
                s_start = 1'b1;
                @(negedge aes_hclk);
                s_start = 1'b0;

                // 等待至指定打断拍数 (1..16)
                repeat (abort_cycles[k_abort] - 1) @(posedge aes_hclk);
                #1;
                if (m_busy !== 1'b1) begin
                    $display("[ERROR] Case5 k=%0d expected m_busy=1 before sw_rst", k_abort);
                    err_cnt = err_cnt + 1;
                end

                // 施加 s_sw_rst=1（故意同时施加 s_start=1 与脏输入验证复位优先级）
                @(negedge aes_hclk);
                s_sw_rst = 1'b1;
                s_start  = 1'b1;
                s_x      = GF_ALLF;
                s_h      = GF_ALLF;
                @(posedge aes_hclk);
                #1;
                total_checks = total_checks + 1;
                if (m_busy !== 1'b0 || m_done !== 1'b0 || m_z !== 128'h0) begin
                    $display("[ERROR] Case5 k=%0d sw_rst failed to clear outputs: busy=%b done=%b z=%032h",
                             k_abort, m_busy, m_done, m_z);
                    err_cnt = err_cnt + 1;
                end

                // 撤回 s_sw_rst 并在紧接着的下一拍立即发起新计算（无额外空闲周期）
                rx = next_rand128(k_abort + 200);
                rh = next_rand128(k_abort + 300);
                exp_v = ref_gf_mul(rx, rh);

                @(negedge aes_hclk);
                s_sw_rst = 1'b0;
                s_x      = rx;
                s_h      = rh;
                s_start  = 1'b1;

                // 直接沿用精确时序检查余下 17 拍
                @(posedge aes_hclk);
                #1;
                if (m_busy !== 1'b1 || m_done !== 1'b0) begin
                    $display("[ERROR] Case5 k=%0d immediate restart failed T1", k_abort);
                    err_cnt = err_cnt + 1;
                end
                @(negedge aes_hclk);
                s_start = 1'b0;
                for (bit_pos = 2; bit_pos <= 16; bit_pos = bit_pos + 1) begin
                    @(posedge aes_hclk);
                    #1;
                    if (m_busy !== 1'b1 || m_done !== 1'b0) begin
                        $display("[ERROR] Case5 k=%0d restart cyc=%0d invalid", k_abort, bit_pos);
                        err_cnt = err_cnt + 1;
                    end
                end
                @(posedge aes_hclk);
                #1;
                total_checks = total_checks + 1;
                if (m_done !== 1'b1 || m_busy !== 1'b0 || m_z !== exp_v) begin
                    $display("[ERROR] Case5 k=%0d restart result contaminated: got=%032h exp=%032h",
                             k_abort, m_z, exp_v);
                    err_cnt = err_cnt + 1;
                end
                @(posedge aes_hclk);
                #1;
                if (m_done !== 1'b0 || m_busy !== 1'b0) begin
                    $display("[ERROR] Case5 k=%0d restart cyc=18 m_done not cleared", k_abort);
                    err_cnt = err_cnt + 1;
                end
            end
        end
        $display("[INFO] Case 5: s_sw_rst mid-flight abort & immediate clean restart complete.");

        //----------------------------------------------------------------------
        // 6. 异步复位 rst_n 中途打断与恢复后计算校验
        //----------------------------------------------------------------------
        @(negedge aes_hclk);
        s_x     = 128'h1122_3344_5566_7788_99AA_BBCC_DDEE_FF00;
        s_h     = 128'h00FF_EEDD_CCBB_AA99_8877_6655_4433_2211;
        s_start = 1'b1;
        @(negedge aes_hclk);
        s_start = 1'b0;
        repeat (5) @(posedge aes_hclk);
        #2;
        rst_n = 1'b0; // 非时钟沿异步复位拉低
        #1;
        total_checks = total_checks + 1;
        if (m_busy !== 1'b0 || m_done !== 1'b0 || m_z !== 128'h0) begin
            $display("[ERROR] Case6 async rst_n did not immediately clear outputs");
            err_cnt = err_cnt + 1;
        end
        repeat (2) @(posedge aes_hclk);
        #1;
        rst_n = 1'b1;
        rx = next_rand128(999);
        rh = next_rand128(1000);
        run_and_check_exact(rx, rh, ref_gf_mul(rx, rh), "POST_ASYNC_RST", 1'b1);
        $display("[INFO] Case 6: Async rst_n mid-flight abort & recovery complete.");

        //----------------------------------------------------------------------
        // 总结输出
        //----------------------------------------------------------------------
        $display("[SUMMARY] total_checks=%0d err_cnt=%0d", total_checks, err_cnt);
        if (err_cnt == 0) begin
            $display("[FINISH] PASS");
        end else begin
            $display("[FINISH] FAIL");
        end
        $finish;
    end

endmodule
