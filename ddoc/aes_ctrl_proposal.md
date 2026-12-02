# 设计方案：aes_ctrl

## Function Description

`aes_ctrl` 是 AES 硬件加速器的主控调度引擎，协调 `aes_core` 与 `aes_ghash`，完整实现 ECB、CBC、CTR、GCM、GMAC、CCM 六种链式模式、ECB/CBC 解密密钥派生、`AES_IVRx`/`AES_SUSPRx` 上下文维护、末块有效字节掩码（`NPBLB`）以及双通道 DMA 单次请求握手。

## Ports

| 端口名 | 方向 | 位宽 | 复位值 | 说明 |
|---|---|---|---|---|
| `aes_hclk` | input | 1 | — | 工作时钟 |
| `rst_n` | input | 1 | — | 异步复位，低电平有效（同步释放） |
| `s_sw_rst` | input | 1 | — | 同步软件复位（高有效） |
| `s_keysize` | input | 1 | — | 密钥长度（`0`=128-bit，`1`=256-bit） |
| `m_dma_in_req` | output | 1 | `1'b0` | DMA 输入单次传输请求 |
| `s_dma_in_ack` | input | 1 | — | DMA 输入单次传输应答 |
| `m_dma_out_req` | output | 1 | `1'b0` | DMA 输出单次传输请求 |
| `s_dma_out_ack` | input | 1 | — | DMA 输出单次传输应答 |
| `s_en` | input | 1 | — | `AES_CR.EN` 使能电平 |
| `s_mode` | input | 2 | — | `AES_CR.MODE[1:0]` 操作模式 |
| `s_chmod` | input | 3 | — | `AES_CR.CHMOD[2:0]` 链式模式 |
| `s_gcmph` | input | 2 | — | `AES_CR.GCMPH[1:0]` GCM/CCM 阶段 |
| `s_gcmph_wr_pulse` | input | 1 | — | 软件写 `AES_CR` 更新 `GCMPH` 的脉冲 |
| `s_npblb` | input | 4 | — | `AES_CR.NPBLB[3:0]` 末块填充字节数 |
| `s_dmainen` | input | 1 | — | `AES_CR.DMAINEN` DMA 输入使能 |
| `s_dmaouten` | input | 1 | — | `AES_CR.DMAOUTEN` DMA 输出使能 |
| `s_din_block` | input | 128 | — | 拼装完成的 128-bit 输入块 |
| `s_din_valid` | input | 1 | — | 4 字输入就绪单周期脉冲 |
| `s_dout_done` | input | 1 | — | 4 字输出读完单周期脉冲 |
| `s_iv` | input | 128 | — | 当前 `AES_IVR3..0` 值 |
| `s_susp` | input | 256 | — | 当前 `AES_SUSPR7..0` 值 |
| `m_busy` | output | 1 | `1'b0` | 运算引擎忙碌状态 |
| `m_ccf_set` | output | 1 | `1'b0` | 置位 `CCF` 单周期脉冲 |
| `m_en_clr` | output | 1 | `1'b0` | 硬件自动清零 `EN` 单周期脉冲 |
| `m_in_phase` | output | 1 | `1'b0` | 输入阶段指示 |
| `m_out_phase` | output | 1 | `1'b0` | 输出阶段指示 |
| `m_din_noswap` | output | 1 | `1'b0` | 禁止对 `AES_DINR` 交换（GCM Final 长度块专用） |
| `m_dout_block` | output | 128 | `128'h0` | 待输出 128-bit 结果块 |
| `m_dout_load` | output | 1 | `1'b0` | 锁存输出块脉冲 |
| `m_iv_we` | output | 1 | `1'b0` | 更新 `AES_IVR3..0` 写使能脉冲 |
| `m_iv_wdata` | output | 128 | `128'h0` | 更新 `AES_IVR3..0` 数据 |
| `m_susp_we` | output | 1 | `1'b0` | 更新 `AES_SUSPR7..0` 写使能脉冲 |
| `m_susp_wdata` | output | 256 | `256'h0` | 更新 `AES_SUSPR7..0` 数据 |
| `m_fault` | output | 1 | `1'b0` | 非法状态故障脉冲 |
| `m_core_start` | output | 1 | `1'b0` | 启动 `aes_core` 单周期脉冲 |
| `m_core_op` | output | 2 | `2'd0` | `aes_core` 操作模式 |
| `m_core_din` | output | 128 | `128'h0` | 送入 `aes_core` 的 128-bit 数据块 |
| `s_core_dout` | input | 128 | — | 来自 `aes_core` 的输出块 |
| `s_core_done` | input | 1 | — | `aes_core` 完成脉冲 |
| `s_core_busy` | input | 1 | — | `aes_core` 忙碌标志 |
| `m_gh_start` | output | 1 | `1'b0` | 启动 `aes_ghash` 单周期脉冲 |
| `m_gh_x` | output | 128 | `128'h0` | 送入 `aes_ghash` 的操作数 $X$ |
| `m_gh_h` | output | 128 | `128'h0` | 送入 `aes_ghash` 的子密钥 $H$ |
| `s_gh_z` | input | 128 | — | 来自 `aes_ghash` 的乘法结果 $Z$ |
| `s_gh_done` | input | 1 | — | `aes_ghash` 完成脉冲 |
| `s_gh_busy` | input | 1 | — | `aes_ghash` 忙碌标志 |

