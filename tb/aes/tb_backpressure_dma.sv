`timescale 1ns/1ps

module tb_backpressure_dma;
    localparam integer T_AES_HCLK = 10;
    localparam integer AHB_ADDR_W = 12;

    reg aes_hclk;
    reg rst_n;

`include "clock.vh"
`include "dut.vh"

    initial begin
        #300000;
        $display("[ERROR] time= %0t, watchdog timeout", $time);
        $display("[FINISH] FAIL");
        $finish;
    end

    localparam [127:0] K128 = 128'h2b7e1516_28aed2a6_abf71588_09cf4f3c;
    localparam [127:0] P1   = 128'h6bc1bee2_2e409f96_e93d7e11_7393172a;
    localparam [127:0] P2   = 128'hae2d8a57_1e03ac9c_9eb76fac_45af8e51;
    localparam [127:0] C1   = 128'h3ad77bb4_0d7a3660_a89ecaf3_2466ef97;
    localparam [127:0] C2   = 128'hf5d3d585_03b9699d_e785895a_96fdbaaf;

    reg [31:0] out_cnt;
    integer polls;

    initial begin
        cpu_bus_init();
        @(posedge rst_n);
        repeat (2) @(posedge aes_hclk);

        // 1. 装载 2 块明文进 sti_dma IN_BUF[0..7]，设置慢速反压节流 RATE=5
        cpu_write(STI_DMA_BASE + DMA_OFF_CLR,  32'd1);
        cpu_write(STI_DMA_BASE + DMA_OFF_RATE, 32'd5);
        cpu_write(STI_DMA_BASE + DMA_OFF_INBUF + 0*4, P1[127:96]);
        cpu_write(STI_DMA_BASE + DMA_OFF_INBUF + 1*4, P1[95:64]);
        cpu_write(STI_DMA_BASE + DMA_OFF_INBUF + 2*4, P1[63:32]);
        cpu_write(STI_DMA_BASE + DMA_OFF_INBUF + 3*4, P1[31:0]);
        cpu_write(STI_DMA_BASE + DMA_OFF_INBUF + 4*4, P2[127:96]);
        cpu_write(STI_DMA_BASE + DMA_OFF_INBUF + 5*4, P2[95:64]);
        cpu_write(STI_DMA_BASE + DMA_OFF_INBUF + 6*4, P2[63:32]);
        cpu_write(STI_DMA_BASE + DMA_OFF_INBUF + 7*4, P2[31:0]);

        // 2. 配置 AES 为 ECB-128 加密 + 双通道 DMA (DMAINEN=1, DMAOUTEN=1)
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b1, 1'b1, 2'd0, 2'd0, 1'b0));
        aes_load_key128(K128, 1'b0);

        // 启用 sti_dma 与 AES
        cpu_write(STI_DMA_BASE + DMA_OFF_ENA, 32'h3);
        cpu_write(REG_AES_CR, make_cr(2'd0, 4'd0, 1'b0, 3'd0, 2'd0, 1'b1, 1'b1, 2'd0, 2'd0, 1'b1));

        // 轮询等待 DMA 输出 8 个字完成
        out_cnt = 32'd0;
        for (polls = 0; polls < 400 && out_cnt < 32'd8; polls = polls + 1) begin
            cpu_read(STI_DMA_BASE + DMA_OFF_OUTCNT, out_cnt);
        end
        cpu_read_check(STI_DMA_BASE + DMA_OFF_INCNT,  32'd8);
        cpu_read_check(STI_DMA_BASE + DMA_OFF_OUTCNT, 32'd8);

        // 验证 DMA 读完后 CCF 保持置位，直到切回软件模式写 AES_ICR.CCF=1 清除
        cpu_read_check(REG_AES_ISR, 32'h0000_0001);
        cpu_write(REG_AES_ICR, 32'h0000_0001);
        cpu_read_check(REG_AES_ISR, 32'h0000_0000);

        // 核对捕获到的 2 块密文
        cpu_read_check(STI_DMA_BASE + DMA_OFF_OUTBUF + 0*4, C1[127:96]);
        cpu_read_check(STI_DMA_BASE + DMA_OFF_OUTBUF + 1*4, C1[95:64]);
        cpu_read_check(STI_DMA_BASE + DMA_OFF_OUTBUF + 2*4, C1[63:32]);
        cpu_read_check(STI_DMA_BASE + DMA_OFF_OUTBUF + 3*4, C1[31:0]);
        cpu_read_check(STI_DMA_BASE + DMA_OFF_OUTBUF + 4*4, C2[127:96]);
        cpu_read_check(STI_DMA_BASE + DMA_OFF_OUTBUF + 5*4, C2[95:64]);
        cpu_read_check(STI_DMA_BASE + DMA_OFF_OUTBUF + 6*4, C2[63:32]);
        cpu_read_check(STI_DMA_BASE + DMA_OFF_OUTBUF + 7*4, C2[31:0]);

        // 3. 验证关闭 EN 时 DMA 请求信号 (m_dma_in_req / m_dma_out_req) 立即撤销
        cpu_write(STI_DMA_BASE + DMA_OFF_ENA, 32'h0);
        repeat (5) @(posedge aes_hclk);
        cpu_write(REG_AES_CR, 32'h0);
        cpu_read_check(STI_MON_BASE + MON_OFF_PINS, 32'h0000_0000);

        $display("[FINISH] PASS");
        $finish;
    end
endmodule
