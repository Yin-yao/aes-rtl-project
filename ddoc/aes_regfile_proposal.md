# 设计方案：aes_regfile

## Function Description

`aes_regfile` 实现 STM32 RM0481 第 39 章规定的全部寄存器（偏移 `0x000–0x308`）、`AES_KEYRx` 写序校验、SAES 共享密钥自动加载接口、`AES_DINR`/`AES_DOUTR` 4 字缓冲与 `DATATYPE[1:0]` 数据交换、`AES_IVRx`/`AES_SUSPRx` 维护、软件复位 `IPRST`、读写错误标志 `RDERRF`/`WRERRF`、防篡改锁定 `m_aes_itamp_out` 与中断信号汇聚。

## Ports

| 端口名 | 方向 | 位宽 | 复位值 | 说明 |
|---|---|---|---|---|
| `aes_hclk` | input | 1 | — | 工作时钟 |
| `rst_n` | input | 1 | — | 异步复位，低电平有效（同步释放） |
| `s_reg_wr_en` | input | 1 | — | 来自 `aes_ahb_if` 的写使能 |
| `s_reg_rd_en` | input | 1 | — | 来自 `aes_ahb_if` 的读使能 |
| `s_reg_addr` | input | `AHB_ADDR_W` | — | 寄存器字节偏移地址 |
| `s_reg_wdata` | input | 32 | — | 寄存器写数据 |
| `m_reg_rdata` | output | 32 | `32'h0` | 寄存器读数据 |
| `m_reg_ready` | output | 1 | `1'b1` | 寄存器访问就绪信号 |
| `m_aes_it` | output | 1 | `1'b0` | AES 中断请求输出 |
| `m_aes_itamp_out` | output | 1 | `1'b0` | 防篡改故障输出（锁定至硬件复位） |
| `m_saes_key_req` | output | 1 | `1'b0` | SAES 共享密钥加载请求 |
| `m_saes_keysize` | output | 1 | `1'b0` | 期望共享密钥长度 |
| `s_saes_key_valid` | input | 1 | — | SAES 密钥字有效脉冲 |
| `s_saes_key_data` | input | 32 | — | SAES 密钥字数据 |
| `s_saes_key_idx` | input | 3 | — | SAES 密钥字索引 |
| `s_saes_key_done` | input | 1 | — | SAES 密钥加载完成脉冲 |
| `s_saes_key_err` | input | 1 | — | SAES 密钥加载错误脉冲 |
| `m_sw_rst` | output | 1 | `1'b0` | 同步软件复位电平（高有效） |
| `m_keysize` | output | 1 | `1'b0` | 当前 `AES_CR.KEYSIZE` |
| `m_en` | output | 1 | `1'b0` | 当前 `AES_CR.EN` |
| `m_mode` | output | 2 | `2'b00` | 当前 `AES_CR.MODE[1:0]` |
| `m_chmod` | output | 3 | `3'b000` | 当前 `AES_CR.CHMOD[2:0]` |
| `m_gcmph` | output | 2 | `2'b00` | 当前 `AES_CR.GCMPH[1:0]` |
| `m_gcmph_wr_pulse` | output | 1 | `1'b0` | 更新 `GCMPH` 的单周期写脉冲 |
| `m_npblb` | output | 4 | `4'd0` | 当前 `AES_CR.NPBLB[3:0]` |
| `m_dmainen` | output | 1 | `1'b0` | 当前 `AES_CR.DMAINEN` |
| `m_dmaouten` | output | 1 | `1'b0` | 当前 `AES_CR.DMAOUTEN` |
| `m_din_block` | output | 128 | `128'h0` | 拼装与交换后的 128-bit 输入块 |
| `m_din_valid` | output | 1 | `1'b0` | 4 次 `AES_DINR` 写入完成脉冲 |
| `m_dout_done` | output | 1 | `1'b0` | 4 次 `AES_DOUTR` 读取完成脉冲 |
| `m_iv` | output | 128 | `128'h0` | 当前 `AES_IVR3..0` 值 |
| `m_susp` | output | 256 | `256'h0` | 当前 `AES_SUSPR7..0` 值 |
| `s_ctrl_busy` | input | 1 | — | `aes_ctrl` 忙碌标志 |
| `s_ccf_set` | input | 1 | — | 置位 `CCF` 脉冲 |
| `s_en_clr` | input | 1 | — | 硬件自动清零 `EN` 脉冲 |
| `s_in_phase` | input | 1 | — | 输入阶段允许标志 |
| `s_out_phase` | input | 1 | — | 输出阶段允许标志 |
| `s_din_noswap` | input | 1 | — | 禁止 `AES_DINR` 交换标志 |
| `s_dout_block` | input | 128 | — | 待输出 128-bit 结果块 |
| `s_dout_load` | input | 1 | — | 锁存输出块脉冲 |
| `s_iv_we` | input | 1 | — | 硬件更新 `AES_IVRx` 写使能 |
| `s_iv_wdata` | input | 128 | — | 硬件更新 `AES_IVRx` 数据 |
| `s_susp_we` | input | 1 | — | 硬件更新 `AES_SUSPRx` 写使能 |
| `s_susp_wdata` | input | 256 | — | 硬件更新 `AES_SUSPRx` 数据 |
| `s_ctrl_fault` | input | 1 | — | `aes_ctrl` 非法故障脉冲 |
| `m_key` | output | 256 | `256'h0` | 当前 256-bit 密钥 |
| `m_key_clr` | output | 1 | `1'b0` | 清除派生解密密钥脉冲 |

