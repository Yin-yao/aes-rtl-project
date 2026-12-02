`timescale 1ns/1ps

module aes_ahb_if_verify_tb;
    localparam AHB_ADDR_W   = 12;
    localparam DOUTR_ADDR   = 12'h01C;
    localparam AHB_ADDR_W32 = 32;

    // -------------------------------------------------------------------------
    // 时钟与复位
    // -------------------------------------------------------------------------
    reg aes_hclk;
    reg rst_n;

    initial aes_hclk = 1'b0;
    always #5 aes_hclk = ~aes_hclk;

    // -------------------------------------------------------------------------
    // 主 DUT (AHB_ADDR_W = 12) 接口信号
    // -------------------------------------------------------------------------
    reg                   s_ahb_hsel;
    reg  [AHB_ADDR_W-1:0] s_ahb_haddr;
    reg  [1:0]            s_ahb_htrans;
    reg                   s_ahb_hwrite;
    reg  [2:0]            s_ahb_hsize;
    reg  [2:0]            s_ahb_hburst;
    reg  [31:0]           s_ahb_hwdata;
    reg                   ext_bus_stall;  // 模拟其他从设备拉低全局 HREADY
    wire                  s_ahb_hready;
    wire [31:0]           m_ahb_hrdata;
    wire                  m_ahb_hreadyout;
    wire                  m_ahb_hresp;
    wire                  m_reg_wr_en;
    wire                  m_reg_rd_en;
    wire [AHB_ADDR_W-1:0] m_reg_addr;
    wire [31:0]           m_reg_wdata;
    wire [31:0]           s_reg_rdata;
    reg                   s_reg_ready;

    // 标准 AHB-Lite 总线 HREADY：本从设备就绪输出与外部从设备总线停顿与门
    assign s_ahb_hready = m_ahb_hreadyout & (~ext_bus_stall);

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

    // -------------------------------------------------------------------------
    // 辅助参数化 DUT (AHB_ADDR_W = 32)
    // -------------------------------------------------------------------------
    reg                     s32_ahb_hsel;
    reg  [AHB_ADDR_W32-1:0] s32_ahb_haddr;
    reg  [1:0]              s32_ahb_htrans;
    reg                     s32_ahb_hwrite;
    reg  [2:0]              s32_ahb_hsize;
    reg  [2:0]              s32_ahb_hburst;
    reg  [31:0]             s32_ahb_hwdata;
    wire                    s32_ahb_hready;
    wire [31:0]             m32_ahb_hrdata;
    wire                    m32_ahb_hreadyout;
    wire                    m32_ahb_hresp;
    wire                    m32_reg_wr_en;
    wire                    m32_reg_rd_en;
    wire [AHB_ADDR_W32-1:0] m32_reg_addr;
    wire [31:0]             m32_reg_wdata;
    reg  [31:0]             s32_reg_rdata;
    reg                     s32_reg_ready;

    assign s32_ahb_hready = m32_ahb_hreadyout;

    aes_ahb_if #(
        .AHB_ADDR_W (AHB_ADDR_W32)
    ) u_dut_32 (
        .aes_hclk        (aes_hclk),
        .rst_n           (rst_n),
        .s_ahb_hsel      (s32_ahb_hsel),
        .s_ahb_haddr     (s32_ahb_haddr),
        .s_ahb_htrans    (s32_ahb_htrans),
        .s_ahb_hwrite    (s32_ahb_hwrite),
        .s_ahb_hsize     (s32_ahb_hsize),
        .s_ahb_hburst    (s32_ahb_hburst),
        .s_ahb_hwdata    (s32_ahb_hwdata),
        .s_ahb_hready    (s32_ahb_hready),
        .m_ahb_hrdata    (m32_ahb_hrdata),
        .m_ahb_hreadyout (m32_ahb_hreadyout),
        .m_ahb_hresp     (m32_ahb_hresp),
        .m_reg_wr_en     (m32_reg_wr_en),
        .m_reg_rd_en     (m32_reg_rd_en),
        .m_reg_addr      (m32_reg_addr),
        .m_reg_wdata     (m32_reg_wdata),
        .s_reg_rdata     (s32_reg_rdata),
        .s_reg_ready     (s32_reg_ready)
    );

    // -------------------------------------------------------------------------
    // 带读副作用（DOUTR FIFO 指针）与反压支持的从设备模型
    // -------------------------------------------------------------------------
    reg [31:0] reg_mem    [0:1023];
    reg [31:0] doutr_fifo [0:7];
    integer    doutr_ptr;
    integer    doutr_commit_cnt;
    integer    wr_commit_cnt;
    integer    rd_commit_cnt;

    always @(posedge aes_hclk or negedge rst_n) begin
        if (!rst_n) begin
            // 仅重置计数器，reg_mem 模拟寄存器内容由软件或测试初始化
        end else begin
            if (m_reg_wr_en && s_reg_ready) begin
                reg_mem[m_reg_addr[11:2]] <= m_reg_wdata;
                wr_commit_cnt             <= wr_commit_cnt + 1;
            end
            if (m_reg_rd_en && s_reg_ready) begin
                rd_commit_cnt <= rd_commit_cnt + 1;
                if (m_reg_addr == DOUTR_ADDR) begin
                    doutr_ptr        <= (doutr_ptr + 1) & 7;
                    doutr_commit_cnt <= doutr_commit_cnt + 1;
                end
            end
        end
    end

    assign s_reg_rdata = (!m_reg_rd_en)              ? 32'hDEAD_C0DE :
                         (m_reg_addr == DOUTR_ADDR)  ? doutr_fifo[doutr_ptr & 7] :
                                                       reg_mem[m_reg_addr[11:2]];

    // -------------------------------------------------------------------------
    // 统计与错误计数
    // -------------------------------------------------------------------------
    integer err_cnt;
    integer pass_cnt;
    reg     monitor_en;

    task check_eq;
        input        cond;
        input [8*80-1:0] msg;
        begin
            if (!cond) begin
                $display("[FAIL] t=%0t: %0s", $time, msg);
                err_cnt = err_cnt + 1;
            end else begin
                pass_cnt = pass_cnt + 1;
            end
        end
    endtask

    // -------------------------------------------------------------------------
    // 连续协议不变量监视器 (每拍负沿检查半周期稳定值)
    // -------------------------------------------------------------------------
    reg                  prev_was_err1;
    reg                  prev_wait_active;
    reg                  prev_wr_en;
    reg                  prev_rd_en;
    reg [AHB_ADDR_W-1:0] prev_reg_addr;

    always @(negedge aes_hclk) begin
        if (!rst_n || !monitor_en) begin
            prev_was_err1    <= 1'b0;
            prev_wait_active <= 1'b0;
            prev_wr_en       <= 1'b0;
            prev_rd_en       <= 1'b0;
            prev_reg_addr    <= {AHB_ADDR_W{1'b0}};
        end else begin
            // 1. 读写使能绝不同时为高
            if (m_reg_wr_en && m_reg_rd_en) begin
                $display("[PROTO_ERR] t=%0t: m_reg_wr_en and m_reg_rd_en both high!", $time);
                err_cnt = err_cnt + 1;
            end

            // 2. ERROR 响应期间绝对禁止任何寄存器读写使能
            if (m_ahb_hresp && (m_reg_wr_en || m_reg_rd_en)) begin
                $display("[PROTO_ERR] t=%0t: reg access asserted during ERROR (wr=%b rd=%b)",
                         $time, m_reg_wr_en, m_reg_rd_en);
                err_cnt = err_cnt + 1;
            end

            // 3. 标准 AMBA AHB-Lite 两周期 ERROR 序列检查
            if (prev_was_err1) begin
                if (!(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b1)) begin
                    $display("[PROTO_ERR] t=%0t: ERR1 not followed by ERR2 (hresp=%b hreadyout=%b)",
                             $time, m_ahb_hresp, m_ahb_hreadyout);
                    err_cnt = err_cnt + 1;
                end
            end else begin
                if (m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b1) begin
                    $display("[PROTO_ERR] t=%0t: ERR2 observed without preceding ERR1!", $time);
                    err_cnt = err_cnt + 1;
                end
            end

            // 4. 数据相等待态稳定性检查：前一拍在数据相被 s_reg_ready=0 阻塞，本拍信号必须保持一致
            if (prev_wait_active) begin
                if (m_reg_wr_en !== prev_wr_en || m_reg_rd_en !== prev_rd_en || m_reg_addr !== prev_reg_addr) begin
                    $display("[PROTO_ERR] t=%0t: control/addr changed during wait state! wr(%b->%b) rd(%b->%b) addr(%03h->%03h)",
                             $time, prev_wr_en, m_reg_wr_en, prev_rd_en, m_reg_rd_en, prev_reg_addr, m_reg_addr);
                    err_cnt = err_cnt + 1;
                end
            end

            // 5. 数据相 s_reg_ready 与 m_ahb_hreadyout 一致性
            if ((m_reg_wr_en || m_reg_rd_en) && (m_ahb_hreadyout !== s_reg_ready)) begin
                $display("[PROTO_ERR] t=%0t: hreadyout(%b) != s_reg_ready(%b) during ST_DATA",
                         $time, m_ahb_hreadyout, s_reg_ready);
                err_cnt = err_cnt + 1;
            end

            prev_was_err1    <= (m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b0);
            prev_wait_active <= (m_reg_wr_en || m_reg_rd_en) && !s_reg_ready;
            prev_wr_en       <= m_reg_wr_en;
            prev_rd_en       <= m_reg_rd_en;
            prev_reg_addr    <= m_reg_addr;
        end
    end

    // -------------------------------------------------------------------------
    // 辅助驱动 Task：复位、空闲总线、单拍地址相配置
    // -------------------------------------------------------------------------
    task apply_sync_reset;
        begin
            monitor_en    = 1'b0;
            rst_n         = 1'b0;
            s_ahb_hsel    = 1'b0;
            s_ahb_haddr   = {AHB_ADDR_W{1'b0}};
            s_ahb_htrans  = 2'b00;
            s_ahb_hwrite  = 1'b0;
            s_ahb_hsize   = 3'b010;
            s_ahb_hburst  = 3'b000;
            s_ahb_hwdata  = 32'h0;
            ext_bus_stall = 1'b0;
            s_reg_ready   = 1'b1;

            s32_ahb_hsel   = 1'b0;
            s32_ahb_haddr  = 32'h0;
            s32_ahb_htrans = 2'b00;
            s32_ahb_hwrite = 1'b0;
            s32_ahb_hsize  = 3'b010;
            s32_ahb_hburst = 3'b000;
            s32_ahb_hwdata = 32'h0;
            s32_reg_rdata  = 32'h0;
            s32_reg_ready  = 1'b1;

            repeat (3) @(posedge aes_hclk);
            #1;
            check_eq(m_ahb_hreadyout === 1'b1 && m_ahb_hresp === 1'b0 &&
                     m_reg_wr_en === 1'b0 && m_reg_rd_en === 1'b0 && m_reg_addr === 12'h0,
                     "Reset outputs mismatch");
            @(posedge aes_hclk);
            rst_n      <= 1'b1;
            monitor_en <= 1'b1;
            @(posedge aes_hclk);
        end
    endtask

    task drive_idle_nba;
        begin
            s_ahb_hsel   <= 1'b0;
            s_ahb_htrans <= 2'b00;
            s_ahb_hwrite <= 1'b0;
            s_ahb_hsize  <= 3'b010;
            s_ahb_hburst <= 3'b000;
            s_ahb_haddr  <= 12'h000;
        end
    endtask

    task drive_req_nba;
        input                  hsel;
        input [1:0]            htrans;
        input                  hwrite;
        input [2:0]            hsize;
        input [2:0]            hburst;
        input [AHB_ADDR_W-1:0] haddr;
        begin
            s_ahb_hsel   <= hsel;
            s_ahb_htrans <= htrans;
            s_ahb_hwrite <= hwrite;
            s_ahb_hsize  <= hsize;
            s_ahb_hburst <= hburst;
            s_ahb_haddr  <= haddr;
        end
    endtask

    // -------------------------------------------------------------------------
    // TC1: 复位后 IDLE 状态检查
    // -------------------------------------------------------------------------
    task run_tc1_reset_idle;
        begin
            $display("--- Running TC1: Reset & Idle Checks ---");
            apply_sync_reset;
            @(negedge aes_hclk);
            check_eq(m_ahb_hreadyout === 1'b1, "TC1 hreadyout=1 in idle");
            check_eq(m_ahb_hresp === 1'b0,     "TC1 hresp=0 in idle");
            check_eq(m_reg_wr_en === 1'b0,     "TC1 wr_en=0 in idle");
            check_eq(m_reg_rd_en === 1'b0,     "TC1 rd_en=0 in idle");
        end
    endtask

    // -------------------------------------------------------------------------
    // TC2: 背靠背流水线读写 (W->R, R->W, W*8, R*8, 连续 DOUTR*4)
    // -------------------------------------------------------------------------
    task run_tc2_back_to_back;
        integer k;
        integer base_wr_cnt, base_rd_cnt, base_doutr_cnt;
        reg [31:0] rdata_cap [0:7];
        begin
            $display("--- Running TC2: Back-to-Back Pipelined R/W ---");
            base_wr_cnt    = wr_commit_cnt;
            base_rd_cnt    = rd_commit_cnt;
            base_doutr_cnt = doutr_commit_cnt;

            // 2.1 同地址 W -> R -> 同地址 R -> W -> R
            // T0: 发 W(0x004) 地址相
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h004);

            // T1: W(0x004) 数据相 + R(0x004) 地址相
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'h1122_3344;
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h004);
            @(negedge aes_hclk);
            check_eq(m_reg_wr_en === 1'b1 && m_reg_addr === 12'h004 && m_reg_wdata === 32'h1122_3344,
                     "TC2.1 W(0x004) data phase");

            // T2: R(0x004) 数据相 + W(0x004) 地址相 (R->W 同地址!)
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h004);
            @(negedge aes_hclk);
            check_eq(m_reg_rd_en === 1'b1 && m_reg_addr === 12'h004 && m_ahb_hrdata === 32'h1122_3344,
                     "TC2.1 W->R same-addr readback 11223344");

            // T3: W(0x004) 数据相 + R(0x004) 地址相
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'h5566_7788;
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h004);
            @(negedge aes_hclk);
            check_eq(m_reg_wr_en === 1'b1 && m_reg_addr === 12'h004 && m_reg_wdata === 32'h5566_7788,
                     "TC2.1 R->W overwrite data phase");

            // T4: R(0x004) 数据相 + IDLE
            @(posedge aes_hclk);
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_reg_rd_en === 1'b1 && m_ahb_hrdata === 32'h5566_7788,
                     "TC2.1 R->W->R verify overwritten 55667788");

            @(posedge aes_hclk);

            // 2.2 连续 8 笔背靠背写 (0x020 ~ 0x03C) 后无缝紧接连续 8 笔背靠背读
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h020);
            for (k = 0; k < 8; k = k + 1) begin
                @(posedge aes_hclk);
                s_ahb_hwdata <= 32'hA000_0000 + k;
                if (k < 7)
                    drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h020 + ((k + 1) << 2));
                else
                    drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h020); // 最后一笔写紧接第一笔读!
                @(negedge aes_hclk);
                check_eq(m_reg_wr_en === 1'b1 && m_reg_addr === (12'h020 + (k << 2)),
                         "TC2.2 burst-less 8x back-to-back write");
            end

            for (k = 0; k < 8; k = k + 1) begin
                @(posedge aes_hclk);
                if (k < 7)
                    drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h020 + ((k + 1) << 2));
                else
                    drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, DOUTR_ADDR); // 紧接连续 4 笔 DOUTR 读
                @(negedge aes_hclk);
                rdata_cap[k] = m_ahb_hrdata;
                check_eq(m_reg_rd_en === 1'b1 && rdata_cap[k] === (32'hA000_0000 + k),
                         "TC2.2 8x back-to-back read mismatch");
            end

            // 2.3 连续 4 笔背靠背 DOUTR 读 (验证指针每拍递增 1)
            for (k = 0; k < 4; k = k + 1) begin
                @(posedge aes_hclk);
                if (k < 3)
                    drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, DOUTR_ADDR);
                else
                    drive_idle_nba;
                @(negedge aes_hclk);
                check_eq(m_reg_rd_en === 1'b1 && m_ahb_hrdata === doutr_fifo[(k) & 7],
                         "TC2.3 back-to-back DOUTR read mismatch");
            end

            @(posedge aes_hclk);
            #1;
            check_eq((wr_commit_cnt - base_wr_cnt) == 10,   "TC2 total wr_commit_cnt == 10");
            check_eq((rd_commit_cnt - base_rd_cnt) == 14,   "TC2 total rd_commit_cnt == 14");
            check_eq((doutr_commit_cnt - base_doutr_cnt) == 4, "TC2 doutr_commit_cnt == 4");
        end
    endtask

    // -------------------------------------------------------------------------
    // TC3: HTRANS=IDLE/BUSY, hsel=0, hready=0 地址相屏蔽
    // -------------------------------------------------------------------------
    task run_tc3_phase_masking;
        integer base_wr_cnt, base_rd_cnt, base_doutr_cnt;
        begin
            $display("--- Running TC3: IDLE/BUSY/hsel=0/hready=0 Masking ---");
            // 预写 0x040 = 0xA5A5_5A5A
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h040);
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'hA5A5_5A5A;
            drive_idle_nba;
            @(posedge aes_hclk);
            #1;

            base_wr_cnt    = wr_commit_cnt;
            base_rd_cnt    = rd_commit_cnt;
            base_doutr_cnt = doutr_commit_cnt;

            // 3.1 HTRANS = IDLE(2'b00) 携带各种非法控制与写请求，必须完全屏蔽且 OKAY
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b00, 1'b1, 3'b000, 3'b011, 12'h043); // 8-bit INCR4 unaligned IDLE
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'hDEAD_DEAD;
            drive_req_nba(1'b1, 2'b00, 1'b0, 3'b001, 3'b111, DOUTR_ADDR); // 16-bit INCR16 IDLE read DOUTR
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b0 && m_ahb_hreadyout === 1'b1 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC3.1 IDLE with illegal fields masked");

            // 3.2 HTRANS = BUSY(2'b01) 携带非法控制，必须完全屏蔽且 OKAY
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b01, 1'b1, 3'b011, 3'b101, 12'h041); // 64-bit INCR8 unaligned BUSY
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'hDEAD_BEEF;
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b0 && m_ahb_hreadyout === 1'b1 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC3.2 BUSY with illegal fields masked");

            // 3.3 流水线中插入 BUSY：W(0x044) -> BUSY(非法写0x040) -> R(0x044)
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h044);
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'h2468_ACE0;
            drive_req_nba(1'b1, 2'b01, 1'b1, 3'b000, 3'b010, 12'h040); // BUSY 夹杂非法写
            @(negedge aes_hclk);
            check_eq(m_reg_wr_en === 1'b1 && m_reg_addr === 12'h044, "TC3.3 W(0x044) before BUSY");

            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'hBAD0_BAD0;
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h044); // 下一笔 R(0x044)
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b0 && m_ahb_hreadyout === 1'b1 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC3.3 BUSY phase returns OKAY without reg op");

            @(posedge aes_hclk);
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_reg_rd_en === 1'b1 && m_ahb_hrdata === 32'h2468_ACE0,
                     "TC3.3 R(0x044) after BUSY");

            // 3.4 s_ahb_hsel = 0 屏蔽 (NONSEQ & SEQ, 合法 & 非法)
            @(posedge aes_hclk);
            drive_req_nba(1'b0, 2'b10, 1'b1, 3'b010, 3'b000, 12'h040);
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'h9999_9999;
            drive_req_nba(1'b0, 2'b11, 1'b1, 3'b000, 3'b001, 12'h041);
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b0 && m_ahb_hreadyout === 1'b1 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC3.4 hsel=0 NONSEQ masked");
            @(posedge aes_hclk);
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b0 && m_ahb_hreadyout === 1'b1 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC3.4 hsel=0 SEQ illegal masked");

            // 3.5 s_ahb_hready = 0 屏蔽 (模拟其他从设备拉低 HREADY 两拍)
            // 先试在 hready=0 期间送入非法请求，必须完全被屏蔽；然后在 hready=1 之前 Master 改为合法读 0x040，才在 hready=1 拍采样！
            @(posedge aes_hclk);
            ext_bus_stall <= 1'b1;
            drive_req_nba(1'b1, 2'b11, 1'b1, 3'b000, 3'b011, 12'h041); // 非法请求但 hready=0
            @(posedge aes_hclk);
            // T+1: 上一拍 hready=0，不应进入 ERR1！继续保持 ext_bus_stall=1
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b0 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC3.5 hready=0 masked illegal req");

            @(posedge aes_hclk);
            // 释放 ext_bus_stall，且改送合法读 0x040
            ext_bus_stall <= 1'b0;
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h040);
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b0 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC3.5 addr phase of R(0x040) before sample");

            @(posedge aes_hclk);
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_reg_rd_en === 1'b1 && m_ahb_hrdata === 32'hA5A5_5A5A,
                     "TC3.5 R(0x040) unaffected by masked writes");

            @(posedge aes_hclk);
            #1;
            // wr_commit_cnt 只应增加 1 (0x044)，rd_commit_cnt 只应增加 2 (0x044, 0x040)，doutr 不变
            check_eq((wr_commit_cnt - base_wr_cnt) == 1,       "TC3 wr_commit_cnt == 1");
            check_eq((rd_commit_cnt - base_rd_cnt) == 2,       "TC3 rd_commit_cnt == 2");
            check_eq((doutr_commit_cnt - base_doutr_cnt) == 0, "TC3 doutr_commit_cnt == 0");
        end
    endtask

    // -------------------------------------------------------------------------
    // TC4: 多拍 s_reg_ready=0 反压稳定性与 DOUTR 读副作用防重入
    // -------------------------------------------------------------------------
    task run_tc4_wait_states_and_doutr;
        integer base_wr_cnt, base_doutr_cnt, prev_ptr;
        integer wait_cycles [0:3];
        integer idx, w;
        begin
            $display("--- Running TC4: Multi-Cycle s_reg_ready=0 & DOUTR Anti-Reentrancy ---");
            base_wr_cnt    = wr_commit_cnt;
            base_doutr_cnt = doutr_commit_cnt;

            // 4.1 3拍 s_reg_ready=0 写反压 + 流水线下一笔地址相在总线上保持
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h048);

            // 进入 W(0x048) 数据相，拉低 s_reg_ready 3 拍；同时流水线放 R(0x048) 在总线上
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'hCAFE_1234;
            s_reg_ready  <= 1'b0;
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h048);

            for (w = 0; w < 3; w = w + 1) begin
                @(negedge aes_hclk);
                check_eq(m_reg_wr_en === 1'b1 && m_reg_addr === 12'h048 &&
                         m_ahb_hreadyout === 1'b0 && m_ahb_hresp === 1'b0,
                         "TC4.1 write wait state stability");
                check_eq(wr_commit_cnt == base_wr_cnt, "TC4.1 write must NOT commit during wait");
                @(posedge aes_hclk);
                if (w == 2) s_reg_ready <= 1'b1; // 第3拍等待结束后释放 ready
            end

            // 第4拍：s_reg_ready=1，写完成拍；总线上保持的 R(0x048) 将在本拍末被采样！
            @(negedge aes_hclk);
            check_eq(m_reg_wr_en === 1'b1 && m_reg_addr === 12'h048 && m_ahb_hreadyout === 1'b1,
                     "TC4.1 write final ready cycle");
            @(posedge aes_hclk);
            // 此时上一拍写已提交，当前进入 R(0x048) 数据相；紧接发 DOUTR 读
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, DOUTR_ADDR);
            @(negedge aes_hclk);
            check_eq(wr_commit_cnt == (base_wr_cnt + 1), "TC4.1 wr_commit_cnt incremented once");
            check_eq(m_reg_rd_en === 1'b1 && m_reg_addr === 12'h048 && m_ahb_hrdata === 32'hCAFE_1234,
                     "TC4.1 pipelined R(0x048) after 3-cycle stalled write");

            // 4.2 连续 4 笔 DOUTR 读，每笔插入不同拍数的 s_reg_ready=0 反压 (3, 2, 4, 1 拍)
            wait_cycles[0] = 3;
            wait_cycles[1] = 2;
            wait_cycles[2] = 4;
            wait_cycles[3] = 1;

            for (idx = 0; idx < 4; idx = idx + 1) begin
                @(posedge aes_hclk);
                s_reg_ready <= 1'b0;
                if (idx < 3)
                    drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, DOUTR_ADDR);
                else
                    drive_idle_nba;
                #1;
                prev_ptr = doutr_ptr;

                for (w = 0; w < wait_cycles[idx]; w = w + 1) begin
                    @(negedge aes_hclk);
                    check_eq(m_reg_rd_en === 1'b1 && m_reg_addr === DOUTR_ADDR && m_ahb_hreadyout === 1'b0,
                             "TC4.2 DOUTR wait state rd_en/addr stable");
                    check_eq(doutr_ptr == prev_ptr, "TC4.2 DOUTR ptr MUST NOT increment during wait");
                    @(posedge aes_hclk);
                    if (w == wait_cycles[idx] - 1) s_reg_ready <= 1'b1;
                end

                // 释放 ready 的完成拍
                @(negedge aes_hclk);
                check_eq(m_reg_rd_en === 1'b1 && m_ahb_hreadyout === 1'b1 &&
                         m_ahb_hrdata === doutr_fifo[prev_ptr & 7],
                         "TC4.2 DOUTR data valid on ready cycle without skipping");
            end

            @(posedge aes_hclk);
            @(negedge aes_hclk);
            check_eq((doutr_commit_cnt - base_doutr_cnt) == 4,
                     "TC4.2 DOUTR committed exactly 4 times across 10 wait cycles");
        end
    endtask

    // -------------------------------------------------------------------------
    // TC5: 全覆盖非法访问两周期 ERROR (HSIZE, HBURST, HTRANS=SEQ, HADDR[1:0])
    // -------------------------------------------------------------------------
    task test_single_illegal_access;
        input                  hwrite;
        input [1:0]            htrans;
        input [2:0]            hsize;
        input [2:0]            hburst;
        input [AHB_ADDR_W-1:0] haddr;
        begin
            @(posedge aes_hclk);
            drive_req_nba(1'b1, htrans, hwrite, hsize, hburst, haddr);

            // ERR1 拍
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'hDEAD_BEEF;
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b0 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC5 ERR1 phase check");

            // ERR2 拍
            @(posedge aes_hclk);
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b1 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC5 ERR2 phase check");

            // 回到 IDLE
            @(posedge aes_hclk);
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b0 && m_ahb_hreadyout === 1'b1 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC5 return IDLE after ERR2");
        end
    endtask

    task run_tc5_all_illegal_accesses;
        integer i;
        integer base_wr_cnt, base_rd_cnt, base_doutr_cnt;
        begin
            $display("--- Running TC5: Full Coverage Illegal Accesses (2-Cycle ERROR) ---");
            // 预写 0x050 = 32'h1357_2468
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h050);
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'h1357_2468;
            drive_idle_nba;
            @(posedge aes_hclk);
            #1;

            base_wr_cnt    = wr_commit_cnt;
            base_rd_cnt    = rd_commit_cnt;
            base_doutr_cnt = doutr_commit_cnt;

            // 5.1 全枚举非法 HSIZE (3'b000..3'b111 except 3'b010), 读写各一次
            for (i = 0; i < 8; i = i + 1) begin
                if (i != 2) begin
                    test_single_illegal_access(1'b1, 2'b10, i[2:0], 3'b000, 12'h050);
                    test_single_illegal_access(1'b0, 2'b10, i[2:0], 3'b000, DOUTR_ADDR);
                end
            end

            // 5.2 全枚举非法 HBURST (3'b001..3'b111), 读写各一次
            for (i = 1; i < 8; i = i + 1) begin
                test_single_illegal_access(1'b1, 2'b10, 3'b010, i[2:0], 12'h050);
                test_single_illegal_access(1'b0, 2'b10, 3'b010, i[2:0], DOUTR_ADDR);
            end

            // 5.3 HTRANS = SEQ (2'b11), 读写各一次
            test_single_illegal_access(1'b1, 2'b11, 3'b010, 3'b000, 12'h050);
            test_single_illegal_access(1'b0, 2'b11, 3'b010, 3'b000, DOUTR_ADDR);

            // 5.4 HADDR[1:0] 非对齐 (01, 10, 11), 读写各一次
            for (i = 1; i < 4; i = i + 1) begin
                test_single_illegal_access(1'b1, 2'b10, 3'b010, 3'b000, 12'h050 | i[1:0]);
                test_single_illegal_access(1'b0, 2'b10, 3'b010, 3'b000, DOUTR_ADDR | i[1:0]);
            end

            // 检查全部非法访问未触发任何读写提交，且 0x050 原值完好
            check_eq(wr_commit_cnt == base_wr_cnt,       "TC5 zero wr_commit on all illegal writes");
            check_eq(rd_commit_cnt == base_rd_cnt,       "TC5 zero rd_commit on all illegal reads");
            check_eq(doutr_commit_cnt == base_doutr_cnt, "TC5 zero DOUTR commit on all illegal reads");

            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h050);
            @(posedge aes_hclk);
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_reg_rd_en === 1'b1 && m_ahb_hrdata === 32'h1357_2468,
                     "TC5 0x050 preserved intact");
            @(posedge aes_hclk);
        end
    endtask

    // -------------------------------------------------------------------------
    // TC6: ST_ERR2 周期紧接合法/非法新请求的无缝流水衔接
    // -------------------------------------------------------------------------
    task run_tc6_err2_pipelining;
        begin
            $display("--- Running TC6: ST_ERR2 Back-to-Back Pipelined Transitions ---");

            // 6.1 非法写 -> ST_ERR1 (Master保持合法写0x060) -> ST_ERR2 (采样合法写0x060) -> ST_DATA(写) -> 紧接合法读0x060
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b001, 3'b000, 12'h060); // 16-bit 非法

            // ERR1 拍：按照 AHB 协议，Master 在此拍驱动下一个请求 W(0x060)，并因 hready=0 保持到 ERR2
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h060);
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b0, "TC6.1 ERR1 phase");

            // ERR2 拍：Master 保持合法写 W(0x060)
            @(posedge aes_hclk);
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b1, "TC6.1 ERR2 phase");

            // 紧接着直接进入 W(0x060) 数据相！同时地址相发 R(0x060)
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'h7788_99AA;
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h060);
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b0 && m_ahb_hreadyout === 1'b1 &&
                     m_reg_wr_en === 1'b1 && m_reg_addr === 12'h060,
                     "TC6.1 ST_ERR2 -> ST_DATA seamless write");

            // R(0x060) 数据相 -> 同时发非法读 A(HSIZE=64bit)
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b011, 3'b000, 12'h060);
            @(negedge aes_hclk);
            check_eq(m_reg_rd_en === 1'b1 && m_ahb_hrdata === 32'h7788_99AA,
                     "TC6.1 pipelined readback 778899AA");

            // 6.2 ERR1(非法A) -> ERR2(紧接非法B: SEQ) -> ERR1(非法B) -> ERR2(紧接合法读0x060) -> ST_DATA(读0x060)
            @(posedge aes_hclk);
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b0, "TC6.2 Illegal A ERR1");

            // ERR2(A): 在总线上驱动非法 B (HTRANS=SEQ)
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b11, 1'b1, 3'b010, 3'b000, 12'h060);
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b1, "TC6.2 Illegal A ERR2");

            // 应无缝直接进入 Illegal B 的 ERR1！
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h060); // 准备在 ERR2(B) 接合法读
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b0, "TC6.2 Illegal B ERR1 seamless");

            // ERR2(B)
            @(posedge aes_hclk);
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b1, "TC6.2 Illegal B ERR2");

            // 应无缝直接进入合法读 0x060 的数据相！
            @(posedge aes_hclk);
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b0 && m_ahb_hreadyout === 1'b1 &&
                     m_reg_rd_en === 1'b1 && m_ahb_hrdata === 32'h7788_99AA,
                     "TC6.2 ST_ERR2 -> ST_DATA seamless read");

            // 6.3 带 2 拍 s_reg_ready=0 反压的合法写期间，总线保持非法请求，完成拍后无缝进入 ST_ERR1 -> ST_ERR2 -> IDLE
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h064);

            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'h5A5A_C3C3;
            s_reg_ready  <= 1'b0;
            // 在写等待期间总线放非法访问 (HSIZE=8bit, 地址0x064)
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b000, 3'b000, 12'h064);
            @(negedge aes_hclk);
            check_eq(m_reg_wr_en === 1'b1 && m_ahb_hreadyout === 1'b0 && m_ahb_hresp === 1'b0,
                     "TC6.3 stalled write cycle 1 ignores pipelined illegal req");

            @(posedge aes_hclk);
            @(negedge aes_hclk);
            check_eq(m_reg_wr_en === 1'b1 && m_ahb_hreadyout === 1'b0 && m_ahb_hresp === 1'b0,
                     "TC6.3 stalled write cycle 2 ignores pipelined illegal req");

            @(posedge aes_hclk);
            s_reg_ready <= 1'b1; // 释放等待，本拍完成合法写且采样非法请求
            @(negedge aes_hclk);
            check_eq(m_reg_wr_en === 1'b1 && m_ahb_hreadyout === 1'b1 && m_ahb_hresp === 1'b0,
                     "TC6.3 write ready cycle");

            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'hDEAD_DEAD;
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b0 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC6.3 seamless ST_DATA -> ST_ERR1");

            @(posedge aes_hclk);
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b1 && !m_reg_wr_en && !m_reg_rd_en,
                     "TC6.3 ST_ERR2");

            // 校验 0x064 已写入 5A5A_C3C3 且未被非法写覆盖
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h064);
            @(posedge aes_hclk);
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_reg_rd_en === 1'b1 && m_ahb_hrdata === 32'h5A5A_C3C3,
                     "TC6.3 verify 0x064 preserved 5A5A_C3C3");

            @(posedge aes_hclk);
        end
    endtask

    // -------------------------------------------------------------------------
    // TC7: 传输中途异步复位 rst_n 恢复测试 (ST_DATA-W/Wait, ST_DATA-R/Wait, ST_ERR1, ST_ERR2)
    // -------------------------------------------------------------------------
    task verify_async_reset_and_recover;
        input [8*40-1:0] label;
        begin
            // 在非时钟沿时刻异步拉低 rst_n
            #2;
            monitor_en = 1'b0;
            rst_n      = 1'b0;
            #1; // 在下一个时钟沿到来之前立即检查异步复位！
            check_eq(m_ahb_hreadyout === 1'b1 && m_ahb_hresp === 1'b0 &&
                     m_reg_wr_en === 1'b0 && m_reg_rd_en === 1'b0 && m_reg_addr === 12'h000,
                     label);

            // 保持复位 2 拍并清零输入
            s_reg_ready <= 1'b1;
            drive_idle_nba;
            repeat (2) @(posedge aes_hclk);
            rst_n      <= 1'b1;
            monitor_en <= 1'b1;
            @(posedge aes_hclk);

            // 恢复后立即执行一笔合法写-读验证
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h070);
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'hF00D_CAFE;
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h070);
            @(posedge aes_hclk);
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_reg_rd_en === 1'b1 && m_ahb_hrdata === 32'hF00D_CAFE,
                     "TC7 post-reset W->R recovery");
            @(posedge aes_hclk);
        end
    endtask

    task run_tc7_async_reset_recovery;
        begin
            $display("--- Running TC7: Mid-Transfer Async Reset Recovery ---");

            // 7.1 在 ST_DATA (写 + 反压等待) 中途异步复位
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h074);
            @(posedge aes_hclk);
            s_ahb_hwdata <= 32'hBAD1_BAD1;
            s_reg_ready  <= 1'b0;
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b000, 12'h078); // 总线上已有下一笔请求
            @(negedge aes_hclk);
            check_eq(m_reg_wr_en === 1'b1 && m_ahb_hreadyout === 1'b0, "TC7.1 in ST_DATA-W wait");
            verify_async_reset_and_recover("TC7.1 async reset during ST_DATA-W");

            // 7.2 在 ST_DATA (读 + 反压等待) 中途异步复位
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b0, 3'b010, 3'b000, 12'h070);
            @(posedge aes_hclk);
            s_reg_ready <= 1'b0;
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_reg_rd_en === 1'b1 && m_ahb_hreadyout === 1'b0, "TC7.2 in ST_DATA-R wait");
            verify_async_reset_and_recover("TC7.2 async reset during ST_DATA-R");

            // 7.3 在 ST_ERR1 中途异步复位
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b000, 3'b000, 12'h070);
            @(posedge aes_hclk);
            drive_idle_nba;
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b0, "TC7.3 in ST_ERR1");
            verify_async_reset_and_recover("TC7.3 async reset during ST_ERR1");

            // 7.4 在 ST_ERR2 中途异步复位
            @(posedge aes_hclk);
            drive_req_nba(1'b1, 2'b10, 1'b1, 3'b010, 3'b001, 12'h070);
            @(posedge aes_hclk);
            drive_idle_nba;
            @(posedge aes_hclk);
            @(negedge aes_hclk);
            check_eq(m_ahb_hresp === 1'b1 && m_ahb_hreadyout === 1'b1, "TC7.4 in ST_ERR2");
            verify_async_reset_and_recover("TC7.4 async reset during ST_ERR2");
        end
    endtask

    // -------------------------------------------------------------------------
    // TC8: 32-bit 参数化实例验证 (AHB_ADDR_W = 32)
    // -------------------------------------------------------------------------
    task run_tc8_param_32bit;
        reg [31:0] stored_val;
        begin
            $display("--- Running TC8: Parameterized AHB_ADDR_W=32 Check ---");
            stored_val = 32'h0;

            // 合法 32-bit 高地址写 32'hA500_FFFC
            @(posedge aes_hclk);
            s32_ahb_hsel   <= 1'b1;
            s32_ahb_htrans <= 2'b10;
            s32_ahb_hwrite <= 1'b1;
            s32_ahb_hsize  <= 3'b010;
            s32_ahb_hburst <= 3'b000;
            s32_ahb_haddr  <= 32'hA500_FFFC;

            @(posedge aes_hclk);
            s32_ahb_hwdata <= 32'h3232_A5A5;
            s32_ahb_hwrite <= 1'b0;
            s32_ahb_haddr  <= 32'hA500_FFFC;
            @(negedge aes_hclk);
            check_eq(m32_reg_wr_en === 1'b1 && m32_reg_addr === 32'hA500_FFFC && m32_reg_wdata === 32'h3232_A5A5,
                     "TC8 32-bit addr write");
            stored_val = m32_reg_wdata;

            @(posedge aes_hclk);
            s32_ahb_hsel   <= 1'b0;
            s32_ahb_htrans <= 2'b00;
            s32_reg_rdata  <= stored_val;
            @(negedge aes_hclk);
            check_eq(m32_reg_rd_en === 1'b1 && m32_reg_addr === 32'hA500_FFFC && m32_ahb_hrdata === 32'h3232_A5A5,
                     "TC8 32-bit addr read");

            // 非对齐 32-bit 地址 32'hA500_FFFD -> ERR1 -> ERR2
            @(posedge aes_hclk);
            s32_ahb_hsel   <= 1'b1;
            s32_ahb_htrans <= 2'b10;
            s32_ahb_hwrite <= 1'b1;
            s32_ahb_haddr  <= 32'hA500_FFFD;

            @(posedge aes_hclk);
            s32_ahb_hsel   <= 1'b0;
            s32_ahb_htrans <= 2'b00;
            @(negedge aes_hclk);
            check_eq(m32_ahb_hresp === 1'b1 && m32_ahb_hreadyout === 1'b0 && !m32_reg_wr_en,
                     "TC8 32-bit unaligned ERR1");

            @(posedge aes_hclk);
            @(negedge aes_hclk);
            check_eq(m32_ahb_hresp === 1'b1 && m32_ahb_hreadyout === 1'b1 && !m32_reg_wr_en,
                     "TC8 32-bit unaligned ERR2");
            @(posedge aes_hclk);
        end
    endtask

    // -------------------------------------------------------------------------
    // 主测试流程
    // -------------------------------------------------------------------------
    integer idx_init;
    initial begin
        err_cnt          = 0;
        pass_cnt         = 0;
        monitor_en       = 1'b0;
        doutr_ptr        = 0;
        doutr_commit_cnt = 0;
        wr_commit_cnt    = 0;
        rd_commit_cnt    = 0;

        for (idx_init = 0; idx_init < 1024; idx_init = idx_init + 1)
            reg_mem[idx_init] = 32'h0;
        for (idx_init = 0; idx_init < 8; idx_init = idx_init + 1)
            doutr_fifo[idx_init] = 32'hD000_0000 + (idx_init * 32'h0101_0101);

        run_tc1_reset_idle;
        run_tc2_back_to_back;
        run_tc3_phase_masking;
        run_tc4_wait_states_and_doutr;
        run_tc5_all_illegal_accesses;
        run_tc6_err2_pipelining;
        run_tc7_async_reset_recovery;
        run_tc8_param_32bit;

        $display("============================================================");
        $display("Verification Summary: pass_checks=%0d, err_cnt=%0d", pass_cnt, err_cnt);
        $display("============================================================");
        if (err_cnt == 0)
            $display("[FINISH] PASS");
        else
            $display("[FINISH] FAIL");
        $finish;
    end
endmodule
