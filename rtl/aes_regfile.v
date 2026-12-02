`default_nettype none

module aes_regfile #(
    parameter AHB_ADDR_W = 12   //! 寄存器字节偏移地址位宽
) (
    input  wire                  aes_hclk,         //! 工作时钟
    input  wire                  rst_n,            //! 异步复位，低电平有效（同步释放）
    input  wire                  s_reg_wr_en,      //! 寄存器写使能
    input  wire                  s_reg_rd_en,      //! 寄存器读使能
    input  wire [AHB_ADDR_W-1:0] s_reg_addr,       //! 寄存器字节偏移地址
    input  wire [31:0]           s_reg_wdata,      //! 寄存器写数据
    output reg  [31:0]           m_reg_rdata,      //! 寄存器读数据
    output wire                  m_reg_ready,      //! 寄存器访问就绪信号
    output wire                  m_aes_it,         //! AES 聚合中断请求输出
    output wire                  m_aes_itamp_out,  //! 硬件异常防篡改事件输出
    output wire                  m_saes_key_req,   //! SAES 共享密钥加载请求
    output wire                  m_saes_keysize,   //! SAES 期望密钥长度（0=128-bit，1=256-bit）
    input  wire                  s_saes_key_valid, //! SAES 密钥字有效脉冲
    input  wire [31:0]           s_saes_key_data,  //! SAES 32-bit 密钥字
    input  wire [2:0]            s_saes_key_idx,   //! SAES 密钥字索引（0..7）
    input  wire                  s_saes_key_done,  //! SAES 共享密钥加载完成脉冲
    input  wire                  s_saes_key_err,   //! SAES 共享密钥加载错误脉冲
    output wire                  m_sw_rst,         //! 同步软件复位信号（高有效）
    output wire                  m_keysize,        //! 当前 AES_CR.KEYSIZE
    output wire                  m_en,             //! 当前 AES_CR.EN
    output wire [1:0]            m_mode,           //! 当前 AES_CR.MODE[1:0]
    output wire [2:0]            m_chmod,          //! 当前 AES_CR.CHMOD[2:0]
    output wire [1:0]            m_gcmph,          //! 当前 AES_CR.GCMPH[1:0]
    output reg                   m_gcmph_wr_pulse, //! 写 AES_CR 触发 GCMPH 更新的单周期脉冲
    output wire [3:0]            m_npblb,          //! 当前 AES_CR.NPBLB[3:0]
    output wire                  m_dmainen,        //! 当前 AES_CR.DMAINEN
    output wire                  m_dmaouten,       //! 当前 AES_CR.DMAOUTEN
    output wire [127:0]          m_din_block,      //! 拼装与交换后的 128-bit 输入数据块
    output reg                   m_din_valid,      //! 4 次 AES_DINR 写入完成单周期脉冲
    output reg                   m_dout_done,      //! 4 次 AES_DOUTR 读取完成单周期脉冲
    output wire [127:0]          m_iv,             //! 当前 AES_IVR3..0 值
    output wire [255:0]          m_susp,           //! 当前 AES_SUSPR7..0 值
    input  wire                  s_ctrl_busy,      //! 来自 aes_ctrl 的忙碌标志
    input  wire                  s_ccf_set,        //! 来自 aes_ctrl 的置位 CCF 脉冲
    input  wire                  s_en_clr,         //! 来自 aes_ctrl 的自动清 EN 脉冲
    input  wire                  s_in_phase,       //! 来自 aes_ctrl 的输入阶段使能标志
    input  wire                  s_out_phase,      //! 来自 aes_ctrl 的输出阶段使能标志
    input  wire                  s_din_noswap,     //! 来自 aes_ctrl 的禁止 DINR 交换标志
    input  wire [127:0]          s_dout_block,     //! 来自 aes_ctrl 的待输出 128-bit 数据块
    input  wire                  s_dout_load,      //! 来自 aes_ctrl 的锁存输出块脉冲
    input  wire                  s_iv_we,          //! 来自 aes_ctrl 的更新 AES_IVRx 脉冲
    input  wire [127:0]          s_iv_wdata,       //! 来自 aes_ctrl 的更新 AES_IVRx 数据
    input  wire                  s_susp_we,        //! 来自 aes_ctrl 的更新 AES_SUSPRx 脉冲
    input  wire [255:0]          s_susp_wdata,     //! 来自 aes_ctrl 的更新 AES_SUSPRx 数据
    input  wire                  s_ctrl_fault,     //! 来自 aes_ctrl 的非法状态故障脉冲
    output wire [255:0]          m_key,            //! 当前 256-bit 原始密钥
    output reg                   m_key_clr         //! 清除外部派生解密密钥脉冲
);

    //==========================================================================
    // 寄存器偏移地址与状态常量
    //==========================================================================

    localparam [9:0] ADDR_CR     = 10'h000;
    localparam [9:0] ADDR_SR     = 10'h004;
    localparam [9:0] ADDR_DINR   = 10'h008;
    localparam [9:0] ADDR_DOUTR  = 10'h00C;
    localparam [9:0] ADDR_KEYR0  = 10'h010;
    localparam [9:0] ADDR_KEYR1  = 10'h014;
    localparam [9:0] ADDR_KEYR2  = 10'h018;
    localparam [9:0] ADDR_KEYR3  = 10'h01C;
    localparam [9:0] ADDR_IVR0   = 10'h020;
    localparam [9:0] ADDR_IVR1   = 10'h024;
    localparam [9:0] ADDR_IVR2   = 10'h028;
    localparam [9:0] ADDR_IVR3   = 10'h02C;
    localparam [9:0] ADDR_KEYR4  = 10'h030;
    localparam [9:0] ADDR_KEYR5  = 10'h034;
    localparam [9:0] ADDR_KEYR6  = 10'h038;
    localparam [9:0] ADDR_KEYR7  = 10'h03C;
    localparam [9:0] ADDR_SUSPR0 = 10'h040;
    localparam [9:0] ADDR_SUSPR1 = 10'h044;
    localparam [9:0] ADDR_SUSPR2 = 10'h048;
    localparam [9:0] ADDR_SUSPR3 = 10'h04C;
    localparam [9:0] ADDR_SUSPR4 = 10'h050;
    localparam [9:0] ADDR_SUSPR5 = 10'h054;
    localparam [9:0] ADDR_SUSPR6 = 10'h058;
    localparam [9:0] ADDR_SUSPR7 = 10'h05C;
    localparam [9:0] ADDR_IER    = 10'h300;
    localparam [9:0] ADDR_ISR    = 10'h304;
    localparam [9:0] ADDR_ICR    = 10'h308;

    localparam [1:0] KSEQ_IDLE = 2'd0;
    localparam [1:0] KSEQ_ASC  = 2'd1;
    localparam [1:0] KSEQ_DESC = 2'd2;

    localparam       SAES_IDLE = 1'b0;
    localparam       SAES_WAIT = 1'b1;

    //==========================================================================
    // 数据交换函数
    //==========================================================================

    function [31:0] fn_swap;
        input [31:0] w;
        input [1:0]  dtype;
        input        noswap;
        integer      bi;
        begin
            if (noswap) begin
                fn_swap = w;
            end else begin
                case (dtype)
                    2'b00 : fn_swap = w;
                    2'b01 : fn_swap = {w[15:0], w[31:16]};
                    2'b10 : fn_swap = {w[7:0], w[15:8], w[23:16], w[31:24]};
                    2'b11 : begin
                        for (bi = 0; bi < 32; bi = bi + 1) begin
                            fn_swap[bi] = w[31 - bi];
                        end
                    end
                    default : fn_swap = w;
                endcase // dtype
            end
        end
    endfunction

    //==========================================================================
    // 内部寄存器声明
    //==========================================================================

    reg         iprst_ff;
    reg [1:0]   kmod_ff;
    reg [3:0]   npblb_ff;
    reg         keysize_ff;
    reg [2:0]   chmod_ff;
    reg [1:0]   gcmph_ff;
    reg         dmaouten_ff;
    reg         dmainen_ff;
    reg [1:0]   mode_ff;
    reg [1:0]   datatype_ff;
    reg         en_ff;

    reg [31:0]  key_ff0, key_ff1, key_ff2, key_ff3;
    reg [31:0]  key_ff4, key_ff5, key_ff6, key_ff7;
    reg         keyvalid_ff;
    reg [1:0]   kseq_state_ff;
    reg [2:0]   kseq_idx_ff;
    reg         saes_state_ff;

    reg [31:0]  ivr_ff0, ivr_ff1, ivr_ff2, ivr_ff3;
    reg [31:0]  suspr_ff0, suspr_ff1, suspr_ff2, suspr_ff3;
    reg [31:0]  suspr_ff4, suspr_ff5, suspr_ff6, suspr_ff7;

    reg [127:0] din_buf_ff;
    reg [1:0]   din_cnt_ff;
    reg [127:0] dout_buf_ff;
    reg [1:0]   dout_cnt_ff;
    reg         dout_valid_ff;

    reg         ccf_ff;
    reg         rderrf_ff;
    reg         wrerrf_ff;
    reg         keif_ff;
    reg         ccfie_ff;
    reg         rweie_ff;
    reg         keie_ff;
    reg         tamper_lock_ff;

    //==========================================================================
    // 地址译码与访问控制
    //==========================================================================

    wire [9:0] addr_off = s_reg_addr[9:0];
    wire       reg_wr   = s_reg_wr_en && m_reg_ready;
    wire       reg_rd   = s_reg_rd_en && m_reg_ready;

    wire       saes_busy = (saes_state_ff == SAES_WAIT);
    wire       busy_all  = s_ctrl_busy || saes_busy;

    assign m_reg_ready     = 1'b1;
    assign m_sw_rst        = iprst_ff;
    assign m_keysize       = keysize_ff;
    assign m_en            = en_ff && !tamper_lock_ff;
    assign m_mode          = mode_ff;
    assign m_chmod         = chmod_ff;
    assign m_gcmph         = gcmph_ff;
    assign m_npblb         = npblb_ff;
    assign m_dmainen       = dmainen_ff;
    assign m_dmaouten      = dmaouten_ff;
    assign m_din_block     = din_buf_ff;
    assign m_iv            = {ivr_ff3, ivr_ff2, ivr_ff1, ivr_ff0};
    assign m_susp          = {suspr_ff7, suspr_ff6, suspr_ff5, suspr_ff4, suspr_ff3, suspr_ff2, suspr_ff1, suspr_ff0};
    assign m_key           = {key_ff7, key_ff6, key_ff5, key_ff4, key_ff3, key_ff2, key_ff1, key_ff0};
    assign m_aes_itamp_out = tamper_lock_ff;
    assign m_saes_key_req  = saes_busy;
    assign m_saes_keysize  = keysize_ff;

    wire rweif_val = rderrf_ff || wrerrf_ff;
    assign m_aes_it = (ccf_ff && ccfie_ff) || (rweif_val && rweie_ff) || (keif_ff && keie_ff);

    // 写 AES_CR 时的受保护条件与软件清 EN 识别
    wire wr_cr      = reg_wr && (addr_off == ADDR_CR);
    wire sw_rst_set = wr_cr && s_reg_wdata[31];
    wire cr_active  = wr_cr && !iprst_ff && !s_reg_wdata[31] && !tamper_lock_ff;
    wire cr_prot    = busy_all || (en_ff && s_reg_wdata[0]);
    wire sw_en_clr  = cr_active && en_ff && !s_reg_wdata[0];

    // 密钥寄存器写入识别
    wire wr_keyr = reg_wr && !iprst_ff && !tamper_lock_ff && !en_ff
                 && ((addr_off >= ADDR_KEYR0 && addr_off <= ADDR_KEYR3) || (addr_off >= ADDR_KEYR4 && addr_off <= ADDR_KEYR7));

    reg [2:0] wr_key_idx;
    always @* begin
        case (addr_off)
            ADDR_KEYR0: wr_key_idx = 3'd0;
            ADDR_KEYR1: wr_key_idx = 3'd1;
            ADDR_KEYR2: wr_key_idx = 3'd2;
            ADDR_KEYR3: wr_key_idx = 3'd3;
            ADDR_KEYR4: wr_key_idx = 3'd4;
            ADDR_KEYR5: wr_key_idx = 3'd5;
            ADDR_KEYR6: wr_key_idx = 3'd6;
            ADDR_KEYR7: wr_key_idx = 3'd7;
            default:    wr_key_idx = 3'd0;
        endcase // addr_off
    end

    // 组合判断密钥写序错误、完成、SAES 错误及读写错误脉冲
    reg kseq_err;
    reg kseq_first;
    reg kseq_done;
    always @* begin
        kseq_err   = 1'b0;
        kseq_first = 1'b0;
        kseq_done  = 1'b0;
        if (wr_keyr) begin
            if (kmod_ff == 2'b10) begin
                kseq_err = 1'b1;
            end else if (kmod_ff == 2'b00) begin
                if (!keysize_ff && (wr_key_idx >= 3'd4)) begin
                    kseq_err = 1'b1;
                end else begin
                    case (kseq_state_ff)
                        KSEQ_IDLE : begin
                            if (wr_key_idx == 3'd0) begin
                                kseq_first = 1'b1;
                            end else if (wr_key_idx == (keysize_ff ? 3'd7 : 3'd3)) begin
                                kseq_first = 1'b1;
                            end else begin
                                kseq_err = 1'b1;
                            end
                        end
                        KSEQ_ASC : begin
                            if (wr_key_idx == (kseq_idx_ff + 3'd1)) begin
                                if (wr_key_idx == (keysize_ff ? 3'd7 : 3'd3)) begin
                                    kseq_done = 1'b1;
                                end
                            end else begin
                                kseq_err = 1'b1;
                            end
                        end
                        KSEQ_DESC : begin
                            if ((kseq_idx_ff != 3'd0) && (wr_key_idx == (kseq_idx_ff - 3'd1))) begin
                                if (wr_key_idx == 3'd0) begin
                                    kseq_done = 1'b1;
                                end
                            end else begin
                                kseq_err = 1'b1;
                            end
                        end
                        default : begin
                            kseq_err = 1'b1;
                        end
                    endcase // kseq_state_ff
                end
            end
        end
    end

    wire cr_keysize_chg  = cr_active && !cr_prot && (s_reg_wdata[18] != keysize_ff);
    wire cr_kmod_to_saes = cr_active && !cr_prot && (s_reg_wdata[25:24] == 2'b10) && (kmod_ff != 2'b10);
    wire cr_saes_retrig  = cr_active && !cr_prot && (s_reg_wdata[25:24] == 2'b10)
                        && ((kmod_ff != 2'b10) || (s_reg_wdata[18] != keysize_ff) || !keyvalid_ff);
    wire saes_start_cond = (kmod_ff == 2'b10) && !keyvalid_ff && !keif_ff && !iprst_ff && !tamper_lock_ff && (saes_state_ff == SAES_IDLE);
    wire saes_err_pulse  = (saes_state_ff == SAES_WAIT) && s_saes_key_err;
    wire keif_set_pulse  = kseq_err || saes_err_pulse;

    wire wr_dinr      = reg_wr && !iprst_ff && !tamper_lock_ff && (addr_off == ADDR_DINR);
    wire wr_dinr_ok   = wr_dinr && en_ff && s_in_phase;
    wire wrerrf_pulse = wr_dinr && !(en_ff && s_in_phase) && (mode_ff != 2'b01);

    wire rd_doutr     = reg_rd && !iprst_ff && !tamper_lock_ff && (addr_off == ADDR_DOUTR);
    wire rd_doutr_ok  = rd_doutr && en_ff && s_out_phase && dout_valid_ff;
    wire rderrf_pulse = rd_doutr && !(en_ff && s_out_phase && dout_valid_ff) && (mode_ff != 2'b01);

    //==========================================================================
    // 控制寄存器 AES_CR 与软件复位管理
    //==========================================================================

    // 实现 AES_CR 位域读写与写保护、IPRST 软复位及 GCMPH 写脉冲
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            iprst_ff         <= 1'b0;
            kmod_ff          <= 2'b00;
            npblb_ff         <= 4'd0;
            keysize_ff       <= 1'b0;
            chmod_ff         <= 3'd0;
            gcmph_ff         <= 2'b00;
            dmaouten_ff      <= 1'b0;
            dmainen_ff       <= 1'b0;
            mode_ff          <= 2'b00;
            datatype_ff      <= 2'b00;
            en_ff            <= 1'b0;
            m_gcmph_wr_pulse <= 1'b0;
        end else begin
            m_gcmph_wr_pulse <= 1'b0;
            if (sw_rst_set) begin
                iprst_ff    <= 1'b1;
                kmod_ff     <= 2'b00;
                npblb_ff    <= 4'd0;
                keysize_ff  <= 1'b0;
                chmod_ff    <= 3'd0;
                gcmph_ff    <= 2'b00;
                dmaouten_ff <= 1'b0;
                dmainen_ff  <= 1'b0;
                mode_ff     <= 2'b00;
                datatype_ff <= 2'b00;
                en_ff       <= 1'b0;
            end else if (wr_cr && !s_reg_wdata[31] && iprst_ff) begin
                iprst_ff <= 1'b0;
            end else if (tamper_lock_ff || s_ctrl_fault) begin
                en_ff <= 1'b0;
            end else begin
                if (s_en_clr) begin
                    en_ff <= 1'b0;
                end else if (cr_active) begin
                    if (!s_reg_wdata[0]) begin
                        en_ff <= 1'b0;
                    end else if (keyvalid_ff && !keif_ff && !cr_keysize_chg && !cr_kmod_to_saes) begin
                        en_ff <= 1'b1;
                    end
                end

                if (cr_active) begin
                    npblb_ff         <= s_reg_wdata[23:20];
                    gcmph_ff         <= s_reg_wdata[14:13];
                    m_gcmph_wr_pulse <= 1'b1;
                    if (!cr_prot) begin
                        kmod_ff     <= s_reg_wdata[25:24];
                        keysize_ff  <= s_reg_wdata[18];
                        chmod_ff    <= {s_reg_wdata[16], s_reg_wdata[6:5]};
                        mode_ff     <= s_reg_wdata[4:3];
                        datatype_ff <= s_reg_wdata[2:1];
                        if (s_reg_wdata[4:3] != 2'b01) begin
                            dmaouten_ff <= s_reg_wdata[12];
                            dmainen_ff  <= s_reg_wdata[11];
                        end
                    end else if (mode_ff != 2'b01) begin
                        dmaouten_ff <= s_reg_wdata[12];
                        dmainen_ff  <= s_reg_wdata[11];
                    end
                end
            end
        end
    end

    //==========================================================================
    // 密钥存储、写序检查 FSM 与 SAES 共享密钥接口
    //==========================================================================

    // 实现 AES_KEYR0..7 只写存储、写序校验 FSM 与 SAES 共享密钥加载
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            key_ff0       <= 32'h0; key_ff1 <= 32'h0; key_ff2 <= 32'h0; key_ff3 <= 32'h0;
            key_ff4       <= 32'h0; key_ff5 <= 32'h0; key_ff6 <= 32'h0; key_ff7 <= 32'h0;
            keyvalid_ff   <= 1'b0;
            kseq_state_ff <= KSEQ_IDLE;
            kseq_idx_ff   <= 3'd0;
            saes_state_ff <= SAES_IDLE;
            m_key_clr     <= 1'b0;
        end else if (sw_rst_set || tamper_lock_ff || s_ctrl_fault) begin
            key_ff0       <= 32'h0; key_ff1 <= 32'h0; key_ff2 <= 32'h0; key_ff3 <= 32'h0;
            key_ff4       <= 32'h0; key_ff5 <= 32'h0; key_ff6 <= 32'h0; key_ff7 <= 32'h0;
            keyvalid_ff   <= 1'b0;
            kseq_state_ff <= KSEQ_IDLE;
            kseq_idx_ff   <= 3'd0;
            saes_state_ff <= SAES_IDLE;
            m_key_clr     <= 1'b1;
        end else begin
            m_key_clr <= 1'b0;

            // 修改 KEYSIZE 或切入 KMOD=0x2 时复位写序并清除 KEYVALID
            if (cr_keysize_chg || cr_kmod_to_saes) begin
                keyvalid_ff   <= 1'b0;
                kseq_state_ff <= KSEQ_IDLE;
                kseq_idx_ff   <= 3'd0;
            end

            // SAES 状态机（写 CR 置 KMOD=0x2 时同拍进入 SAES_WAIT 拉高 BUSY）
            if (saes_state_ff == SAES_IDLE) begin
                if (saes_start_cond || (cr_saes_retrig && !keif_ff)) begin
                    saes_state_ff <= SAES_WAIT;
                end
            end else begin
                if (kmod_ff != 2'b10) begin
                    saes_state_ff <= SAES_IDLE;
                end else if (s_saes_key_err) begin
                    saes_state_ff <= SAES_IDLE;
                    key_ff0 <= 32'h0; key_ff1 <= 32'h0; key_ff2 <= 32'h0; key_ff3 <= 32'h0;
                    key_ff4 <= 32'h0; key_ff5 <= 32'h0; key_ff6 <= 32'h0; key_ff7 <= 32'h0;
                    keyvalid_ff <= 1'b0;
                    m_key_clr   <= 1'b1;
                end else begin
                    if (s_saes_key_valid) begin
                        case (s_saes_key_idx)
                            3'd0: key_ff0 <= s_saes_key_data;
                            3'd1: key_ff1 <= s_saes_key_data;
                            3'd2: key_ff2 <= s_saes_key_data;
                            3'd3: key_ff3 <= s_saes_key_data;
                            3'd4: key_ff4 <= s_saes_key_data;
                            3'd5: key_ff5 <= s_saes_key_data;
                            3'd6: key_ff6 <= s_saes_key_data;
                            3'd7: key_ff7 <= s_saes_key_data;
                            default: ;
                        endcase // s_saes_key_idx
                    end
                    if (s_saes_key_done) begin
                        saes_state_ff <= SAES_IDLE;
                        if (!keif_ff) begin
                            keyvalid_ff <= 1'b1;
                        end
                    end
                end
            end

            // 正常密钥写序检查与存储
            if (wr_keyr) begin
                if (kseq_err) begin
                    key_ff0       <= 32'h0; key_ff1 <= 32'h0; key_ff2 <= 32'h0; key_ff3 <= 32'h0;
                    key_ff4       <= 32'h0; key_ff5 <= 32'h0; key_ff6 <= 32'h0; key_ff7 <= 32'h0;
                    keyvalid_ff   <= 1'b0;
                    kseq_state_ff <= KSEQ_IDLE;
                    kseq_idx_ff   <= 3'd0;
                    m_key_clr     <= 1'b1;
                end else if ((kmod_ff == 2'b00) && !keif_ff) begin
                    case (wr_key_idx)
                        3'd0: key_ff0 <= s_reg_wdata;
                        3'd1: key_ff1 <= s_reg_wdata;
                        3'd2: key_ff2 <= s_reg_wdata;
                        3'd3: key_ff3 <= s_reg_wdata;
                        3'd4: key_ff4 <= s_reg_wdata;
                        3'd5: key_ff5 <= s_reg_wdata;
                        3'd6: key_ff6 <= s_reg_wdata;
                        3'd7: key_ff7 <= s_reg_wdata;
                        default: ;
                    endcase // wr_key_idx

                    if (kseq_first) begin
                        keyvalid_ff <= 1'b0;
                        kseq_idx_ff <= wr_key_idx;
                        if (wr_key_idx == 3'd0) begin
                            kseq_state_ff <= KSEQ_ASC;
                        end else begin
                            kseq_state_ff <= KSEQ_DESC;
                        end
                    end else if (kseq_done) begin
                        kseq_state_ff <= KSEQ_IDLE;
                        kseq_idx_ff   <= 3'd0;
                        if (!keif_ff) begin
                            keyvalid_ff <= 1'b1;
                        end
                    end else begin
                        kseq_idx_ff <= wr_key_idx;
                    end
                end
            end
        end
    end

    //==========================================================================
    // IV 寄存器与 SUSPR 挂起寄存器维护
    //==========================================================================

    // 实现 AES_IVR0..3 与 AES_SUSPR0..7 的软件读写、硬件更新以及软件清 EN 清零 SUSPRx
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            ivr_ff0   <= 32'h0; ivr_ff1   <= 32'h0; ivr_ff2   <= 32'h0; ivr_ff3   <= 32'h0;
            suspr_ff0 <= 32'h0; suspr_ff1 <= 32'h0; suspr_ff2 <= 32'h0; suspr_ff3 <= 32'h0;
            suspr_ff4 <= 32'h0; suspr_ff5 <= 32'h0; suspr_ff6 <= 32'h0; suspr_ff7 <= 32'h0;
        end else if (sw_rst_set || tamper_lock_ff || s_ctrl_fault) begin
            ivr_ff0   <= 32'h0; ivr_ff1   <= 32'h0; ivr_ff2   <= 32'h0; ivr_ff3   <= 32'h0;
            suspr_ff0 <= 32'h0; suspr_ff1 <= 32'h0; suspr_ff2 <= 32'h0; suspr_ff3 <= 32'h0;
            suspr_ff4 <= 32'h0; suspr_ff5 <= 32'h0; suspr_ff6 <= 32'h0; suspr_ff7 <= 32'h0;
        end else begin
            // IV 更新（硬件写优先，软件仅在 EN=0 时可写）
            if (s_iv_we) begin
                ivr_ff0 <= s_iv_wdata[31:0];
                ivr_ff1 <= s_iv_wdata[63:32];
                ivr_ff2 <= s_iv_wdata[95:64];
                ivr_ff3 <= s_iv_wdata[127:96];
            end else if (reg_wr && !iprst_ff && !en_ff) begin
                case (addr_off)
                    ADDR_IVR0: ivr_ff0 <= s_reg_wdata;
                    ADDR_IVR1: ivr_ff1 <= s_reg_wdata;
                    ADDR_IVR2: ivr_ff2 <= s_reg_wdata;
                    ADDR_IVR3: ivr_ff3 <= s_reg_wdata;
                    default: ;
                endcase // addr_off
            end

            // SUSPR 更新（软件清 EN 清零；EN=0 时软件可写以恢复 Suspend）
            if (sw_en_clr) begin
                suspr_ff0 <= 32'h0; suspr_ff1 <= 32'h0; suspr_ff2 <= 32'h0; suspr_ff3 <= 32'h0;
                suspr_ff4 <= 32'h0; suspr_ff5 <= 32'h0; suspr_ff6 <= 32'h0; suspr_ff7 <= 32'h0;
            end else if (s_susp_we) begin
                suspr_ff0 <= s_susp_wdata[31:0];
                suspr_ff1 <= s_susp_wdata[63:32];
                suspr_ff2 <= s_susp_wdata[95:64];
                suspr_ff3 <= s_susp_wdata[127:96];
                suspr_ff4 <= s_susp_wdata[159:128];
                suspr_ff5 <= s_susp_wdata[191:160];
                suspr_ff6 <= s_susp_wdata[223:192];
                suspr_ff7 <= s_susp_wdata[255:224];
            end else if (reg_wr && !iprst_ff && !en_ff) begin
                case (addr_off)
                    ADDR_SUSPR0: suspr_ff0 <= s_reg_wdata;
                    ADDR_SUSPR1: suspr_ff1 <= s_reg_wdata;
                    ADDR_SUSPR2: suspr_ff2 <= s_reg_wdata;
                    ADDR_SUSPR3: suspr_ff3 <= s_reg_wdata;
                    ADDR_SUSPR4: suspr_ff4 <= s_reg_wdata;
                    ADDR_SUSPR5: suspr_ff5 <= s_reg_wdata;
                    ADDR_SUSPR6: suspr_ff6 <= s_reg_wdata;
                    ADDR_SUSPR7: suspr_ff7 <= s_reg_wdata;
                    default: ;
                endcase // addr_off
            end
        end
    end

    //==========================================================================
    // 数据输入/输出 4 字缓冲与 DATATYPE 数据交换（P3）
    //==========================================================================

    wire [31:0] din_swapped = fn_swap(s_reg_wdata, datatype_ff, s_din_noswap);

    // 实现基于 2-bit 计数器的 AES_DINR 4 字写入与 AES_DOUTR 4 字读取
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            din_buf_ff    <= 128'h0;
            din_cnt_ff    <= 2'd0;
            m_din_valid   <= 1'b0;
            dout_buf_ff   <= 128'h0;
            dout_cnt_ff   <= 2'd0;
            dout_valid_ff <= 1'b0;
            m_dout_done   <= 1'b0;
        end else if (sw_rst_set || tamper_lock_ff || s_ctrl_fault || sw_en_clr || s_en_clr) begin
            din_buf_ff    <= 128'h0;
            din_cnt_ff    <= 2'd0;
            m_din_valid   <= 1'b0;
            dout_buf_ff   <= 128'h0;
            dout_cnt_ff   <= 2'd0;
            dout_valid_ff <= 1'b0;
            m_dout_done   <= 1'b0;
        end else begin
            m_din_valid <= 1'b0;
            m_dout_done <= 1'b0;

            if (wr_dinr_ok) begin
                case (din_cnt_ff)
                    2'd0: din_buf_ff[127:96] <= din_swapped;
                    2'd1: din_buf_ff[95:64]  <= din_swapped;
                    2'd2: din_buf_ff[63:32]  <= din_swapped;
                    2'd3: din_buf_ff[31:0]   <= din_swapped;
                    default: ;
                endcase // din_cnt_ff
                if (din_cnt_ff == 2'd3) begin
                    din_cnt_ff  <= 2'd0;
                    m_din_valid <= 1'b1;
                end else begin
                    din_cnt_ff  <= din_cnt_ff + 2'd1;
                end
            end

            if (s_dout_load) begin
                dout_buf_ff   <= s_dout_block;
                dout_cnt_ff   <= 2'd0;
                dout_valid_ff <= 1'b1;
            end else if (rd_doutr_ok) begin
                if (dout_cnt_ff == 2'd3) begin
                    dout_cnt_ff   <= 2'd0;
                    dout_valid_ff <= 1'b0;
                    m_dout_done   <= 1'b1;
                end else begin
                    dout_cnt_ff   <= dout_cnt_ff + 2'd1;
                end
            end
        end
    end

    //==========================================================================
    // 中断标志（P5 粘滞 W1C）与防篡改锁定
    //==========================================================================

    wire wr_ier    = reg_wr && !iprst_ff && !tamper_lock_ff && (addr_off == ADDR_IER);
    wire wr_icr    = reg_wr && !iprst_ff && !tamper_lock_ff && (addr_off == ADDR_ICR);
    wire ccf_clr   = wr_icr && s_reg_wdata[0];
    wire rweif_clr = wr_icr && s_reg_wdata[1];
    wire keif_clr  = wr_icr && s_reg_wdata[2];

    // 实现 CCF/RWEIF/KEIF 置位优先于清零的 W1C 锁存器与防篡改单次置位锁存
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            ccf_ff         <= 1'b0;
            rderrf_ff      <= 1'b0;
            wrerrf_ff      <= 1'b0;
            keif_ff        <= 1'b0;
            ccfie_ff       <= 1'b0;
            rweie_ff       <= 1'b0;
            keie_ff        <= 1'b0;
            tamper_lock_ff <= 1'b0;
        end else begin
            // 防篡改单次置位锁存器（仅外部硬件复位 rst_n 可清除）
            if (s_ctrl_fault) begin
                tamper_lock_ff <= 1'b1;
            end

            if (sw_rst_set) begin
                ccf_ff    <= 1'b0;
                rderrf_ff <= 1'b0;
                wrerrf_ff <= 1'b0;
                keif_ff   <= 1'b0;
                ccfie_ff  <= 1'b0;
                rweie_ff  <= 1'b0;
                keie_ff   <= 1'b0;
            end else begin
                if (wr_ier) begin
                    keie_ff  <= s_reg_wdata[2];
                    rweie_ff <= s_reg_wdata[1];
                    ccfie_ff <= s_reg_wdata[0];
                end

                // P5：硬件置位优先级高于清零
                if (s_ccf_set)         ccf_ff <= 1'b1;
                else if (ccf_clr)      ccf_ff <= 1'b0;

                if (rderrf_pulse)      rderrf_ff <= 1'b1;
                else if (rweif_clr)    rderrf_ff <= 1'b0;

                if (wrerrf_pulse)      wrerrf_ff <= 1'b1;
                else if (rweif_clr)    wrerrf_ff <= 1'b0;

                if (keif_set_pulse)    keif_ff <= 1'b1;
                else if (keif_clr)     keif_ff <= 1'b0;
            end
        end
    end

    //==========================================================================
    // 读多路选择器
    //==========================================================================

    reg [31:0] doutr_word_raw;
    always @* begin
        case (dout_cnt_ff)
            2'd0:    doutr_word_raw = dout_buf_ff[127:96];
            2'd1:    doutr_word_raw = dout_buf_ff[95:64];
            2'd2:    doutr_word_raw = dout_buf_ff[63:32];
            2'd3:    doutr_word_raw = dout_buf_ff[31:0];
            default: doutr_word_raw = 32'h0;
        endcase // dout_cnt_ff
    end

    always @* begin
        m_reg_rdata = 32'h0;
        case (addr_off)
            ADDR_CR : begin
                m_reg_rdata = { iprst_ff
                              , 5'b0
                              , kmod_ff
                              , npblb_ff
                              , 1'b0
                              , keysize_ff
                              , 1'b0
                              , chmod_ff[2]
                              , 1'b0
                              , gcmph_ff
                              , dmaouten_ff
                              , dmainen_ff
                              , 4'b0
                              , chmod_ff[1:0]
                              , mode_ff
                              , datatype_ff
                              , en_ff
                              };
            end
            ADDR_SR : begin
                m_reg_rdata = { 24'b0
                              , keyvalid_ff
                              , 3'b0
                              , busy_all
                              , wrerrf_ff
                              , rderrf_ff
                              , 1'b0
                              };
            end
            ADDR_DOUTR : begin
                m_reg_rdata = rd_doutr_ok ? fn_swap(doutr_word_raw, datatype_ff, 1'b0) : 32'h0;
            end
            ADDR_IVR0   : m_reg_rdata = ivr_ff0;
            ADDR_IVR1   : m_reg_rdata = ivr_ff1;
            ADDR_IVR2   : m_reg_rdata = ivr_ff2;
            ADDR_IVR3   : m_reg_rdata = ivr_ff3;
            ADDR_SUSPR0 : m_reg_rdata = suspr_ff0;
            ADDR_SUSPR1 : m_reg_rdata = suspr_ff1;
            ADDR_SUSPR2 : m_reg_rdata = suspr_ff2;
            ADDR_SUSPR3 : m_reg_rdata = suspr_ff3;
            ADDR_SUSPR4 : m_reg_rdata = suspr_ff4;
            ADDR_SUSPR5 : m_reg_rdata = suspr_ff5;
            ADDR_SUSPR6 : m_reg_rdata = suspr_ff6;
            ADDR_SUSPR7 : m_reg_rdata = suspr_ff7;
            ADDR_IER    : m_reg_rdata = {29'b0, keie_ff, rweie_ff, ccfie_ff};
            ADDR_ISR    : m_reg_rdata = {29'b0, keif_ff, rweif_val, ccf_ff};
            default     : m_reg_rdata = 32'h0;
        endcase // addr_off
    end

endmodule

`default_nettype wire
