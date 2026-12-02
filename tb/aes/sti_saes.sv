//==============================================================================
// sti_saes.sv : CPU 可控 SAES 共享密钥响应从设备
//   寄存器偏移（相对 STI_ADDR，4 字节对齐）：
//     0x00 : CTRL   (bit0: ENA, bit1: ERR_INJ, bits[15:8]: DELAY, bit16: KEYSIZE_MATCH)
//     0x04 : STAT   (bit0: BUSY, bit1: DONE_CNT[15:0])
//     0x08..0x24 : KEY0..KEY7 (共享密钥 256-bit)
//==============================================================================
`timescale 1ns/1ps

module sti_saes #(
    parameter [19:0] STI_ADDR = 20'h8000
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        s_wr_en,
    input  wire        s_rd_en,
    input  wire [19:0] s_addr,
    input  wire [31:0] s_wdata,
    output reg  [31:0] m_rdata,
    // 与 aes_top SAES 端口对接
    input  wire        i_saes_key_req,
    input  wire        i_saes_keysize,
    output reg         o_saes_key_valid,
    output reg  [31:0] o_saes_key_data,
    output reg  [2:0]  o_saes_key_idx,
    output reg         o_saes_key_done,
    output reg         o_saes_key_err
);

    wire sel = (s_addr[19:10] == STI_ADDR[19:10]);
    wire [9:0] off = s_addr[9:0];

    reg        ena_ff;
    reg        err_inj_ff;
    reg        exp_ksize_ff;
    reg [7:0]  delay_ff;
    reg [31:0] key_mem [0:7];
    reg [15:0] done_cnt_ff;

    reg [1:0]  st_ff;
    reg [7:0]  wait_cnt_ff;
    reg [2:0]  word_idx_ff;

    localparam ST_IDLE = 2'd0;
    localparam ST_WAIT = 2'd1;
    localparam ST_SEND = 2'd2;
    localparam ST_HOLD = 2'd3;

    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ena_ff           <= 1'b1;
            err_inj_ff       <= 1'b0;
            exp_ksize_ff     <= 1'b0;
            delay_ff         <= 8'd2;
            done_cnt_ff      <= 16'd0;
            for (i = 0; i < 8; i = i + 1) key_mem[i] <= 32'h0;
            st_ff            <= ST_IDLE;
            wait_cnt_ff      <= 8'd0;
            word_idx_ff      <= 3'd0;
            o_saes_key_valid <= 1'b0;
            o_saes_key_data  <= 32'h0;
            o_saes_key_idx   <= 3'd0;
            o_saes_key_done  <= 1'b0;
            o_saes_key_err   <= 1'b0;
        end else begin
            o_saes_key_valid <= 1'b0;
            o_saes_key_done  <= 1'b0;
            o_saes_key_err   <= 1'b0;

            if (sel && s_wr_en) begin
                case (off)
                    10'h000 : begin
                        ena_ff       <= s_wdata[0];
                        err_inj_ff   <= s_wdata[1];
                        delay_ff     <= s_wdata[15:8];
                        exp_ksize_ff <= s_wdata[16];
                    end
                    10'h008 : key_mem[0] <= s_wdata;
                    10'h00C : key_mem[1] <= s_wdata;
                    10'h010 : key_mem[2] <= s_wdata;
                    10'h014 : key_mem[3] <= s_wdata;
                    10'h018 : key_mem[4] <= s_wdata;
                    10'h01C : key_mem[5] <= s_wdata;
                    10'h020 : key_mem[6] <= s_wdata;
                    10'h024 : key_mem[7] <= s_wdata;
                    default : ;
                endcase
            end

            case (st_ff)
                ST_IDLE : begin
                    if (ena_ff && i_saes_key_req) begin
                        wait_cnt_ff <= delay_ff;
                        word_idx_ff <= 3'd0;
                        st_ff       <= ST_WAIT;
                    end
                end
                ST_WAIT : begin
                    if (!i_saes_key_req) begin
                        st_ff <= ST_IDLE;
                    end else if (wait_cnt_ff != 8'd0) begin
                        wait_cnt_ff <= wait_cnt_ff - 8'd1;
                    end else if (err_inj_ff || (i_saes_keysize != exp_ksize_ff)) begin
                        o_saes_key_err <= 1'b1;
                        st_ff          <= ST_HOLD;
                    end else begin
                        st_ff <= ST_SEND;
                    end
                end
                ST_SEND : begin
                    if (!i_saes_key_req) begin
                        st_ff <= ST_IDLE;
                    end else begin
                        o_saes_key_valid <= 1'b1;
                        o_saes_key_data  <= key_mem[word_idx_ff];
                        o_saes_key_idx   <= word_idx_ff;
                        if (word_idx_ff == (i_saes_keysize ? 3'd7 : 3'd3)) begin
                            o_saes_key_done <= 1'b1;
                            done_cnt_ff     <= done_cnt_ff + 16'd1;
                            st_ff           <= ST_HOLD;
                        end else begin
                            word_idx_ff <= word_idx_ff + 3'd1;
                        end
                    end
                end
                ST_HOLD : begin
                    if (!i_saes_key_req) begin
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
            case (off)
                10'h000 : m_rdata = {15'b0, exp_ksize_ff, delay_ff, 6'b0, err_inj_ff, ena_ff};
                10'h004 : m_rdata = {15'b0, (st_ff != ST_IDLE), done_cnt_ff};
                default : m_rdata = 32'h0;
            endcase
        end
    end

endmodule
