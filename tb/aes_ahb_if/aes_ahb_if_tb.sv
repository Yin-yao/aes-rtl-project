`timescale 1ns/1ps

module aes_ahb_if_tb;
    localparam AHB_ADDR_W = 12;

    reg                   aes_hclk;
    reg                   rst_n;
    reg                   s_ahb_hsel;
    reg  [AHB_ADDR_W-1:0] s_ahb_haddr;
    reg  [1:0]            s_ahb_htrans;
    reg                   s_ahb_hwrite;
    reg  [2:0]            s_ahb_hsize;
    reg  [2:0]            s_ahb_hburst;
    reg  [31:0]           s_ahb_hwdata;
    reg                   s_ahb_hready;
    wire [31:0]           m_ahb_hrdata;
    wire                  m_ahb_hreadyout;
    wire                  m_ahb_hresp;
    wire                  m_reg_wr_en;
    wire                  m_reg_rd_en;
    wire [AHB_ADDR_W-1:0] m_reg_addr;
    wire [31:0]           m_reg_wdata;
    reg  [31:0]           s_reg_rdata;
    reg                   s_reg_ready;

    reg [31:0] mem [0:15];
    integer    err_cnt;

    aes_ahb_if #(
        .AHB_ADDR_W (AHB_ADDR_W)
    ) u_dut (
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
        .m_reg_wr_en     (m_reg_wr_en),
        .m_reg_rd_en     (m_reg_rd_en),
        .m_reg_addr      (m_reg_addr),
        .m_reg_wdata     (m_reg_wdata),
        .s_reg_rdata     (s_reg_rdata),
        .s_reg_ready     (s_reg_ready)
    );

    initial aes_hclk = 1'b0;
    always #5 aes_hclk = ~aes_hclk;

    // 简单从寄存器模型
    always @(posedge aes_hclk) begin
        if (m_reg_wr_en && s_reg_ready) begin
            mem[m_reg_addr[5:2]] <= m_reg_wdata;
        end
    end
    always @* begin
        s_reg_rdata = m_reg_rd_en ? mem[m_reg_addr[5:2]] : 32'h0;
    end

    task ahb_access;
        input                  write;
        input [AHB_ADDR_W-1:0] addr;
        input [1:0]            htrans;
        input [2:0]            hsize;
        input [2:0]            hburst;
        input [31:0]           wdata;
        input                  exp_err;
        input [31:0]           exp_rdata;
        input                  inject_wait;
        begin
            @(negedge aes_hclk);
            s_ahb_hsel   = 1'b1;
            s_ahb_haddr  = addr;
            s_ahb_htrans = htrans;
            s_ahb_hwrite = write;
            s_ahb_hsize  = hsize;
            s_ahb_hburst = hburst;
            s_ahb_hready = 1'b1;

            @(posedge aes_hclk); // 地址相采样
            @(negedge aes_hclk);
            s_ahb_hsel   = 1'b0;
            s_ahb_htrans = 2'b00;
            s_ahb_hwdata = wdata;
            if (inject_wait) s_reg_ready = 1'b0;

            if (exp_err) begin
                #1;
                if (m_ahb_hresp !== 1'b1 || m_ahb_hreadyout !== 1'b0 || m_reg_wr_en || m_reg_rd_en) begin
                    $display("[ERROR] time=%0t ERR1 phase mismatch hresp=%b hreadyout=%b wr=%b rd=%b",
                             $time, m_ahb_hresp, m_ahb_hreadyout, m_reg_wr_en, m_reg_rd_en);
                    err_cnt = err_cnt + 1;
                end
                @(posedge aes_hclk);
                #1;
                if (m_ahb_hresp !== 1'b1 || m_ahb_hreadyout !== 1'b1 || m_reg_wr_en || m_reg_rd_en) begin
                    $display("[ERROR] time=%0t ERR2 phase mismatch hresp=%b hreadyout=%b",
                             $time, m_ahb_hresp, m_ahb_hreadyout);
                    err_cnt = err_cnt + 1;
                end
            end else begin
                if (inject_wait) begin
                    #1;
                    if (m_ahb_hreadyout !== 1'b0) begin
                        $display("[ERROR] time=%0t expected wait state hreadyout=0", $time);
                        err_cnt = err_cnt + 1;
                    end
                    @(negedge aes_hclk);
                    s_reg_ready = 1'b1;
                end
                #1;
                if (m_ahb_hresp !== 1'b0 || m_ahb_hreadyout !== 1'b1) begin
                    $display("[ERROR] time=%0t expected OKAY hreadyout=1", $time);
                    err_cnt = err_cnt + 1;
                end
                if (!write && m_ahb_hrdata !== exp_rdata) begin
                    $display("[ERROR] time=%0t read mismatch got=%08h exp=%08h", $time, m_ahb_hrdata, exp_rdata);
                    err_cnt = err_cnt + 1;
                end
                @(posedge aes_hclk);
            end
        end
    endtask

    integer i;
    initial begin
        err_cnt      = 0;
        rst_n        = 1'b0;
        s_ahb_hsel   = 1'b0;
        s_ahb_haddr  = 12'h0;
        s_ahb_htrans = 2'b00;
        s_ahb_hwrite = 1'b0;
        s_ahb_hsize  = 3'b010;
        s_ahb_hburst = 3'b000;
        s_ahb_hwdata = 32'h0;
        s_ahb_hready = 1'b1;
        s_reg_ready  = 1'b1;
        for (i = 0; i < 16; i = i + 1) mem[i] = 32'h0;

        repeat (4) @(posedge aes_hclk);
        #(1);
        rst_n = 1'b1;

        // 1. 合法 32-bit 单次写 & 读
        ahb_access(1'b1, 12'h004, 2'b10, 3'b010, 3'b000, 32'hCAFE_BABE, 1'b0, 32'h0, 1'b0);
        ahb_access(1'b0, 12'h004, 2'b10, 3'b010, 3'b000, 32'h0,         1'b0, 32'hCAFE_BABE, 1'b0);

        // 2. 等待状态写 & 等待状态读
        ahb_access(1'b1, 12'h008, 2'b10, 3'b010, 3'b000, 32'h1234_5678, 1'b0, 32'h0, 1'b1);
        ahb_access(1'b0, 12'h008, 2'b10, 3'b010, 3'b000, 32'h0,         1'b0, 32'h1234_5678, 1'b1);

        // 3. 非 32-bit 写必须返回 ERROR 且不破坏寄存器原值
        ahb_access(1'b1, 12'h004, 2'b10, 3'b001, 3'b000, 32'hDEAD_BEEF, 1'b1, 32'h0, 1'b0);
        ahb_access(1'b0, 12'h004, 2'b10, 3'b010, 3'b000, 32'h0,         1'b0, 32'hCAFE_BABE, 1'b0);

        // 4. 非 SINGLE 突发或非对齐地址必须返回 ERROR
        ahb_access(1'b1, 12'h004, 2'b10, 3'b010, 3'b011, 32'hDEAD_BEEF, 1'b1, 32'h0, 1'b0);
        ahb_access(1'b1, 12'h005, 2'b10, 3'b010, 3'b000, 32'hDEAD_BEEF, 1'b1, 32'h0, 1'b0);

        if (err_cnt == 0)
            $display("[FINISH] PASS");
        else
            $display("[FINISH] FAIL");
        $finish;
    end
endmodule
