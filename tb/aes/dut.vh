//==============================================================================
// dut.vh : aes IP 级测试平台核心（32-bit AMBA AHB-Lite 控制平面）
//==============================================================================

    //=========================================================================
    // 寄存器映射表（字节寻址，4 字节对齐）
    //=========================================================================
    localparam [19:0] STI_BASE       = 20'h08000;
    localparam [19:0] STI_SAES_BASE  = 20'h08000;
    localparam [19:0] STI_DMA_BASE   = 20'h08400;
    localparam [19:0] STI_MON_BASE   = 20'h08800;

    // DUT 寄存器偏移
    localparam [19:0] REG_AES_CR     = 20'h00000;
    localparam [19:0] REG_AES_SR     = 20'h00004;
    localparam [19:0] REG_AES_DINR   = 20'h00008;
    localparam [19:0] REG_AES_DOUTR  = 20'h0000C;
    localparam [19:0] REG_AES_KEYR0  = 20'h00010;
    localparam [19:0] REG_AES_KEYR1  = 20'h00014;
    localparam [19:0] REG_AES_KEYR2  = 20'h00018;
    localparam [19:0] REG_AES_KEYR3  = 20'h0001C;
    localparam [19:0] REG_AES_IVR0   = 20'h00020;
    localparam [19:0] REG_AES_IVR1   = 20'h00024;
    localparam [19:0] REG_AES_IVR2   = 20'h00028;
    localparam [19:0] REG_AES_IVR3   = 20'h0002C;
    localparam [19:0] REG_AES_KEYR4  = 20'h00030;
    localparam [19:0] REG_AES_KEYR5  = 20'h00034;
    localparam [19:0] REG_AES_KEYR6  = 20'h00038;
    localparam [19:0] REG_AES_KEYR7  = 20'h0003C;
    localparam [19:0] REG_AES_SUSPR0 = 20'h00040;
    localparam [19:0] REG_AES_SUSPR1 = 20'h00044;
    localparam [19:0] REG_AES_SUSPR2 = 20'h00048;
    localparam [19:0] REG_AES_SUSPR3 = 20'h0004C;
    localparam [19:0] REG_AES_SUSPR4 = 20'h00050;
    localparam [19:0] REG_AES_SUSPR5 = 20'h00054;
    localparam [19:0] REG_AES_SUSPR6 = 20'h00058;
    localparam [19:0] REG_AES_SUSPR7 = 20'h0005C;
    localparam [19:0] REG_AES_IER    = 20'h00300;
    localparam [19:0] REG_AES_ISR    = 20'h00304;
    localparam [19:0] REG_AES_ICR    = 20'h00308;

    // STI_SAES 寄存器
    localparam [19:0] SAES_OFF_CTRL  = 20'h00000;
    localparam [19:0] SAES_OFF_STAT  = 20'h00004;
    localparam [19:0] SAES_OFF_KEY0  = 20'h00008;

    // STI_DMA 寄存器
    localparam [19:0] DMA_OFF_ENA    = 20'h00000;
    localparam [19:0] DMA_OFF_RATE   = 20'h00004;
    localparam [19:0] DMA_OFF_CLR    = 20'h00008;
    localparam [19:0] DMA_OFF_INCNT  = 20'h0000C;
    localparam [19:0] DMA_OFF_OUTCNT = 20'h00010;
    localparam [19:0] DMA_OFF_INBUF  = 20'h00040;
    localparam [19:0] DMA_OFF_OUTBUF = 20'h00080;

    // STI_MON 寄存器
    localparam [19:0] MON_OFF_PINS   = 20'h00000;
    localparam [19:0] MON_OFF_ITAMP  = 20'h00004;

    //=========================================================================
    // 总线信号、CPU BFM 驱动寄存器与仲裁逻辑
    //=========================================================================
    reg                   cpu_hsel;
    reg  [19:0]           cpu_haddr;
    reg  [1:0]            cpu_htrans;
    reg                   cpu_hwrite;
    reg  [2:0]            cpu_hsize;
    reg  [2:0]            cpu_hburst;
    reg  [31:0]           cpu_hwdata;

    wire                  dma_ahb_req;
    wire                  dma_ahb_write;
    wire [11:0]           dma_ahb_addr;
    wire [31:0]           dma_ahb_wdata;
    reg                   dma_ahb_in_data_ff;
    reg                   bus_data_is_sti_ff;
    reg                   bus_data_is_wr_ff;
    reg  [19:0]           bus_data_addr_ff;

    wire [31:0]           dut_hrdata;
    wire                  dut_hreadyout;
    wire                  dut_hresp;

    wire [31:0]           saes_rdata;
    wire [31:0]           dma_rdata;
    wire [31:0]           mon_rdata;

    wire                  dma_in_req;
    wire                  dma_in_ack;
    wire                  dma_out_req;
    wire                  dma_out_ack;
    wire                  aes_it;
    wire                  aes_itamp_out;
    wire                  saes_key_req;
    wire                  saes_keysize;
    wire                  saes_key_valid;
    wire [31:0]           saes_key_data;
    wire [2:0]            saes_key_idx;
    wire                  saes_key_done;
    wire                  saes_key_err;

    wire cpu_req_active = cpu_hsel && (cpu_htrans[1] == 1'b1);
    wire dma_req_start  = !cpu_req_active && dma_ahb_req && !dma_ahb_in_data_ff;

    wire                  ahb_hsel_dut = cpu_req_active ? (cpu_haddr < STI_BASE) : dma_req_start;
    wire [AHB_ADDR_W-1:0] ahb_haddr    = cpu_req_active ? cpu_haddr[AHB_ADDR_W-1:0] : dma_ahb_addr[AHB_ADDR_W-1:0];
    wire [1:0]            ahb_htrans   = cpu_req_active ? cpu_htrans : (dma_req_start ? 2'b10 : 2'b00);
    wire                  ahb_hwrite   = cpu_req_active ? cpu_hwrite : dma_ahb_write;
    wire [2:0]            ahb_hsize    = cpu_req_active ? cpu_hsize  : 3'b010;
    wire [2:0]            ahb_hburst   = cpu_req_active ? cpu_hburst : 3'b000;
    wire [31:0]           ahb_hwdata   = dma_ahb_in_data_ff ? dma_ahb_wdata : cpu_hwdata;

    wire                  ahb_hready   = bus_data_is_sti_ff ? 1'b1 : dut_hreadyout;
    wire [31:0]           ahb_hrdata   = bus_data_is_sti_ff ? (saes_rdata | dma_rdata | mon_rdata) : dut_hrdata;
    wire                  ahb_hresp    = bus_data_is_sti_ff ? 1'b0 : dut_hresp;

    wire sti_wr_en = bus_data_is_sti_ff && bus_data_is_wr_ff;
    wire sti_rd_en = bus_data_is_sti_ff && !bus_data_is_wr_ff;
    wire dma_ahb_gnt_done = dma_ahb_in_data_ff && ahb_hready;

    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            bus_data_is_sti_ff <= 1'b0;
            bus_data_is_wr_ff  <= 1'b0;
            bus_data_addr_ff   <= 20'h0;
            dma_ahb_in_data_ff <= 1'b0;
        end else if (ahb_hready) begin
            if (cpu_req_active && (cpu_haddr >= STI_BASE)) begin
                bus_data_is_sti_ff <= 1'b1;
                bus_data_is_wr_ff  <= cpu_hwrite;
                bus_data_addr_ff   <= cpu_haddr;
                dma_ahb_in_data_ff <= 1'b0;
            end else begin
                bus_data_is_sti_ff <= 1'b0;
                bus_data_is_wr_ff  <= 1'b0;
                dma_ahb_in_data_ff <= dma_req_start;
            end
        end
    end

    //=========================================================================
    // DUT 例化 (u_dut)
    //=========================================================================
    aes_top #(
        .AHB_ADDR_W (AHB_ADDR_W)
    ) u_dut (
        .aes_hclk         (aes_hclk),
        .rst_n            (rst_n),
        .s_ahb_hsel       (ahb_hsel_dut),
        .s_ahb_haddr      (ahb_haddr),
        .s_ahb_htrans     (ahb_htrans),
        .s_ahb_hwrite     (ahb_hwrite),
        .s_ahb_hsize      (ahb_hsize),
        .s_ahb_hburst     (ahb_hburst),
        .s_ahb_hwdata     (ahb_hwdata),
        .s_ahb_hready     (ahb_hready),
        .m_ahb_hrdata     (dut_hrdata),
        .m_ahb_hreadyout  (dut_hreadyout),
        .m_ahb_hresp      (dut_hresp),
        .m_dma_in_req     (dma_in_req),
        .s_dma_in_ack     (dma_in_ack),
        .m_dma_out_req    (dma_out_req),
        .s_dma_out_ack    (dma_out_ack),
        .m_aes_it         (aes_it),
        .m_aes_itamp_out  (aes_itamp_out),
        .m_saes_key_req   (saes_key_req),
        .m_saes_keysize   (saes_keysize),
        .s_saes_key_valid (saes_key_valid),
        .s_saes_key_data  (saes_key_data),
        .s_saes_key_idx   (saes_key_idx),
        .s_saes_key_done  (saes_key_done),
        .s_saes_key_err   (saes_key_err)
    );

    //=========================================================================
    // 激励与监控从设备例化 (sti_*)
    //=========================================================================
    sti_saes #(.STI_ADDR(STI_SAES_BASE)) u_sti_saes (
        .clk              (aes_hclk),
        .rst_n            (rst_n),
        .s_wr_en          (sti_wr_en),
        .s_rd_en          (sti_rd_en),
        .s_addr           (bus_data_addr_ff),
        .s_wdata          (cpu_hwdata),
        .m_rdata          (saes_rdata),
        .i_saes_key_req   (saes_key_req),
        .i_saes_keysize   (saes_keysize),
        .o_saes_key_valid (saes_key_valid),
        .o_saes_key_data  (saes_key_data),
        .o_saes_key_idx   (saes_key_idx),
        .o_saes_key_done  (saes_key_done),
        .o_saes_key_err   (saes_key_err)
    );

    sti_dma #(.STI_ADDR(STI_DMA_BASE)) u_sti_dma (
        .clk            (aes_hclk),
        .rst_n          (rst_n),
        .s_wr_en        (sti_wr_en),
        .s_rd_en        (sti_rd_en),
        .s_addr         (bus_data_addr_ff),
        .s_wdata        (cpu_hwdata),
        .m_rdata        (dma_rdata),
        .i_dma_in_req   (dma_in_req),
        .o_dma_in_ack   (dma_in_ack),
        .i_dma_out_req  (dma_out_req),
        .o_dma_out_ack  (dma_out_ack),
        .o_ahb_req      (dma_ahb_req),
        .o_ahb_write    (dma_ahb_write),
        .o_ahb_addr     (dma_ahb_addr),
        .o_ahb_wdata    (dma_ahb_wdata),
        .i_ahb_gnt_done (dma_ahb_gnt_done),
        .i_ahb_rdata    (ahb_hrdata)
    );

    sti_mon #(.STI_ADDR(STI_MON_BASE)) u_sti_mon (
        .clk             (aes_hclk),
        .rst_n           (rst_n),
        .s_wr_en         (sti_wr_en),
        .s_rd_en         (sti_rd_en),
        .s_addr          (bus_data_addr_ff),
        .s_wdata         (cpu_hwdata),
        .m_rdata         (mon_rdata),
        .i_aes_it        (aes_it),
        .i_aes_itamp_out (aes_itamp_out),
        .i_dma_in_req    (dma_in_req),
        .i_dma_out_req   (dma_out_req),
        .i_saes_key_req  (saes_key_req),
        .i_saes_keysize  (saes_keysize)
    );

    //=========================================================================
    // AHB-Lite 总线功能任务 (cpu_write / cpu_read / cpu_read_check)
    //=========================================================================
    task cpu_bus_init;
    begin
        cpu_hsel   = 1'b0;
        cpu_haddr  = 20'h0;
        cpu_htrans = 2'b00;
        cpu_hwrite = 1'b0;
        cpu_hsize  = 3'b010;
        cpu_hburst = 3'b000;
        cpu_hwdata = 32'h0;
    end
    endtask

    task cpu_write;
        input [19:0] addr;
        input [31:0] data;
    begin
        @(posedge aes_hclk);
        while (!ahb_hready) @(posedge aes_hclk);
        #(0.1);
        cpu_hsel   = 1'b1;
        cpu_haddr  = addr;
        cpu_htrans = 2'b10;
        cpu_hwrite = 1'b1;
        cpu_hsize  = 3'b010;
        cpu_hburst = 3'b000;
        @(posedge aes_hclk);
        while (!ahb_hready) @(posedge aes_hclk);
        #(0.1);
        cpu_hsel   = 1'b0;
        cpu_htrans = 2'b00;
        cpu_hwrite = 1'b0;
        cpu_hwdata = data;
        @(posedge aes_hclk);
        while (!ahb_hready) @(posedge aes_hclk);
        #(0.1);
    end
    endtask

    task cpu_read;
        input  [19:0] addr;
        output [31:0] data;
    begin
        @(posedge aes_hclk);
        while (!ahb_hready) @(posedge aes_hclk);
        #(0.1);
        cpu_hsel   = 1'b1;
        cpu_haddr  = addr;
        cpu_htrans = 2'b10;
        cpu_hwrite = 1'b0;
        cpu_hsize  = 3'b010;
        cpu_hburst = 3'b000;
        @(posedge aes_hclk);
        while (!ahb_hready) @(posedge aes_hclk);
        #(0.1);
        cpu_hsel   = 1'b0;
        cpu_htrans = 2'b00;
        @(posedge aes_hclk);
        while (!ahb_hready) @(posedge aes_hclk);
        data = ahb_hrdata;
        #(0.1);
    end
    endtask

    task cpu_read_check;
        input [19:0] addr;
        input [31:0] exp_data;
        reg   [31:0] rdata;
    begin
        cpu_read(addr, rdata);
        if (rdata !== exp_data) begin
            $display("[ERROR] time= %0t, AHB Read 0x%5x = 0x%8x, MISMATCH, expected 0x%8x",
                     $time, addr, rdata, exp_data);
            $display("[FINISH] FAIL");
            $finish;
        end
    end
    endtask

    // 发起非法 AHB 访问并检查 2 周期 ERROR 响应
    task cpu_ahb_err_check;
        input [19:0] addr;
        input [1:0]  htrans;
        input        hwrite;
        input [2:0]  hsize;
        input [2:0]  hburst;
        input [31:0] wdata;
    begin
        @(posedge aes_hclk);
        while (!ahb_hready) @(posedge aes_hclk);
        #(0.1);
        cpu_hsel   = 1'b1;
        cpu_haddr  = addr;
        cpu_htrans = htrans;
        cpu_hwrite = hwrite;
        cpu_hsize  = hsize;
        cpu_hburst = hburst;
        @(posedge aes_hclk);
        while (!ahb_hready) @(posedge aes_hclk);
        #(0.1);
        cpu_hsel   = 1'b0;
        cpu_htrans = 2'b00;
        cpu_hwrite = 1'b0;
        cpu_hwdata = wdata;
        // ERROR 第1拍：hresp=1, hready=0
        if (ahb_hresp !== 1'b1 || ahb_hready !== 1'b0) begin
            $display("[ERROR] time= %0t, AHB ERR1 check failed hresp=%b hready=%b", $time, ahb_hresp, ahb_hready);
            $display("[FINISH] FAIL");
            $finish;
        end
        @(posedge aes_hclk);
        #(0.1);
        // ERROR 第2拍：hresp=1, hready=1
        if (ahb_hresp !== 1'b1 || ahb_hready !== 1'b1) begin
            $display("[ERROR] time= %0t, AHB ERR2 check failed hresp=%b hready=%b", $time, ahb_hresp, ahb_hready);
            $display("[FINISH] FAIL");
            $finish;
        end
    end
    endtask

    //=========================================================================
    // 可复用高层操作序列
    //=========================================================================
    task aes_load_key128;
        input [127:0] key128;
        input         desc_order;
    begin
        if (desc_order) begin
            cpu_write(REG_AES_KEYR3, key128[127:96]);
            cpu_write(REG_AES_KEYR2, key128[95:64]);
            cpu_write(REG_AES_KEYR1, key128[63:32]);
            cpu_write(REG_AES_KEYR0, key128[31:0]);
        end else begin
            cpu_write(REG_AES_KEYR0, key128[31:0]);
            cpu_write(REG_AES_KEYR1, key128[63:32]);
            cpu_write(REG_AES_KEYR2, key128[95:64]);
            cpu_write(REG_AES_KEYR3, key128[127:96]);
        end
    end
    endtask

    task aes_load_key256;
        input [255:0] key256;
        input         desc_order;
    begin
        if (desc_order) begin
            cpu_write(REG_AES_KEYR7, key256[255:224]);
            cpu_write(REG_AES_KEYR6, key256[223:192]);
            cpu_write(REG_AES_KEYR5, key256[191:160]);
            cpu_write(REG_AES_KEYR4, key256[159:128]);
            cpu_write(REG_AES_KEYR3, key256[127:96]);
            cpu_write(REG_AES_KEYR2, key256[95:64]);
            cpu_write(REG_AES_KEYR1, key256[63:32]);
            cpu_write(REG_AES_KEYR0, key256[31:0]);
        end else begin
            cpu_write(REG_AES_KEYR0, key256[31:0]);
            cpu_write(REG_AES_KEYR1, key256[63:32]);
            cpu_write(REG_AES_KEYR2, key256[95:64]);
            cpu_write(REG_AES_KEYR3, key256[127:96]);
            cpu_write(REG_AES_KEYR4, key256[159:128]);
            cpu_write(REG_AES_KEYR5, key256[191:160]);
            cpu_write(REG_AES_KEYR6, key256[223:192]);
            cpu_write(REG_AES_KEYR7, key256[255:224]);
        end
    end
    endtask

    task aes_load_iv;
        input [127:0] iv;
    begin
        cpu_write(REG_AES_IVR3, iv[127:96]);
        cpu_write(REG_AES_IVR2, iv[95:64]);
        cpu_write(REG_AES_IVR1, iv[63:32]);
        cpu_write(REG_AES_IVR0, iv[31:0]);
    end
    endtask

    task aes_wait_ccf;
        reg [31:0] isr_val;
        integer    polls;
    begin
        isr_val = 32'h0;
        polls   = 0;
        while ((isr_val[0] == 1'b0) && (polls < 500)) begin
            cpu_read(REG_AES_ISR, isr_val);
            polls = polls + 1;
        end
        if (isr_val[0] == 1'b0) begin
            $display("[ERROR] time= %0t, aes_wait_ccf timeout", $time);
            $display("[FINISH] FAIL");
            $finish;
        end
    end
    endtask

    task aes_clear_ccf;
    begin
        cpu_write(REG_AES_ICR, 32'h1);
    end
    endtask

    task aes_feed_block;
        input [127:0] blk;
    begin
        cpu_write(REG_AES_DINR, blk[127:96]);
        cpu_write(REG_AES_DINR, blk[95:64]);
        cpu_write(REG_AES_DINR, blk[63:32]);
        cpu_write(REG_AES_DINR, blk[31:0]);
    end
    endtask

    task aes_check_block;
        input [127:0] exp_blk;
    begin
        cpu_read_check(REG_AES_DOUTR, exp_blk[127:96]);
        cpu_read_check(REG_AES_DOUTR, exp_blk[95:64]);
        cpu_read_check(REG_AES_DOUTR, exp_blk[63:32]);
        cpu_read_check(REG_AES_DOUTR, exp_blk[31:0]);
    end
    endtask

    function [31:0] make_cr;
        input [1:0] kmod;
        input [3:0] npblb;
        input       ksize;
        input [2:0] chmod;
        input [1:0] gcmph;
        input       dmaout;
        input       dmain;
        input [1:0] mode;
        input [1:0] dtype;
        input       en;
    begin
        make_cr = { 1'b0
                  , 5'b0
                  , kmod
                  , npblb
                  , 1'b0
                  , ksize
                  , 1'b0
                  , chmod[2]
                  , 1'b0
                  , gcmph
                  , dmaout
                  , dmain
                  , 4'b0
                  , chmod[1:0]
                  , mode
                  , dtype
                  , en
                  };
    end
    endfunction