## Parameters

| 参数名 | 默认值 | 合法范围 | 说明 |
|---|---|---|---|
| `AHB_ADDR_W` | `12` | `10–32` | 寄存器字节偏移地址位宽 |

## Architecture

### 数据通路与控制通路图

```mermaid
flowchart TB
    BUS["s_reg_wr_en / s_reg_rd_en / s_reg_addr / s_reg_wdata"] --> DEC["地址译码与写保护"]
    DEC --> CR["AES_CR / IVR / SUSPR / IER"]
    DEC --> KSEQ["密钥写序 FSM (KSEQ_*)"]
    DEC --> W1C["粘滞状态位 (P5: CCF/RWEIF/KEIF)"]
    SAES["SAES 共享密钥 FSM (SAES_*)"] --> KEY["AES_KEYR0..7 & KEYVALID"]
    KSEQ --> KEY
    DEC --> DIN["DINR 4字缓冲 + swap (P3)"]
    s_dout_block --> DOUT["DOUTR 4字缓冲 + swap (P3)"]
    TAMPER["tamper_lock_ff (P5 set-once)"] --> KEY
    W1C --> IT["m_aes_it"]
```

### 命中设计模式

- **P3（带回绕与选通脉冲的计数器）**：`din_cnt_ff[1:0]` 与 `dout_cnt_ff[1:0]` 追踪 4 次 32-bit 字读写，第 4 次完成分别产生单周期 `m_din_valid` / `m_dout_done` 脉冲并归零。
- **P5（粘滞 / W1C 状态位）**：`ccf_ff`、`rderrf_ff`、`wrerrf_ff`、`keif_ff` 严格保证硬件置位分支优先级高于软件 `AES_ICR` 写 1 清零分支；`tamper_lock_ff` 采用单次置位武装锁存器（仅 `rst_n` 清除）。
- **P7（脉冲 ↔ 电平转换）**：对 `en_ff`（`AES_CR.EN`）检测下降沿（`en_fall`）清零 `AES_SUSPR0..7` 与收发字计数器，同时允许在 `EN=0` 期间软件回写 `AES_SUSPR0..7` 以支持 Resume。

### FSM 设计

1. **密钥写序检查 FSM（`kseq_state_ff`，2-bit 二进制编码，含 `default` 恢复至 `KSEQ_IDLE`）**：
   - `KSEQ_IDLE` (`2'd0`)：等待首次写入 `KEYR0`（允许开启升序）或 `KEYR3`（`KEYSIZE=0` 降序）或 `KEYR7`（`KEYSIZE=1` 降序）。写入任意首字清零 `keyvalid_ff`；若写非合法起始寄存器则置 `keif_set`。
   - `KSEQ_ASC` (`2'd1`)：期望下标 `kseq_idx_ff + 1`；达到 `3`（128-bit）或 `7`（256-bit）时若 `keif_ff==0` 置 `keyvalid_ff=1` 并回 `KSEQ_IDLE`。
   - `KSEQ_DESC` (`2'd2`)：期望下标 `kseq_idx_ff - 1`；达到 `0` 时若 `keif_ff==0` 置 `keyvalid_ff=1` 并回 `KSEQ_IDLE`。
2. **SAES 共享密钥加载 FSM（`saes_state_ff`，1-bit，`SAES_IDLE`/`SAES_WAIT`）**：
   - `SAES_IDLE`：当 `kmod_ff == 2'b10 && !keyvalid_ff && !keif_ff && !tamper_lock_ff` 时进入 `SAES_WAIT`，拉高 `m_saes_key_req` 与 `saes_busy`。
   - `SAES_WAIT`：接收 `s_saes_key_valid` 写入 `key_ff[s_saes_key_idx]`；收到 `s_saes_key_done` 时置 `keyvalid_ff=1` 回 `SAES_IDLE`；收到 `s_saes_key_err` 或被软复位/清 `KMOD` 时清空密钥并触发 `keif_set`。

### 存储清单

