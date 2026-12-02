`default_nettype none

module aes_core (
    input  wire         aes_hclk,   //! 工作时钟
    input  wire         rst_n,      //! 异步复位，低电平有效（同步释放）
    input  wire         s_sw_rst,   //! 同步软件复位（高有效）
    input  wire         s_keysize,  //! 密钥长度（0=128-bit，1=256-bit）
    input  wire         s_start,    //! 启动块运算或密钥派生脉冲
    input  wire [1:0]   s_op,       //! 操作类型（0=加密，1=派生，2=解密）
    input  wire [127:0] s_data_in,  //! 128-bit 输入数据块
    output reg  [127:0] m_data_out, //! 128-bit 输出数据块
    output reg          m_done,     //! 运算完成单周期脉冲
    output wire         m_busy,     //! 核心运算忙碌标志
    output wire         m_ke_init,  //! 初始化 aes_key_exp 脉冲
    output wire [1:0]   m_ke_mode,  //! aes_key_exp 工作模式
    output wire         m_ke_next,  //! 推进 aes_key_exp 下一轮脉冲
    output wire [3:0]   m_ke_round, //! 当前轮序号（0..14）
    input  wire [127:0] s_rkey      //! 来自 aes_key_exp 的当前轮密钥
);

    //==========================================================================
    // 正/逆 S-Box 查找表与 GF(2^8) xtime 辅助函数
    //==========================================================================

    // 定义正向 S-Box、逆向 S-Box 与 GF(2^8) 有限域乘数函数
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

    function [7:0] fn_inv_sbox;
        input [7:0] x;
        begin
            case (x)
                8'h00: fn_inv_sbox = 8'h52; 8'h01: fn_inv_sbox = 8'h09; 8'h02: fn_inv_sbox = 8'h6a; 8'h03: fn_inv_sbox = 8'hd5;
                8'h04: fn_inv_sbox = 8'h30; 8'h05: fn_inv_sbox = 8'h36; 8'h06: fn_inv_sbox = 8'ha5; 8'h07: fn_inv_sbox = 8'h38;
                8'h08: fn_inv_sbox = 8'hbf; 8'h09: fn_inv_sbox = 8'h40; 8'h0a: fn_inv_sbox = 8'ha3; 8'h0b: fn_inv_sbox = 8'h9e;
                8'h0c: fn_inv_sbox = 8'h81; 8'h0d: fn_inv_sbox = 8'hf3; 8'h0e: fn_inv_sbox = 8'hd7; 8'h0f: fn_inv_sbox = 8'hfb;
                8'h10: fn_inv_sbox = 8'h7c; 8'h11: fn_inv_sbox = 8'he3; 8'h12: fn_inv_sbox = 8'h39; 8'h13: fn_inv_sbox = 8'h82;
                8'h14: fn_inv_sbox = 8'h9b; 8'h15: fn_inv_sbox = 8'h2f; 8'h16: fn_inv_sbox = 8'hff; 8'h17: fn_inv_sbox = 8'h87;
                8'h18: fn_inv_sbox = 8'h34; 8'h19: fn_inv_sbox = 8'h8e; 8'h1a: fn_inv_sbox = 8'h43; 8'h1b: fn_inv_sbox = 8'h44;
                8'h1c: fn_inv_sbox = 8'hc4; 8'h1d: fn_inv_sbox = 8'hde; 8'h1e: fn_inv_sbox = 8'he9; 8'h1f: fn_inv_sbox = 8'hcb;
                8'h20: fn_inv_sbox = 8'h54; 8'h21: fn_inv_sbox = 8'h7b; 8'h22: fn_inv_sbox = 8'h94; 8'h23: fn_inv_sbox = 8'h32;
                8'h24: fn_inv_sbox = 8'ha6; 8'h25: fn_inv_sbox = 8'hc2; 8'h26: fn_inv_sbox = 8'h23; 8'h27: fn_inv_sbox = 8'h3d;
                8'h28: fn_inv_sbox = 8'hee; 8'h29: fn_inv_sbox = 8'h4c; 8'h2a: fn_inv_sbox = 8'h95; 8'h2b: fn_inv_sbox = 8'h0b;
                8'h2c: fn_inv_sbox = 8'h42; 8'h2d: fn_inv_sbox = 8'hfa; 8'h2e: fn_inv_sbox = 8'hc3; 8'h2f: fn_inv_sbox = 8'h4e;
                8'h30: fn_inv_sbox = 8'h08; 8'h31: fn_inv_sbox = 8'h2e; 8'h32: fn_inv_sbox = 8'ha1; 8'h33: fn_inv_sbox = 8'h66;
                8'h34: fn_inv_sbox = 8'h28; 8'h35: fn_inv_sbox = 8'hd9; 8'h36: fn_inv_sbox = 8'h24; 8'h37: fn_inv_sbox = 8'hb2;
                8'h38: fn_inv_sbox = 8'h76; 8'h39: fn_inv_sbox = 8'h5b; 8'h3a: fn_inv_sbox = 8'ha2; 8'h3b: fn_inv_sbox = 8'h49;
                8'h3c: fn_inv_sbox = 8'h6d; 8'h3d: fn_inv_sbox = 8'h8b; 8'h3e: fn_inv_sbox = 8'hd1; 8'h3f: fn_inv_sbox = 8'h25;
                8'h40: fn_inv_sbox = 8'h72; 8'h41: fn_inv_sbox = 8'hf8; 8'h42: fn_inv_sbox = 8'hf6; 8'h43: fn_inv_sbox = 8'h64;
                8'h44: fn_inv_sbox = 8'h86; 8'h45: fn_inv_sbox = 8'h68; 8'h46: fn_inv_sbox = 8'h98; 8'h47: fn_inv_sbox = 8'h16;
                8'h48: fn_inv_sbox = 8'hd4; 8'h49: fn_inv_sbox = 8'ha4; 8'h4a: fn_inv_sbox = 8'h5c; 8'h4b: fn_inv_sbox = 8'hcc;
                8'h4c: fn_inv_sbox = 8'h5d; 8'h4d: fn_inv_sbox = 8'h65; 8'h4e: fn_inv_sbox = 8'hb6; 8'h4f: fn_inv_sbox = 8'h92;
                8'h50: fn_inv_sbox = 8'h6c; 8'h51: fn_inv_sbox = 8'h70; 8'h52: fn_inv_sbox = 8'h48; 8'h53: fn_inv_sbox = 8'h50;
                8'h54: fn_inv_sbox = 8'hfd; 8'h55: fn_inv_sbox = 8'hed; 8'h56: fn_inv_sbox = 8'hb9; 8'h57: fn_inv_sbox = 8'hda;
                8'h58: fn_inv_sbox = 8'h5e; 8'h59: fn_inv_sbox = 8'h15; 8'h5a: fn_inv_sbox = 8'h46; 8'h5b: fn_inv_sbox = 8'h57;
                8'h5c: fn_inv_sbox = 8'ha7; 8'h5d: fn_inv_sbox = 8'h8d; 8'h5e: fn_inv_sbox = 8'h9d; 8'h5f: fn_inv_sbox = 8'h84;
                8'h60: fn_inv_sbox = 8'h90; 8'h61: fn_inv_sbox = 8'hd8; 8'h62: fn_inv_sbox = 8'hab; 8'h63: fn_inv_sbox = 8'h00;
                8'h64: fn_inv_sbox = 8'h8c; 8'h65: fn_inv_sbox = 8'hbc; 8'h66: fn_inv_sbox = 8'hd3; 8'h67: fn_inv_sbox = 8'h0a;
                8'h68: fn_inv_sbox = 8'hf7; 8'h69: fn_inv_sbox = 8'he4; 8'h6a: fn_inv_sbox = 8'h58; 8'h6b: fn_inv_sbox = 8'h05;
                8'h6c: fn_inv_sbox = 8'hb8; 8'h6d: fn_inv_sbox = 8'hb3; 8'h6e: fn_inv_sbox = 8'h45; 8'h6f: fn_inv_sbox = 8'h06;
                8'h70: fn_inv_sbox = 8'hd0; 8'h71: fn_inv_sbox = 8'h2c; 8'h72: fn_inv_sbox = 8'h1e; 8'h73: fn_inv_sbox = 8'h8f;
                8'h74: fn_inv_sbox = 8'hca; 8'h75: fn_inv_sbox = 8'h3f; 8'h76: fn_inv_sbox = 8'h0f; 8'h77: fn_inv_sbox = 8'h02;
                8'h78: fn_inv_sbox = 8'hc1; 8'h79: fn_inv_sbox = 8'haf; 8'h7a: fn_inv_sbox = 8'hbd; 8'h7b: fn_inv_sbox = 8'h03;
                8'h7c: fn_inv_sbox = 8'h01; 8'h7d: fn_inv_sbox = 8'h13; 8'h7e: fn_inv_sbox = 8'h8a; 8'h7f: fn_inv_sbox = 8'h6b;
                8'h80: fn_inv_sbox = 8'h3a; 8'h81: fn_inv_sbox = 8'h91; 8'h82: fn_inv_sbox = 8'h11; 8'h83: fn_inv_sbox = 8'h41;
                8'h84: fn_inv_sbox = 8'h4f; 8'h85: fn_inv_sbox = 8'h67; 8'h86: fn_inv_sbox = 8'hdc; 8'h87: fn_inv_sbox = 8'hea;
                8'h88: fn_inv_sbox = 8'h97; 8'h89: fn_inv_sbox = 8'hf2; 8'h8a: fn_inv_sbox = 8'hcf; 8'h8b: fn_inv_sbox = 8'hce;
                8'h8c: fn_inv_sbox = 8'hf0; 8'h8d: fn_inv_sbox = 8'hb4; 8'h8e: fn_inv_sbox = 8'he6; 8'h8f: fn_inv_sbox = 8'h73;
                8'h90: fn_inv_sbox = 8'h96; 8'h91: fn_inv_sbox = 8'hac; 8'h92: fn_inv_sbox = 8'h74; 8'h93: fn_inv_sbox = 8'h22;
                8'h94: fn_inv_sbox = 8'he7; 8'h95: fn_inv_sbox = 8'had; 8'h96: fn_inv_sbox = 8'h35; 8'h97: fn_inv_sbox = 8'h85;
                8'h98: fn_inv_sbox = 8'he2; 8'h99: fn_inv_sbox = 8'hf9; 8'h9a: fn_inv_sbox = 8'h37; 8'h9b: fn_inv_sbox = 8'he8;
                8'h9c: fn_inv_sbox = 8'h1c; 8'h9d: fn_inv_sbox = 8'h75; 8'h9e: fn_inv_sbox = 8'hdf; 8'h9f: fn_inv_sbox = 8'h6e;
                8'ha0: fn_inv_sbox = 8'h47; 8'ha1: fn_inv_sbox = 8'hf1; 8'ha2: fn_inv_sbox = 8'h1a; 8'ha3: fn_inv_sbox = 8'h71;
                8'ha4: fn_inv_sbox = 8'h1d; 8'ha5: fn_inv_sbox = 8'h29; 8'ha6: fn_inv_sbox = 8'hc5; 8'ha7: fn_inv_sbox = 8'h89;
                8'ha8: fn_inv_sbox = 8'h6f; 8'ha9: fn_inv_sbox = 8'hb7; 8'haa: fn_inv_sbox = 8'h62; 8'hab: fn_inv_sbox = 8'h0e;
                8'hac: fn_inv_sbox = 8'haa; 8'had: fn_inv_sbox = 8'h18; 8'hae: fn_inv_sbox = 8'hbe; 8'haf: fn_inv_sbox = 8'h1b;
                8'hb0: fn_inv_sbox = 8'hfc; 8'hb1: fn_inv_sbox = 8'h56; 8'hb2: fn_inv_sbox = 8'h3e; 8'hb3: fn_inv_sbox = 8'h4b;
                8'hb4: fn_inv_sbox = 8'hc6; 8'hb5: fn_inv_sbox = 8'hd2; 8'hb6: fn_inv_sbox = 8'h79; 8'hb7: fn_inv_sbox = 8'h20;
                8'hb8: fn_inv_sbox = 8'h9a; 8'hb9: fn_inv_sbox = 8'hdb; 8'hba: fn_inv_sbox = 8'hc0; 8'hbb: fn_inv_sbox = 8'hfe;
                8'hbc: fn_inv_sbox = 8'h78; 8'hbd: fn_inv_sbox = 8'hcd; 8'hbe: fn_inv_sbox = 8'h5a; 8'hbf: fn_inv_sbox = 8'hf4;
                8'hc0: fn_inv_sbox = 8'h1f; 8'hc1: fn_inv_sbox = 8'hdd; 8'hc2: fn_inv_sbox = 8'ha8; 8'hc3: fn_inv_sbox = 8'h33;
                8'hc4: fn_inv_sbox = 8'h88; 8'hc5: fn_inv_sbox = 8'h07; 8'hc6: fn_inv_sbox = 8'hc7; 8'hc7: fn_inv_sbox = 8'h31;
                8'hc8: fn_inv_sbox = 8'hb1; 8'hc9: fn_inv_sbox = 8'h12; 8'hca: fn_inv_sbox = 8'h10; 8'hcb: fn_inv_sbox = 8'h59;
                8'hcc: fn_inv_sbox = 8'h27; 8'hcd: fn_inv_sbox = 8'h80; 8'hce: fn_inv_sbox = 8'hec; 8'hcf: fn_inv_sbox = 8'h5f;
                8'hd0: fn_inv_sbox = 8'h60; 8'hd1: fn_inv_sbox = 8'h51; 8'hd2: fn_inv_sbox = 8'h7f; 8'hd3: fn_inv_sbox = 8'ha9;
                8'hd4: fn_inv_sbox = 8'h19; 8'hd5: fn_inv_sbox = 8'hb5; 8'hd6: fn_inv_sbox = 8'h4a; 8'hd7: fn_inv_sbox = 8'h0d;
                8'hd8: fn_inv_sbox = 8'h2d; 8'hd9: fn_inv_sbox = 8'he5; 8'hda: fn_inv_sbox = 8'h7a; 8'hdb: fn_inv_sbox = 8'h9f;
                8'hdc: fn_inv_sbox = 8'h93; 8'hdd: fn_inv_sbox = 8'hc9; 8'hde: fn_inv_sbox = 8'h9c; 8'hdf: fn_inv_sbox = 8'hef;
                8'he0: fn_inv_sbox = 8'ha0; 8'he1: fn_inv_sbox = 8'he0; 8'he2: fn_inv_sbox = 8'h3b; 8'he3: fn_inv_sbox = 8'h4d;
                8'he4: fn_inv_sbox = 8'hae; 8'he5: fn_inv_sbox = 8'h2a; 8'he6: fn_inv_sbox = 8'hf5; 8'he7: fn_inv_sbox = 8'hb0;
                8'he8: fn_inv_sbox = 8'hc8; 8'he9: fn_inv_sbox = 8'heb; 8'hea: fn_inv_sbox = 8'hbb; 8'heb: fn_inv_sbox = 8'h3c;
                8'hec: fn_inv_sbox = 8'h83; 8'hed: fn_inv_sbox = 8'h53; 8'hee: fn_inv_sbox = 8'h99; 8'hef: fn_inv_sbox = 8'h61;
                8'hf0: fn_inv_sbox = 8'h17; 8'hf1: fn_inv_sbox = 8'h2b; 8'hf2: fn_inv_sbox = 8'h04; 8'hf3: fn_inv_sbox = 8'h7e;
                8'hf4: fn_inv_sbox = 8'hba; 8'hf5: fn_inv_sbox = 8'h77; 8'hf6: fn_inv_sbox = 8'hd6; 8'hf7: fn_inv_sbox = 8'h26;
                8'hf8: fn_inv_sbox = 8'he1; 8'hf9: fn_inv_sbox = 8'h69; 8'hfa: fn_inv_sbox = 8'h14; 8'hfb: fn_inv_sbox = 8'h63;
                8'hfc: fn_inv_sbox = 8'h55; 8'hfd: fn_inv_sbox = 8'h21; 8'hfe: fn_inv_sbox = 8'h0c; 8'hff: fn_inv_sbox = 8'h7d;
                default: fn_inv_sbox = 8'h00;
            endcase // x
        end
    endfunction

    function [7:0] fn_xtime;
        input [7:0] b;
        begin
            fn_xtime = {b[6:0], 1'b0} ^ (b[7] ? 8'h1b : 8'h00);
        end
    endfunction

    function [31:0] fn_mix_col;
        input [31:0] col;
        reg [7:0] a0, a1, a2, a3;
        reg [7:0] tmp;
        begin
            a0         = col[31:24];
            a1         = col[23:16];
            a2         = col[15:8];
            a3         = col[7:0];
            tmp        = a0 ^ a1 ^ a2 ^ a3;
            fn_mix_col = { a0 ^ tmp ^ fn_xtime(a0 ^ a1)
                         , a1 ^ tmp ^ fn_xtime(a1 ^ a2)
                         , a2 ^ tmp ^ fn_xtime(a2 ^ a3)
                         , a3 ^ tmp ^ fn_xtime(a3 ^ a0)
                         };
        end
    endfunction

    function [31:0] fn_inv_mix_col;
        input [31:0] col;
        reg [7:0] a0, a1, a2, a3;
        reg [7:0] u, v;
        begin
            a0             = col[31:24];
            a1             = col[23:16];
            a2             = col[15:8];
            a3             = col[7:0];
            u              = fn_xtime(fn_xtime(a0 ^ a2));
            v              = fn_xtime(fn_xtime(a1 ^ a3));
            fn_inv_mix_col = fn_mix_col({a0 ^ u, a1 ^ v, a2 ^ u, a3 ^ v});
        end
    endfunction

    //==========================================================================
    // 组合逻辑：加密轮变换与标准逆向解密轮变换
    //==========================================================================

    localparam       ST_IDLE = 1'b0;
    localparam       ST_RUN  = 1'b1;
    localparam [1:0] OP_ENC  = 2'd0;
    localparam [1:0] OP_DRV  = 2'd1;
    localparam [1:0] OP_DEC  = 2'd2;

    reg         core_state_ff;
    reg [3:0]   round_ff;
    reg [1:0]   op_ff;
    reg [127:0] din_ff;
    reg [127:0] state_ff;

    wire [3:0]  max_round   = s_keysize ? 4'd14 : 4'd10;
    wire        is_last_rnd = (round_ff == max_round);

    // 加密 SubBytes + ShiftRows
    wire [127:0] sb_sr_state = { fn_sbox(state_ff[127:120]), fn_sbox(state_ff[87:80]),  fn_sbox(state_ff[47:40]),  fn_sbox(state_ff[7:0])
                               , fn_sbox(state_ff[95:88]),   fn_sbox(state_ff[55:48]),  fn_sbox(state_ff[15:8]),   fn_sbox(state_ff[103:96])
                               , fn_sbox(state_ff[63:56]),   fn_sbox(state_ff[23:16]),  fn_sbox(state_ff[111:104]),fn_sbox(state_ff[71:64])
                               , fn_sbox(state_ff[31:24]),   fn_sbox(state_ff[119:112]),fn_sbox(state_ff[79:72]),  fn_sbox(state_ff[39:32])
                               };

    wire [127:0] enc_mc_state = { fn_mix_col(sb_sr_state[127:96])
                                , fn_mix_col(sb_sr_state[95:64])
                                , fn_mix_col(sb_sr_state[63:32])
                                , fn_mix_col(sb_sr_state[31:0])
                                };

    wire [127:0] enc_next_state = (round_ff == 4'd0) ? (din_ff ^ s_rkey)
                                : is_last_rnd        ? (sb_sr_state ^ s_rkey)
                                                     : (enc_mc_state ^ s_rkey)
                                                     ;

    // 解密 InvShiftRows + InvSubBytes
    wire [127:0] isr_isb_state = { fn_inv_sbox(state_ff[127:120]), fn_inv_sbox(state_ff[23:16]),  fn_inv_sbox(state_ff[47:40]),  fn_inv_sbox(state_ff[71:64])
                                 , fn_inv_sbox(state_ff[95:88]),   fn_inv_sbox(state_ff[119:112]),fn_inv_sbox(state_ff[15:8]),   fn_inv_sbox(state_ff[39:32])
                                 , fn_inv_sbox(state_ff[63:56]),   fn_inv_sbox(state_ff[87:80]),  fn_inv_sbox(state_ff[111:104]),fn_inv_sbox(state_ff[7:0])
                                 , fn_inv_sbox(state_ff[31:24]),   fn_inv_sbox(state_ff[55:48]),  fn_inv_sbox(state_ff[79:72]),  fn_inv_sbox(state_ff[103:96])
                                 };

    wire [127:0] dec_ark_state = isr_isb_state ^ s_rkey;

    wire [127:0] dec_imc_state = { fn_inv_mix_col(dec_ark_state[127:96])
                                 , fn_inv_mix_col(dec_ark_state[95:64])
                                 , fn_inv_mix_col(dec_ark_state[63:32])
                                 , fn_inv_mix_col(dec_ark_state[31:0])
                                 };

    wire [127:0] dec_next_state = (round_ff == 4'd0) ? (din_ff ^ s_rkey)
                                : is_last_rnd        ? dec_ark_state
                                                     : dec_imc_state
                                                     ;

    wire [127:0] round_result = (op_ff == OP_DEC) ? dec_next_state : enc_next_state;

    //==========================================================================
    // 控制 FSM 与轮次计数器（ST_IDLE / ST_RUN，P3）
    //==========================================================================

    assign m_busy     = (core_state_ff == ST_RUN);
    assign m_ke_init  = (core_state_ff == ST_IDLE) && s_start && !s_sw_rst;
    assign m_ke_mode  = s_op;
    assign m_ke_next  = (core_state_ff == ST_RUN) && !is_last_rnd;
    assign m_ke_round = round_ff;

    // 实现 ST_IDLE 与 ST_RUN 两态控制机及 4-bit 轮次计数器，输出密钥扩展控制握手与完成脉冲
    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            core_state_ff <= ST_IDLE;
            round_ff      <= 4'd0;
            op_ff         <= OP_ENC;
            din_ff        <= 128'h0;
            state_ff      <= 128'h0;
            m_data_out    <= 128'h0;
            m_done        <= 1'b0;
        end else if (s_sw_rst) begin
            core_state_ff <= ST_IDLE;
            round_ff      <= 4'd0;
            op_ff         <= OP_ENC;
            din_ff        <= 128'h0;
            state_ff      <= 128'h0;
            m_data_out    <= 128'h0;
            m_done        <= 1'b0;
        end else begin
            m_done <= 1'b0;
            case (core_state_ff)
                ST_IDLE : begin
                    if (s_start) begin
                        core_state_ff <= ST_RUN;
                        round_ff      <= 4'd0;
                        op_ff         <= s_op;
                        din_ff        <= s_data_in;
                    end
                end
                ST_RUN : begin
                    if (op_ff != OP_DRV) begin
                        state_ff <= round_result;
                    end
                    if (is_last_rnd) begin
                        core_state_ff <= ST_IDLE;
                        round_ff      <= 4'd0;
                        m_done        <= 1'b1;
                        if (op_ff != OP_DRV) begin
                            m_data_out <= round_result;
                        end else begin
                            m_data_out <= 128'h0;
                        end
                    end else begin
                        round_ff <= round_ff + 4'd1;
                    end
                end
                default : begin
                    core_state_ff <= ST_IDLE;
                    round_ff      <= 4'd0;
                end
            endcase // core_state_ff
        end
    end

endmodule

`default_nettype wire
