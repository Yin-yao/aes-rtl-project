`default_nettype none

module aes_ahb_if #(
    parameter AHB_ADDR_W = 12   //! AHB-Lite 从接口字节地址位宽
) (
    input  wire                  aes_hclk,         //! AHB 总线时钟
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
    output wire                  m_ahb_hresp,      //! AHB 响应（0=OKAY，1=ERROR）
    output wire                  m_reg_wr_en,      //! 寄存器单周期写使能
    output wire                  m_reg_rd_en,      //! 寄存器单周期读使能
    output wire [AHB_ADDR_W-1:0] m_reg_addr,       //! 对齐至数据相的寄存器字节地址
    output wire [31:0]           m_reg_wdata,      //! 寄存器 32-bit 写数据
    input  wire [31:0]           s_reg_rdata,      //! 来自寄存器堆的 32-bit 读数据
    input  wire                  s_reg_ready       //! 来自寄存器堆的就绪信号
);

    //==========================================================================
    // 状态编码与内部寄存器声明
    //==========================================================================

    localparam [1:0] ST_IDLE = 2'd0;
    localparam [1:0] ST_DATA = 2'd1;
    localparam [1:0] ST_ERR1 = 2'd2;
    localparam [1:0] ST_ERR2 = 2'd3;

    localparam [1:0] HTRANS_NONSEQ = 2'b10;
    localparam [2:0] HSIZE_WORD    = 3'b010;
    localparam [2:0] HBURST_SINGLE = 3'b000;

    reg [1:0]            ahb_state_ff;
    reg [1:0]            ahb_state_ns;
    reg [AHB_ADDR_W-1:0] req_addr_ff;
    reg                  req_write_ff;

    //==========================================================================
    // 合法传输检测组合逻辑
    //==========================================================================

    // 识别选中且总线就绪的活动 AHB 传输，并校验 32-bit 单次与 4 字节对齐条件
    wire req_active = s_ahb_hsel && s_ahb_hready && (s_ahb_htrans[1] == 1'b1);
    wire req_legal  = (s_ahb_htrans == HTRANS_NONSEQ)
                   && (s_ahb_hsize == HSIZE_WORD)
                   && (s_ahb_hburst == HBURST_SINGLE)
                   && (s_ahb_haddr[1:0] == 2'b00)
                   ;

    wire sample_new_phase = (ahb_state_ff == ST_IDLE)
                         || ((ahb_state_ff == ST_DATA) && s_reg_ready)
                         || (ahb_state_ff == ST_ERR2)
                         ;

    //==========================================================================
    // AHB 协议状态机与地址/方向锁存（ST_IDLE / ST_DATA / ST_ERR1 / ST_ERR2）
    //==========================================================================

    // 实现设计方案中的 ST_IDLE、ST_DATA、ST_ERR1、ST_ERR2 四态二进制状态机，含 default 恢复至 ST_IDLE
    always @* begin
        ahb_state_ns = ahb_state_ff;
        case (ahb_state_ff)
            ST_IDLE : begin
                if (req_active) begin
                    ahb_state_ns = req_legal ? ST_DATA : ST_ERR1;
                end else begin
                    ahb_state_ns = ST_IDLE;
                end
            end
            ST_DATA : begin
                if (!s_reg_ready) begin
                    ahb_state_ns = ST_DATA;
                end else if (req_active) begin
                    ahb_state_ns = req_legal ? ST_DATA : ST_ERR1;
                end else begin
                    ahb_state_ns = ST_IDLE;
                end
            end
            ST_ERR1 : begin
                ahb_state_ns = ST_ERR2;
            end
            ST_ERR2 : begin
                if (req_active) begin
                    ahb_state_ns = req_legal ? ST_DATA : ST_ERR1;
                end else begin
                    ahb_state_ns = ST_IDLE;
                end
            end
            default : begin
                ahb_state_ns = ST_IDLE;
            end
        endcase // ahb_state_ff
    end

    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            ahb_state_ff <= ST_IDLE;
            req_addr_ff  <= {AHB_ADDR_W{1'b0}};
            req_write_ff <= 1'b0;
        end else begin
            ahb_state_ff <= ahb_state_ns;
            if (sample_new_phase && req_active && req_legal) begin
                req_addr_ff  <= s_ahb_haddr;
                req_write_ff <= s_ahb_hwrite;
            end
        end
    end

    //==========================================================================
    // 输出驱动与等待状态映射
    //==========================================================================

    // 在 ST_DATA 下驱动寄存器读写使能、地址和写数据，透传读数据与 s_reg_ready，在 ST_ERR1/ST_ERR2 输出 ERROR
    assign m_reg_wr_en     = (ahb_state_ff == ST_DATA) && req_write_ff;
    assign m_reg_rd_en     = (ahb_state_ff == ST_DATA) && !req_write_ff;
    assign m_reg_addr      = req_addr_ff;
    assign m_reg_wdata     = s_ahb_hwdata;
    assign m_ahb_hrdata    = s_reg_rdata;
    assign m_ahb_hresp     = (ahb_state_ff == ST_ERR1) || (ahb_state_ff == ST_ERR2);
    assign m_ahb_hreadyout = (ahb_state_ff == ST_DATA) ? s_reg_ready
                           : (ahb_state_ff == ST_ERR1) ? 1'b0
                                                       : 1'b1
                                                       ;

endmodule

`default_nettype wire