## Parameters

无。

## Architecture

### 数据通路与控制通路图

```mermaid
flowchart TB
    RF["aes_regfile 接口<br/>s_en / s_mode / s_chmod / s_gcmph / s_din_* / s_iv / s_susp"] --> FSM["主控 FSM (ctrl_state_ff)"]
    FSM --> DMA["DMA 单次握手计数 (P3: dma_in_cnt_ff / dma_out_cnt_ff)"]
    s_din_block --> DIN_MUX["AES_CORE 输入多路选择<br/>(din / din^iv / iv / 0 / susp_y^din / ctr0)"]
    DIN_MUX --> CORE["aes_core"]
    CORE --> OUT_MUX["输出/IV/SUSP 更新路由"]
    OUT_MUX --> GH_MUX["GHASH 掩码与 NPBLB 字节清零"]
    GH_MUX --> GH["aes_ghash"]
    GH --> OUT_MUX
```

### 命中设计模式

- **P3（带回绕与选通脉冲的计数器）**：`dma_in_cnt_ff[1:0]` 与 `dma_out_cnt_ff[1:0]` 追踪每块 4 次 DMA 单次字传输，收到第 4 个 ack 后停止拉高对应请求并复位字计数。
- **P7（脉冲 ↔ 电平转换）**：`en_d1_ff` 检测 `s_en` 上升沿，确保仅在使能有效且状态机位于空闲时发起初始化/派生流程；若软件在任一时刻清零 `s_en`，立即中止并回归 `ST_IDLE`。

### FSM 设计