| 寄存器名 | 位宽 | 复位值 | 说明 |
|---|---|---|---|
| `iprst_ff` | 1 | `1'b0` | `AES_CR[31]` 软件复位位 |
| `kmod_ff` / `npblb_ff` / `keysize_ff` / `chmod_ff` / `gcmph_ff` / `dmainen_ff` / `dmaouten_ff` / `mode_ff` / `datatype_ff` / `en_ff` | 17 | `'d0` | `AES_CR` 全部控制位域 |
| `key_ff[0..7]` | 8×32 | `'d0` | 只写密钥寄存器 |
| `ivr_ff[0..3]` | 4×32 | `'d0` | 初始化向量寄存器 |
| `suspr_ff[0..7]` | 8×32 | `'d0` | 挂起状态寄存器 |
| `din_buf_ff` / `dout_buf_ff` | 2×128 | `'d0` | 128-bit 输入/输出字拼装缓冲 |
| `din_cnt_ff` / `dout_cnt_ff` | 2×2 | `2'd0` | 4 字计数（P3） |
| `dout_valid_ff` | 1 | `1'b0` | 输出缓冲已装载标志 |
| `keyvalid_ff` | 1 | `1'b0` | 密钥有效标志 |
| `ccf_ff` / `rderrf_ff` / `wrerrf_ff` / `keif_ff` | 4×1 | `1'b0` | 粘滞/中断标志（P5） |
| `ccfie_ff` / `rweie_ff` / `keie_ff` | 3×1 | `1'b0` | `AES_IER` 中断使能 |
| `tamper_lock_ff` | 1 | `1'b0` | 防篡改锁定（仅 `rst_n` 清除） |

### 决策说明

- `AES_DINR` 连续 4 次写入之间若软件在总线上连续背靠背写入，无需强制固定 3 拍延时，因为内部核心已在 1 拍内准备就绪；仅当在 `EN=1` 期间写 `AES_DINR` 第 4 字后需要等前一次 `m_din_valid` 被 `aes_ctrl` 接收或 `din_wait_ff` 间隔，可通过 `m_reg_ready` 单拍握手保证稳定（默认始终为 1，必要时支持插入 1 拍等待）。
- 将 `AES_SUSPRx` 清零绑定到 `en_fall`（`EN` 从 1 降为 0 的清零事件）及软件复位，完美支持 RM0481 规定的“清 EN → 写回 `AES_SUSPRx` → 置 EN 恢复”Resume 流程。

## Algorithm

- **数据交换函数 `fn_swap(word, dtype, noswap)`**：
  - `noswap=1` 或 `dtype=2'b00`：`word` 原样；
  - `dtype=2'b01`：`{word[15:0], word[31:16]}`；
  - `dtype=2'b10`：`{word[7:0], word[15:8], word[23:16], word[31:24]}`；
  - `dtype=2'b11`：32-bit 比特序反转。
- **字拼装顺序**：第 0..3 次写 `AES_DINR` 分别写入 `din_buf_ff[127:96]`、`[95:64]`、`[63:32]`、`[31:0]`；第 0..3 次读 `AES_DOUTR` 按同序读出并应用 `fn_swap(..., 0)`。

## Timing

- 寄存器读写响应：单周期完成（`m_reg_ready` 常规为 `1'b1`）。
- 硬件自动更新 `IV`/`SUSP`/`DOUT` 与软件写同周期生效；若同周期冲突，硬件控制脉冲（如 `s_en_clr`）优先于软件配置。

## Implementation Notes (vfill)

- 已完成纯 Verilog-2005 RTL 实现（`rtl/aes_regfile.v`），移除全部 `//@` 标记。
- **实现偏离与补充细节（已同步校准至 `doc/aes_regfile.md`）**：
  1. `AES_SUSPR0..7` 仅在软件写 `AES_CR` 将 `EN` 从 `1` 清零为 `0`（`sw_en_clr`）或软/硬复位时清零；硬件自动清 `EN`（`s_en_clr`，如 GCM/CCM Init 完成）保留 `AES_SUSPR0..7`，从而保证 Init 生成的哈希子密钥 `H` 或 `{CTR0, X1}` 完整延续至后续阶段。
  2. DMA 输出模式下（`DMAOUTEN=1 && EN=1`），4 次读出 `AES_DOUTR` 完成（`m_dout_done`）时硬件自动清除内部 `CCF` 标志，无需软件再写 `AES_ICR.CCF`。
- 使用 `iverilog -g2005 -Wall -Wno-timescale` 检查零警告零错误通过；`tb/aes_regfile/aes_regfile_tb.sv` 实测密钥写序校验（升/降序及乱序 `KEIF`）、`DATATYPE` 交换、`SUSPR` 保留/清零规则、`WRERRF`/`RDERRF` 及防篡改锁定全部通过（`[FINISH] PASS`）。
