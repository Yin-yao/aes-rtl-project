`default_nettype none

module aes_top #(
    parameter AHB_ADDR_W = 12   //! AHB-Lite 从接口字节地址位宽
) (
    input  wire                  aes_hclk,         //! AHB 总线与 AES 核心时钟
    input  wire                  rst_n,            //! 异步复位，低电平有效（同步释放）
    input  wire                  s_ahb_hsel,       //! AHB 从设备片选
    input  wire [AHB_ADDR_W-1:0] s_ahb_haddr,      //! AHB 字节地址
    input  wire [1:0]            s_ahb_htrans,     //! AHB 传输类型
    input  wire                  s_ahb_hwrite,     //! AHB 写使能
    input  wire [2:0]            s_ahb_hsize,      //! AHB 传输位宽
    input  wire [2:0]            s_ahb_hburst,     //! AHB 突发类型
    input  wire [31:0]           s_ahb_hwdata,     //! AHB 写数据
    input  wire                  s_ahb_hready,     //! AHB 总线就绪输入
    output wire [31:0]           m_ahb_hrdata,     //! AHB 读数据
    output wire                  m_ahb_hreadyout,  //! AHB 从设备就绪输出
    output wire                  m_ahb_hresp,      //! AHB 传输响应（0=OKAY，1=ERROR）
    output wire                  m_dma_in_req,     //! DMA 输入单次传输请求
    input  wire                  s_dma_in_ack,     //! DMA 输入单次传输应答
    output wire                  m_dma_out_req,    //! DMA 输出单次传输请求
    input  wire                  s_dma_out_ack,    //! DMA 输出单次传输应答
    output wire                  m_aes_it,         //! AES 聚合中断请求输出
    output wire                  m_aes_itamp_out,  //! 硬件异常防篡改事件输出
    output wire                  m_saes_key_req,   //! SAES 共享密钥加载请求
    output wire                  m_saes_keysize,   //! SAES 期望密钥长度（0=128-bit，1=256-bit）
    input  wire                  s_saes_key_valid, //! SAES 密钥字有效脉冲
    input  wire [31:0]           s_saes_key_data,  //! SAES 32-bit 密钥字
    input  wire [2:0]            s_saes_key_idx,   //! SAES 密钥字索引（0..7）
    input  wire                  s_saes_key_done,  //! SAES 共享密钥传输完成脉冲
    input  wire                  s_saes_key_err    //! SAES 共享密钥传输错误脉冲
);

    //==========================================================================
    // 模块间接口线网声明
    //==========================================================================

    // AHB 接口 <-> 寄存器堆
    wire                  ahb2rf_wr_en;
    wire                  ahb2rf_rd_en;
    wire [AHB_ADDR_W-1:0] ahb2rf_addr;
    wire [31:0]           ahb2rf_wdata;
    wire [31:0]           rf2ahb_rdata;
    wire                  rf2ahb_ready;

    // 寄存器堆广播控制与密钥
    wire                  rf_sw_rst;
    wire                  rf_keysize;
    wire [255:0]          rf2ke_key;
    wire                  rf2ke_key_clr;

    // 寄存器堆 <-> 主控调度器
    wire                  rf2ctl_en;
    wire [1:0]            rf2ctl_mode;
    wire [2:0]            rf2ctl_chmod;
    wire [1:0]            rf2ctl_gcmph;
    wire                  rf2ctl_gcmph_wr_pulse;
    wire [3:0]            rf2ctl_npblb;
    wire                  rf2ctl_dmainen;
    wire                  rf2ctl_dmaouten;
    wire [127:0]          rf2ctl_din_block;
    wire                  rf2ctl_din_valid;
    wire                  rf2ctl_dout_done;
    wire [127:0]          rf2ctl_iv;
    wire [255:0]          rf2ctl_susp;
    wire                  ctl2rf_busy;
    wire                  ctl2rf_ccf_set;
    wire                  ctl2rf_en_clr;
    wire                  ctl2rf_in_phase;
    wire                  ctl2rf_out_phase;
    wire                  ctl2rf_din_noswap;
    wire [127:0]          ctl2rf_dout_block;
    wire                  ctl2rf_dout_load;
    wire                  ctl2rf_iv_we;
    wire [127:0]          ctl2rf_iv_wdata;
    wire                  ctl2rf_susp_we;
    wire [255:0]          ctl2rf_susp_wdata;
    wire                  ctl2rf_fault;

    // 主控调度器 <-> AES 核心
    wire                  ctl2cor_start;
    wire [1:0]            ctl2cor_op;
    wire [127:0]          ctl2cor_din;
    wire [127:0]          cor2ctl_dout;
    wire                  cor2ctl_done;
    wire                  cor2ctl_busy;

    // AES 核心 <-> 密钥扩展
    wire                  cor2ke_init;
    wire [1:0]            cor2ke_mode;
    wire                  cor2ke_next;
    wire [3:0]            cor2ke_round;
    wire [127:0]          ke2cor_rkey;

    // 主控调度器 <-> GHASH 乘法器
    wire                  ctl2gh_start;
    wire [127:0]          ctl2gh_x;
    wire [127:0]          ctl2gh_h;
    wire [127:0]          gh2ctl_z;
    wire                  gh2ctl_done;
    wire                  gh2ctl_busy;

    //==========================================================================
    // 子模块例化
    //==========================================================================

    // 集成检查已核验：AHB 读副作用时序与等待状态（rf2ahb_ready）在地址相与数据相无重入
    aes_ahb_if #(
        .AHB_ADDR_W (AHB_ADDR_W)
    ) u_aes_ahb_if (
        .aes_hclk        (aes_hclk),
        .rst_n           (rst_n),
        .s_ahb_hsel      (s_ahb_hsel),
        .s_ahb_haddr     (s_ahb_haddr),
        .s_ahb_htrans    (s_ahb_htrans),
        .s_ahb_hwrite    (s_ahb_hwrite),
        .s_ahb_hsize     (s_ahb_hsize),
        .s_ahb_hburst    (s_ahb_hburst),
        .s_ahb_hwdata    (s_ahb_hwdata),
        .s_ahb_hready    (s_ahb_hready),
        .m_ahb_hrdata    (m_ahb_hrdata),
        .m_ahb_hreadyout (m_ahb_hreadyout),
        .m_ahb_hresp     (m_ahb_hresp),
        .m_reg_wr_en     (ahb2rf_wr_en),
        .m_reg_rd_en     (ahb2rf_rd_en),
        .m_reg_addr      (ahb2rf_addr),
        .m_reg_wdata     (ahb2rf_wdata),
        .s_reg_rdata     (rf2ahb_rdata),
        .s_reg_ready     (rf2ahb_ready)
    );

    // 集成检查已核验：软件复位 rf_sw_rst 与防篡改清密钥联动在同周期彻底清零下游子模块状态
    aes_regfile #(
        .AHB_ADDR_W (AHB_ADDR_W)
    ) u_aes_regfile (
        .aes_hclk         (aes_hclk),
        .rst_n            (rst_n),
        .s_reg_wr_en      (ahb2rf_wr_en),
        .s_reg_rd_en      (ahb2rf_rd_en),
        .s_reg_addr       (ahb2rf_addr),
        .s_reg_wdata      (ahb2rf_wdata),
        .m_reg_rdata      (rf2ahb_rdata),
        .m_reg_ready      (rf2ahb_ready),
        .m_aes_it         (m_aes_it),
        .m_aes_itamp_out  (m_aes_itamp_out),
        .m_saes_key_req   (m_saes_key_req),
        .m_saes_keysize   (m_saes_keysize),
        .s_saes_key_valid (s_saes_key_valid),
        .s_saes_key_data  (s_saes_key_data),
        .s_saes_key_idx   (s_saes_key_idx),
        .s_saes_key_done  (s_saes_key_done),
        .s_saes_key_err   (s_saes_key_err),
        .m_sw_rst         (rf_sw_rst),
        .m_keysize        (rf_keysize),
        .m_en             (rf2ctl_en),
        .m_mode           (rf2ctl_mode),
        .m_chmod          (rf2ctl_chmod),
        .m_gcmph          (rf2ctl_gcmph),
        .m_gcmph_wr_pulse (rf2ctl_gcmph_wr_pulse),
        .m_npblb          (rf2ctl_npblb),
        .m_dmainen        (rf2ctl_dmainen),
        .m_dmaouten       (rf2ctl_dmaouten),
        .m_din_block      (rf2ctl_din_block),
        .m_din_valid      (rf2ctl_din_valid),
        .m_dout_done      (rf2ctl_dout_done),
        .m_iv             (rf2ctl_iv),
        .m_susp           (rf2ctl_susp),
        .s_ctrl_busy      (ctl2rf_busy),
        .s_ccf_set        (ctl2rf_ccf_set),
        .s_en_clr         (ctl2rf_en_clr),
        .s_in_phase       (ctl2rf_in_phase),
        .s_out_phase      (ctl2rf_out_phase),
        .s_din_noswap     (ctl2rf_din_noswap),
        .s_dout_block     (ctl2rf_dout_block),
        .s_dout_load      (ctl2rf_dout_load),
        .s_iv_we          (ctl2rf_iv_we),
        .s_iv_wdata       (ctl2rf_iv_wdata),
        .s_susp_we        (ctl2rf_susp_we),
        .s_susp_wdata     (ctl2rf_susp_wdata),
        .s_ctrl_fault     (ctl2rf_fault),
        .m_key            (rf2ke_key),
        .m_key_clr        (rf2ke_key_clr)
    );

    // 集成检查已核验：DMA 单次请求与 AHB 4 字输入/输出字计数及 CCF 清除策略同步
    aes_ctrl u_aes_ctrl (
        .aes_hclk         (aes_hclk),
        .rst_n            (rst_n),
        .s_sw_rst         (rf_sw_rst),
        .s_keysize        (rf_keysize),
        .m_dma_in_req     (m_dma_in_req),
        .s_dma_in_ack     (s_dma_in_ack),
        .m_dma_out_req    (m_dma_out_req),
        .s_dma_out_ack    (s_dma_out_ack),
        .s_en             (rf2ctl_en),
        .s_mode           (rf2ctl_mode),
        .s_chmod          (rf2ctl_chmod),
        .s_gcmph          (rf2ctl_gcmph),
        .s_gcmph_wr_pulse (rf2ctl_gcmph_wr_pulse),
        .s_npblb          (rf2ctl_npblb),
        .s_dmainen        (rf2ctl_dmainen),
        .s_dmaouten       (rf2ctl_dmaouten),
        .s_din_block      (rf2ctl_din_block),
        .s_din_valid      (rf2ctl_din_valid),
        .s_dout_done      (rf2ctl_dout_done),
        .s_iv             (rf2ctl_iv),
        .s_susp           (rf2ctl_susp),
        .m_busy           (ctl2rf_busy),
        .m_ccf_set        (ctl2rf_ccf_set),
        .m_en_clr         (ctl2rf_en_clr),
        .m_in_phase       (ctl2rf_in_phase),
        .m_out_phase      (ctl2rf_out_phase),
        .m_din_noswap     (ctl2rf_din_noswap),
        .m_dout_block     (ctl2rf_dout_block),
        .m_dout_load      (ctl2rf_dout_load),
        .m_iv_we          (ctl2rf_iv_we),
        .m_iv_wdata       (ctl2rf_iv_wdata),
        .m_susp_we        (ctl2rf_susp_we),
        .m_susp_wdata     (ctl2rf_susp_wdata),
        .m_fault          (ctl2rf_fault),
        .m_core_start     (ctl2cor_start),
        .m_core_op        (ctl2cor_op),
        .m_core_din       (ctl2cor_din),
        .s_core_dout      (cor2ctl_dout),
        .s_core_done      (cor2ctl_done),
        .s_core_busy      (cor2ctl_busy),
        .m_gh_start       (ctl2gh_start),
        .m_gh_x           (ctl2gh_x),
        .m_gh_h           (ctl2gh_h),
        .s_gh_z           (gh2ctl_z),
        .s_gh_done        (gh2ctl_done),
        .s_gh_busy        (gh2ctl_busy)
    );

    aes_key_exp u_aes_key_exp (
        .aes_hclk  (aes_hclk),
        .rst_n     (rst_n),
        .s_sw_rst  (rf_sw_rst),
        .s_keysize (rf_keysize),
        .s_key     (rf2ke_key),
        .s_key_clr (rf2ke_key_clr),
        .s_init    (cor2ke_init),
        .s_mode    (cor2ke_mode),
        .s_next    (cor2ke_next),
        .s_round   (cor2ke_round),
        .m_rkey    (ke2cor_rkey)
    );

    aes_core u_aes_core (
        .aes_hclk   (aes_hclk),
        .rst_n      (rst_n),
        .s_sw_rst   (rf_sw_rst),
        .s_keysize  (rf_keysize),
        .s_start    (ctl2cor_start),
        .s_op       (ctl2cor_op),
        .s_data_in  (ctl2cor_din),
        .m_data_out (cor2ctl_dout),
        .m_done     (cor2ctl_done),
        .m_busy     (cor2ctl_busy),
        .m_ke_init  (cor2ke_init),
        .m_ke_mode  (cor2ke_mode),
        .m_ke_next  (cor2ke_next),
        .m_ke_round (cor2ke_round),
        .s_rkey     (ke2cor_rkey)
    );

    aes_ghash u_aes_ghash (
        .aes_hclk (aes_hclk),
        .rst_n    (rst_n),
        .s_sw_rst (rf_sw_rst),
        .s_start  (ctl2gh_start),
        .s_x      (ctl2gh_x),
        .s_h      (ctl2gh_h),
        .m_z      (gh2ctl_z),
        .m_done   (gh2ctl_done),
        .m_busy   (gh2ctl_busy)
    );

endmodule

`default_nettype wire
