`timescale 1ns/1ps

module aes_key_exp_verify_tb;
    reg          aes_hclk;
    reg          rst_n;
    reg          s_sw_rst;
    reg          s_keysize;
    reg  [255:0] s_key;
    reg          s_key_clr;
    reg          s_init;
    reg  [1:0]   s_mode;
    reg          s_next;
    reg  [3:0]   s_round;
    wire [127:0] m_rkey;

    localparam [1:0] MODE_FWD = 2'd0;
    localparam [1:0] MODE_DRV = 2'd1;
    localparam [1:0] MODE_INV = 2'd2;

    integer err_cnt;
    integer check_cnt;

    aes_key_exp u_dut (
        .aes_hclk  (aes_hclk),
        .rst_n     (rst_n),
        .s_sw_rst  (s_sw_rst),
        .s_keysize (s_keysize),
        .s_key     (s_key),
        .s_key_clr (s_key_clr),
        .s_init    (s_init),
        .s_mode    (s_mode),
        .s_next    (s_next),
        .s_round   (s_round),
        .m_rkey    (m_rkey)
    );

    initial aes_hclk = 1'b0;
    always #5 aes_hclk = ~aes_hclk;

    // -------------------------------------------------------------------------
    // 独立黄金参考模型（用于 20 组随机与边界向量的逐轮参考生成）
    // -------------------------------------------------------------------------
    function automatic [7:0] ref_sbox(input [7:0] x);
        begin
            case (x)
                8'h00: ref_sbox = 8'h63; 8'h01: ref_sbox = 8'h7c; 8'h02: ref_sbox = 8'h77; 8'h03: ref_sbox = 8'h7b;
                8'h04: ref_sbox = 8'hf2; 8'h05: ref_sbox = 8'h6b; 8'h06: ref_sbox = 8'h6f; 8'h07: ref_sbox = 8'hc5;
                8'h08: ref_sbox = 8'h30; 8'h09: ref_sbox = 8'h01; 8'h0a: ref_sbox = 8'h67; 8'h0b: ref_sbox = 8'h2b;
                8'h0c: ref_sbox = 8'hfe; 8'h0d: ref_sbox = 8'hd7; 8'h0e: ref_sbox = 8'hab; 8'h0f: ref_sbox = 8'h76;
                8'h10: ref_sbox = 8'hca; 8'h11: ref_sbox = 8'h82; 8'h12: ref_sbox = 8'hc9; 8'h13: ref_sbox = 8'h7d;
                8'h14: ref_sbox = 8'hfa; 8'h15: ref_sbox = 8'h59; 8'h16: ref_sbox = 8'h47; 8'h17: ref_sbox = 8'hf0;
                8'h18: ref_sbox = 8'had; 8'h19: ref_sbox = 8'hd4; 8'h1a: ref_sbox = 8'ha2; 8'h1b: ref_sbox = 8'haf;
                8'h1c: ref_sbox = 8'h9c; 8'h1d: ref_sbox = 8'ha4; 8'h1e: ref_sbox = 8'h72; 8'h1f: ref_sbox = 8'hc0;
                8'h20: ref_sbox = 8'hb7; 8'h21: ref_sbox = 8'hfd; 8'h22: ref_sbox = 8'h93; 8'h23: ref_sbox = 8'h26;
                8'h24: ref_sbox = 8'h36; 8'h25: ref_sbox = 8'h3f; 8'h26: ref_sbox = 8'hf7; 8'h27: ref_sbox = 8'hcc;
                8'h28: ref_sbox = 8'h34; 8'h29: ref_sbox = 8'ha5; 8'h2a: ref_sbox = 8'he5; 8'h2b: ref_sbox = 8'hf1;
                8'h2c: ref_sbox = 8'h71; 8'h2d: ref_sbox = 8'hd8; 8'h2e: ref_sbox = 8'h31; 8'h2f: ref_sbox = 8'h15;
                8'h30: ref_sbox = 8'h04; 8'h31: ref_sbox = 8'hc7; 8'h32: ref_sbox = 8'h23; 8'h33: ref_sbox = 8'hc3;
                8'h34: ref_sbox = 8'h18; 8'h35: ref_sbox = 8'h96; 8'h36: ref_sbox = 8'h05; 8'h37: ref_sbox = 8'h9a;
                8'h38: ref_sbox = 8'h07; 8'h39: ref_sbox = 8'h12; 8'h3a: ref_sbox = 8'h80; 8'h3b: ref_sbox = 8'he2;
                8'h3c: ref_sbox = 8'heb; 8'h3d: ref_sbox = 8'h27; 8'h3e: ref_sbox = 8'hb2; 8'h3f: ref_sbox = 8'h75;
                8'h40: ref_sbox = 8'h09; 8'h41: ref_sbox = 8'h83; 8'h42: ref_sbox = 8'h2c; 8'h43: ref_sbox = 8'h1a;
                8'h44: ref_sbox = 8'h1b; 8'h45: ref_sbox = 8'h6e; 8'h46: ref_sbox = 8'h5a; 8'h47: ref_sbox = 8'ha0;
                8'h48: ref_sbox = 8'h52; 8'h49: ref_sbox = 8'h3b; 8'h4a: ref_sbox = 8'hd6; 8'h4b: ref_sbox = 8'hb3;
                8'h4c: ref_sbox = 8'h29; 8'h4d: ref_sbox = 8'he3; 8'h4e: ref_sbox = 8'h2f; 8'h4f: ref_sbox = 8'h84;
                8'h50: ref_sbox = 8'h53; 8'h51: ref_sbox = 8'hd1; 8'h52: ref_sbox = 8'h00; 8'h53: ref_sbox = 8'hed;
                8'h54: ref_sbox = 8'h20; 8'h55: ref_sbox = 8'hfc; 8'h56: ref_sbox = 8'hb1; 8'h57: ref_sbox = 8'h5b;
                8'h58: ref_sbox = 8'h6a; 8'h59: ref_sbox = 8'hcb; 8'h5a: ref_sbox = 8'hbe; 8'h5b: ref_sbox = 8'h39;
                8'h5c: ref_sbox = 8'h4a; 8'h5d: ref_sbox = 8'h4c; 8'h5e: ref_sbox = 8'h58; 8'h5f: ref_sbox = 8'hcf;
                8'h60: ref_sbox = 8'hd0; 8'h61: ref_sbox = 8'hef; 8'h62: ref_sbox = 8'haa; 8'h63: ref_sbox = 8'hfb;
                8'h64: ref_sbox = 8'h43; 8'h65: ref_sbox = 8'h4d; 8'h66: ref_sbox = 8'h33; 8'h67: ref_sbox = 8'h85;
                8'h68: ref_sbox = 8'h45; 8'h69: ref_sbox = 8'hf9; 8'h6a: ref_sbox = 8'h02; 8'h6b: ref_sbox = 8'h7f;
                8'h6c: ref_sbox = 8'h50; 8'h6d: ref_sbox = 8'h3c; 8'h6e: ref_sbox = 8'h9f; 8'h6f: ref_sbox = 8'ha8;
                8'h70: ref_sbox = 8'h51; 8'h71: ref_sbox = 8'ha3; 8'h72: ref_sbox = 8'h40; 8'h73: ref_sbox = 8'h8f;
                8'h74: ref_sbox = 8'h92; 8'h75: ref_sbox = 8'h9d; 8'h76: ref_sbox = 8'h38; 8'h77: ref_sbox = 8'hf5;
                8'h78: ref_sbox = 8'hbc; 8'h79: ref_sbox = 8'hb6; 8'h7a: ref_sbox = 8'hda; 8'h7b: ref_sbox = 8'h21;
                8'h7c: ref_sbox = 8'h10; 8'h7d: ref_sbox = 8'hff; 8'h7e: ref_sbox = 8'hf3; 8'h7f: ref_sbox = 8'hd2;
                8'h80: ref_sbox = 8'hcd; 8'h81: ref_sbox = 8'h0c; 8'h82: ref_sbox = 8'h13; 8'h83: ref_sbox = 8'hec;
                8'h84: ref_sbox = 8'h5f; 8'h85: ref_sbox = 8'h97; 8'h86: ref_sbox = 8'h44; 8'h87: ref_sbox = 8'h17;
                8'h88: ref_sbox = 8'hc4; 8'h89: ref_sbox = 8'ha7; 8'h8a: ref_sbox = 8'h7e; 8'h8b: ref_sbox = 8'h3d;
                8'h8c: ref_sbox = 8'h64; 8'h8d: ref_sbox = 8'h5d; 8'h8e: ref_sbox = 8'h19; 8'h8f: ref_sbox = 8'h73;
                8'h90: ref_sbox = 8'h60; 8'h91: ref_sbox = 8'h81; 8'h92: ref_sbox = 8'h4f; 8'h93: ref_sbox = 8'hdc;
                8'h94: ref_sbox = 8'h22; 8'h95: ref_sbox = 8'h2a; 8'h96: ref_sbox = 8'h90; 8'h97: ref_sbox = 8'h88;
                8'h98: ref_sbox = 8'h46; 8'h99: ref_sbox = 8'hee; 8'h9a: ref_sbox = 8'hb8; 8'h9b: ref_sbox = 8'h14;
                8'h9c: ref_sbox = 8'hde; 8'h9d: ref_sbox = 8'h5e; 8'h9e: ref_sbox = 8'h0b; 8'h9f: ref_sbox = 8'hdb;
                8'ha0: ref_sbox = 8'he0; 8'ha1: ref_sbox = 8'h32; 8'ha2: ref_sbox = 8'h3a; 8'ha3: ref_sbox = 8'h0a;
                8'ha4: ref_sbox = 8'h49; 8'ha5: ref_sbox = 8'h06; 8'ha6: ref_sbox = 8'h24; 8'ha7: ref_sbox = 8'h5c;
                8'ha8: ref_sbox = 8'hc2; 8'ha9: ref_sbox = 8'hd3; 8'haa: ref_sbox = 8'hac; 8'hab: ref_sbox = 8'h62;
                8'hac: ref_sbox = 8'h91; 8'had: ref_sbox = 8'h95; 8'hae: ref_sbox = 8'he4; 8'haf: ref_sbox = 8'h79;
                8'hb0: ref_sbox = 8'he7; 8'hb1: ref_sbox = 8'hc8; 8'hb2: ref_sbox = 8'h37; 8'hb3: ref_sbox = 8'h6d;
                8'hb4: ref_sbox = 8'h8d; 8'hb5: ref_sbox = 8'hd5; 8'hb6: ref_sbox = 8'h4e; 8'hb7: ref_sbox = 8'ha9;
                8'hb8: ref_sbox = 8'h6c; 8'hb9: ref_sbox = 8'h56; 8'hba: ref_sbox = 8'hf4; 8'hbb: ref_sbox = 8'hea;
                8'hbc: ref_sbox = 8'h65; 8'hbd: ref_sbox = 8'h7a; 8'hbe: ref_sbox = 8'hae; 8'hbf: ref_sbox = 8'h08;
                8'hc0: ref_sbox = 8'hba; 8'hc1: ref_sbox = 8'h78; 8'hc2: ref_sbox = 8'h25; 8'hc3: ref_sbox = 8'h2e;
                8'hc4: ref_sbox = 8'h1c; 8'hc5: ref_sbox = 8'ha6; 8'hc6: ref_sbox = 8'hb4; 8'hc7: ref_sbox = 8'hc6;
                8'hc8: ref_sbox = 8'he8; 8'hc9: ref_sbox = 8'hdd; 8'hca: ref_sbox = 8'h74; 8'hcb: ref_sbox = 8'h1f;
                8'hcc: ref_sbox = 8'h4b; 8'hcd: ref_sbox = 8'hbd; 8'hce: ref_sbox = 8'h8b; 8'hcf: ref_sbox = 8'h8a;
                8'hd0: ref_sbox = 8'h70; 8'hd1: ref_sbox = 8'h3e; 8'hd2: ref_sbox = 8'hb5; 8'hd3: ref_sbox = 8'h66;
                8'hd4: ref_sbox = 8'h48; 8'hd5: ref_sbox = 8'h03; 8'hd6: ref_sbox = 8'hf6; 8'hd7: ref_sbox = 8'h0e;
                8'hd8: ref_sbox = 8'h61; 8'hd9: ref_sbox = 8'h35; 8'hda: ref_sbox = 8'h57; 8'hdb: ref_sbox = 8'hb9;
                8'hdc: ref_sbox = 8'h86; 8'hdd: ref_sbox = 8'hc1; 8'hde: ref_sbox = 8'h1d; 8'hdf: ref_sbox = 8'h9e;
                8'he0: ref_sbox = 8'he1; 8'he1: ref_sbox = 8'hf8; 8'he2: ref_sbox = 8'h98; 8'he3: ref_sbox = 8'h11;
                8'he4: ref_sbox = 8'h69; 8'he5: ref_sbox = 8'hd9; 8'he6: ref_sbox = 8'h8e; 8'he7: ref_sbox = 8'h94;
                8'he8: ref_sbox = 8'h9b; 8'he9: ref_sbox = 8'h1e; 8'hea: ref_sbox = 8'h87; 8'heb: ref_sbox = 8'he9;
                8'hec: ref_sbox = 8'hce; 8'hed: ref_sbox = 8'h55; 8'hee: ref_sbox = 8'h28; 8'hef: ref_sbox = 8'hdf;
                8'hf0: ref_sbox = 8'h8c; 8'hf1: ref_sbox = 8'ha1; 8'hf2: ref_sbox = 8'h89; 8'hf3: ref_sbox = 8'h0d;
                8'hf4: ref_sbox = 8'hbf; 8'hf5: ref_sbox = 8'he6; 8'hf6: ref_sbox = 8'h42; 8'hf7: ref_sbox = 8'h68;
                8'hf8: ref_sbox = 8'h41; 8'hf9: ref_sbox = 8'h99; 8'hfa: ref_sbox = 8'h2d; 8'hfb: ref_sbox = 8'h0f;
                8'hfc: ref_sbox = 8'hb0; 8'hfd: ref_sbox = 8'h54; 8'hfe: ref_sbox = 8'hbb; 8'hff: ref_sbox = 8'h16;
            endcase
        end
    endfunction

    function automatic [31:0] ref_subword(input [31:0] w);
        begin
            ref_subword = {ref_sbox(w[31:24]), ref_sbox(w[23:16]), ref_sbox(w[15:8]), ref_sbox(w[7:0])};
        end
    endfunction

    function automatic [31:0] ref_rotword(input [31:0] w);
        begin
            ref_rotword = {w[23:0], w[31:24]};
        end
    endfunction

    function automatic [7:0] ref_rcon(input integer idx);
        reg [7:0] rc;
        integer k;
        begin
            rc = 8'h01;
            for (k = 0; k < idx; k = k + 1) begin
                rc = (rc[7]) ? ((rc << 1) ^ 8'h1b) : (rc << 1);
            end
            ref_rcon = rc;
        end
    endfunction

    // 使用打包宽向量 [15*128-1:0]（即 1920-bit）传递 0..14 组轮密钥
    task automatic compute_ref_keys(
        input               keysize,
        input  [255:0]      key_in,
        output [15*128-1:0] ref_rk_flat
    );
        reg [31:0] w [0:59];
        reg [31:0] tmp;
        integer nk, nr, total_w, i;
        begin
            ref_rk_flat = {(15*128){1'b0}};
            if (!keysize) begin
                nk = 4;
                nr = 10;
                w[0] = key_in[127:96];
                w[1] = key_in[95:64];
                w[2] = key_in[63:32];
                w[3] = key_in[31:0];
            end else begin
                nk = 8;
                nr = 14;
                w[0] = key_in[255:224];
                w[1] = key_in[223:192];
                w[2] = key_in[191:160];
                w[3] = key_in[159:128];
                w[4] = key_in[127:96];
                w[5] = key_in[95:64];
                w[6] = key_in[63:32];
                w[7] = key_in[31:0];
            end
            total_w = 4 * (nr + 1);
            for (i = nk; i < total_w; i = i + 1) begin
                tmp = w[i - 1];
                if ((i % nk) == 0) begin
                    tmp = ref_subword(ref_rotword(tmp)) ^ {ref_rcon((i / nk) - 1), 24'h0};
                end else if ((nk > 6) && ((i % nk) == 4)) begin
                    tmp = ref_subword(tmp);
                end
                w[i] = w[i - nk] ^ tmp;
            end
            for (i = 0; i <= nr; i = i + 1) begin
                ref_rk_flat[i*128 +: 128] = {w[i*4], w[i*4+1], w[i*4+2], w[i*4+3]};
            end
        end
    endtask

    // -------------------------------------------------------------------------
    // 通用检查与驱动任务
    // -------------------------------------------------------------------------
    task automatic check_eq128(
        input [127:0] got,
        input [127:0] exp,
        input string  tag
    );
        begin
            check_cnt = check_cnt + 1;
            if (got !== exp) begin
                $display("[ERROR] t=%0t %s got=%032h exp=%032h", $time, tag, got, exp);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    task automatic run_key_schedule(
        input               keysize,
        input  [1:0]        mode,
        input  [255:0]      key_in,
        output [15*128-1:0] cap_rk_flat
    );
        integer nr, r;
        begin
            nr = keysize ? 14 : 10;
            cap_rk_flat = {(15*128){1'b0}};

            @(negedge aes_hclk);
            s_keysize = keysize;
            s_key     = key_in;
            s_mode    = mode;
            s_init    = 1'b1;
            s_next    = 1'b0;
            s_round   = 4'd0;

            @(negedge aes_hclk);
            s_init    = 1'b0;

            for (r = 0; r <= nr; r = r + 1) begin
                s_round = r[3:0];
                s_next  = (r < nr) ? 1'b1 : 1'b0;
                #1;
                cap_rk_flat[r*128 +: 128] = m_rkey;
                @(negedge aes_hclk);
            end
            s_next  = 1'b0;
            s_round = 4'd0;
        end
    endtask

    task automatic verify_full_flow(
        input          keysize,
        input  [255:0] key_in,
        input  string  case_name
    );
        reg [15*128-1:0] ref_rk_flat;
        reg [15*128-1:0] fwd_rk_flat;
        reg [15*128-1:0] drv_rk_flat;
        reg [15*128-1:0] inv_rk_flat;
        integer nr, r;
        begin
            nr = keysize ? 14 : 10;
            compute_ref_keys(keysize, key_in, ref_rk_flat);

            run_key_schedule(keysize, MODE_FWD, key_in, fwd_rk_flat);
            run_key_schedule(keysize, MODE_DRV, key_in, drv_rk_flat);
            run_key_schedule(keysize, MODE_INV, 256'h0, inv_rk_flat);

            for (r = 0; r <= nr; r = r + 1) begin
                check_eq128(fwd_rk_flat[r*128 +: 128], ref_rk_flat[r*128 +: 128],        $sformatf("%s FWD r=%0d", case_name, r));
                check_eq128(drv_rk_flat[r*128 +: 128], ref_rk_flat[r*128 +: 128],        $sformatf("%s DRV r=%0d", case_name, r));
                check_eq128(inv_rk_flat[r*128 +: 128], ref_rk_flat[(nr - r)*128 +: 128], $sformatf("%s INV r=%0d", case_name, r));
            end
        end
    endtask

    // -------------------------------------------------------------------------
    // FIPS 197 Appendix A.1 与 A.3 硬编码黄金表
    // -------------------------------------------------------------------------
    reg [127:0]      fips_a1_rk [0:10];
    reg [127:0]      fips_a3_rk [0:14];
    reg [255:0]      test_keys  [0:19];

    reg [15*128-1:0] got_fwd;
    reg [15*128-1:0] got_drv;
    reg [15*128-1:0] got_inv;
    reg [15*128-1:0] ref_a;
    reg [15*128-1:0] ref_b;

    reg [255:0] prng;
    integer i, r;

    function automatic [255:0] next_prng256(input [255:0] cur);
        reg [255:0] v;
        integer j;
        begin
            v = cur;
            for (j = 0; j < 256; j = j + 1) begin
                v = {v[254:0], v[255] ^ v[250] ^ v[245] ^ v[242] ^ v[127] ^ v[63] ^ 1'b1};
            end
            next_prng256 = v;
        end
    endfunction

    initial begin
        err_cnt   = 0;
        check_cnt = 0;

        // FIPS 197 Appendix A.1 (AES-128)
        fips_a1_rk[ 0] = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;
        fips_a1_rk[ 1] = 128'ha0fafe17_88542cb1_23a33939_2a6c7605;
        fips_a1_rk[ 2] = 128'hf2c295f2_7a96b943_5935807a_7359f67f;
        fips_a1_rk[ 3] = 128'h3d80477d_4716fe3e_1e237e44_6d7a883b;
        fips_a1_rk[ 4] = 128'hef44a541_a8525b7f_b671253b_db0bad00;
        fips_a1_rk[ 5] = 128'hd4d1c6f8_7c839d87_caf2b8bc_11f915bc;
        fips_a1_rk[ 6] = 128'h6d88a37a_110b3efd_dbf98641_ca0093fd;
        fips_a1_rk[ 7] = 128'h4e54f70e_5f5fc9f3_84a64fb2_4ea6dc4f;
        fips_a1_rk[ 8] = 128'head27321_b58dbad2_312bf560_7f8d292f;
        fips_a1_rk[ 9] = 128'hac7766f3_19fadc21_28d12941_575c006e;
        fips_a1_rk[10] = 128'hd014f9a8_c9ee2589_e13f0cc8_b6630ca6;

        // FIPS 197 Appendix A.3 (AES-256)
        fips_a3_rk[ 0] = 128'h603deb10_15ca71be_2b73aef0_857d7781;
        fips_a3_rk[ 1] = 128'h1f352c07_3b6108d7_2d9810a3_0914dff4;
        fips_a3_rk[ 2] = 128'h9ba35411_8e6925af_a51a8b5f_2067fcde;
        fips_a3_rk[ 3] = 128'ha8b09c1a_93d194cd_be49846e_b75d5b9a;
        fips_a3_rk[ 4] = 128'hd59aecb8_5bf3c917_fee94248_de8ebe96;
        fips_a3_rk[ 5] = 128'hb5a9328a_2678a647_98312229_2f6c79b3;
        fips_a3_rk[ 6] = 128'h812c81ad_dadf48ba_24360af2_fab8b464;
        fips_a3_rk[ 7] = 128'h98c5bfc9_bebd198e_268c3ba7_09e04214;
        fips_a3_rk[ 8] = 128'h68007bac_b2df3316_96e939e4_6c518d80;
        fips_a3_rk[ 9] = 128'hc814e204_76a9fb8a_5025c02d_59c58239;
        fips_a3_rk[10] = 128'hde136967_6ccc5a71_fa256395_9674ee15;
        fips_a3_rk[11] = 128'h5886ca5d_2e2f31d7_7e0af1fa_27cf73c3;
        fips_a3_rk[12] = 128'h749c47ab_18501dda_e2757e4f_7401905a;
        fips_a3_rk[13] = 128'hcafaaae3_e4d59b34_9adf6ace_bd10190d;
        fips_a3_rk[14] = 128'hfe4890d1_e6188d0b_046df344_706c631e;

        // 20 组边界与随机测试密钥
        test_keys[0] = 256'h0;
        test_keys[1] = {256{1'b1}};
        test_keys[2] = {32{8'hAA}};
        test_keys[3] = {32{8'h55}};
        test_keys[4] = 256'h1;
        test_keys[5] = {1'b1, 255'h0};
        test_keys[6] = 256'h00010203_04050607_08090a0b_0c0d0e0f_10111213_14151617_18191a1b_1c1d1e1f;
        prng = 256'hA55A_1234_5678_9ABC_DEF0_1357_2468_ACE0_0F1E_2D3C_4B5A_6978_8796_A5B4_C3D2_E1F0;
        for (i = 7; i < 20; i = i + 1) begin
            prng = next_prng256(prng);
            test_keys[i] = prng;
        end

        // 初始化与复位检查
        rst_n     = 1'b0;
        s_sw_rst  = 1'b0;
        s_keysize = 1'b0;
        s_key     = 256'h0;
        s_key_clr = 1'b0;
        s_init    = 1'b0;
        s_mode    = MODE_FWD;
        s_next    = 1'b0;
        s_round   = 4'd0;

        #1;
        check_eq128(m_rkey, 128'h0, "RESET_INIT");
        repeat (4) @(posedge aes_hclk);
        #1;
        rst_n = 1'b1;

        // =====================================================================
        // 1. FIPS 197 Appendix A.1 (AES-128 全部 11 组轮密钥逐轮精校)
        // =====================================================================
        $display("[INFO] Running Test 1: FIPS 197 Appendix A.1 (AES-128 all 11 round keys)...");
        run_key_schedule(1'b0, MODE_FWD, {128'hDEAD_BEEF_CAFE_BABE_1122_3344_5566_7788, fips_a1_rk[0]}, got_fwd);
        run_key_schedule(1'b0, MODE_DRV, {128'hFFFF_FFFF_FFFF_FFFF_FFFF_FFFF_FFFF_FFFF, fips_a1_rk[0]}, got_drv);
        run_key_schedule(1'b0, MODE_INV, 256'h0, got_inv);
        for (r = 0; r <= 10; r = r + 1) begin
            check_eq128(got_fwd[r*128 +: 128], fips_a1_rk[r],      $sformatf("FIPS_A1 FWD r=%0d", r));
            check_eq128(got_drv[r*128 +: 128], fips_a1_rk[r],      $sformatf("FIPS_A1 DRV r=%0d", r));
            check_eq128(got_inv[r*128 +: 128], fips_a1_rk[10 - r], $sformatf("FIPS_A1 INV r=%0d", r));
        end

        // =====================================================================
        // 2. FIPS 197 Appendix A.3 (AES-256 全部 15 组轮密钥逐轮精校)
        // =====================================================================
        $display("[INFO] Running Test 2: FIPS 197 Appendix A.3 (AES-256 all 15 round keys)...");
        run_key_schedule(1'b1, MODE_FWD, {fips_a3_rk[0], fips_a3_rk[1]}, got_fwd);
        run_key_schedule(1'b1, MODE_DRV, {fips_a3_rk[0], fips_a3_rk[1]}, got_drv);
        run_key_schedule(1'b1, MODE_INV, 256'h0, got_inv);
        for (r = 0; r <= 14; r = r + 1) begin
            check_eq128(got_fwd[r*128 +: 128], fips_a3_rk[r],      $sformatf("FIPS_A3 FWD r=%0d", r));
            check_eq128(got_drv[r*128 +: 128], fips_a3_rk[r],      $sformatf("FIPS_A3 DRV r=%0d", r));
            check_eq128(got_inv[r*128 +: 128], fips_a3_rk[14 - r], $sformatf("FIPS_A3 INV r=%0d", r));
        end

        // =====================================================================
        // 3. 20 组随机与边界密钥（128-bit & 256-bit）全流程逐轮互逆验证
        // =====================================================================
        $display("[INFO] Running Test 3: 20 boundary/random keys x (128b & 256b) FWD->DRV->INV...");
        for (i = 0; i < 20; i = i + 1) begin
            verify_full_flow(1'b0, test_keys[i], $sformatf("VEC%02d_128", i));
            verify_full_flow(1'b1, test_keys[i], $sformatf("VEC%02d_256", i));
        end

        // =====================================================================
        // 4. 128-bit 与 256-bit 交替切换无状态串扰 & 共享 dec_key_ff 边界验证
        // =====================================================================
        $display("[INFO] Running Test 4: 128b <-> 256b alternation & shared dec_key_ff boundary...");
        // 4a: 派生 256-bit -> 128-bit 正向加密 -> 256-bit 逆向解密
        compute_ref_keys(1'b1, test_keys[8], ref_a);
        compute_ref_keys(1'b0, test_keys[9], ref_b);
        run_key_schedule(1'b1, MODE_DRV, test_keys[8], got_drv);
        run_key_schedule(1'b0, MODE_FWD, test_keys[9], got_fwd);
        for (r = 0; r <= 10; r = r + 1) begin
            check_eq128(got_fwd[r*128 +: 128], ref_b[r*128 +: 128], $sformatf("ALT_4A_128FWD r=%0d", r));
        end
        run_key_schedule(1'b1, MODE_INV, 256'h0, got_inv);
        for (r = 0; r <= 14; r = r + 1) begin
            check_eq128(got_inv[r*128 +: 128], ref_a[(14 - r)*128 +: 128], $sformatf("ALT_4A_256INV r=%0d", r));
        end

        // 4b: 派生 128-bit -> 256-bit 正向加密 -> 128-bit 逆向解密
        run_key_schedule(1'b0, MODE_DRV, test_keys[10], got_drv);
        compute_ref_keys(1'b0, test_keys[10], ref_a);
        compute_ref_keys(1'b1, test_keys[11], ref_b);
        run_key_schedule(1'b1, MODE_FWD, test_keys[11], got_fwd);
        for (r = 0; r <= 14; r = r + 1) begin
            check_eq128(got_fwd[r*128 +: 128], ref_b[r*128 +: 128], $sformatf("ALT_4B_256FWD r=%0d", r));
        end
        run_key_schedule(1'b0, MODE_INV, 256'h0, got_inv);
        for (r = 0; r <= 10; r = r + 1) begin
            check_eq128(got_inv[r*128 +: 128], ref_a[(10 - r)*128 +: 128], $sformatf("ALT_4B_128INV r=%0d", r));
        end

        // 4c: 验证半途中断的 MODE_DRV 不会覆盖先前已锁存的 dec_key_ff
        @(negedge aes_hclk);
        s_keysize = 1'b1;
        s_key     = test_keys[12];
        s_mode    = MODE_DRV;
        s_init    = 1'b1;
        s_round   = 4'd0;
        @(negedge aes_hclk);
        s_init    = 1'b0;
        for (r = 0; r <= 12; r = r + 1) begin
            s_round = r[3:0];
            s_next  = 1'b1;
            @(negedge aes_hclk);
        end
        s_next = 1'b0;
        run_key_schedule(1'b0, MODE_INV, 256'h0, got_inv);
        for (r = 0; r <= 10; r = r + 1) begin
            check_eq128(got_inv[r*128 +: 128], ref_a[(10 - r)*128 +: 128], $sformatf("ALT_4C_ABORT_DRV r=%0d", r));
        end

        // 4d: 共享 dec_key_ff 覆盖边界验证：派生 256-bit -> 再派生 128-bit
        run_key_schedule(1'b1, MODE_DRV, test_keys[13], got_drv);
        run_key_schedule(1'b0, MODE_DRV, test_keys[14], got_drv);
        compute_ref_keys(1'b0, test_keys[14], ref_a);
        run_key_schedule(1'b0, MODE_INV, 256'h0, got_inv);
        for (r = 0; r <= 10; r = r + 1) begin
            check_eq128(got_inv[r*128 +: 128], ref_a[(10 - r)*128 +: 128], $sformatf("ALT_4D_OVERWRITE_128INV r=%0d", r));
        end
        // 核查共享 dec_key_ff[255:128] 在 128-bit 派生后已被清零（无旧 256-bit 密钥高位残留）
        @(negedge aes_hclk);
        s_keysize = 1'b1;
        s_mode    = MODE_INV;
        s_init    = 1'b1;
        s_round   = 4'd0;
        @(negedge aes_hclk);
        s_init    = 1'b0;
        #1;
        check_eq128(m_rkey, ref_a[10*128 +: 128], "ALT_4D_SHARED_LO");
        s_round   = 4'd0;
        s_next    = 1'b1;
        @(negedge aes_hclk);
        s_next    = 1'b0;
        s_round   = 4'd1;
        #1;
        check_eq128(m_rkey, 128'h0, "ALT_4D_SHARED_HI_ZERO");

        // =====================================================================
        // 5. 控制优先级与空闲保持
        // =====================================================================
        $display("[INFO] Running Test 5: Control priority and pause-hold checks...");
        compute_ref_keys(1'b0, {128'h0, fips_a1_rk[0]}, ref_a);
        @(negedge aes_hclk);
        s_keysize = 1'b0;
        s_key     = {128'h0, fips_a1_rk[0]};
        s_mode    = MODE_FWD;
        s_init    = 1'b1;
        s_next    = 1'b1;
        s_round   = 4'd0;
        @(negedge aes_hclk);
        s_init    = 1'b0;
        s_next    = 1'b0;
        #1;
        check_eq128(m_rkey, ref_a[0*128 +: 128], "PRIO_INIT_OVER_NEXT");

        repeat (3) @(negedge aes_hclk);
        #1;
        check_eq128(m_rkey, ref_a[0*128 +: 128], "HOLD_ON_SNEXT0");
        s_round = 4'd0;
        s_next  = 1'b1;
        @(negedge aes_hclk);
        s_next  = 1'b0;
        s_round = 4'd1;
        #1;
        check_eq128(m_rkey, ref_a[1*128 +: 128], "RESUME_TO_K1");

        // =====================================================================
        // 6. s_key_clr、s_sw_rst 与 rst_n 清零 cur_key_ff 与 dec_key_ff 后逆向输出归零
        // =====================================================================
        $display("[INFO] Running Test 6: s_key_clr, s_sw_rst and rst_n zeroing checks...");

        // 6a: s_key_clr
        run_key_schedule(1'b1, MODE_DRV, {fips_a3_rk[0], fips_a3_rk[1]}, got_drv);
        @(negedge aes_hclk);
        s_key_clr = 1'b1;
        s_init    = 1'b1;
        s_key     = {256{1'b1}};
        @(negedge aes_hclk);
        s_key_clr = 1'b0;
        s_init    = 1'b0;
        #1;
        check_eq128(m_rkey, 128'h0, "CLR_CUR_ZERO");

        @(negedge aes_hclk);
        s_keysize = 1'b0;
        s_mode    = MODE_INV;
        s_init    = 1'b1;
        s_round   = 4'd0;
        @(negedge aes_hclk);
        s_init    = 1'b0;
        #1;
        check_eq128(m_rkey, 128'h0, "CLR_DEC_128_R0");

        @(negedge aes_hclk);
        s_keysize = 1'b1;
        s_mode    = MODE_INV;
        s_init    = 1'b1;
        s_round   = 4'd0;
        @(negedge aes_hclk);
        s_init    = 1'b0;
        #1;
        check_eq128(m_rkey, 128'h0, "CLR_DEC_256_R0");
        s_round   = 4'd0;
        s_next    = 1'b1;
        @(negedge aes_hclk);
        s_next    = 1'b0;
        s_round   = 4'd1;
        #1;
        check_eq128(m_rkey, 128'h0, "CLR_DEC_256_R1");

        // 6b: s_sw_rst
        run_key_schedule(1'b1, MODE_DRV, {fips_a3_rk[0], fips_a3_rk[1]}, got_drv);
        @(negedge aes_hclk);
        s_sw_rst  = 1'b1;
        s_init    = 1'b1;
        s_key     = {256{1'b1}};
        @(negedge aes_hclk);
        s_sw_rst  = 1'b0;
        s_init    = 1'b0;
        #1;
        check_eq128(m_rkey, 128'h0, "SWRST_CUR_ZERO");

        @(negedge aes_hclk);
        s_keysize = 1'b0;
        s_mode    = MODE_INV;
        s_init    = 1'b1;
        s_round   = 4'd0;
        @(negedge aes_hclk);
        s_init    = 1'b0;
        #1;
        check_eq128(m_rkey, 128'h0, "SWRST_DEC_128_R0");

        @(negedge aes_hclk);
        s_keysize = 1'b1;
        s_mode    = MODE_INV;
        s_init    = 1'b1;
        s_round   = 4'd0;
        @(negedge aes_hclk);
        s_init    = 1'b0;
        #1;
        check_eq128(m_rkey, 128'h0, "SWRST_DEC_256_R0");
        s_round   = 4'd0;
        s_next    = 1'b1;
        @(negedge aes_hclk);
        s_next    = 1'b0;
        s_round   = 4'd1;
        #1;
        check_eq128(m_rkey, 128'h0, "SWRST_DEC_256_R1");

        // 6c: 异步 rst_n 清零
        run_key_schedule(1'b1, MODE_DRV, {fips_a3_rk[0], fips_a3_rk[1]}, got_drv);
        #2;
        rst_n = 1'b0;
        #1;
        check_eq128(m_rkey, 128'h0, "ARST_IMMEDIATE_ZERO");
        repeat (2) @(posedge aes_hclk);
        #1;
        rst_n = 1'b1;

        @(negedge aes_hclk);
        s_keysize = 1'b1;
        s_mode    = MODE_INV;
        s_init    = 1'b1;
        s_round   = 4'd0;
        @(negedge aes_hclk);
        s_init    = 1'b0;
        #1;
        check_eq128(m_rkey, 128'h0, "ARST_DEC_256_R0");
        s_round   = 4'd0;
        s_next    = 1'b1;
        @(negedge aes_hclk);
        s_next    = 1'b0;
        s_round   = 4'd1;
        #1;
        check_eq128(m_rkey, 128'h0, "ARST_DEC_256_R1");

        $display("[SUMMARY] total_checks=%0d err_cnt=%0d", check_cnt, err_cnt);
        if (err_cnt == 0)
            $display("[FINISH] PASS");
        else
            $display("[FINISH] FAIL");
        $finish;
    end
endmodule
