`timescale 1ns/1ps

module aes_regfile_verify_tb;
    localparam AHB_ADDR_W = 12;

    // 寄存器偏移地址常量
    localparam [11:0] ADDR_CR     = 12'h000;
    localparam [11:0] ADDR_SR     = 12'h004;
    localparam [11:0] ADDR_DINR   = 12'h008;
    localparam [11:0] ADDR_DOUTR  = 12'h00C;
    localparam [11:0] ADDR_KEYR0  = 12'h010;
    localparam [11:0] ADDR_KEYR1  = 12'h014;
    localparam [11:0] ADDR_KEYR2  = 12'h018;
    localparam [11:0] ADDR_KEYR3  = 12'h01C;
    localparam [11:0] ADDR_IVR0   = 12'h020;
    localparam [11:0] ADDR_IVR1   = 12'h024;
    localparam [11:0] ADDR_IVR2   = 12'h028;
    localparam [11:0] ADDR_IVR3   = 12'h02C;
    localparam [11:0] ADDR_KEYR4  = 12'h030;
    localparam [11:0] ADDR_KEYR5  = 12'h034;
    localparam [11:0] ADDR_KEYR6  = 12'h038;
    localparam [11:0] ADDR_KEYR7  = 12'h03C;
    localparam [11:0] ADDR_SUSPR0 = 12'h040;
    localparam [11:0] ADDR_SUSPR1 = 12'h044;
    localparam [11:0] ADDR_SUSPR2 = 12'h048;
    localparam [11:0] ADDR_SUSPR3 = 12'h04C;
    localparam [11:0] ADDR_SUSPR4 = 12'h050;
    localparam [11:0] ADDR_SUSPR5 = 12'h054;
    localparam [11:0] ADDR_SUSPR6 = 12'h058;
    localparam [11:0] ADDR_SUSPR7 = 12'h05C;
    localparam [11:0] ADDR_IER    = 12'h300;
    localparam [11:0] ADDR_ISR    = 12'h304;
    localparam [11:0] ADDR_ICR    = 12'h308;

    reg                   aes_hclk;
    reg                   rst_n;
    reg                   s_reg_wr_en;
    reg                   s_reg_rd_en;
    reg  [AHB_ADDR_W-1:0] s_reg_addr;
    reg  [31:0]           s_reg_wdata;
    wire [31:0]           m_reg_rdata;
    wire                  m_reg_ready;
    wire                  m_aes_it;
    wire                  m_aes_itamp_out;
    wire                  m_saes_key_req;
    wire                  m_saes_keysize;
    reg                   s_saes_key_valid;
    reg  [31:0]           s_saes_key_data;
    reg  [2:0]            s_saes_key_idx;
    reg                   s_saes_key_done;
    reg                   s_saes_key_err;
    wire                  m_sw_rst;
    wire                  m_keysize;
    wire                  m_en;
    wire [1:0]            m_mode;
    wire [2:0]            m_chmod;
    wire [1:0]            m_gcmph;
    wire                  m_gcmph_wr_pulse;
    wire [3:0]            m_npblb;
    wire                  m_dmainen;
    wire                  m_dmaouten;
    wire [127:0]          m_din_block;
    wire                  m_din_valid;
    wire                  m_dout_done;
    wire [127:0]          m_iv;
    wire [255:0]          m_susp;
    reg                   s_ctrl_busy;
    reg                   s_ccf_set;
    reg                   s_en_clr;
    reg                   s_in_phase;
    reg                   s_out_phase;
    reg                   s_din_noswap;
    reg  [127:0]          s_dout_block;
    reg                   s_dout_load;
    reg                   s_iv_we;
    reg  [127:0]          s_iv_wdata;
    reg                   s_susp_we;
    reg  [255:0]          s_susp_wdata;
    reg                   s_ctrl_fault;
    wire [255:0]          m_key;
    wire                  m_key_clr;

    integer err_cnt;
    integer case_cnt;
    integer i;
    reg [31:0] rd_val;
    reg [31:0] exp_val;
    reg        obs_pulse;

    aes_regfile #(
        .AHB_ADDR_W (AHB_ADDR_W)
    ) u_dut (
        .aes_hclk         (aes_hclk),
        .rst_n            (rst_n),
        .s_reg_wr_en      (s_reg_wr_en),
        .s_reg_rd_en      (s_reg_rd_en),
        .s_reg_addr       (s_reg_addr),
        .s_reg_wdata      (s_reg_wdata),
        .m_reg_rdata      (m_reg_rdata),
        .m_reg_ready      (m_reg_ready),
        .m_aes_it         (m_aes_it),
        .m_aes_itamp_out  (m_aes_itamp_out),
        .m_saes_key_req   (m_saes_key_req),
        .m_saes_keysize   (m_saes_keysize),
        .s_saes_key_valid (s_saes_key_valid),
        .s_saes_key_data  (s_saes_key_data),
        .s_saes_key_idx   (s_saes_key_idx),
        .s_saes_key_done  (s_saes_key_done),
        .s_saes_key_err   (s_saes_key_err),
        .m_sw_rst         (m_sw_rst),
        .m_keysize        (m_keysize),
        .m_en             (m_en),
        .m_mode           (m_mode),
        .m_chmod          (m_chmod),
        .m_gcmph          (m_gcmph),
        .m_gcmph_wr_pulse (m_gcmph_wr_pulse),
        .m_npblb          (m_npblb),
        .m_dmainen        (m_dmainen),
        .m_dmaouten       (m_dmaouten),
        .m_din_block      (m_din_block),
        .m_din_valid      (m_din_valid),
        .m_dout_done      (m_dout_done),
        .m_iv             (m_iv),
        .m_susp           (m_susp),
        .s_ctrl_busy      (s_ctrl_busy),
        .s_ccf_set        (s_ccf_set),
        .s_en_clr         (s_en_clr),
        .s_in_phase       (s_in_phase),
        .s_out_phase      (s_out_phase),
        .s_din_noswap     (s_din_noswap),
        .s_dout_block     (s_dout_block),
        .s_dout_load      (s_dout_load),
        .s_iv_we          (s_iv_we),
        .s_iv_wdata       (s_iv_wdata),
        .s_susp_we        (s_susp_we),
        .s_susp_wdata     (s_susp_wdata),
        .s_ctrl_fault     (s_ctrl_fault),
        .m_key            (m_key),
        .m_key_clr        (m_key_clr)
    );

    initial aes_hclk = 1'b0;
    always #5 aes_hclk = ~aes_hclk;

    // 独立黄金参考交换函数
    function [31:0] ref_swap;
        input [31:0] w;
        input [1:0]  dtype;
        input        noswap;
        integer b;
        begin
            if (noswap) begin
                ref_swap = w;
            end else begin
                case (dtype)
                    2'd0: ref_swap = w;
                    2'd1: ref_swap = {w[15:0], w[31:16]};
                    2'd2: ref_swap = {w[7:0], w[15:8], w[23:16], w[31:24]};
                    2'd3: begin
                        for (b = 0; b < 32; b = b + 1)
                            ref_swap[b] = w[31 - b];
                    end
                    default: ref_swap = w;
                endcase
            end
        end
    endfunction

    // 辅助任务：清零所有驱动信号并执行硬复位
    task hard_reset;
        begin
            rst_n            = 1'b0;
            s_reg_wr_en      = 1'b0;
            s_reg_rd_en      = 1'b0;
            s_reg_addr       = 12'h0;
            s_reg_wdata      = 32'h0;
            s_saes_key_valid = 1'b0;
            s_saes_key_data  = 32'h0;
            s_saes_key_idx   = 3'd0;
            s_saes_key_done  = 1'b0;
            s_saes_key_err   = 1'b0;
            s_ctrl_busy      = 1'b0;
            s_ccf_set        = 1'b0;
            s_en_clr         = 1'b0;
            s_in_phase       = 1'b0;
            s_out_phase      = 1'b0;
            s_din_noswap     = 1'b0;
            s_dout_block     = 128'h0;
            s_dout_load      = 1'b0;
            s_iv_we          = 1'b0;
            s_iv_wdata       = 128'h0;
            s_susp_we        = 1'b0;
            s_susp_wdata     = 256'h0;
            s_ctrl_fault     = 1'b0;
            repeat (3) @(posedge aes_hclk);
            #1;
            rst_n = 1'b1;
            @(posedge aes_hclk);
        end
    endtask

    task reg_write;
        input [AHB_ADDR_W-1:0] addr;
        input [31:0]           data;
        begin
            @(negedge aes_hclk);
            s_reg_wr_en = 1'b1;
            s_reg_addr  = addr;
            s_reg_wdata = data;
            @(posedge aes_hclk);
            #1;
            obs_pulse   = m_key_clr;
            @(negedge aes_hclk);
            s_reg_wr_en = 1'b0;
        end
    endtask

    task reg_read;
        input  [AHB_ADDR_W-1:0] addr;
        output [31:0]           data;
        begin
            @(negedge aes_hclk);
            s_reg_rd_en = 1'b1;
            s_reg_addr  = addr;
            #1;
            data = m_reg_rdata;
            @(posedge aes_hclk);
            @(negedge aes_hclk);
            s_reg_rd_en = 1'b0;
        end
    endtask

    task check_32;
        input [31:0] got;
        input [31:0] exp;
        input [8*40-1:0] label;
        begin
            case_cnt = case_cnt + 1;
            if (got !== exp) begin
                $display("[ERROR] time=%0t %0s got=0x%08h exp=0x%08h", $time, label, got, exp);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    task check_1;
        input got;
        input exp;
        input [8*40-1:0] label;
        begin
            case_cnt = case_cnt + 1;
            if (got !== exp) begin
                $display("[ERROR] time=%0t %0s got=%0b exp=%0b", $time, label, got, exp);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    task check_128;
        input [127:0] got;
        input [127:0] exp;
        input [8*40-1:0] label;
        begin
            case_cnt = case_cnt + 1;
            if (got !== exp) begin
                $display("[ERROR] time=%0t %0s got=0x%032h exp=0x%032h", $time, label, got, exp);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    task check_256;
        input [255:0] got;
        input [255:0] exp;
        input [8*40-1:0] label;
        begin
            case_cnt = case_cnt + 1;
            if (got !== exp) begin
                $display("[ERROR] time=%0t %0s got=0x%064h exp=0x%064h", $time, label, got, exp);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    // 辅助任务：软件写密钥字并按序列加载 128b 或 256b 密钥
    task load_key128_asc;
        input [31:0] k0, k1, k2, k3;
        begin
            reg_write(ADDR_KEYR0, k0);
            reg_write(ADDR_KEYR1, k1);
            reg_write(ADDR_KEYR2, k2);
            reg_write(ADDR_KEYR3, k3);
        end
    endtask

    task load_key128_desc;
        input [31:0] k0, k1, k2, k3;
        begin
            reg_write(ADDR_KEYR3, k3);
            reg_write(ADDR_KEYR2, k2);
            reg_write(ADDR_KEYR1, k1);
            reg_write(ADDR_KEYR0, k0);
        end
    endtask

    task load_key256_asc;
        input [31:0] k0, k1, k2, k3, k4, k5, k6, k7;
        begin
            reg_write(ADDR_KEYR0, k0);
            reg_write(ADDR_KEYR1, k1);
            reg_write(ADDR_KEYR2, k2);
            reg_write(ADDR_KEYR3, k3);
            reg_write(ADDR_KEYR4, k4);
            reg_write(ADDR_KEYR5, k5);
            reg_write(ADDR_KEYR6, k6);
            reg_write(ADDR_KEYR7, k7);
        end
    endtask

    task load_key256_desc;
        input [31:0] k0, k1, k2, k3, k4, k5, k6, k7;
        begin
            reg_write(ADDR_KEYR7, k7);
            reg_write(ADDR_KEYR6, k6);
            reg_write(ADDR_KEYR5, k5);
            reg_write(ADDR_KEYR4, k4);
            reg_write(ADDR_KEYR3, k3);
            reg_write(ADDR_KEYR2, k2);
            reg_write(ADDR_KEYR1, k1);
            reg_write(ADDR_KEYR0, k0);
        end
    endtask

    // 验证密钥出错后的状态并清除 KEIF
    task verify_keif_clear_and_reset;
        input [8*40-1:0] tag;
        begin
            check_1(obs_pulse, 1'b1, {tag, "_M_KEY_CLR"});
            check_256(m_key, 256'h0, {tag, "_KEY_ZERO"});
            reg_read(ADDR_SR, rd_val);
            check_1(rd_val[7], 1'b0, {tag, "_KEYVALID_0"});
            reg_read(ADDR_ISR, rd_val);
            check_1(rd_val[2], 1'b1, {tag, "_KEIF_1"});
            reg_write(ADDR_ICR, 32'h0000_0004);
            reg_read(ADDR_ISR, rd_val);
            check_1(rd_val[2], 1'b0, {tag, "_KEIF_CLR"});
        end
    endtask

    // =========================================================================
    // 主测试流程
    // =========================================================================
    initial begin
        err_cnt  = 0;
        case_cnt = 0;

        $display("============================================================");
        $display("[INFO] aes_regfile 深度独立验证启动");
        $display("============================================================");

        // ---------------------------------------------------------------------
        // Test 1: 复位默认值、全寄存器映射读写与未映射偏移
        // ---------------------------------------------------------------------
        $display("[TEST 1] 复位默认值、全寄存器映射读写与未映射偏移");
        hard_reset();

        check_32(m_reg_rdata, 32'h0, "RST_RDATA");
        check_1(m_reg_ready, 1'b1, "RST_READY");
        check_1(m_aes_it, 1'b0, "RST_IT");
        check_1(m_aes_itamp_out, 1'b0, "RST_ITAMP");
        check_1(m_saes_key_req, 1'b0, "RST_SAES_REQ");
        check_1(m_saes_keysize, 1'b0, "RST_SAES_KSIZE");
        check_1(m_sw_rst, 1'b0, "RST_SW_RST");
        check_1(m_keysize, 1'b0, "RST_KEYSIZE");
        check_1(m_en, 1'b0, "RST_EN");
        check_32({30'b0, m_mode}, 32'd0, "RST_MODE");
        check_32({29'b0, m_chmod}, 32'd0, "RST_CHMOD");
        check_32({30'b0, m_gcmph}, 32'd0, "RST_GCMPH");
        check_1(m_gcmph_wr_pulse, 1'b0, "RST_GCMPH_P");
        check_32({28'b0, m_npblb}, 32'd0, "RST_NPBLB");
        check_1(m_dmainen, 1'b0, "RST_DMAIN");
        check_1(m_dmaouten, 1'b0, "RST_DMAOUT");
        check_128(m_din_block, 128'h0, "RST_DIN_BLK");
        check_1(m_din_valid, 1'b0, "RST_DIN_VAL");
        check_1(m_dout_done, 1'b0, "RST_DOUT_DONE");
        check_128(m_iv, 128'h0, "RST_IV");
        check_256(m_susp, 256'h0, "RST_SUSP");
        check_256(m_key, 256'h0, "RST_KEY");
        check_1(m_key_clr, 1'b0, "RST_KEY_CLR");

        // AES_CR 保留位写 1 应屏蔽（EN=0, IPRST=0, KMOD=00）
        // 合法可写位掩码: [25:24]=3, [23:20]=F, [18]=1, [16]=1, [14:13]=3, [12:11]=3, [6:1]=3F -> 0x03F5_787E
        reg_write(ADDR_CR, 32'h7FFF_FFFE);
        reg_read(ADDR_CR, rd_val);
        check_32(rd_val, 32'h03F5_787E, "CR_RSVD_MASK");
        // 清回 0
        reg_write(ADDR_CR, 32'h0000_0000);

        // AES_SR 只读（写无效）
        reg_write(ADDR_SR, 32'hFFFF_FFFF);
        reg_read(ADDR_SR, rd_val);
        check_32(rd_val, 32'h0000_0000, "SR_RO");

        // AES_DINR 只写（读返回 0，且 EN=0 时不置 RDERRF）
        reg_read(ADDR_DINR, rd_val);
        check_32(rd_val, 32'h0000_0000, "DINR_RD0");
        reg_read(ADDR_SR, rd_val);
        check_32(rd_val, 32'h0000_0000, "DINR_NO_ERR");

        // AES_IVR0..3 RW 测试
        for (i = 0; i < 4; i = i + 1) begin
            reg_write(ADDR_IVR0 + (i * 4), 32'hA000_0001 + i);
            reg_read(ADDR_IVR0 + (i * 4), rd_val);
            check_32(rd_val, 32'hA000_0001 + i, "IVR_RW");
        end
        check_128(m_iv, {32'hA000_0004, 32'hA000_0003, 32'hA000_0002, 32'hA000_0001}, "M_IV_MATCH");

        // AES_SUSPR0..7 RW 测试
        for (i = 0; i < 8; i = i + 1) begin
            reg_write(ADDR_SUSPR0 + (i * 4), 32'hB100_0010 + i);
            reg_read(ADDR_SUSPR0 + (i * 4), rd_val);
            check_32(rd_val, 32'hB100_0010 + i, "SUSPR_RW");
        end
        check_256(m_susp, {32'hB100_0017, 32'hB100_0016, 32'hB100_0015, 32'hB100_0014,
                           32'hB100_0013, 32'hB100_0012, 32'hB100_0011, 32'hB100_0010}, "M_SUSP_MATCH");

        // AES_IER RW（高位保留写 1 读 0）
        reg_write(ADDR_IER, 32'hFFFF_FFFF);
        reg_read(ADDR_IER, rd_val);
        check_32(rd_val, 32'h0000_0007, "IER_RW");
        reg_write(ADDR_IER, 32'h0000_0000);

        // AES_ISR RO（写无效），AES_ICR W1C（读返回 0）
        reg_write(ADDR_ISR, 32'hFFFF_FFFF);
        reg_read(ADDR_ISR, rd_val);
        check_32(rd_val, 32'h0000_0000, "ISR_RO");
        reg_read(ADDR_ICR, rd_val);
        check_32(rd_val, 32'h0000_0000, "ICR_RD0");

        // 未映射偏移读写：0x060, 0x064, 0x100, 0x2FC, 0x30C, 0x3FC
        reg_write(12'h060, 32'hDEAD_BEEF);
        reg_read(12'h060, rd_val);
        check_32(rd_val, 32'h0, "UNMAP_060");
        reg_write(12'h064, 32'h1234_5678);
        reg_read(12'h064, rd_val);
        check_32(rd_val, 32'h0, "UNMAP_064");
        reg_write(12'h100, 32'hCAFE_BABE);
        reg_read(12'h100, rd_val);
        check_32(rd_val, 32'h0, "UNMAP_100");
        reg_write(12'h2FC, 32'h55AA_55AA);
        reg_read(12'h2FC, rd_val);
        check_32(rd_val, 32'h0, "UNMAP_2FC");
        reg_write(12'h30C, 32'h9988_7766);
        reg_read(12'h30C, rd_val);
        check_32(rd_val, 32'h0, "UNMAP_30C");
        reg_write(12'h3FC, 32'hFFFF_FFFF);
        reg_read(12'h3FC, rd_val);
        check_32(rd_val, 32'h0, "UNMAP_3FC");
        // 未映射地址写不应影响 SR/ISR
        reg_read(ADDR_SR, rd_val);
        check_32(rd_val, 32'h0, "UNMAP_NO_SR_SIDE_EFF");
        reg_read(ADDR_ISR, rd_val);
        check_32(rd_val, 32'h0, "UNMAP_NO_ISR_SIDE_EFF");

        // 观察高位地址 [11:10] != 0 的译码行为（仅记录，不强行断言）
        reg_read(12'h420, rd_val);
        $display("[OBS] addr=0x420 (expected unmapped if full decode, IVR0=0x%08h) got=0x%08h", 32'hA000_0001, rd_val);

        // ---------------------------------------------------------------------
        // Test 2: 密钥写序与 KEYSIZE 深度测试
        // ---------------------------------------------------------------------
        $display("[TEST 2] 密钥写序（升序/降序/乱序/重复/改向/KEYSIZE=0写KEYR4..7）");
        hard_reset();

        // 2a. 128b 升序写，中间步骤检查 KEYVALID=0，且 KEYRx 读始终返回 0
        reg_write(ADDR_KEYR0, 32'h0102_0304);
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b0, "K128_ASC_W0_KV0");
        reg_write(ADDR_KEYR1, 32'h0506_0708);
        reg_write(ADDR_KEYR2, 32'h090A_0B0C);
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b0, "K128_ASC_W2_KV0");
        reg_write(ADDR_KEYR3, 32'h0D0E_0F10);
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b1, "K128_ASC_KV1");
        check_128(m_key[127:0], {32'h0D0E_0F10, 32'h090A_0B0C, 32'h0506_0708, 32'h0102_0304}, "K128_ASC_VAL");
        for (i = 0; i < 4; i = i + 1) begin
            reg_read(ADDR_KEYR0 + (i * 4), rd_val);
            check_32(rd_val, 32'h0, "KEYR0_3_WO");
        end

        // 写 KEYR3（降序首字）应立即清除 KEYVALID
        reg_write(ADDR_KEYR3, 32'h4444_4444);
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b0, "K128_DESC_W3_CLR_KV");
        reg_write(ADDR_KEYR2, 32'h3333_3333);
        reg_write(ADDR_KEYR1, 32'h2222_2222);
        reg_write(ADDR_KEYR0, 32'h1111_1111);
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b1, "K128_DESC_KV1");
        check_128(m_key[127:0], {32'h4444_4444, 32'h3333_3333, 32'h2222_2222, 32'h1111_1111}, "K128_DESC_VAL");

        // 2b. 改写 KEYSIZE=1 自动清 KEYVALID
        reg_write(ADDR_CR, 32'h0004_0000); // KEYSIZE=1 (bit18)
        check_1(m_keysize, 1'b1, "KEYSIZE_SET1");
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b0, "KEYSIZE_CHG_CLR_KV");

        // 2c. 256b 升序写
        load_key256_asc(32'h1000_0000, 32'h1000_0001, 32'h1000_0002, 32'h1000_0003,
                        32'h1000_0004, 32'h1000_0005, 32'h1000_0006, 32'h1000_0007);
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b1, "K256_ASC_KV1");
        check_256(m_key, {32'h1000_0007, 32'h1000_0006, 32'h1000_0005, 32'h1000_0004,
                          32'h1000_0003, 32'h1000_0002, 32'h1000_0001, 32'h1000_0000}, "K256_ASC_VAL");
        for (i = 0; i < 4; i = i + 1) begin
            reg_read(ADDR_KEYR4 + (i * 4), rd_val);
            check_32(rd_val, 32'h0, "KEYR4_7_WO");
        end

        // 2d. 256b 降序写
        load_key256_desc(32'h2000_0000, 32'h2000_0001, 32'h2000_0002, 32'h2000_0003,
                         32'h2000_0004, 32'h2000_0005, 32'h2000_0006, 32'h2000_0007);
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b1, "K256_DESC_KV1");
        check_256(m_key, {32'h2000_0007, 32'h2000_0006, 32'h2000_0005, 32'h2000_0004,
                          32'h2000_0003, 32'h2000_0002, 32'h2000_0001, 32'h2000_0000}, "K256_DESC_VAL");

        // 2e. 256b 乱序/错误起始字（IDLE 下写 KEYR3 不合法）
        reg_write(ADDR_KEYR3, 32'hDEAD_0001);
        verify_keif_clear_and_reset("K256_IDLE_KEYR3");

        // 2f. 256b 重复写同字（升序 0->1->1）
        reg_write(ADDR_KEYR0, 32'h11);
        reg_write(ADDR_KEYR1, 32'h22);
        reg_write(ADDR_KEYR1, 32'h33);
        verify_keif_clear_and_reset("K256_DUP_ASC");

        // 2g. 256b 降序中途改向（7->6->7）
        reg_write(ADDR_KEYR7, 32'h77);
        reg_write(ADDR_KEYR6, 32'h66);
        reg_write(ADDR_KEYR7, 32'h88);
        verify_keif_clear_and_reset("K256_REV_DESC");

        // 2h. 256b 跳号（0->2）
        reg_write(ADDR_KEYR0, 32'h11);
        reg_write(ADDR_KEYR2, 32'h22);
        verify_keif_clear_and_reset("K256_SKIP");

        // 2i. 切回 KEYSIZE=0（128b），测试写 KEYR4..7 全部触发 KEIF
        reg_write(ADDR_CR, 32'h0000_0000);
        check_1(m_keysize, 1'b0, "KEYSIZE_SET0");
        reg_write(ADDR_KEYR4, 32'h4444);
        verify_keif_clear_and_reset("K128_WR_KEYR4");
        reg_write(ADDR_KEYR5, 32'h5555);
        verify_keif_clear_and_reset("K128_WR_KEYR5");
        reg_write(ADDR_KEYR6, 32'h6666);
        verify_keif_clear_and_reset("K128_WR_KEYR6");
        reg_write(ADDR_KEYR7, 32'h7777);
        verify_keif_clear_and_reset("K128_WR_KEYR7");
        // 128b 升序写到 KEYR3 后故意写 KEYR4
        load_key128_asc(32'h1, 32'h2, 32'h3, 32'h4);
        reg_write(ADDR_KEYR4, 32'h5);
        verify_keif_clear_and_reset("K128_AFTER_DONE_KEYR4");

        // 2j. 128b 重复写同字、中途改向
        reg_write(ADDR_KEYR0, 32'hAA);
        reg_write(ADDR_KEYR0, 32'hBB);
        verify_keif_clear_and_reset("K128_DUP_W0");
        reg_write(ADDR_KEYR0, 32'hAA);
        reg_write(ADDR_KEYR1, 32'hBB);
        reg_write(ADDR_KEYR0, 32'hCC);
        verify_keif_clear_and_reset("K128_REV_ASC");

        // 2k. KEIF=1 未清零时，即便按合法顺序写完 KEYR0..3，KEYVALID 也不得置 1
        reg_write(ADDR_KEYR1, 32'hBAD0); // 置 KEIF=1，先不清零
        load_key128_asc(32'hA1, 32'hA2, 32'hA3, 32'hA4);
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b0, "KEIF1_BLOCK_KEYVALID");
        reg_write(ADDR_ICR, 32'h4); // 清 KEIF
        // 清除 KEIF 后重新加载应成功
        load_key128_asc(32'hA1, 32'hA2, 32'hA3, 32'hA4);
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b1, "KEIF0_ALLOW_KEYVALID");

        // ---------------------------------------------------------------------
        // Test 3: SAES 共享密钥接口深度测试
        // ---------------------------------------------------------------------
        $display("[TEST 3] SAES 共享密钥 128b/256b 加载、s_saes_key_err 与 KMOD=2 软件写报错");
        hard_reset();

        // 3a. 配置 KMOD=2 (bits[25:24]=10 -> 0x0200_0000), KEYSIZE=0 (128b)
        reg_write(ADDR_CR, 32'h0200_0000);
        @(posedge aes_hclk); #1; // 给 SAES_IDLE -> SAES_WAIT 一拍转移
        check_1(m_saes_key_req, 1'b1, "SAES128_REQ");
        check_1(m_saes_keysize, 1'b0, "SAES128_KSIZE");
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[3], 1'b1, "SAES128_BUSY");

        // 期间软件写 KEYR0 触发 KEIF 且不会损坏后续测试（先测加载完再测，这里先测正常加载）
        // 发送 4 个 32-bit 字（故意乱序索引 3, 0, 2, 1）
        @(negedge aes_hclk); s_saes_key_valid = 1'b1; s_saes_key_idx = 3'd3; s_saes_key_data = 32'h5A03_0003; @(posedge aes_hclk);
        @(negedge aes_hclk); s_saes_key_valid = 1'b1; s_saes_key_idx = 3'd0; s_saes_key_data = 32'h5A00_0000; @(posedge aes_hclk);
        @(negedge aes_hclk); s_saes_key_valid = 1'b1; s_saes_key_idx = 3'd2; s_saes_key_data = 32'h5A02_0002; @(posedge aes_hclk);
        @(negedge aes_hclk); s_saes_key_valid = 1'b1; s_saes_key_idx = 3'd1; s_saes_key_data = 32'h5A01_0001;
                             s_saes_key_done  = 1'b1; // 末字与 done 同拍
        @(posedge aes_hclk); #1;
        @(negedge aes_hclk); s_saes_key_valid = 1'b0; s_saes_key_done = 1'b0;

        check_1(m_saes_key_req, 1'b0, "SAES128_DONE_REQ0");
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b1, "SAES128_KV1");
        check_1(rd_val[3], 1'b0, "SAES128_BUSY0");
        check_128(m_key[127:0], {32'h5A03_0003, 32'h5A02_0002, 32'h5A01_0001, 32'h5A00_0000}, "SAES128_KEY");

        // 3b. KMOD=2 下软件写 KEYRx 触发 KEIF
        reg_write(ADDR_KEYR2, 32'hCAFE_0000);
        verify_keif_clear_and_reset("SAES_SW_WR_KEYR");
        // 清 KEIF 后 SAES 应自动重新发起请求
        @(posedge aes_hclk); #1;
        check_1(m_saes_key_req, 1'b1, "SAES_RE_REQ_AFTER_KEIF_CLR");

        // 3c. SAES 加载错误 s_saes_key_err
        @(negedge aes_hclk); s_saes_key_valid = 1'b1; s_saes_key_idx = 3'd0; s_saes_key_data = 32'hBAD0_0001; @(posedge aes_hclk);
        @(negedge aes_hclk); s_saes_key_valid = 1'b0; s_saes_key_err = 1'b1;
        @(posedge aes_hclk); #1;
        obs_pulse = m_key_clr;
        @(negedge aes_hclk); s_saes_key_err = 1'b0;
        check_1(m_saes_key_req, 1'b0, "SAES_ERR_REQ0");
        verify_keif_clear_and_reset("SAES_ERR");

        // 清 KEIF 后先完成 128b SAES 加载，再改 KEYSIZE=1 触发 256b SAES 加载
        @(posedge aes_hclk); #1;
        for (i = 0; i < 4; i = i + 1) begin
            @(negedge aes_hclk); s_saes_key_valid = 1'b1; s_saes_key_idx = i[2:0]; s_saes_key_data = 32'h1280_0000 + i; @(posedge aes_hclk);
        end
        @(negedge aes_hclk); s_saes_key_valid = 1'b0; s_saes_key_done = 1'b1; @(posedge aes_hclk);
        @(negedge aes_hclk); s_saes_key_done = 1'b0;

        // 改 KEYSIZE=1，保持 KMOD=2
        reg_write(ADDR_CR, 32'h0204_0000);
        @(posedge aes_hclk); #1;
        check_1(m_saes_key_req, 1'b1, "SAES256_REQ");
        check_1(m_saes_keysize, 1'b1, "SAES256_KSIZE");
        for (i = 0; i < 8; i = i + 1) begin
            @(negedge aes_hclk); s_saes_key_valid = 1'b1; s_saes_key_idx = i[2:0]; s_saes_key_data = 32'h2560_0000 + i; @(posedge aes_hclk);
        end
        @(negedge aes_hclk); s_saes_key_valid = 1'b0; s_saes_key_done = 1'b1; @(posedge aes_hclk);
        @(negedge aes_hclk); s_saes_key_done = 1'b0;
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b1, "SAES256_KV1");
        check_256(m_key, {32'h2560_0007, 32'h2560_0006, 32'h2560_0005, 32'h2560_0004,
                          32'h2560_0003, 32'h2560_0002, 32'h2560_0001, 32'h2560_0000}, "SAES256_KEY");

        // ---------------------------------------------------------------------
        // Test 4: 全部 4 种 DATATYPE (0/1/2/3) 双向收发交换与 s_din_noswap=1 旁路
        // ---------------------------------------------------------------------
        $display("[TEST 4] 全部 4 种 DATATYPE (0/1/2/3) 双向交换与 s_din_noswap=1 旁路");
        hard_reset();
        load_key128_asc(32'h2B7E_1516, 32'h28AE_D2A6, 32'hABF7_1588, 32'h09CF_4F3C);

        begin : blk_dtype
            reg [31:0] w0, w1, w2, w3;
            reg [127:0] dout_vec;
            integer dt;
            w0 = 32'h1234_5678;
            w1 = 32'h9ABC_DEF0;
            w2 = 32'hA55A_F00F;
            w3 = 32'h0123_4567;
            dout_vec = {32'h89AB_CDEF, 32'h7654_3210, 32'hFEDC_BA98, 32'h0F1E_2D3C};

            for (dt = 0; dt < 4; dt = dt + 1) begin
                // 配置 DATATYPE=dt, EN=1
                reg_write(ADDR_CR, ({29'b0, dt[1:0], 1'b1}));
                check_1(m_en, 1'b1, "DTYPE_EN1");

                // 4a. 正常 DINR 交换
                s_in_phase   = 1'b1;
                s_din_noswap = 1'b0;
                reg_write(ADDR_DINR, w0); check_1(m_din_valid, 1'b0, "DIN_W0_NV");
                reg_write(ADDR_DINR, w1); check_1(m_din_valid, 1'b0, "DIN_W1_NV");
                reg_write(ADDR_DINR, w2); check_1(m_din_valid, 1'b0, "DIN_W2_NV");
                @(negedge aes_hclk);
                s_reg_wr_en = 1'b1; s_reg_addr = ADDR_DINR; s_reg_wdata = w3;
                @(posedge aes_hclk); #1;
                check_1(m_din_valid, 1'b1, "DIN_W3_VALID");
                @(negedge aes_hclk);
                s_reg_wr_en = 1'b0;
                @(posedge aes_hclk); #1;
                check_1(m_din_valid, 1'b0, "DIN_VALID_1CLK");
                check_128(m_din_block, {ref_swap(w0, dt[1:0], 1'b0), ref_swap(w1, dt[1:0], 1'b0),
                                        ref_swap(w2, dt[1:0], 1'b0), ref_swap(w3, dt[1:0], 1'b0)}, "DIN_SWAP_MATCH");

                // 4b. s_din_noswap=1 旁路交换
                s_din_noswap = 1'b1;
                reg_write(ADDR_DINR, w0);
                reg_write(ADDR_DINR, w1);
                reg_write(ADDR_DINR, w2);
                reg_write(ADDR_DINR, w3);
                check_128(m_din_block, {w0, w1, w2, w3}, "DIN_NOSWAP_MATCH");
                s_in_phase = 1'b0;

                // 4c. DOUTR 交换（即使 s_din_noswap=1，DOUTR 仍需按 DATATYPE 交换）
                @(negedge aes_hclk);
                s_dout_block = dout_vec;
                s_dout_load  = 1'b1;
                @(posedge aes_hclk);
                @(negedge aes_hclk);
                s_dout_load  = 1'b0;
                s_out_phase  = 1'b1;

                reg_read(ADDR_DOUTR, rd_val);
                check_32(rd_val, ref_swap(dout_vec[127:96], dt[1:0], 1'b0), "DOUT_W0");
                check_1(m_dout_done, 1'b0, "DOUT_W0_ND");
                reg_read(ADDR_DOUTR, rd_val);
                check_32(rd_val, ref_swap(dout_vec[95:64], dt[1:0], 1'b0), "DOUT_W1");
                check_1(m_dout_done, 1'b0, "DOUT_W1_ND");
                reg_read(ADDR_DOUTR, rd_val);
                check_32(rd_val, ref_swap(dout_vec[63:32], dt[1:0], 1'b0), "DOUT_W2");
                check_1(m_dout_done, 1'b0, "DOUT_W2_ND");

                @(negedge aes_hclk);
                s_reg_rd_en = 1'b1; s_reg_addr = ADDR_DOUTR; #1;
                rd_val = m_reg_rdata;
                check_32(rd_val, ref_swap(dout_vec[31:0], dt[1:0], 1'b0), "DOUT_W3");
                @(posedge aes_hclk); #1;
                check_1(m_dout_done, 1'b1, "DOUT_W3_DONE");
                @(negedge aes_hclk);
                s_reg_rd_en = 1'b0;
                @(posedge aes_hclk); #1;
                check_1(m_dout_done, 1'b0, "DOUT_DONE_1CLK");
                s_out_phase  = 1'b0;
                s_din_noswap = 1'b0;

                // 清 EN 以便下一轮切换 DATATYPE
                reg_write(ADDR_CR, 32'h0000_0000);
            end
        end

        // ---------------------------------------------------------------------
        // Test 5: AES_CR 写保护、解锁、MODE=1 屏蔽 DMA、KEYVALID/KEIF 门控 EN
        // ---------------------------------------------------------------------
        $display("[TEST 5] AES_CR 写保护、同拍清EN解锁、MODE=1屏蔽DMA、KEYVALID/KEIF门控EN");
        hard_reset();

        // 5a. KEYVALID=0 时写 EN=1 被屏蔽，但允许写其他位域并触发 m_gcmph_wr_pulse
        @(negedge aes_hclk);
        s_reg_wr_en = 1'b1; s_reg_addr = ADDR_CR;
        s_reg_wdata = 32'h0050_2029; // NPBLB=5, GCMPH=1, CHMOD=1, MODE=1, EN=1
        @(posedge aes_hclk); #1;
        check_1(m_gcmph_wr_pulse, 1'b1, "GCMPH_WR_PULSE_1");
        @(negedge aes_hclk); s_reg_wr_en = 1'b0;
        @(posedge aes_hclk); #1;
        check_1(m_gcmph_wr_pulse, 1'b0, "GCMPH_WR_PULSE_0");
        check_1(m_en, 1'b0, "EN_BLK_NO_KEYVALID");
        check_32({30'b0, m_mode}, 32'd1, "MODE_SET_1");

        // 5b. MODE=1 时写 DMAINEN=1, DMAOUTEN=1 应保持 0
        reg_write(ADDR_CR, 32'h0000_1808); // DMAINEN=1, DMAOUTEN=1, MODE=1
        check_1(m_dmainen, 1'b0, "MODE1_BLK_DMAIN");
        check_1(m_dmaouten, 1'b0, "MODE1_BLK_DMAOUT");

        // 恢复 MODE=0 并加载密钥
        reg_write(ADDR_CR, 32'h0000_0000);
        load_key128_asc(32'h1111, 32'h2222, 32'h3333, 32'h4444);

        // 5c. KEIF=1 时即使 KEYVALID=0/1（实际 KEIF 置位已清 KEYVALID），写 EN=1 被屏蔽
        // 模拟：先不破坏已有状态，测试 BUSY=1（EN=0）时的保护位域锁定
        s_ctrl_busy = 1'b1;
        reg_write(ADDR_CR, 32'h0255_787E); // 尝试改 KMOD=2, NPBLB=5, KEYSIZE=1, CHMOD=5, GCMPH=3, DMA=1, MODE=3, DATATYPE=3
        check_32({30'b0, m_mode}, 32'd0, "BUSY_PROT_MODE");
        check_32({29'b0, m_chmod}, 32'd0, "BUSY_PROT_CHMOD");
        reg_read(ADDR_CR, rd_val);
        check_32({29'b0, rd_val[2:1]}, 32'd0, "BUSY_PROT_DATATYPE");
        check_32({30'b0, rd_val[25:24]}, 32'd0, "BUSY_PROT_KMOD");
        check_1(m_keysize, 1'b0, "BUSY_PROT_KSIZE");
        // 非保护位域仍可写入
        check_32({28'b0, m_npblb}, 32'd5, "BUSY_ALLOW_NPBLB");
        check_32({30'b0, m_gcmph}, 32'd3, "BUSY_ALLOW_GCMPH");
        check_1(m_dmainen, 1'b1, "BUSY_ALLOW_DMAIN");
        check_1(m_dmaouten, 1'b1, "BUSY_ALLOW_DMAOUT");
        s_ctrl_busy = 1'b0;

        // 5d. EN=1 下保护位域锁定，且写 KEYRx 被忽略
        reg_write(ADDR_CR, 32'h0000_0025); // CHMOD=1 (CBC), DATATYPE=2, EN=1
        check_1(m_en, 1'b1, "EN1_ACTIVE");
        reg_write(ADDR_KEYR1, 32'hBAD0_BAD0);
        reg_read(ADDR_ISR, rd_val);
        check_1(rd_val[2], 1'b0, "EN1_WR_KEYR_IGNORED_NO_KEIF");
        check_128(m_key[127:0], {32'h4444, 32'h3333, 32'h2222, 32'h1111}, "EN1_WR_KEYR_KEEP_KEY");
        reg_write(ADDR_CR, 32'h0205_007F); // 保持 EN=1，尝试改 KMOD=2, KEYSIZE=1, CHMOD=7, MODE=3, DATATYPE=3
        reg_read(ADDR_CR, rd_val);
        check_32({29'b0, m_chmod}, 32'd1, "EN1_PROT_CHMOD");
        check_32({30'b0, m_mode}, 32'd0, "EN1_PROT_MODE");
        check_32({30'b0, rd_val[2:1]}, 32'd2, "EN1_PROT_DTYPE");
        check_1(m_keysize, 1'b0, "EN1_PROT_KSIZE");

        // 5e. EN=1 && BUSY=1 时写 EN=0：EN 清零但保护位域仍锁定
        s_ctrl_busy = 1'b1;
        reg_write(ADDR_CR, 32'h0000_005E); // EN=0, CHMOD=2, MODE=3, DATATYPE=3
        check_1(m_en, 1'b0, "BUSY_EN0_CLR");
        check_32({29'b0, m_chmod}, 32'd1, "BUSY_EN0_STILL_PROT");
        s_ctrl_busy = 1'b0;

        // 5f. EN=1 && BUSY=0 时写 EN=0 同时修改保护位域：应成功解锁并更新
        reg_write(ADDR_CR, 32'h0000_0025); // 先设 EN=1 (保持 CHMOD=1, DATATYPE=2)
        check_1(m_en, 1'b1, "RE_EN1");
        reg_write(ADDR_CR, 32'h0000_0052); // EN=0, CHMOD=2 (CTR), MODE=2 (Decrypt), DATATYPE=1
        check_1(m_en, 1'b0, "SW_EN0_UNLOCK_EN");
        check_32({29'b0, m_chmod}, 32'd2, "SW_EN0_UNLOCK_CHMOD");
        check_32({30'b0, m_mode}, 32'd2, "SW_EN0_UNLOCK_MODE");
        reg_read(ADDR_CR, rd_val);
        check_32({30'b0, rd_val[2:1]}, 32'd1, "SW_EN0_UNLOCK_DTYPE");

        // 5g. 观察性边界测试：
        // 1) 先在 MODE=0 下置 DMAINEN=1, DMAOUTEN=1，再切 MODE=1，观察是否清零或残留
        reg_write(ADDR_CR, 32'h0000_1800); // MODE=0, DMAINEN=1, DMAOUTEN=1
        reg_write(ADDR_CR, 32'h0000_1808); // MODE=1, DMAINEN=1, DMAOUTEN=1
        $display("[OBS] Switch MODE(0->1) when previous DMAINEN/DMAOUTEN=1: m_dmainen=%0b, m_dmaouten=%0b",
                 m_dmainen, m_dmaouten);
        reg_write(ADDR_CR, 32'h0000_0000); // 恢复 MODE=0, DMAINEN=0, DMAOUTEN=0

        // 2) EN=0, KEYVALID=1 时，同拍改 KEYSIZE=1 并置 EN=1
        reg_write(ADDR_CR, 32'h0004_0001); // KEYSIZE=1, EN=1
        reg_read(ADDR_SR, rd_val);
        $display("[OBS] Same-cycle KEYSIZE change (0->1) + EN=1: m_en=%0b, KEYVALID=%0b, m_keysize=%0b",
                 m_en, rd_val[7], m_keysize);
        reg_write(ADDR_CR, 32'h0000_0000); // 清 EN=0, KEYSIZE=0
        load_key128_asc(32'h1111, 32'h2222, 32'h3333, 32'h4444);

        // 3) EN=0, KMOD=00, KEYVALID=1 时，同拍改 KMOD=10 并置 EN=1
        reg_write(ADDR_CR, 32'h0200_0001); // KMOD=10, EN=1
        reg_read(ADDR_SR, rd_val);
        $display("[OBS] Same-cycle KMOD change (0->2) + EN=1: m_en=%0b, KEYVALID=%0b, m_saes_key_req=%0b",
                 m_en, rd_val[7], m_saes_key_req);

        // ---------------------------------------------------------------------
        // Test 6: 读写错误、DMAOUTEN 自动清 CCF、中断汇总与 P5 竞争测试
        // ---------------------------------------------------------------------
        $display("[TEST 6] 读写错误、DMAOUTEN自动清CCF、中断汇总与P5同周期竞争");
        hard_reset();
        load_key128_asc(32'h1, 32'h2, 32'h3, 32'h4);

        // 6a. MODE=0 下意外写 DINR / 读 DOUTR -> WRERRF/RDERRF，不禁用 EN
        reg_write(ADDR_CR, 32'h0000_0001); // EN=1, MODE=0
        reg_write(ADDR_DINR, 32'hAAAA_BBBB); // s_in_phase=0
        reg_read(ADDR_DOUTR, rd_val);        // s_out_phase=0, dout_valid=0
        check_32(rd_val, 32'h0, "RDERR_RET0");
        check_1(m_en, 1'b1, "ERR_KEEP_EN");
        reg_read(ADDR_SR, rd_val);
        check_32(rd_val & 32'h6, 32'h6, "SR_WRERR_RDERR");
        reg_read(ADDR_ISR, rd_val);
        check_1(rd_val[1], 1'b1, "ISR_RWEIF");

        // 中断掩码开关测试
        check_1(m_aes_it, 1'b0, "IT_MASKED");
        reg_write(ADDR_IER, 32'h0000_0002); // RWEIE=1
        check_1(m_aes_it, 1'b1, "IT_RWEIE_ON");
        reg_write(ADDR_ICR, 32'h0000_0002); // RWEIF=1 应同时清 WRERRF, RDERRF, RWEIF
        check_1(m_aes_it, 1'b0, "IT_RWEIF_CLR");
        reg_read(ADDR_SR, rd_val);
        check_32(rd_val & 32'h6, 32'h0, "SR_ERR_CLEARED");

        // 6b. MODE=1 下意外写 DINR / 读 DOUTR 不应置 WRERRF/RDERRF
        reg_write(ADDR_CR, 32'h0000_0008); // EN=0, MODE=1
        reg_write(ADDR_CR, 32'h0000_0009); // EN=1, MODE=1
        reg_write(ADDR_DINR, 32'h1111_2222);
        reg_read(ADDR_DOUTR, rd_val);
        reg_read(ADDR_SR, rd_val);
        check_32(rd_val & 32'h6, 32'h0, "MODE1_NO_RWERR");
        reg_write(ADDR_CR, 32'h0000_0000); // EN=0, MODE=0

        // 6c. DMAOUTEN=1 && EN=1 读完 4 字自动清 CCF vs DMAOUTEN=0 保留 CCF
        reg_write(ADDR_CR, 32'h0000_1001); // DMAOUTEN=1, EN=1
        @(negedge aes_hclk); s_ccf_set = 1'b1; s_dout_load = 1'b1; s_dout_block = 128'h11223344_55667788_99AABBCC_DDEEFF00;
        @(posedge aes_hclk);
        @(negedge aes_hclk); s_ccf_set = 1'b0; s_dout_load = 1'b0; s_out_phase = 1'b1;
        reg_read(ADDR_ISR, rd_val); check_1(rd_val[0], 1'b1, "DMA_CCF_SET");
        reg_read(ADDR_DOUTR, rd_val);
        reg_read(ADDR_DOUTR, rd_val);
        reg_read(ADDR_DOUTR, rd_val);
        reg_read(ADDR_DOUTR, rd_val); // 第 4 字完成，次拍 m_dout_done=1 自动清 CCF
        @(posedge aes_hclk); #1;
        reg_read(ADDR_ISR, rd_val);
        check_1(rd_val[0], 1'b0, "DMA_AUTO_CLR_CCF");
        s_out_phase = 1'b0;

        // 对比 DMAOUTEN=0 不自动清 CCF
        reg_write(ADDR_CR, 32'h0000_0001); // DMAOUTEN=0, EN=1
        @(negedge aes_hclk); s_ccf_set = 1'b1; s_dout_load = 1'b1;
        @(posedge aes_hclk);
        @(negedge aes_hclk); s_ccf_set = 1'b0; s_dout_load = 1'b0; s_out_phase = 1'b1;
        for (i = 0; i < 4; i = i + 1) reg_read(ADDR_DOUTR, rd_val);
        @(posedge aes_hclk); #1;
        reg_read(ADDR_ISR, rd_val);
        check_1(rd_val[0], 1'b1, "NODMA_KEEP_CCF");
        s_out_phase = 1'b0;

        // 6d. P5 竞争 1：s_ccf_set 与软件写 AES_ICR.CCF=1 同周期到达（分别测原本 CCF=0 与 CCF=1）
        reg_write(ADDR_ICR, 32'h1); // 清 CCF=0
        @(negedge aes_hclk);
        s_ccf_set   = 1'b1;
        s_reg_wr_en = 1'b1;
        s_reg_addr  = ADDR_ICR;
        s_reg_wdata = 32'h0000_0001; // 软件同拍清 CCF
        @(posedge aes_hclk); #1;
        @(negedge aes_hclk);
        s_ccf_set   = 1'b0;
        s_reg_wr_en = 1'b0;
        reg_read(ADDR_ISR, rd_val);
        check_1(rd_val[0], 1'b1, "P5_CCF_SET_WIN_FROM0");

        // 原 CCF=1 时同拍竞争
        @(negedge aes_hclk);
        s_ccf_set   = 1'b1;
        s_reg_wr_en = 1'b1;
        s_reg_addr  = ADDR_ICR;
        s_reg_wdata = 32'h0000_0001;
        @(posedge aes_hclk); #1;
        @(negedge aes_hclk);
        s_ccf_set   = 1'b0;
        s_reg_wr_en = 1'b0;
        reg_read(ADDR_ISR, rd_val);
        check_1(rd_val[0], 1'b1, "P5_CCF_SET_WIN_FROM1");

        // 6e. P5 竞争 2：s_ccf_set 与 DMAOUTEN 自动清零同周期到达
        reg_write(ADDR_CR, 32'h0000_1001); // DMAOUTEN=1, EN=1
        @(negedge aes_hclk); s_dout_load = 1'b1; @(posedge aes_hclk);
        @(negedge aes_hclk); s_dout_load = 1'b0; s_out_phase = 1'b1;
        reg_read(ADDR_DOUTR, rd_val);
        reg_read(ADDR_DOUTR, rd_val);
        reg_read(ADDR_DOUTR, rd_val);
        // 读第 4 字，下一拍 m_dout_done=1 且 ccf_clr=1，同拍拉高 s_ccf_set=1
        reg_read(ADDR_DOUTR, rd_val); // 该拍上升沿使 m_dout_done<=1
        // 注意此时 m_dout_done 已经是 1
        @(negedge aes_hclk);
        s_ccf_set = 1'b1;
        @(posedge aes_hclk); #1;
        @(negedge aes_hclk);
        s_ccf_set   = 1'b0;
        s_out_phase = 1'b0;
        reg_read(ADDR_ISR, rd_val);
        check_1(rd_val[0], 1'b1, "P5_CCF_SET_VS_DMACLR");
        reg_write(ADDR_ICR, 32'h1);

        // 6f. P5 竞争 3：s_saes_key_err 与软件写 AES_ICR.KEIF=1 同周期到达
        reg_write(ADDR_CR, 32'h0004_0000); // EN=0, 切换 KEYSIZE=1 以清 KEYVALID
        reg_write(ADDR_CR, 32'h0200_0000); // KEYSIZE=0, KMOD=2 (进入 SAES_WAIT)
        @(posedge aes_hclk); #1;
        check_1(m_saes_key_req, 1'b1, "P5_SAES_WAIT");
        @(negedge aes_hclk);
        s_saes_key_err = 1'b1;
        s_reg_wr_en    = 1'b1;
        s_reg_addr     = ADDR_ICR;
        s_reg_wdata    = 32'h0000_0004; // 软件同拍清 KEIF
        @(posedge aes_hclk); #1;
        @(negedge aes_hclk);
        s_saes_key_err = 1'b0;
        s_reg_wr_en    = 1'b0;
        reg_read(ADDR_ISR, rd_val);
        check_1(rd_val[2], 1'b1, "P5_KEIF_SET_WIN");
        reg_write(ADDR_IER, 32'h0000_0007);
        check_1(m_aes_it, 1'b1, "IT_KEIE_ON");
        reg_write(ADDR_ICR, 32'h0000_0007);

        // 6g. 单独核实 CCFIE 中断路径
        reg_write(ADDR_IER, 32'h0000_0001);
        @(negedge aes_hclk); s_ccf_set = 1'b1; @(posedge aes_hclk);
        @(negedge aes_hclk); s_ccf_set = 1'b0;
        check_1(m_aes_it, 1'b1, "IT_CCFIE_ON");
        reg_write(ADDR_ICR, 32'h0000_0001);
        check_1(m_aes_it, 1'b0, "IT_CCFIE_CLR");

        // ---------------------------------------------------------------------
        // Test 7: sw_en_clr vs s_en_clr 对比与 Resume 流程
        // ---------------------------------------------------------------------
        $display("[TEST 7] sw_en_clr（清SUSPR）vs s_en_clr（保留SUSPR）及 Resume 流程");
        hard_reset();
        load_key128_asc(32'h11, 32'h22, 32'h33, 32'h44);

        // 7a. EN=0 下软件写入 SUSPR0..7 并读回验证
        for (i = 0; i < 8; i = i + 1)
            reg_write(ADDR_SUSPR0 + (i * 4), 32'h5000_0000 + i);
        reg_write(ADDR_CR, 32'h0000_0001); // EN=1
        check_1(m_en, 1'b1, "SUSP_EN1");

        // EN=1 期间软件写 SUSPR0 必须被忽略
        reg_write(ADDR_SUSPR0, 32'hFFFF_FFFF);
        reg_read(ADDR_SUSPR0, rd_val);
        check_32(rd_val, 32'h5000_0000, "EN1_PROT_SUSPR0");

        // 7b. 硬件 s_susp_we 与 s_en_clr 同周期更新 SUSPR 并清 EN -> SUSPR 必须保留新值
        @(negedge aes_hclk);
        s_susp_we    = 1'b1;
        s_susp_wdata = {32'hAAAA_0007, 32'hAAAA_0006, 32'hAAAA_0005, 32'hAAAA_0004,
                        32'hAAAA_0003, 32'hAAAA_0002, 32'hAAAA_0001, 32'hAAAA_0000};
        s_en_clr     = 1'b1;
        @(posedge aes_hclk);
        @(negedge aes_hclk);
        s_susp_we    = 1'b0;
        s_en_clr     = 1'b0;
        check_1(m_en, 1'b0, "HW_EN_CLR_M_EN0");
        check_256(m_susp, {32'hAAAA_0007, 32'hAAAA_0006, 32'hAAAA_0005, 32'hAAAA_0004,
                           32'hAAAA_0003, 32'hAAAA_0002, 32'hAAAA_0001, 32'hAAAA_0000}, "HW_EN_CLR_KEEP_SUSPR");

        // 7c. 单发 s_en_clr（EN=1 -> 0）保留 SUSPR0..7
        reg_write(ADDR_CR, 32'h0000_0001); // EN=1
        @(negedge aes_hclk); s_en_clr = 1'b1; @(posedge aes_hclk);
        @(negedge aes_hclk); s_en_clr = 1'b0;
        check_1(m_en, 1'b0, "HW_EN_CLR2_M_EN0");
        for (i = 0; i < 8; i = i + 1) begin
            reg_read(ADDR_SUSPR0 + (i * 4), rd_val);
            check_32(rd_val, 32'hAAAA_0000 + i, "HW_EN_CLR2_KEEP_SUSPR");
        end

        // 7d. 软件写 EN=1 后再由软件写 EN=0 (sw_en_clr=1) -> 必须全部清零 SUSPR0..7
        reg_write(ADDR_CR, 32'h0000_0001); // EN=1
        reg_write(ADDR_CR, 32'h0000_0000); // sw_en_clr=1
        check_1(m_en, 1'b0, "SW_EN_CLR_M_EN0");
        check_256(m_susp, 256'h0, "SW_EN_CLR_ZERO_SUSPR");
        for (i = 0; i < 8; i = i + 1) begin
            reg_read(ADDR_SUSPR0 + (i * 4), rd_val);
            check_32(rd_val, 32'h0, "SW_EN_CLR_RD_SUSPR0");
        end

        // ---------------------------------------------------------------------
        // Test 8: IPRST=1 拒绝配置写 & s_ctrl_fault 防篡改锁定
        // ---------------------------------------------------------------------
        $display("[TEST 8] IPRST=1 期间拒绝配置写与 s_ctrl_fault 防篡改锁定");
        hard_reset();
        load_key128_asc(32'hDEAD_0001, 32'hDEAD_0002, 32'hDEAD_0003, 32'hDEAD_0004);
        reg_write(ADDR_IVR0, 32'h1234_ABCD);
        reg_write(ADDR_SUSPR0, 32'h5678_EF01);
        reg_write(ADDR_IER, 32'h0000_0007);
        reg_write(ADDR_CR, 32'h0000_0001); // EN=1
        @(negedge aes_hclk); s_ccf_set = 1'b1; @(posedge aes_hclk);
        @(negedge aes_hclk); s_ccf_set = 1'b0;

        // 8a. 写 IPRST=1
        reg_write(ADDR_CR, 32'h8000_0000);
        check_1(obs_pulse, 1'b1, "IPRST_KEY_CLR");
        check_1(m_sw_rst, 1'b1, "IPRST_SW_RST_1");
        reg_read(ADDR_CR, rd_val);
        check_32(rd_val, 32'h8000_0000, "IPRST_CR_VAL");
        check_256(m_key, 256'h0, "IPRST_KEY_0");
        check_128(m_iv, 128'h0, "IPRST_IV_0");
        check_256(m_susp, 256'h0, "IPRST_SUSP_0");
        reg_read(ADDR_ISR, rd_val); check_32(rd_val, 32'h0, "IPRST_ISR_0");
        reg_read(ADDR_IER, rd_val); check_32(rd_val, 32'h0, "IPRST_IER_0");

        // 8b. IPRST=1 期间尝试写配置寄存器（全部拒绝）
        reg_write(ADDR_KEYR0, 32'h1111_1111);
        reg_write(ADDR_IVR0, 32'h2222_2222);
        reg_write(ADDR_SUSPR0, 32'h3333_3333);
        reg_write(ADDR_IER, 32'h0000_0007);
        reg_write(ADDR_DINR, 32'h4444_4444);
        reg_read(ADDR_DOUTR, rd_val);
        check_128(m_iv, 128'h0, "IPRST_REJ_IV");
        check_256(m_susp, 256'h0, "IPRST_REJ_SUSP");
        check_256(m_key, 256'h0, "IPRST_REJ_KEY");
        reg_read(ADDR_IER, rd_val); check_32(rd_val, 32'h0, "IPRST_REJ_IER");
        reg_read(ADDR_SR, rd_val);  check_32(rd_val, 32'h0, "IPRST_NO_ERR");

        // 写 AES_CR 清 IPRST=0 时，同拍携带的其他配置位不应生效
        reg_write(ADDR_CR, 32'h0004_0014);
        check_1(m_sw_rst, 1'b0, "IPRST_CLR_0");
        reg_read(ADDR_CR, rd_val);
        check_32(rd_val, 32'h0000_0000, "IPRST_CLR_NO_CFG");

        // 8c. 恢复配置，触发 s_ctrl_fault 验证防篡改锁定
        load_key128_asc(32'hAAAA_1111, 32'hBBBB_2222, 32'hCCCC_3333, 32'hDDDD_4444);
        reg_write(ADDR_IVR0, 32'h1357_2468);
        reg_write(ADDR_SUSPR0, 32'h2468_1357);
        reg_write(ADDR_IER, 32'h0000_0007);
        reg_write(ADDR_CR, 32'h0000_0001); // EN=1
        check_1(m_en, 1'b1, "TAMPER_PRE_EN1");

        @(negedge aes_hclk);
        s_ctrl_fault = 1'b1;
        @(posedge aes_hclk); #1;
        obs_pulse = m_key_clr;
        @(negedge aes_hclk);
        s_ctrl_fault = 1'b0;

        check_1(m_aes_itamp_out, 1'b1, "TAMPER_OUT_1");
        check_1(obs_pulse, 1'b1, "TAMPER_KEY_CLR");
        check_1(m_en, 1'b0, "TAMPER_EN_0");
        check_256(m_key, 256'h0, "TAMPER_KEY_0");
        check_128(m_iv, 128'h0, "TAMPER_IV_0");
        check_256(m_susp, 256'h0, "TAMPER_SUSP_0");

        // IPRST=1 -> IPRST=0 无法解除防篡改锁定
        reg_write(ADDR_CR, 32'h8000_0000);
        check_1(m_aes_itamp_out, 1'b1, "TAMPER_SURVIVE_IPRST1");
        reg_write(ADDR_CR, 32'h0000_0000);
        check_1(m_aes_itamp_out, 1'b1, "TAMPER_SURVIVE_IPRST0");

        // 锁定期间尝试加载密钥、使能 SAES、写 IV/SUSP/CR/IER 均被拒绝
        load_key128_asc(32'h1, 32'h2, 32'h3, 32'h4);
        check_256(m_key, 256'h0, "TAMPER_BLK_KEY");
        reg_write(ADDR_CR, 32'h0200_0001); // 尝试 KMOD=2 + EN=1
        @(posedge aes_hclk); #1;
        check_1(m_en, 1'b0, "TAMPER_BLK_EN");
        check_1(m_saes_key_req, 1'b0, "TAMPER_BLK_SAES");
        reg_write(ADDR_IVR0, 32'h9999_9999);
        reg_write(ADDR_SUSPR0, 32'h8888_8888);
        reg_write(ADDR_IER, 32'h0000_0007);
        check_128(m_iv, 128'h0, "TAMPER_BLK_IV");
        check_256(m_susp, 256'h0, "TAMPER_BLK_SUSP");
        reg_read(ADDR_IER, rd_val); check_32(rd_val, 32'h0, "TAMPER_BLK_IER");

        // 仅外部 rst_n=0 可解除防篡改锁定并恢复正常功能
        hard_reset();
        check_1(m_aes_itamp_out, 1'b0, "RST_CLEAR_TAMPER");
        load_key128_asc(32'h11, 32'h22, 32'h33, 32'h44);
        reg_read(ADDR_SR, rd_val);
        check_1(rd_val[7], 1'b1, "RECOVER_KEYVALID");
        reg_write(ADDR_CR, 32'h0000_0001);
        check_1(m_en, 1'b1, "RECOVER_EN1");

        $display("============================================================");
        $display("[SUMMARY] 检查点总数=%0d, 错误数=%0d", case_cnt, err_cnt);
        if (err_cnt == 0)
            $display("[FINISH] PASS");
        else
            $display("[FINISH] FAIL");
        $finish;
    end
endmodule
