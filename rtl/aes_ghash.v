`default_nettype none

module aes_ghash (
    input  wire         aes_hclk, //! 工作时钟
    input  wire         rst_n,    //! 异步复位，低电平有效（同步释放）
    input  wire         s_sw_rst, //! 同步软件复位（高有效）
    input  wire         s_start,  //! 启动有限域乘法单周期脉冲
    input  wire [127:0] s_x,      //! 输入操作数 X
    input  wire [127:0] s_h,      //! 输入哈希子密钥 H
    output reg  [127:0] m_z,      //! 乘法输出 Z = X * H
    output reg          m_done,   //! 计算完成单周期脉冲
    output wire         m_busy    //! 运算忙碌标志
);

    //==========================================================================
    // 常量与状态定义
    //==========================================================================

    localparam         ST_IDLE = 1'b0;
    localparam         ST_RUN  = 1'b1;
    localparam [127:0] GHASH_R = 128'hE100_0000_0000_0000_0000_0000_0000_0000;

    reg         gh_state_ff;
    reg [3:0]   cnt_ff;
    reg [127:0] x_ff;
    reg [127:0] v_ff;
    reg [127:0] z_ff;

    assign m_busy = (gh_state_ff == ST_RUN);

    //==========================================================================
    // 组合逻辑：8-bit/周期 GF(2^128) 迭代步进网络
    //==========================================================================

    // 基于当前累加器 z_ff、基值 v_ff 与 x_ff 最高字节开展 8 步有限域乘加与约化计算
    reg [127:0] z_step;
    reg [127:0] v_step;
    integer     k;

    always @* begin
        z_step = z_ff;
        v_step = v_ff;
        for (k = 0; k < 8; k = k + 1) begin
            if (x_ff[127 - k]) begin
                z_step = z_step ^ v_step;
            end
            if (v_step[0]) begin
                v_step = ({1'b0, v_step[127:1]}) ^ GHASH_R;
            end else begin
                v_step = {1'b0, v_step[127:1]};
            end
        end
    end

    //==========================================================================
    // 控制 FSM 与迭代计数器（ST_IDLE / ST_RUN，P3）
    //==========================================================================

    // 实现 ST_IDLE 与 ST_RUN 两态控制机及 4-bit 字节迭代计数器，完成 16 拍后输出 m_z 与 m_done
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            gh_state_ff <= ST_IDLE;
            cnt_ff      <= 4'd0;
            x_ff        <= 128'h0;
            v_ff        <= 128'h0;
            z_ff        <= 128'h0;
            m_z         <= 128'h0;
            m_done      <= 1'b0;
        end else if (s_sw_rst) begin
            gh_state_ff <= ST_IDLE;
            cnt_ff      <= 4'd0;
            x_ff        <= 128'h0;
            v_ff        <= 128'h0;
            z_ff        <= 128'h0;
            m_z         <= 128'h0;
            m_done      <= 1'b0;
        end else begin
            m_done <= 1'b0;
            case (gh_state_ff)
                ST_IDLE : begin
                    if (s_start) begin
                        gh_state_ff <= ST_RUN;
                        cnt_ff      <= 4'd0;
                        x_ff        <= s_x;
                        v_ff        <= s_h;
                        z_ff        <= 128'h0;
                    end
                end
                ST_RUN : begin
                    x_ff <= {x_ff[119:0], 8'h00};
                    v_ff <= v_step;
                    z_ff <= z_step;
                    if (cnt_ff == 4'd15) begin
                        gh_state_ff <= ST_IDLE;
                        cnt_ff      <= 4'd0;
                        m_z         <= z_step;
                        m_done      <= 1'b1;
                    end else begin
                        cnt_ff      <= cnt_ff + 4'd1;
                    end
                end
                default : begin
                    gh_state_ff <= ST_IDLE;
                    cnt_ff      <= 4'd0;
                end
            endcase // gh_state_ff
        end
    end

endmodule

`default_nettype wire
