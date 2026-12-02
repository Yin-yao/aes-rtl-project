`default_nettype none

module aes_key_exp (
    input  wire         aes_hclk,  //! 工作时钟
    input  wire         rst_n,     //! 异步复位，低电平有效（同步释放）
    input  wire         s_sw_rst,  //! 同步软件复位（高有效）
    input  wire         s_keysize, //! 密钥长度（0=128-bit，1=256-bit）
    input  wire [255:0] s_key,     //! 原始 256-bit 密钥
    input  wire         s_key_clr, //! 清除派生解密密钥脉冲
    input  wire         s_init,    //! 初始化轮密钥扩展状态脉冲
    input  wire [1:0]   s_mode,    //! 扩展模式（0=正向，1=派生，2=逆向）
    input  wire         s_next,    //! 推进至下一轮密钥脉冲
    input  wire [3:0]   s_round,   //! 当前轮序号（0..14）
    output wire [127:0] m_rkey     //! 当前轮 128-bit 轮密钥
);

    //==========================================================================
    // 正向 S-Box LUT 与 Rcon 常量辅助逻辑
    //==========================================================================

    // 实现 4 字节并行正向 SubWord 与 FIPS 197 Rcon 轮常量查找函数
    function [7:0] fn_sbox;
        input [7:0] x;
        begin
            case (x)
                8'h00: fn_sbox = 8'h63; 8'h01: fn_sbox = 8'h7c; 8'h02: fn_sbox = 8'h77; 8'h03: fn_sbox = 8'h7b;
                8'h04: fn_sbox = 8'hf2; 8'h05: fn_sbox = 8'h6b; 8'h06: fn_sbox = 8'h6f; 8'h07: fn_sbox = 8'hc5;
                8'h08: fn_sbox = 8'h30; 8'h09: fn_sbox = 8'h01; 8'h0a: fn_sbox = 8'h67; 8'h0b: fn_sbox = 8'h2b;
                8'h0c: fn_sbox = 8'hfe; 8'h0d: fn_sbox = 8'hd7; 8'h0e: fn_sbox = 8'hab; 8'h0f: fn_sbox = 8'h76;
                8'h10: fn_sbox = 8'hca; 8'h11: fn_sbox = 8'h82; 8'h12: fn_sbox = 8'hc9; 8'h13: fn_sbox = 8'h7d;
                8'h14: fn_sbox = 8'hfa; 8'h15: fn_sbox = 8'h59; 8'h16: fn_sbox = 8'h47; 8'h17: fn_sbox = 8'hf0;
                8'h18: fn_sbox = 8'had; 8'h19: fn_sbox = 8'hd4; 8'h1a: fn_sbox = 8'ha2; 8'h1b: fn_sbox = 8'haf;
                8'h1c: fn_sbox = 8'h9c; 8'h1d: fn_sbox = 8'ha4; 8'h1e: fn_sbox = 8'h72; 8'h1f: fn_sbox = 8'hc0;
                8'h20: fn_sbox = 8'hb7; 8'h21: fn_sbox = 8'hfd; 8'h22: fn_sbox = 8'h93; 8'h23: fn_sbox = 8'h26;
                8'h24: fn_sbox = 8'h36; 8'h25: fn_sbox = 8'h3f; 8'h26: fn_sbox = 8'hf7; 8'h27: fn_sbox = 8'hcc;
                8'h28: fn_sbox = 8'h34; 8'h29: fn_sbox = 8'ha5; 8'h2a: fn_sbox = 8'he5; 8'h2b: fn_sbox = 8'hf1;
                8'h2c: fn_sbox = 8'h71; 8'h2d: fn_sbox = 8'hd8; 8'h2e: fn_sbox = 8'h31; 8'h2f: fn_sbox = 8'h15;
                8'h30: fn_sbox = 8'h04; 8'h31: fn_sbox = 8'hc7; 8'h32: fn_sbox = 8'h23; 8'h33: fn_sbox = 8'hc3;
                8'h34: fn_sbox = 8'h18; 8'h35: fn_sbox = 8'h96; 8'h36: fn_sbox = 8'h05; 8'h37: fn_sbox = 8'h9a;
                8'h38: fn_sbox = 8'h07; 8'h39: fn_sbox = 8'h12; 8'h3a: fn_sbox = 8'h80; 8'h3b: fn_sbox = 8'he2;
                8'h3c: fn_sbox = 8'heb; 8'h3d: fn_sbox = 8'h27; 8'h3e: fn_sbox = 8'hb2; 8'h3f: fn_sbox = 8'h75;
                8'h40: fn_sbox = 8'h09; 8'h41: fn_sbox = 8'h83; 8'h42: fn_sbox = 8'h2c; 8'h43: fn_sbox = 8'h1a;
                8'h44: fn_sbox = 8'h1b; 8'h45: fn_sbox = 8'h6e; 8'h46: fn_sbox = 8'h5a; 8'h47: fn_sbox = 8'ha0;
                8'h48: fn_sbox = 8'h52; 8'h49: fn_sbox = 8'h3b; 8'h4a: fn_sbox = 8'hd6; 8'h4b: fn_sbox = 8'hb3;
                8'h4c: fn_sbox = 8'h29; 8'h4d: fn_sbox = 8'he3; 8'h4e: fn_sbox = 8'h2f; 8'h4f: fn_sbox = 8'h84;
                8'h50: fn_sbox = 8'h53; 8'h51: fn_sbox = 8'hd1; 8'h52: fn_sbox = 8'h00; 8'h53: fn_sbox = 8'hed;
                8'h54: fn_sbox = 8'h20; 8'h55: fn_sbox = 8'hfc; 8'h56: fn_sbox = 8'hb1; 8'h57: fn_sbox = 8'h5b;
                8'h58: fn_sbox = 8'h6a; 8'h59: fn_sbox = 8'hcb; 8'h5a: fn_sbox = 8'hbe; 8'h5b: fn_sbox = 8'h39;
                8'h5c: fn_sbox = 8'h4a; 8'h5d: fn_sbox = 8'h4c; 8'h5e: fn_sbox = 8'h58; 8'h5f: fn_sbox = 8'hcf;
                8'h60: fn_sbox = 8'hd0; 8'h61: fn_sbox = 8'hef; 8'h62: fn_sbox = 8'haa; 8'h63: fn_sbox = 8'hfb;
                8'h64: fn_sbox = 8'h43; 8'h65: fn_sbox = 8'h4d; 8'h66: fn_sbox = 8'h33; 8'h67: fn_sbox = 8'h85;
                8'h68: fn_sbox = 8'h45; 8'h69: fn_sbox = 8'hf9; 8'h6a: fn_sbox = 8'h02; 8'h6b: fn_sbox = 8'h7f;
                8'h6c: fn_sbox = 8'h50; 8'h6d: fn_sbox = 8'h3c; 8'h6e: fn_sbox = 8'h9f; 8'h6f: fn_sbox = 8'ha8;
                8'h70: fn_sbox = 8'h51; 8'h71: fn_sbox = 8'ha3; 8'h72: fn_sbox = 8'h40; 8'h73: fn_sbox = 8'h8f;
                8'h74: fn_sbox = 8'h92; 8'h75: fn_sbox = 8'h9d; 8'h76: fn_sbox = 8'h38; 8'h77: fn_sbox = 8'hf5;
                8'h78: fn_sbox = 8'hbc; 8'h79: fn_sbox = 8'hb6; 8'h7a: fn_sbox = 8'hda; 8'h7b: fn_sbox = 8'h21;
                8'h7c: fn_sbox = 8'h10; 8'h7d: fn_sbox = 8'hff; 8'h7e: fn_sbox = 8'hf3; 8'h7f: fn_sbox = 8'hd2;
                8'h80: fn_sbox = 8'hcd; 8'h81: fn_sbox = 8'h0c; 8'h82: fn_sbox = 8'h13; 8'h83: fn_sbox = 8'hec;
                8'h84: fn_sbox = 8'h5f; 8'h85: fn_sbox = 8'h97; 8'h86: fn_sbox = 8'h44; 8'h87: fn_sbox = 8'h17;
                8'h88: fn_sbox = 8'hc4; 8'h89: fn_sbox = 8'ha7; 8'h8a: fn_sbox = 8'h7e; 8'h8b: fn_sbox = 8'h3d;
                8'h8c: fn_sbox = 8'h64; 8'h8d: fn_sbox = 8'h5d; 8'h8e: fn_sbox = 8'h19; 8'h8f: fn_sbox = 8'h73;
                8'h90: fn_sbox = 8'h60; 8'h91: fn_sbox = 8'h81; 8'h92: fn_sbox = 8'h4f; 8'h93: fn_sbox = 8'hdc;
                8'h94: fn_sbox = 8'h22; 8'h95: fn_sbox = 8'h2a; 8'h96: fn_sbox = 8'h90; 8'h97: fn_sbox = 8'h88;
                8'h98: fn_sbox = 8'h46; 8'h99: fn_sbox = 8'hee; 8'h9a: fn_sbox = 8'hb8; 8'h9b: fn_sbox = 8'h14;
                8'h9c: fn_sbox = 8'hde; 8'h9d: fn_sbox = 8'h5e; 8'h9e: fn_sbox = 8'h0b; 8'h9f: fn_sbox = 8'hdb;
                8'ha0: fn_sbox = 8'he0; 8'ha1: fn_sbox = 8'h32; 8'ha2: fn_sbox = 8'h3a; 8'ha3: fn_sbox = 8'h0a;
                8'ha4: fn_sbox = 8'h49; 8'ha5: fn_sbox = 8'h06; 8'ha6: fn_sbox = 8'h24; 8'ha7: fn_sbox = 8'h5c;
                8'ha8: fn_sbox = 8'hc2; 8'ha9: fn_sbox = 8'hd3; 8'haa: fn_sbox = 8'hac; 8'hab: fn_sbox = 8'h62;
                8'hac: fn_sbox = 8'h91; 8'had: fn_sbox = 8'h95; 8'hae: fn_sbox = 8'he4; 8'haf: fn_sbox = 8'h79;
                8'hb0: fn_sbox = 8'he7; 8'hb1: fn_sbox = 8'hc8; 8'hb2: fn_sbox = 8'h37; 8'hb3: fn_sbox = 8'h6d;
                8'hb4: fn_sbox = 8'h8d; 8'hb5: fn_sbox = 8'hd5; 8'hb6: fn_sbox = 8'h4e; 8'hb7: fn_sbox = 8'ha9;
                8'hb8: fn_sbox = 8'h6c; 8'hb9: fn_sbox = 8'h56; 8'hba: fn_sbox = 8'hf4; 8'hbb: fn_sbox = 8'hea;
                8'hbc: fn_sbox = 8'h65; 8'hbd: fn_sbox = 8'h7a; 8'hbe: fn_sbox = 8'hae; 8'hbf: fn_sbox = 8'h08;
                8'hc0: fn_sbox = 8'hba; 8'hc1: fn_sbox = 8'h78; 8'hc2: fn_sbox = 8'h25; 8'hc3: fn_sbox = 8'h2e;
                8'hc4: fn_sbox = 8'h1c; 8'hc5: fn_sbox = 8'ha6; 8'hc6: fn_sbox = 8'hb4; 8'hc7: fn_sbox = 8'hc6;
                8'hc8: fn_sbox = 8'he8; 8'hc9: fn_sbox = 8'hdd; 8'hca: fn_sbox = 8'h74; 8'hcb: fn_sbox = 8'h1f;
                8'hcc: fn_sbox = 8'h4b; 8'hcd: fn_sbox = 8'hbd; 8'hce: fn_sbox = 8'h8b; 8'hcf: fn_sbox = 8'h8a;
                8'hd0: fn_sbox = 8'h70; 8'hd1: fn_sbox = 8'h3e; 8'hd2: fn_sbox = 8'hb5; 8'hd3: fn_sbox = 8'h66;
                8'hd4: fn_sbox = 8'h48; 8'hd5: fn_sbox = 8'h03; 8'hd6: fn_sbox = 8'hf6; 8'hd7: fn_sbox = 8'h0e;
                8'hd8: fn_sbox = 8'h61; 8'hd9: fn_sbox = 8'h35; 8'hda: fn_sbox = 8'h57; 8'hdb: fn_sbox = 8'hb9;
                8'hdc: fn_sbox = 8'h86; 8'hdd: fn_sbox = 8'hc1; 8'hde: fn_sbox = 8'h1d; 8'hdf: fn_sbox = 8'h9e;
                8'he0: fn_sbox = 8'he1; 8'he1: fn_sbox = 8'hf8; 8'he2: fn_sbox = 8'h98; 8'he3: fn_sbox = 8'h11;
                8'he4: fn_sbox = 8'h69; 8'he5: fn_sbox = 8'hd9; 8'he6: fn_sbox = 8'h8e; 8'he7: fn_sbox = 8'h94;
                8'he8: fn_sbox = 8'h9b; 8'he9: fn_sbox = 8'h1e; 8'hea: fn_sbox = 8'h87; 8'heb: fn_sbox = 8'he9;
                8'hec: fn_sbox = 8'hce; 8'hed: fn_sbox = 8'h55; 8'hee: fn_sbox = 8'h28; 8'hef: fn_sbox = 8'hdf;
                8'hf0: fn_sbox = 8'h8c; 8'hf1: fn_sbox = 8'ha1; 8'hf2: fn_sbox = 8'h89; 8'hf3: fn_sbox = 8'h0d;
                8'hf4: fn_sbox = 8'hbf; 8'hf5: fn_sbox = 8'he6; 8'hf6: fn_sbox = 8'h42; 8'hf7: fn_sbox = 8'h68;
                8'hf8: fn_sbox = 8'h41; 8'hf9: fn_sbox = 8'h99; 8'hfa: fn_sbox = 8'h2d; 8'hfb: fn_sbox = 8'h0f;
                8'hfc: fn_sbox = 8'hb0; 8'hfd: fn_sbox = 8'h54; 8'hfe: fn_sbox = 8'hbb; 8'hff: fn_sbox = 8'h16;
                default: fn_sbox = 8'h00;
            endcase // x
        end
    endfunction

    function [31:0] fn_subword;
        input [31:0] w;
        begin
            fn_subword = { fn_sbox(w[31:24])
                         , fn_sbox(w[23:16])
                         , fn_sbox(w[15:8])
                         , fn_sbox(w[7:0])
                         };
        end
    endfunction

    function [7:0] fn_rcon;
        input [3:0] idx;
        begin
            case (idx)
                4'd0:    fn_rcon = 8'h01;
                4'd1:    fn_rcon = 8'h02;
                4'd2:    fn_rcon = 8'h04;
                4'd3:    fn_rcon = 8'h08;
                4'd4:    fn_rcon = 8'h10;
                4'd5:    fn_rcon = 8'h20;
                4'd6:    fn_rcon = 8'h40;
                4'd7:    fn_rcon = 8'h80;
                4'd8:    fn_rcon = 8'h1b;
                4'd9:    fn_rcon = 8'h36;
                default: fn_rcon = 8'h00;
            endcase // idx
        end
    endfunction

    //==========================================================================
    // 组合逻辑：AES-128 / AES-256 正向与逆向单步扩展计算
    //==========================================================================

    localparam [1:0] MODE_FWD = 2'd0;
    localparam [1:0] MODE_DRV = 2'd1;
    localparam [1:0] MODE_INV = 2'd2;

    reg [255:0] cur_key_ff;
    reg [255:0] dec_key_ff;
    reg [1:0]   mode_ff;

    wire [31:0] hi_w0 = cur_key_ff[255:224];
    wire [31:0] hi_w1 = cur_key_ff[223:192];
    wire [31:0] hi_w2 = cur_key_ff[191:160];
    wire [31:0] hi_w3 = cur_key_ff[159:128];

    wire [31:0] lo_w0 = cur_key_ff[127:96];
    wire [31:0] lo_w1 = cur_key_ff[95:64];
    wire [31:0] lo_w2 = cur_key_ff[63:32];
    wire [31:0] lo_w3 = cur_key_ff[31:0];

    reg [255:0] next_cur_key;

    reg [31:0] g_in;
    reg [31:0] g_out;
    reg [3:0]  rcon_idx;
    reg [31:0] nw0;
    reg [31:0] nw1;
    reg [31:0] nw2;
    reg [31:0] nw3;
    reg [31:0] pw0;
    reg [31:0] pw1;
    reg [31:0] pw2;
    reg [31:0] pw3;

    // 计算 AES-128 与 AES-256 正向递推及逆向倒推的下一组 4 字密钥
    always @* begin
        next_cur_key = cur_key_ff;
        g_in         = 32'h0;
        g_out        = 32'h0;
        rcon_idx     = 4'd0;
        nw0          = 32'h0;
        nw1          = 32'h0;
        nw2          = 32'h0;
        nw3          = 32'h0;
        pw0          = 32'h0;
        pw1          = 32'h0;
        pw2          = 32'h0;
        pw3          = 32'h0;

        if (!s_keysize) begin
            if (mode_ff == MODE_INV) begin
                pw3          = lo_w3 ^ lo_w2;
                pw2          = lo_w2 ^ lo_w1;
                pw1          = lo_w1 ^ lo_w0;
                rcon_idx     = 4'd9 - s_round;
                g_in         = {pw3[23:0], pw3[31:24]};
                g_out        = fn_subword(g_in) ^ {fn_rcon(rcon_idx), 24'h0};
                pw0          = lo_w0 ^ g_out;
                next_cur_key = {128'h0, pw0, pw1, pw2, pw3};
            end else begin
                rcon_idx     = s_round;
                g_in         = {lo_w3[23:0], lo_w3[31:24]};
                g_out        = fn_subword(g_in) ^ {fn_rcon(rcon_idx), 24'h0};
                nw0          = lo_w0 ^ g_out;
                nw1          = lo_w1 ^ nw0;
                nw2          = lo_w2 ^ nw1;
                nw3          = lo_w3 ^ nw2;
                next_cur_key = {128'h0, nw0, nw1, nw2, nw3};
            end
        end else begin
            if (s_round == 4'd0) begin
                next_cur_key = cur_key_ff;
            end else if (mode_ff == MODE_INV) begin
                pw3 = lo_w3 ^ lo_w2;
                pw2 = lo_w2 ^ lo_w1;
                pw1 = lo_w1 ^ lo_w0;
                if (s_round[0]) begin
                    rcon_idx = 4'd6 - ((s_round - 4'd1) >> 1);
                    g_in     = {hi_w3[23:0], hi_w3[31:24]};
                    g_out    = fn_subword(g_in) ^ {fn_rcon(rcon_idx), 24'h0};
                end else begin
                    g_out    = fn_subword(hi_w3);
                end
                pw0          = lo_w0 ^ g_out;
                next_cur_key = {pw0, pw1, pw2, pw3, cur_key_ff[255:128]};
            end else begin
                if (s_round[0]) begin
                    rcon_idx = (s_round - 4'd1) >> 1;
                    g_in     = {lo_w3[23:0], lo_w3[31:24]};
                    g_out    = fn_subword(g_in) ^ {fn_rcon(rcon_idx), 24'h0};
                end else begin
                    g_out    = fn_subword(lo_w3);
                end
                nw0          = hi_w0 ^ g_out;
                nw1          = hi_w1 ^ nw0;
                nw2          = hi_w2 ^ nw1;
                nw3          = hi_w3 ^ nw2;
                next_cur_key = {cur_key_ff[127:0], nw0, nw1, nw2, nw3};
            end
        end
    end

    //==========================================================================
    // 时序逻辑：滑窗寄存器 cur_key_ff 与派生末轮密钥 dec_key_ff
    //==========================================================================

    // 在 s_init 与 s_next 下更新 cur_key_ff，在密钥派生末轮锁存 dec_key_ff，并在 s_sw_rst 或 s_key_clr 时清零
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            cur_key_ff <= 256'h0;
            dec_key_ff <= 256'h0;
            mode_ff    <= MODE_FWD;
        end else if (s_sw_rst || s_key_clr) begin
            cur_key_ff <= 256'h0;
            dec_key_ff <= 256'h0;
            mode_ff    <= MODE_FWD;
        end else if (s_init) begin
            mode_ff <= s_mode;
            if (s_mode == MODE_INV) begin
                cur_key_ff <= s_keysize ? dec_key_ff : {128'h0, dec_key_ff[127:0]};
            end else begin
                cur_key_ff <= s_keysize ? s_key : {128'h0, s_key[127:0]};
            end
        end else if (s_next) begin
            cur_key_ff <= next_cur_key;
            if (mode_ff == MODE_DRV) begin
                if ((!s_keysize && (s_round == 4'd9)) || (s_keysize && (s_round == 4'd13))) begin
                    dec_key_ff <= next_cur_key;
                end
            end
        end
    end

    //==========================================================================
    // 轮密钥输出多路选择
    //==========================================================================

    // 根据 s_keysize、mode_ff 与 s_round 从 cur_key_ff 选择输出当前轮 128-bit m_rkey
    assign m_rkey = (!s_keysize)           ? cur_key_ff[127:0]
                  : (mode_ff == MODE_INV)  ? ((s_round == 4'd0) ? cur_key_ff[127:0] : cur_key_ff[255:128])
                                           : ((s_round == 4'd0) ? cur_key_ff[255:128] : cur_key_ff[127:0])
                                           ;

endmodule

`default_nettype wire
