//==============================================================================
// sti_mon.sv : 顶层辅助引脚只读监视从设备（中断/防篡改/DMA/SAES 引脚状态）
//   寄存器偏移（相对 STI_ADDR）：
//     0x00 : PINS  ({26'b0, saes_ksize, saes_req, dma_out_req, dma_in_req, itamp_out, aes_it})
//     0x04 : ITAMP_STICKY (曾拉高过 itamp_out 的粘滞标志)
//==============================================================================
`timescale 1ns/1ps

module sti_mon #(
    parameter [19:0] STI_ADDR = 20'h8800
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        s_wr_en,
    input  wire        s_rd_en,
    input  wire [19:0] s_addr,
    input  wire [31:0] s_wdata,
    output reg  [31:0] m_rdata,
    input  wire        i_aes_it,
    input  wire        i_aes_itamp_out,
    input  wire        i_dma_in_req,
    input  wire        i_dma_out_req,
    input  wire        i_saes_key_req,
    input  wire        i_saes_keysize
);

    wire sel = (s_addr[19:10] == STI_ADDR[19:10]);
    wire [9:0] off = s_addr[9:0];
    reg  itamp_sticky_ff;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            itamp_sticky_ff <= 1'b0;
        end else begin
            if (i_aes_itamp_out) itamp_sticky_ff <= 1'b1;
            else if (sel && s_wr_en && off == 10'h004 && s_wdata[0]) itamp_sticky_ff <= 1'b0;
        end
    end

    always @* begin
        m_rdata = 32'h0;
        if (sel && s_rd_en) begin
            case (off)
                10'h000 : m_rdata = {26'b0, i_saes_keysize, i_saes_key_req, i_dma_out_req, i_dma_in_req, i_aes_itamp_out, i_aes_it};
                10'h004 : m_rdata = {31'b0, itamp_sticky_ff};
                default : m_rdata = 32'h0;
            endcase
        end
    end

endmodule