- **主控状态机（`ctrl_state_ff`，13 态，4-bit `localparam` 二进制编码，含 `default` 置 `m_fault=1` 并恢复 `ST_IDLE`）**：
  - `ST_IDLE` (`4'd0`)：空闲等待 `s_en == 1`；若 `s_mode == 2'b01` 且 `s_chmod inside {0,1}` → `ST_KEY_DERIV`；若 `s_chmod == 3'd3 && s_gcmph == 2'b00` → `ST_GCM_INIT`；若 `s_chmod == 3'd4 && s_gcmph == 2'b00` → `ST_CCM_INIT`；若 `s_chmod == 3'd4 && s_gcmph == 2'b11` → `ST_CCM_FINAL`；其余合法工作配置 → `ST_WAIT_IN`；若为保留模式编码（如 `s_mode == 2'b11` 或 `s_chmod > 3'd4` 或 GCM/CCM 配 `MODE=1`）→ 触发 `m_fault=1` 回 `ST_IDLE`。
  - `ST_KEY_DERIV` (`4'd1`)：等待 `s_core_done`，发 `m_ccf_set` 与 `m_en_clr` 后回 `ST_IDLE`。
  - `ST_GCM_INIT` (`4'd2`)：等待 `s_core_done`（加密 `128'h0` 得 `H`），更新 `SUSPR = {s_core_dout, 128'h0}`，发 `m_ccf_set` 与 `m_en_clr` 后回 `ST_IDLE`。
  - `ST_CCM_INIT` (`4'd3`)：等待 `s_core_done`（加密 `B0` 得 `X1`），更新 `SUSPR = {CTR0, s_core_dout}`，发 `m_ccf_set` 与 `m_en_clr` 后回 `ST_IDLE`。
  - `ST_WAIT_IN` (`4'd4`)：拉高 `m_in_phase`；若处于 `CCM` 且收到 `s_gcmph_wr_pulse && s_gcmph == 2'b11` → 立即启动 `aes_core(CTR0)` 转 `ST_CCM_FINAL`；否则等待 `s_din_valid`：
    - `GCM Header` → 启动 `aes_ghash` 转 `ST_GCM_HDR_GH`；
    - `GCM Final` → 启动 `aes_ghash` 转 `ST_GCM_FIN_GH`；
    - 其余模式（ECB/CBC/CTR/GCM Payload/CCM Header/CCM Payload）→ 启动 `aes_core` 转 `ST_CORE_RUN`。
  - `ST_CORE_RUN` (`4'd5`)：等待 `s_core_done`：
    - `ECB` → 锁存输出，发 `m_dout_load`、`m_ccf_set` 转 `ST_WAIT_OUT`；
    - `CBC` → 更新 `IV`（加密用 `s_core_dout`，解密用 `din_lat_ff`），输出（加密 `s_core_dout`，解密 `s_core_dout ^ s_iv`），发 `m_dout_load`、`m_ccf_set` 转 `ST_WAIT_OUT`；
    - `CTR` → 更新 `IV[31:0] + 1`，输出 `s_core_dout ^ din_lat_ff`，发 `m_dout_load`、`m_ccf_set` 转 `ST_WAIT_OUT`；
    - `GCM Payload` → 算得 `out_buf_ff <= s_core_dout ^ din_lat_ff`，更新 `IV[31:0] + 1`，对密文低 `s_npblb` 字节掩码（仅加密）并启动 `aes_ghash` 转 `ST_GCM_PAY_GH`；
    - `CCM Header` → 更新 `SUSPR[127:0] = s_core_dout`，发 `m_ccf_set` 回 `ST_WAIT_IN`；
    - `CCM Payload` → 算得 `out_buf_ff <= s_core_dout ^ din_lat_ff`，按 `B0[122:120]` 对应的计数器字段加 1 更新 `IV`，提取明文块（解密时按 `s_npblb` 清零低端字节）并启动 `aes_core(X ^ pt_blk)` 转 `ST_CCM_PAY_MAC`。
  - `ST_GCM_HDR_GH` (`4'd6`)：等待 `s_gh_done`，更新 `SUSPR[127:0] = s_gh_z`，发 `m_ccf_set` 回 `ST_WAIT_IN`。
  - `ST_GCM_PAY_GH` (`4'd7`)：等待 `s_gh_done`，更新 `SUSPR[127:0] = s_gh_z`，输出 `out_buf_ff`，发 `m_dout_load`、`m_ccf_set` 转 `ST_WAIT_OUT`。
  - `ST_GCM_FIN_GH` (`4'd8`)：等待 `s_gh_done`，更新 `SUSPR[127:0] = s_gh_z`，启动 `aes_core({s_iv[127:32], 32'h1})` 转 `ST_GCM_FIN_AES`。
  - `ST_GCM_FIN_AES` (`4'd9`)：等待 `s_core_done`，输出 `Tag = s_core_dout ^ s_susp[127:0]`，发 `m_dout_load`、`m_ccf_set` 转 `ST_WAIT_OUT`。
  - `ST_CCM_PAY_MAC` (`4'd10`)：等待 `s_core_done`，更新 `SUSPR[127:0] = s_core_dout`，输出 `out_buf_ff`，发 `m_dout_load`、`m_ccf_set` 转 `ST_WAIT_OUT`。
  - `ST_CCM_FINAL` (`4'd11`)：等待 `s_core_done`，输出 `EncTAG = s_core_dout ^ s_susp[127:0]`，发 `m_dout_load`、`m_ccf_set` 转 `ST_WAIT_OUT`。
  - `ST_WAIT_OUT` (`4'd12`)：拉高 `m_out_phase` 等待 `s_dout_done`，完成后返回 `ST_WAIT_IN`（若在等待输出期间软件把 `GCMPH` 切为 Final 且不等待输出——标准流程需先读出最后一块再写 Final——此处等待 `s_dout_done` 后回 `ST_WAIT_IN` 响应新阶段）。

### 存储清单

