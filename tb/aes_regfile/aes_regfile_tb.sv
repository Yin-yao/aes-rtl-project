`timescale 1ns/1ps

module aes_regfile_tb;
    localparam AHB_ADDR_W = 12;

    reg                   aes_hclk;
    reg                   rst_n;
    reg                   s_reg_wr_en;
    reg                   s_reg_rd_en;
    reg  [AHB_ADDR_W-1:0] s_reg_addr;
    reg  [31:0]           s_reg_wdata;
    wire [31:0]           m_reg_rdata;
    wire                  m_reg_ready;
    wire                  m_aes_it;
    wire                  m_aes_itamp_out;
    wire                  m_saes_key_req;
    wire                  m_saes_keysize;
    reg                   s_saes_key_valid;
    reg  [31:0]           s_saes_key_data;
    reg  [2:0]            s_saes_key_idx;
    reg                   s_saes_key_done;
    reg                   s_saes_key_err;
    wire                  m_sw_rst;
    wire                  m_keysize;
    wire                  m_en;
    wire [1:0]            m_mode;
    wire [2:0]            m_chmod;
    wire [1:0]            m_gcmph;
    wire                  m_gcmph_wr_pulse;
    wire [3:0]            m_npblb;
    wire                  m_dmainen;
    wire                  m_dmaouten;
    wire [127:0]          m_din_block;
    wire                  m_din_valid;
    wire                  m_dout_done;
    wire [127:0]          m_iv;
    wire [255:0]          m_susp;
    reg                   s_ctrl_busy;
    reg                   s_ccf_set;
    reg                   s_en_clr;
    reg                   s_in_phase;
    reg                   s_out_phase;
    reg                   s_din_noswap;
    reg  [127:0]          s_dout_block;
    reg                   s_dout_load;
    reg                   s_iv_we;
    reg  [127:0]          s_iv_wdata;
    reg                   s_susp_we;
    reg  [255:0]          s_susp_wdata;
    reg                   s_ctrl_fault;
    wire [255:0]          m_key;
    wire                  m_key_clr;

    integer err_cnt;
    reg [31:0] rd_val;

    aes_regfile #(
        .AHB_ADDR_W (AHB_ADDR_W)
    ) u_dut (
        .aes_hclk         (aes_hclk),
        .rst_n            (rst_n),
        .s_reg_wr_en      (s_reg_wr_en),
        .s_reg_rd_en      (s_reg_rd_en),
        .s_reg_addr       (s_reg_addr),
        .s_reg_wdata      (s_reg_wdata),
        .m_reg_rdata      (m_reg_rdata),
        .m_reg_ready      (m_reg_ready),
        .m_aes_it         (m_aes_it),
        .m_aes_itamp_out  (m_aes_itamp_out),
        .m_saes_key_req   (m_saes_key_req),
        .m_saes_keysize   (m_saes_keysize),
        .s_saes_key_valid (s_saes_key_valid),
        .s_saes_key_data  (s_saes_key_data),
        .s_saes_key_idx   (s_saes_key_idx),
        .s_saes_key_done  (s_saes_key_done),
        .s_saes_key_err   (s_saes_key_err),
        .m_sw_rst         (m_sw_rst),
        .m_keysize        (m_keysize),
        .m_en             (m_en),
        .m_mode           (m_mode),
        .m_chmod          (m_chmod),
        .m_gcmph          (m_gcmph),
        .m_gcmph_wr_pulse (m_gcmph_wr_pulse),
        .m_npblb          (m_npblb),
        .m_dmainen        (m_dmainen),
        .m_dmaouten       (m_dmaouten),
        .m_din_block      (m_din_block),
        .m_din_valid      (m_din_valid),
        .m_dout_done      (m_dout_done),
        .m_iv             (m_iv),
        .m_susp           (m_susp),
        .s_ctrl_busy      (s_ctrl_busy),
        .s_ccf_set        (s_ccf_set),
        .s_en_clr         (s_en_clr),
        .s_in_phase       (s_in_phase),
        .s_out_phase      (s_out_phase),
        .s_din_noswap     (s_din_noswap),
        .s_dout_block     (s_dout_block),
        .s_dout_load      (s_dout_load),
        .s_iv_we          (s_iv_we),
        .s_iv_wdata       (s_iv_wdata),
        .s_susp_we        (s_susp_we),
        .s_susp_wdata     (s_susp_wdata),
        .s_ctrl_fault     (s_ctrl_fault),
        .m_key            (m_key),
        .m_key_clr        (m_key_clr)
    );

    initial aes_hclk = 1'b0;
    always #5 aes_hclk = ~aes_hclk;

    task reg_write;
        input [AHB_ADDR_W-1:0] addr;
        input [31:0]           data;
        begin
            @(negedge aes_hclk);
            s_reg_wr_en = 1'b1;
            s_reg_addr  = addr;
            s_reg_wdata = data;
            @(posedge aes_hclk);
            @(negedge aes_hclk);
            s_reg_wr_en = 1'b0;
        end
    endtask

    task reg_read;
        input  [AHB_ADDR_W-1:0] addr;
        output [31:0]           data;
        begin
            @(negedge aes_hclk);
            s_reg_rd_en = 1'b1;
            s_reg_addr  = addr;
            #1;
            data = m_reg_rdata;
            @(posedge aes_hclk);
            @(negedge aes_hclk);
            s_reg_rd_en = 1'b0;
        end
    endtask

    task check_eq;
        input [31:0] got;
        input [31:0] exp;
        input [8*24-1:0] label;
        begin
            if (got !== exp) begin
                $display("[ERROR] time=%0t %0s got=%08h exp=%08h", $time, label, got, exp);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    initial begin
        err_cnt          = 0;
        rst_n            = 1'b0;
        s_reg_wr_en      = 1'b0;
        s_reg_rd_en      = 1'b0;
        s_reg_addr       = 12'h0;
        s_reg_wdata      = 32'h0;
        s_saes_key_valid = 1'b0;
        s_saes_key_data  = 32'h0;
        s_saes_key_idx   = 3'd0;
        s_saes_key_done  = 1'b0;
        s_saes_key_err   = 1'b0;
        s_ctrl_busy      = 1'b0;
        s_ccf_set        = 1'b0;
        s_en_clr         = 1'b0;
        s_in_phase       = 1'b0;
        s_out_phase      = 1'b0;
        s_din_noswap     = 1'b0;
        s_dout_block     = 128'h0;
        s_dout_load      = 1'b0;
        s_iv_we          = 1'b0;
        s_iv_wdata       = 128'h0;
        s_susp_we        = 1'b0;
        s_susp_wdata     = 256'h0;
        s_ctrl_fault     = 1'b0;

        repeat (4) @(posedge aes_hclk);
        #(1);
        rst_n = 1'b1;

        // 1. 密钥乱序写入应触发 KEIF 并清空密钥
        reg_write(12'h010, 32'h1111_1111); // KEYR0
        reg_write(12'h018, 32'h2222_2222); // 跳写 KEYR2 -> 错误
        reg_read(12'h304, rd_val);
        check_eq(rd_val & 32'h4, 32'h4, "KEIF_SET");
        reg_write(12'h308, 32'h4); // 清 KEIF

        // 2. 128-bit 降序写入 KEYR3 -> KEYR0 应置 KEYVALID=1
        reg_write(12'h01C, 32'hAABB_CCDD);
        reg_write(12'h018, 32'h1122_3344);
        reg_write(12'h014, 32'h5566_7788);
        reg_write(12'h010, 32'h9900_AABB);
        reg_read(12'h004, rd_val);
        check_eq(rd_val & 32'h80, 32'h80, "KEYVALID_DESC");

        // 3. 写保护：EN=1 时不可改 DATATYPE；字节交换 DATATYPE=2 测试
        reg_write(12'h000, 32'h0000_0005); // DATATYPE=2 (bits[2:1]=10 -> 0x4), EN=1
        if (!m_en) begin
            $display("[ERROR] time=%0t expected m_en=1", $time);
            err_cnt = err_cnt + 1;
        end
        s_in_phase = 1'b1;
        reg_write(12'h008, 32'h1122_3344);
        reg_write(12'h008, 32'h5566_7788);
        reg_write(12'h008, 32'h99AA_BBCC);
        reg_write(12'h008, 32'hDDEE_FF00);
        if (m_din_block !== 128'h44332211_88776655_CCBBAA99_00FFEEDD) begin
            $display("[ERROR] time=%0t DATATYPE=2 swap mismatch got=%032h", $time, m_din_block);
            err_cnt = err_cnt + 1;
        end

        // 4. 硬件 s_en_clr 不应清除 SUSPR0，软件清 EN 应清除 SUSPR0
        @(negedge aes_hclk);
        s_susp_we    = 1'b1;
        s_susp_wdata = {224'h0, 32'hDEAD_BEEF};
        @(posedge aes_hclk);
        @(negedge aes_hclk);
        s_susp_we    = 1'b0;
        s_en_clr     = 1'b1;
        @(posedge aes_hclk);
        @(negedge aes_hclk);
        s_en_clr     = 1'b0;
        reg_read(12'h040, rd_val);
        check_eq(rd_val, 32'hDEAD_BEEF, "SUSPR_KEEP_ON_HW_CLR");

        // 重新置 EN=1 再由软件清 EN -> SUSPR0 必须清零
        reg_write(12'h000, 32'h0000_0001);
        reg_write(12'h000, 32'h0000_0000);
        reg_read(12'h040, rd_val);
        check_eq(rd_val, 32'h0, "SUSPR_CLR_ON_SW_CLR");

        // 5. 读写错误与 W1C 置位优先
        reg_write(12'h000, 32'h0000_0001);
        s_in_phase = 1'b0;
        reg_write(12'h008, 32'h1234_5678); // 意外写 DINR -> WRERRF
        reg_read(12'h00C, rd_val);         // 意外读 DOUTR -> RDERRF & 返回0
        check_eq(rd_val, 32'h0, "DOUTR_RDERR_RET0");
        reg_read(12'h004, rd_val);
        check_eq(rd_val & 32'h6, 32'h6, "WRERRF_RDERRF");
        reg_write(12'h308, 32'h2);         // 清 RWEIF

        // 6. 防篡改触发：清空密钥并拉高 m_aes_itamp_out
        @(negedge aes_hclk);
        s_ctrl_fault = 1'b1;
        @(posedge aes_hclk);
        @(negedge aes_hclk);
        s_ctrl_fault = 1'b0;
        if (!m_aes_itamp_out || m_key !== 256'h0) begin
            $display("[ERROR] time=%0t tamper lock failed", $time);
            err_cnt = err_cnt + 1;
        end

        if (err_cnt == 0)
            $display("[FINISH] PASS");
        else
            $display("[FINISH] FAIL");
        $finish;
    end
endmodule
