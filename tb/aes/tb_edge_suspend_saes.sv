`timescale 1ns/1ps

module tb_edge_suspend_saes;
    localparam integer T_AES_HCLK = 10;
    localparam integer AHB_ADDR_W = 12;

    reg aes_hclk;
    reg rst_n;

`include "clock.vh"
`include "dut.vh"

    initial begin
        #300000;
        $display("[ERROR] time= %0t, watchdog timeout", $time);
        $display("[FINISH] FAIL");
        $finish;
    end

    localparam [127:0] K_GCM   = 128'hfeffe992_8665731c_6d6a8f94_67308308;
    localparam [127:0] IV_GCM  = 128'hcafebabe_facedbad_decaf888_00000002;
    localparam [127:0] AAD_GCM = 128'hfeedface_deadbeef_feedface_deadbeef;
    localparam [127:0] PB1     = 128'hd9313225_f88406e5_a55909c5_aff5269a;
    localparam [127:0] PB2     = 128'h86a7a953_1534f7da_2e4c303d_8a318a72;
    localparam [127:0] PB3     = 128'h1c3c0c95_95680953_2fcf0e24_49a6b525;

    localparam [127:0] K_ECB   = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;
    localparam [255:0] K_SAES256 = 256'h00010203_04050607_08090a0b_0c0d0e0f_10111213_14151617_18191a1b_1c1d1e1f;

    reg [31:0] saved_susp [0:7];
    reg [31:0] saved_iv   [0:3];
    reg [31:0] sr_val;
    integer i;

    initial begin
        cpu_bus_init();
        @(posedge rst_n);
        repeat (2) @(posedge aes_hclk);

        //======================================================================
        // 1. GCM Payload 中途 Suspend -> 插播高优 ECB -> Resume 恢复并核对 Tag
        //======================================================================
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K_GCM, 1'b0);
        aes_load_iv(IV_GCM);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_wait_ccf(); aes_clear_ccf();

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd1, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(AAD_GCM); aes_wait_ccf(); aes_clear_ccf();

        // Payload 第 1 块
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd2, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(PB1); aes_wait_ccf();
        aes_check_block(128'h42831ec2_21777424_4b7221b7_84d0d49c);
        aes_clear_ccf();

        // 挂起准备：确认 BUSY==0，读取并保存 SUSPR0..7 和 IVR0..3
        cpu_read(REG_AES_SR, sr_val);
        if (sr_val[3] !== 1'b0) begin
            $display("[ERROR] time= %0t, BUSY not 0 before suspend", $time);
            $display("[FINISH] FAIL");
            $finish;
        end
        for (i = 0; i < 8; i = i + 1) cpu_read(REG_AES_SUSPR0 + i*4, saved_susp[i]);
        for (i = 0; i < 4; i = i + 1) cpu_read(REG_AES_IVR0   + i*4, saved_iv[i]);

        // 清 EN (验证 SUSPR0..7 硬件清零)
        cpu_write(REG_AES_CR, 32'h0);
        cpu_read_check(REG_AES_SUSPR0, 32'h0);

        // 插播高优先级 ECB-128 消息
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K_ECB, 1'b0);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(128'h6bc1bee2_2e409f96_e93d7e11_7393172a);
        aes_wait_ccf();
        aes_check_block(128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97);
        aes_clear_ccf();
        cpu_write(REG_AES_CR, 32'h0);

        // 恢复原 GCM 消息：恢复 SUSPR0..7 -> IVR0..3 -> CR -> KEYR -> EN=1
        for (i = 0; i < 8; i = i + 1) cpu_write(REG_AES_SUSPR0 + i*4, saved_susp[i]);
        for (i = 0; i < 4; i = i + 1) cpu_write(REG_AES_IVR0   + i*4, saved_iv[i]);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd2, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K_GCM, 1'b0);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd2, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));

        // 完成 Payload 第 2、3 块与 Final Tag
        aes_feed_block(PB2); aes_wait_ccf();
        aes_check_block(128'he3aa212f_2c02a4e0_35c17e23_29aca12e);
        aes_clear_ccf();
        aes_feed_block(PB3); aes_wait_ccf();
        aes_check_block(128'h21d514b2_5466931c_7d8f6a5a_ac84aa05);
        aes_clear_ccf();

        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd3, 2'd3, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(128'h00000000_00000080_00000000_00000180); // 16B AAD(128b), 48B Pay(384b)
        aes_wait_ccf();
        aes_check_block(128'h3012e76a_56670e87_26f90dc1_c20e7bee);
        aes_clear_ccf();
        cpu_write(REG_AES_CR, 32'h0);

        //======================================================================
        // 2. SAES 共享密钥模式 (KMOD=2) 加载 256-bit 密钥并加密
        //======================================================================
        cpu_write(REG_AES_CR, 32'h8000_0000);
        cpu_write(REG_AES_CR, 32'h0000_0000);

        // 配置 sti_saes 为 256-bit 模式 (bit16=1, delay=2, ENA=1) 并装入 K_SAES256
        cpu_write(STI_SAES_BASE + SAES_OFF_KEY0 + 0*4, K_SAES256[31:0]);
        cpu_write(STI_SAES_BASE + SAES_OFF_KEY0 + 1*4, K_SAES256[63:32]);
        cpu_write(STI_SAES_BASE + SAES_OFF_KEY0 + 2*4, K_SAES256[95:64]);
        cpu_write(STI_SAES_BASE + SAES_OFF_KEY0 + 3*4, K_SAES256[127:96]);
        cpu_write(STI_SAES_BASE + SAES_OFF_KEY0 + 4*4, K_SAES256[159:128]);
        cpu_write(STI_SAES_BASE + SAES_OFF_KEY0 + 5*4, K_SAES256[191:160]);
        cpu_write(STI_SAES_BASE + SAES_OFF_KEY0 + 6*4, K_SAES256[223:192]);
        cpu_write(STI_SAES_BASE + SAES_OFF_KEY0 + 7*4, K_SAES256[255:224]);
        cpu_write(STI_SAES_BASE + SAES_OFF_CTRL, 32'h0001_0201);

        // 在 AES 中先配置 KEYSIZE=1，再置 KMOD=2 触发硬件加载
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        cpu_write(REG_AES_CR, make_cr(2'd2, 4'd0, 1'b1, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));

        // 轮询直至 BUSY=0 且 KEYVALID=1
        sr_val = 32'h0;
        for (i = 0; i < 50 && !sr_val[7]; i = i + 1) cpu_read(REG_AES_SR, sr_val);
        cpu_read_check(REG_AES_SR, 32'h0000_0080);

        // 切回正常密钥模式 KMOD=0 并用加载的共享密钥加密 ECB-256
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(128'h00112233_44556677_8899aabb_ccddeeff);
        aes_wait_ccf();
        aes_check_block(128'h8ea2b7ca_516745bf_eafc4990_4b496089);
        aes_clear_ccf();

        // 3. 验证同 KEYSIZE 且 KEYVALID=1 时关 EN 后再写 KMOD=2 立即置 BUSY 并重新加载 SAES（Suspend/Resume 场景）
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        cpu_write(REG_AES_CR, make_cr(2'd2, 4'd0, 1'b1, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b0));
        cpu_read(REG_AES_SR, sr_val);
        if ((sr_val & 32'h0000_0088) !== 32'h0000_0008) begin
            $display("[ERROR] time= %0t, expected BUSY=1 & KEYVALID=0 after KMOD=2 retrigger, got=%08h", $time, sr_val);
            $display("[FINISH] FAIL");
            $finish;
        end
        for (i = 0; i < 50 && !sr_val[7]; i = i + 1) cpu_read(REG_AES_SR, sr_val);
        cpu_read_check(REG_AES_SR, 32'h0000_0080);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b1, 3'd0, 2'd0, 1'b0, 1'b0, 2'd0, 2'd0, 1'b1));
        aes_feed_block(128'h00112233_44556677_8899aabb_ccddeeff);
        aes_wait_ccf();
        aes_check_block(128'h8ea2b7ca_516745bf_eafc4990_4b496089);
        aes_clear_ccf();

        $display("[FINISH] PASS");
        $finish;
    end
endmodule