| 寄存器名 | 位宽 | 复位值 | 说明 |
|---|---|---|---|
| `ctrl_state_ff` | 4 | `ST_IDLE` | 主控状态机当前状态 |
| `din_lat_ff` | 128 | `128'h0` | 锁存当前输入块（供 CTR/CBC/GCM/CCM 异或与更新） |
| `out_buf_ff` | 128 | `128'h0` | 暂存待输出 Payload 结果（等待 GHASH/CBC-MAC 后一起交出） |
| `en_d1_ff` | 1 | `1'b0` | `s_en` 延迟一拍（P7） |
| `dma_in_cnt_ff` / `dma_out_cnt_ff` | 2×2 | `2'd0` | 4 字 DMA 单次握手计数（P3） |
| `dma_in_wait_ack_ff` / `dma_out_wait_ack_ff` | 2×1 | `1'b0` | 防止同字重复发请求的在途标志 |

### 决策说明

- 将 GCM Payload 的 GHASH 运算与 CCM Payload 的 CBC-MAC 运算都安排在产生 `out_buf_ff` 后、拉高 `m_ccf_set` 之前完成，可确保软件读到 `CCF=1` 时 `AES_SR.BUSY` 已严格清零、且 `AES_SUSPR0..7` 已是最新状态（完全满足 RM0481 第 39.4.11 节 Suspend 检查 `BUSY==0` 要求）。

## Algorithm

- **`NPBLB[3:0]` 字节清零掩码**：对 128-bit 块 `blk` 按字节索引 `b = 0..15`（字节 `0` 为 `[7:0]`，字节 `15` 为 `[127:120]`），当 `b < s_npblb` 时置为 `8'h00`，否则保留原值。
- **CCM `CTR0` 构造**：由 `B0 = s_iv` 清高 5 位（`[127:123] <= 5'b0`）并清最低字节位 `[0] <= 1'b0`（因 Table 389 规定软件已将 Q 计数字段清零并仅置 bit0=1）。Payload 阶段更新 `IV` 计数器仅对低 64 位递增，确保 `Nonce`（最高 7..13 字节）永不被进位破坏。

## Timing

- 状态切换与 `aes_core` / `aes_ghash` 协同开销为 0–1 拍：
  - ECB / CBC / CTR 单块运算：12 拍（128-bit）或 16 拍（256-bit）。
  - GCM Payload 单块：AES(12/16 拍) + GHASH(17 拍) ≈ 29/33 拍。
  - CCM Payload 单块：AES_CTR(12/16 拍) + AES_MAC(12/16 拍) ≈ 24/32 拍。

## Implementation Notes (vfill)

- 已完成纯 Verilog-2005 RTL 实现（`rtl/aes_ctrl.v`），移除全部 `//@` 标记。
- **实现偏离与补充细节（已同步校准至 `doc/aes_ctrl.md`）**：
  1. **防重入保护 `en_eff = s_en && !m_en_clr`**：由于 `aes_regfile` 对 `s_en_clr` 寄存一拍清零 `en_ff`，`aes_ctrl` 在 `ST_KEY_DERIV`/`ST_GCM_INIT`/`ST_CCM_INIT` 完成发出 `m_en_clr` 的下一拍通过 `en_eff` 屏蔽 `s_en` 并配合 `!s_core_busy && !s_gh_busy` 保护，防止单拍假重入。
  2. **CCM Init 自动派生 `CTR0` 与 `CTR1`**：由 `B0`（`s_iv`）按 `q_m1 = B0[122:120]` 清高 5 位和低 `(q_m1+1)` 字节构造 `CTR0` 存入 `AES_SUSPR[255:128]`，同时生成 `CTR1 = CTR0 | 128'h1` 经 `m_iv_we` 写回 `AES_IVR3..0`，使后续 Payload 阶段直接递增低 `q` 字节计数器即可，不污染高位 Nonce。
- 使用 `iverilog -g2005 -Wall -Wno-timescale` 检查零警告零错误通过；`tb/aes_ctrl/aes_ctrl_tb.sv` 联编 `aes_key_exp`/`aes_core`/`aes_ghash` 实测 CBC-128 加解密、CTR-128、GCM-128（含 AAD + 非对齐末块 `NPBLB=12`）、GMAC-128、CCM-128（RM0481 C.1 示例）与 DMA 双通道握手全部通过（`[FINISH] PASS`）。
