`default_nettype none

module aes_ctrl (
    input  wire         aes_hclk,         //! 工作时钟
    input  wire         rst_n,            //! 异步复位，低电平有效（同步释放）
    input  wire         s_sw_rst,         //! 同步软件复位（高有效）
    input  wire         s_keysize,        //! 密钥长度（0=128-bit，1=256-bit）
    output reg          m_dma_in_req,     //! DMA 输入单次传输请求
    input  wire         s_dma_in_ack,     //! DMA 输入单次传输应答
    output reg          m_dma_out_req,    //! DMA 输出单次传输请求
    input  wire         s_dma_out_ack,    //! DMA 输出单次传输应答
    input  wire         s_en,             //! AES_CR.EN 使能电平
    input  wire [1:0]   s_mode,           //! AES_CR.MODE[1:0] 操作模式
    input  wire [2:0]   s_chmod,          //! AES_CR.CHMOD[2:0] 链式模式
    input  wire [1:0]   s_gcmph,          //! AES_CR.GCMPH[1:0] GCM/CCM 阶段
    input  wire         s_gcmph_wr_pulse, //! 软件更新 GCMPH 单周期脉冲
    input  wire [3:0]   s_npblb,          //! AES_CR.NPBLB[3:0] 末块填充字节数
    input  wire         s_dmainen,        //! AES_CR.DMAINEN DMA 输入使能
    input  wire         s_dmaouten,       //! AES_CR.DMAOUTEN DMA 输出使能
    input  wire [127:0] s_din_block,      //! 拼装完成的 128-bit 输入块
    input  wire         s_din_valid,      //! 4 字输入就绪单周期脉冲
    input  wire         s_dout_done,      //! 4 字输出读完单周期脉冲
    input  wire [127:0] s_iv,             //! 当前 AES_IVR3..0 值
    input  wire [255:0] s_susp,           //! 当前 AES_SUSPR7..0 值
    output wire         m_busy,           //! 运算引擎忙碌状态
    output reg          m_ccf_set,        //! 置位 CCF 单周期脉冲
    output reg          m_en_clr,         //! 硬件自动清零 EN 单周期脉冲
    output wire         m_in_phase,       //! 输入阶段指示
    output wire         m_out_phase,      //! 输出阶段指示
    output wire         m_din_noswap,     //! 禁止对 AES_DINR 数据交换
    output reg  [127:0] m_dout_block,     //! 待输出 128-bit 结果块
    output reg          m_dout_load,      //! 锁存输出块脉冲
    output reg          m_iv_we,          //! 更新 AES_IVR3..0 写使能脉冲
    output reg  [127:0] m_iv_wdata,       //! 更新 AES_IVR3..0 数据
    output reg          m_susp_we,        //! 更新 AES_SUSPR7..0 写使能脉冲
    output reg  [255:0] m_susp_wdata,     //! 更新 AES_SUSPR7..0 数据
    output reg          m_fault,          //! 非法状态故障脉冲
    output reg          m_core_start,     //! 启动 aes_core 单周期脉冲
    output reg  [1:0]   m_core_op,        //! aes_core 操作模式
    output reg  [127:0] m_core_din,       //! 送入 aes_core 的 128-bit 数据块
    input  wire [127:0] s_core_dout,      //! 来自 aes_core 的输出块
    input  wire         s_core_done,      //! aes_core 完成单周期脉冲
    input  wire         s_core_busy,      //! aes_core 忙碌标志
    output reg          m_gh_start,       //! 启动 aes_ghash 单周期脉冲
    output reg  [127:0] m_gh_x,           //! 送入 aes_ghash 的操作数 X
    output reg  [127:0] m_gh_h,           //! 送入 aes_ghash 的子密钥 H
    input  wire [127:0] s_gh_z,           //! 来自 aes_ghash 的乘法结果 Z
    input  wire         s_gh_done,        //! aes_ghash 完成单周期脉冲
    input  wire         s_gh_busy         //! aes_ghash 忙碌标志
);

    //==========================================================================
    // 常量与状态定义
    //==========================================================================

    localparam [2:0] CH_ECB  = 3'd0;
    localparam [2:0] CH_CBC  = 3'd1;
    localparam [2:0] CH_CTR  = 3'd2;
    localparam [2:0] CH_GCM  = 3'd3;
    localparam [2:0] CH_CCM  = 3'd4;

    localparam [1:0] MD_ENC  = 2'd0;
    localparam [1:0] MD_DRV  = 2'd1;
    localparam [1:0] MD_DEC  = 2'd2;

    localparam [1:0] PH_INIT = 2'd0;
    localparam [1:0] PH_HDR  = 2'd1;
    localparam [1:0] PH_PAY  = 2'd2;
    localparam [1:0] PH_FIN  = 2'd3;

    localparam [3:0] ST_IDLE        = 4'd0;
    localparam [3:0] ST_KEY_DERIV   = 4'd1;
    localparam [3:0] ST_GCM_INIT    = 4'd2;
    localparam [3:0] ST_CCM_INIT    = 4'd3;
    localparam [3:0] ST_WAIT_IN     = 4'd4;
    localparam [3:0] ST_CORE_RUN    = 4'd5;
    localparam [3:0] ST_GCM_HDR_GH  = 4'd6;
    localparam [3:0] ST_GCM_PAY_GH  = 4'd7;
    localparam [3:0] ST_GCM_FIN_GH  = 4'd8;
    localparam [3:0] ST_GCM_FIN_AES = 4'd9;
    localparam [3:0] ST_CCM_PAY_MAC = 4'd10;
    localparam [3:0] ST_CCM_FINAL   = 4'd11;
    localparam [3:0] ST_WAIT_OUT    = 4'd12;

    //==========================================================================
    // 模式合法性检查、NPBLB 掩码与 CCM CTR0/CTR 递增函数
    //==========================================================================

    // 对低 npblb 个字节清零（字节 0 为 [7:0]）
    function [127:0] fn_mask_npblb;
        input [127:0] blk;
        input [3:0]   npblb;
        integer       b;
        begin
            fn_mask_npblb = blk;
            for (b = 0; b < 16; b = b + 1) begin
                if (b < npblb) begin
                    fn_mask_npblb[8*b +: 8] = 8'h00;
                end
            end
        end
    endfunction

    // 由 CCM B0 (s_iv) 构造 CTR0（清除高 5 位和低 (q_m1+1) 字节）
    function [127:0] fn_ccm_ctr0;
        input [127:0] b0;
        reg [2:0] q_m1;
        integer   b;
        begin
            fn_ccm_ctr0          = b0;
            fn_ccm_ctr0[127:123] = 5'b0;
            q_m1                 = b0[122:120];
            for (b = 0; b < 8; b = b + 1) begin
                if (b <= q_m1) begin
                    fn_ccm_ctr0[8*b +: 8] = 8'h00;
                end
            end
        end
    endfunction

    // 对 CCM IV 的低 64-bit 计数器加 1（保持高位 Nonce 与 flags 不变）
    function [127:0] fn_ccm_inc_iv;
        input [127:0] cur_iv;
        reg [63:0] inc64;
        reg [2:0]  q_m1;
        integer    b;
        begin
            fn_ccm_inc_iv = cur_iv;
            q_m1          = cur_iv[122:120];
            inc64         = cur_iv[63:0] + 64'd1;
            for (b = 0; b < 8; b = b + 1) begin
                if (b <= q_m1) begin
                    fn_ccm_inc_iv[8*b +: 8] = inc64[8*b +: 8];
                end
            end
        end
    endfunction

    // 生成模式合法性标志与 GCM Final 不交换标志（密钥派生模式下 CHMOD 无关）
    wire cfg_legal = (s_mode != 2'b11)
                  && ((s_mode == MD_DRV) || (s_chmod <= CH_CCM))
                  ;

    assign m_din_noswap = (s_chmod == CH_GCM) && (s_gcmph == PH_FIN);
    assign m_in_phase   = (ctrl_state_ff == ST_WAIT_IN) && s_en;
    assign m_out_phase  = (ctrl_state_ff == ST_WAIT_OUT) && s_en;

    //==========================================================================
    // 主控 FSM 与寄存器声明
    //==========================================================================

    reg [3:0]   ctrl_state_ff;
    reg [127:0] din_lat_ff;
    reg [127:0] out_buf_ff;
    reg         en_d1_ff;

    reg [1:0]   dma_in_cnt_ff;
    reg         dma_in_done_ff;
    reg [1:0]   dma_out_cnt_ff;
    reg         dma_out_done_ff;

    wire en_eff  = s_en && !m_en_clr;
    wire en_rise = en_eff && !en_d1_ff;

    assign m_busy = (ctrl_state_ff != ST_IDLE)
                 && (ctrl_state_ff != ST_WAIT_IN)
                 && (ctrl_state_ff != ST_WAIT_OUT)
                 || s_core_busy
                 || s_gh_busy
                 ;

    wire [127:0] ccm_ctr0_comb = fn_ccm_ctr0(s_iv);
    wire [127:0] ccm_ctr1_comb = ccm_ctr0_comb | 128'h1;
    wire [127:0] ctr_inc_comb  = {s_iv[127:32], s_iv[31:0] + 32'd1};

    //==========================================================================
    // 主控 FSM 时序逻辑
    //==========================================================================

    // 实现 13 态主控 FSM、IV/SUSPR 自动更新与子引擎协调
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            ctrl_state_ff <= ST_IDLE;
            din_lat_ff    <= 128'h0;
            out_buf_ff    <= 128'h0;
            en_d1_ff      <= 1'b0;
            m_ccf_set     <= 1'b0;
            m_en_clr      <= 1'b0;
            m_dout_block  <= 128'h0;
            m_dout_load   <= 1'b0;
            m_iv_we       <= 1'b0;
            m_iv_wdata    <= 128'h0;
            m_susp_we     <= 1'b0;
            m_susp_wdata  <= 256'h0;
            m_fault       <= 1'b0;
            m_core_start  <= 1'b0;
            m_core_op     <= MD_ENC;
            m_core_din    <= 128'h0;
            m_gh_start    <= 1'b0;
            m_gh_x        <= 128'h0;
            m_gh_h        <= 128'h0;
        end else if (s_sw_rst || !en_eff) begin
            ctrl_state_ff <= ST_IDLE;
            din_lat_ff    <= 128'h0;
            out_buf_ff    <= 128'h0;
            en_d1_ff      <= s_sw_rst ? 1'b0 : en_eff;
            m_ccf_set     <= 1'b0;
            m_en_clr      <= 1'b0;
            m_dout_block  <= 128'h0;
            m_dout_load   <= 1'b0;
            m_iv_we       <= 1'b0;
            m_iv_wdata    <= 128'h0;
            m_susp_we     <= 1'b0;
            m_susp_wdata  <= 256'h0;
            m_fault       <= 1'b0;
            m_core_start  <= 1'b0;
            m_core_op     <= MD_ENC;
            m_core_din    <= 128'h0;
            m_gh_start    <= 1'b0;
            m_gh_x        <= 128'h0;
            m_gh_h        <= 128'h0;
        end else begin
            en_d1_ff     <= en_eff;
            m_ccf_set    <= 1'b0;
            m_en_clr     <= 1'b0;
            m_dout_load  <= 1'b0;
            m_iv_we      <= 1'b0;
            m_susp_we    <= 1'b0;
            m_fault      <= 1'b0;
            m_core_start <= 1'b0;
            m_gh_start   <= 1'b0;

            case (ctrl_state_ff)
                ST_IDLE : begin
                    if (en_eff && !s_core_busy && !s_gh_busy) begin
                        if (!cfg_legal) begin
                            m_fault       <= 1'b1;
                            ctrl_state_ff <= ST_IDLE;
                        end else if (s_mode == MD_DRV) begin
                            m_core_start  <= 1'b1;
                            m_core_op     <= MD_DRV;
                            m_core_din    <= 128'h0;
                            ctrl_state_ff <= ST_KEY_DERIV;
                        end else if ((s_chmod == CH_GCM) && (s_gcmph == PH_INIT)) begin
                            m_core_start  <= 1'b1;
                            m_core_op     <= MD_ENC;
                            m_core_din    <= 128'h0;
                            ctrl_state_ff <= ST_GCM_INIT;
                        end else if ((s_chmod == CH_CCM) && (s_gcmph == PH_INIT)) begin
                            m_core_start  <= 1'b1;
                            m_core_op     <= MD_ENC;
                            m_core_din    <= s_iv;
                            ctrl_state_ff <= ST_CCM_INIT;
                        end else if ((s_chmod == CH_CCM) && (s_gcmph == PH_FIN)) begin
                            m_core_start  <= 1'b1;
                            m_core_op     <= MD_ENC;
                            m_core_din    <= s_susp[255:128];
                            ctrl_state_ff <= ST_CCM_FINAL;
                        end else if (en_rise || (s_chmod <= CH_CTR) || (s_gcmph != PH_INIT)) begin
                            ctrl_state_ff <= ST_WAIT_IN;
                        end
                    end
                end

                ST_KEY_DERIV : begin
                    if (s_core_done) begin
                        m_ccf_set     <= 1'b1;
                        m_en_clr      <= 1'b1;
                        ctrl_state_ff <= ST_IDLE;
                    end
                end

                ST_GCM_INIT : begin
                    if (s_core_done) begin
                        m_susp_we     <= 1'b1;
                        m_susp_wdata  <= {s_core_dout, 128'h0};
                        m_ccf_set     <= 1'b1;
                        m_en_clr      <= 1'b1;
                        ctrl_state_ff <= ST_IDLE;
                    end
                end

                ST_CCM_INIT : begin
                    if (s_core_done) begin
                        m_susp_we     <= 1'b1;
                        m_susp_wdata  <= {ccm_ctr0_comb, s_core_dout};
                        m_iv_we       <= 1'b1;
                        m_iv_wdata    <= ccm_ctr1_comb;
                        m_ccf_set     <= 1'b1;
                        m_en_clr      <= 1'b1;
                        ctrl_state_ff <= ST_IDLE;
                    end
                end

                ST_WAIT_IN : begin
                    if ((s_chmod == CH_CCM) && s_gcmph_wr_pulse && (s_gcmph == PH_FIN)) begin
                        m_core_start  <= 1'b1;
                        m_core_op     <= MD_ENC;
                        m_core_din    <= s_susp[255:128];
                        ctrl_state_ff <= ST_CCM_FINAL;
                    end else if (s_din_valid) begin
                        din_lat_ff <= s_din_block;
                        if ((s_chmod == CH_GCM) && (s_gcmph == PH_HDR)) begin
                            m_gh_start    <= 1'b1;
                            m_gh_x        <= s_susp[127:0] ^ s_din_block;
                            m_gh_h        <= s_susp[255:128];
                            ctrl_state_ff <= ST_GCM_HDR_GH;
                        end else if ((s_chmod == CH_GCM) && (s_gcmph == PH_FIN)) begin
                            m_gh_start    <= 1'b1;
                            m_gh_x        <= s_susp[127:0] ^ s_din_block;
                            m_gh_h        <= s_susp[255:128];
                            ctrl_state_ff <= ST_GCM_FIN_GH;
                        end else begin
                            m_core_start  <= 1'b1;
                            ctrl_state_ff <= ST_CORE_RUN;
                            case (s_chmod)
                                CH_ECB : begin
                                    m_core_op  <= s_mode;
                                    m_core_din <= s_din_block;
                                end
                                CH_CBC : begin
                                    m_core_op  <= s_mode;
                                    m_core_din <= (s_mode == MD_ENC) ? (s_din_block ^ s_iv) : s_din_block;
                                end
                                CH_CTR : begin
                                    m_core_op  <= MD_ENC;
                                    m_core_din <= s_iv;
                                end
                                CH_GCM : begin
                                    m_core_op  <= MD_ENC;
                                    m_core_din <= s_iv;
                                end
                                CH_CCM : begin
                                    m_core_op  <= MD_ENC;
                                    m_core_din <= (s_gcmph == PH_HDR) ? (s_susp[127:0] ^ s_din_block) : s_iv;
                                end
                                default : begin
                                    m_core_op  <= MD_ENC;
                                    m_core_din <= s_din_block;
                                end
                            endcase // s_chmod
                        end
                    end
                end

                ST_CORE_RUN : begin
                    if (s_core_done) begin
                        case (s_chmod)
                            CH_ECB : begin
                                m_dout_block  <= s_core_dout;
                                m_dout_load   <= 1'b1;
                                m_ccf_set     <= 1'b1;
                                ctrl_state_ff <= ST_WAIT_OUT;
                            end
                            CH_CBC : begin
                                m_iv_we       <= 1'b1;
                                m_iv_wdata    <= (s_mode == MD_ENC) ? s_core_dout : din_lat_ff;
                                m_dout_block  <= (s_mode == MD_ENC) ? s_core_dout : (s_core_dout ^ s_iv);
                                m_dout_load   <= 1'b1;
                                m_ccf_set     <= 1'b1;
                                ctrl_state_ff <= ST_WAIT_OUT;
                            end
                            CH_CTR : begin
                                m_iv_we       <= 1'b1;
                                m_iv_wdata    <= ctr_inc_comb;
                                m_dout_block  <= s_core_dout ^ din_lat_ff;
                                m_dout_load   <= 1'b1;
                                m_ccf_set     <= 1'b1;
                                ctrl_state_ff <= ST_WAIT_OUT;
                            end
                            CH_GCM : begin
                                out_buf_ff    <= s_core_dout ^ din_lat_ff;
                                m_iv_we       <= 1'b1;
                                m_iv_wdata    <= ctr_inc_comb;
                                m_gh_start    <= 1'b1;
                                m_gh_h        <= s_susp[255:128];
                                if (s_mode == MD_ENC) begin
                                    m_gh_x <= s_susp[127:0] ^ fn_mask_npblb(s_core_dout ^ din_lat_ff, s_npblb);
                                end else begin
                                    m_gh_x <= s_susp[127:0] ^ din_lat_ff;
                                end
                                ctrl_state_ff <= ST_GCM_PAY_GH;
                            end
                            CH_CCM : begin
                                if (s_gcmph == PH_HDR) begin
                                    m_susp_we     <= 1'b1;
                                    m_susp_wdata  <= {s_susp[255:128], s_core_dout};
                                    m_ccf_set     <= 1'b1;
                                    ctrl_state_ff <= ST_WAIT_IN;
                                end else begin
                                    out_buf_ff    <= s_core_dout ^ din_lat_ff;
                                    m_iv_we       <= 1'b1;
                                    m_iv_wdata    <= fn_ccm_inc_iv(s_iv);
                                    m_core_start  <= 1'b1;
                                    m_core_op     <= MD_ENC;
                                    if (s_mode == MD_ENC) begin
                                        m_core_din <= s_susp[127:0] ^ din_lat_ff;
                                    end else begin
                                        m_core_din <= s_susp[127:0] ^ fn_mask_npblb(s_core_dout ^ din_lat_ff, s_npblb);
                                    end
                                    ctrl_state_ff <= ST_CCM_PAY_MAC;
                                end
                            end
                            default : begin
                                m_fault       <= 1'b1;
                                ctrl_state_ff <= ST_IDLE;
                            end
                        endcase // s_chmod
                    end
                end

                ST_GCM_HDR_GH : begin
                    if (s_gh_done) begin
                        m_susp_we     <= 1'b1;
                        m_susp_wdata  <= {s_susp[255:128], s_gh_z};
                        m_ccf_set     <= 1'b1;
                        ctrl_state_ff <= ST_WAIT_IN;
                    end
                end

                ST_GCM_PAY_GH : begin
                    if (s_gh_done) begin
                        m_susp_we     <= 1'b1;
                        m_susp_wdata  <= {s_susp[255:128], s_gh_z};
                        m_dout_block  <= out_buf_ff;
                        m_dout_load   <= 1'b1;
                        m_ccf_set     <= 1'b1;
                        ctrl_state_ff <= ST_WAIT_OUT;
                    end
                end

                ST_GCM_FIN_GH : begin
                    if (s_gh_done) begin
                        m_susp_we     <= 1'b1;
                        m_susp_wdata  <= {s_susp[255:128], s_gh_z};
                        m_core_start  <= 1'b1;
                        m_core_op     <= MD_ENC;
                        m_core_din    <= {s_iv[127:32], 32'h0000_0001};
                        ctrl_state_ff <= ST_GCM_FIN_AES;
                    end
                end

                ST_GCM_FIN_AES : begin
                    if (s_core_done) begin
                        m_dout_block  <= s_core_dout ^ s_susp[127:0];
                        m_dout_load   <= 1'b1;
                        m_ccf_set     <= 1'b1;
                        ctrl_state_ff <= ST_WAIT_OUT;
                    end
                end

                ST_CCM_PAY_MAC : begin
                    if (s_core_done) begin
                        m_susp_we     <= 1'b1;
                        m_susp_wdata  <= {s_susp[255:128], s_core_dout};
                        m_dout_block  <= out_buf_ff;
                        m_dout_load   <= 1'b1;
                        m_ccf_set     <= 1'b1;
                        ctrl_state_ff <= ST_WAIT_OUT;
                    end
                end

                ST_CCM_FINAL : begin
                    if (s_core_done) begin
                        m_dout_block  <= s_core_dout ^ s_susp[127:0];
                        m_dout_load   <= 1'b1;
                        m_ccf_set     <= 1'b1;
                        ctrl_state_ff <= ST_WAIT_OUT;
                    end
                end

                ST_WAIT_OUT : begin
                    if (s_dout_done) begin
                        ctrl_state_ff <= ST_WAIT_IN;
                    end
                end

                default : begin
                    m_fault       <= 1'b1;
                    ctrl_state_ff <= ST_IDLE;
                end
            endcase // ctrl_state_ff
        end
    end

    //==========================================================================
    // DMA 双通道单次传输握手（P3 4 字计数器）
    //==========================================================================

    wire dma_in_active  = s_en && !s_sw_rst && s_dmainen  && (s_mode != MD_DRV) && (ctrl_state_ff == ST_WAIT_IN);
    wire dma_out_active = s_en && !s_sw_rst && s_dmaouten && (s_mode != MD_DRV) && (ctrl_state_ff == ST_WAIT_OUT);

    // 基于 2-bit 字计数器实现输入与输出 DMA 单次请求及应答握手
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            m_dma_in_req    <= 1'b0;
            dma_in_cnt_ff   <= 2'd0;
            dma_in_done_ff  <= 1'b0;
            m_dma_out_req   <= 1'b0;
            dma_out_cnt_ff  <= 2'd0;
            dma_out_done_ff <= 1'b0;
        end else if (s_sw_rst || !en_eff) begin
            m_dma_in_req    <= 1'b0;
            dma_in_cnt_ff   <= 2'd0;
            dma_in_done_ff  <= 1'b0;
            m_dma_out_req   <= 1'b0;
            dma_out_cnt_ff  <= 2'd0;
            dma_out_done_ff <= 1'b0;
        end else begin
            // 输入 DMA 通道
            if (!dma_in_active) begin
                m_dma_in_req   <= 1'b0;
                dma_in_cnt_ff  <= 2'd0;
                dma_in_done_ff <= 1'b0;
            end else if (m_dma_in_req && s_dma_in_ack) begin
                m_dma_in_req <= 1'b0;
                if (dma_in_cnt_ff == 2'd3) begin
                    dma_in_cnt_ff  <= 2'd0;
                    dma_in_done_ff <= 1'b1;
                end else begin
                    dma_in_cnt_ff  <= dma_in_cnt_ff + 2'd1;
                end
            end else if (!m_dma_in_req && !dma_in_done_ff && !s_dma_in_ack && !s_din_valid) begin
                m_dma_in_req <= 1'b1;
            end

            // 输出 DMA 通道
            if (!dma_out_active) begin
                m_dma_out_req   <= 1'b0;
                dma_out_cnt_ff  <= 2'd0;
                dma_out_done_ff <= 1'b0;
            end else if (m_dma_out_req && s_dma_out_ack) begin
                m_dma_out_req <= 1'b0;
                if (dma_out_cnt_ff == 2'd3) begin
                    dma_out_cnt_ff  <= 2'd0;
                    dma_out_done_ff <= 1'b1;
                end else begin
                    dma_out_cnt_ff  <= dma_out_cnt_ff + 2'd1;
                end
            end else if (!m_dma_out_req && !dma_out_done_ff && !s_dma_out_ack && !s_dout_done) begin
                m_dma_out_req <= 1'b1;
            end
        end
    end

endmodule

`default_nettype wire
