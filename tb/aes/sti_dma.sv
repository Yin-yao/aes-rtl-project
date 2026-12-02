//==============================================================================
// sti_dma.sv : CPU 可控双通道单次 DMA 控制器从设备 + AHB 主端发起器
//   寄存器偏移（相对 STI_ADDR，4 字节对齐）：
//     0x00 : ENA     (bit0: IN_ENA, bit1: OUT_ENA)
//     0x04 : RATE    (写请求间等待周期数，用于反压节流测试)
//     0x08 : CLR     (写 1 清零指针与计数)
//     0x0C : IN_CNT  (已完成 DMA 输入字计数)
//     0x10 : OUT_CNT (已完成 DMA 输出字计数)
//     0x40..0x7C : IN_BUF[0..15]  (预装待搬运到 AES_DINR 的 32-bit 字)
//     0x80..0xBC : OUT_BUF[0..15] (从 AES_DOUTR 搬运捕获的 32-bit 字)
//==============================================================================
`timescale 1ns/1ps

module sti_dma #(
    parameter [19:0] STI_ADDR = 20'h8400
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        s_wr_en,
    input  wire        s_rd_en,
    input  wire [19:0] s_addr,
    input  wire [31:0] s_wdata,
    output reg  [31:0] m_rdata,
    // 与 aes_top DMA 端口对接
    input  wire        i_dma_in_req,
    output reg         o_dma_in_ack,
    input  wire        i_dma_out_req,
    output reg         o_dma_out_ack,
    // AHB 主端访问请求接口（接入 dut.vh 仲裁器访问 0x008/0x00C）
    output reg         o_ahb_req,
    output reg         o_ahb_write,
    output reg  [11:0] o_ahb_addr,
    output reg  [31:0] o_ahb_wdata,
    input  wire        i_ahb_gnt_done,
    input  wire [31:0] i_ahb_rdata
);

    wire sel = (s_addr[19:10] == STI_ADDR[19:10]);
    wire [9:0] off = s_addr[9:0];

    reg        in_ena_ff;
    reg        out_ena_ff;
    reg [7:0]  rate_ff;
    reg [7:0]  rate_cnt_ff;
    reg [31:0] in_cnt_ff;
    reg [31:0] out_cnt_ff;
    reg [31:0] in_buf [0:15];
    reg [31:0] out_buf [0:15];

    reg [1:0]  st_ff;
    reg        cur_is_out_ff;

    localparam ST_IDLE = 2'd0;
    localparam ST_WAIT = 2'd1;
    localparam ST_XFER = 2'd2;

    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_ena_ff     <= 1'b0;
            out_ena_ff    <= 1'b0;
            rate_ff       <= 8'd0;
            rate_cnt_ff   <= 8'd0;
            in_cnt_ff     <= 32'd0;
            out_cnt_ff    <= 32'd0;
            for (i = 0; i < 16; i = i + 1) begin
                in_buf[i]  <= 32'h0;
                out_buf[i] <= 32'h0;
            end
            st_ff         <= ST_IDLE;
            cur_is_out_ff <= 1'b0;
            o_dma_in_ack  <= 1'b0;
            o_dma_out_ack <= 1'b0;
            o_ahb_req     <= 1'b0;
            o_ahb_write   <= 1'b0;
            o_ahb_addr    <= 12'h0;
            o_ahb_wdata   <= 32'h0;
        end else begin
            o_dma_in_ack  <= 1'b0;
            o_dma_out_ack <= 1'b0;

            if (sel && s_wr_en) begin
                if (off == 10'h000) begin
                    in_ena_ff  <= s_wdata[0];
                    out_ena_ff <= s_wdata[1];
                end else if (off == 10'h004) begin
                    rate_ff <= s_wdata[7:0];
                end else if (off == 10'h008) begin
                    in_cnt_ff   <= 32'd0;
                    out_cnt_ff  <= 32'd0;
                    rate_cnt_ff <= 8'd0;
                end else if (off >= 10'h040 && off <= 10'h07C) begin
                    in_buf[(off - 10'h040) >> 2] <= s_wdata;
                end
            end

            case (st_ff)
                ST_IDLE : begin
                    if (out_ena_ff && i_dma_out_req) begin
                        cur_is_out_ff <= 1'b1;
                        rate_cnt_ff   <= rate_ff;
                        st_ff         <= ST_WAIT;
                    end else if (in_ena_ff && i_dma_in_req) begin
                        cur_is_out_ff <= 1'b0;
                        rate_cnt_ff   <= rate_ff;
                        st_ff         <= ST_WAIT;
                    end
                end
                ST_WAIT : begin
                    if ((cur_is_out_ff && !(out_ena_ff && i_dma_out_req)) ||
                        (!cur_is_out_ff && !(in_ena_ff && i_dma_in_req))) begin
                        st_ff <= ST_IDLE;
                    end else if (rate_cnt_ff != 8'd0) begin
                        rate_cnt_ff <= rate_cnt_ff - 8'd1;
                    end else begin
                        o_ahb_req <= 1'b1;
                        if (cur_is_out_ff) begin
                            o_ahb_write <= 1'b0;
                            o_ahb_addr  <= 12'h00C; // AES_DOUTR
                        end else begin
                            o_ahb_write <= 1'b1;
                            o_ahb_addr  <= 12'h008; // AES_DINR
                            o_ahb_wdata <= in_buf[in_cnt_ff[3:0]];
                        end
                        st_ff <= ST_XFER;
                    end
                end
                ST_XFER : begin
                    if (i_ahb_gnt_done) begin
                        o_ahb_req <= 1'b0;
                        if (cur_is_out_ff) begin
                            out_buf[out_cnt_ff[3:0]] <= i_ahb_rdata;
                            out_cnt_ff    <= out_cnt_ff + 32'd1;
                            o_dma_out_ack <= 1'b1;
                        end else begin
                            in_cnt_ff     <= in_cnt_ff + 32'd1;
                            o_dma_in_ack  <= 1'b1;
                        end
                        st_ff <= ST_IDLE;
                    end
                end
                default : st_ff <= ST_IDLE;
            endcase
        end
    end

    always @* begin
        m_rdata = 32'h0;
        if (sel && s_rd_en) begin
            if (off == 10'h000)      m_rdata = {30'b0, out_ena_ff, in_ena_ff};
            else if (off == 10'h004) m_rdata = {24'b0, rate_ff};
            else if (off == 10'h00C) m_rdata = in_cnt_ff;
            else if (off == 10'h010) m_rdata = out_cnt_ff;
            else if (off >= 10'h080 && off <= 10'h0BC)
                m_rdata = out_buf[(off - 10'h080) >> 2];
        end
    end

endmodule
