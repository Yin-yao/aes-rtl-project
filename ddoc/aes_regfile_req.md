# 子模块需求：aes_regfile

## 1. 模块概述

`aes_regfile` 实现 AES 加速器的全部内存映射寄存器（`0x000–0x308`）、`AES_KEYRx` 写序与长度合法性检查、SAES 共享密钥加载接口、4 字 `AES_DINR`/`AES_DOUTR` 缓冲与 `DATATYPE` 数据交换、`AES_IVRx`/`AES_SUSPRx` 维护、读写错误（`RDERRF`/`WRERRF`）、防篡改输出及中断汇聚。

## 2. 参数

| 参数名 | 默认值 | 合法范围 | 说明 |
|---|---|---|---|
| `AHB_ADDR_W` | `12` | `10–32` | 寄存器字节偏移地址位宽 |

## 3. 端口列表

| 端口名 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `aes_hclk` | input | 1 | 工作时钟 |
| `rst_n` | input | 1 | 异步复位，低电平有效（同步释放） |
| `s_reg_wr_en` | input | 1 | 来自 `aes_ahb_if` 的寄存器写使能 |
| `s_reg_rd_en` | input | 1 | 来自 `aes_ahb_if` 的寄存器读使能 |
| `s_reg_addr` | input | `AHB_ADDR_W` | 寄存器字节偏移地址 |
| `s_reg_wdata` | input | 32 | 寄存器写数据 |
| `m_reg_rdata` | output | 32 | 寄存器读数据 |
| `m_reg_ready` | output | 1 | 寄存器访问就绪信号（拉低向 AHB 插入等待周期） |
| `m_aes_it` | output | 1 | AES 中断请求输出 |
| `m_aes_itamp_out` | output | 1 | 硬件防篡改事件输出 |
| `m_saes_key_req` | output | 1 | 向 SAES 发起共享密钥加载请求 |
| `m_saes_keysize` | output | 1 | 期望共享密钥长度（`0`=128-bit，`1`=256-bit） |
| `s_saes_key_valid` | input | 1 | SAES 返回密钥字有效脉冲 |
| `s_saes_key_data` | input | 32 | SAES 返回 32-bit 密钥字 |
| `s_saes_key_idx` | input | 3 | SAES 返回密钥字索引（`0..7`） |
| `s_saes_key_done` | input | 1 | SAES 共享密钥加载完成脉冲 |
| `s_saes_key_err` | input | 1 | SAES 共享密钥加载错误脉冲 |
| `m_sw_rst` | output | 1 | 同步软件复位信号（高有效，源自 `AES_CR.IPRST`） |
| `m_keysize` | output | 1 | 当前 `AES_CR.KEYSIZE` 配置 |
| `m_en` | output | 1 | 当前 `AES_CR.EN` 使能状态 |
| `m_mode` | output | 2 | 当前 `AES_CR.MODE[1:0]` |
| `m_chmod` | output | 3 | 当前 `AES_CR.CHMOD[2:0]` |
| `m_gcmph` | output | 2 | 当前 `AES_CR.GCMPH[1:0]` |
| `m_gcmph_wr_pulse` | output | 1 | 写 `AES_CR` 时触发 `GCMPH` 更新的单周期脉冲 |
| `m_npblb` | output | 4 | 当前 `AES_CR.NPBLB[3:0]` |
| `m_dmainen` | output | 1 | 当前 `AES_CR.DMAINEN` |
| `m_dmaouten` | output | 1 | 当前 `AES_CR.DMAOUTEN` |
| `m_din_block` | output | 128 | 拼装并按需交换后的 128-bit 输入数据块 |
| `m_din_valid` | output | 1 | 4 次 `AES_DINR` 写入完成单周期脉冲 |
| `m_dout_done` | output | 1 | 4 次 `AES_DOUTR` 读取完成单周期脉冲 |
| `m_iv` | output | 128 | 当前 `AES_IVR3..0` 寄存器值 |
| `m_susp` | output | 256 | 当前 `AES_SUSPR7..0` 寄存器值 |
| `s_ctrl_busy` | input | 1 | 来自 `aes_ctrl` 的忙碌标志 |
| `s_ccf_set` | input | 1 | 来自 `aes_ctrl` 的置位 `CCF` 脉冲 |
| `s_en_clr` | input | 1 | 来自 `aes_ctrl` 的自动清零 `EN` 脉冲 |
| `s_in_phase` | input | 1 | 来自 `aes_ctrl` 的输入阶段使能标志 |
| `s_out_phase` | input | 1 | 来自 `aes_ctrl` 的输出阶段使能标志 |
| `s_din_noswap` | input | 1 | 来自 `aes_ctrl` 的禁止 `AES_DINR` 交换标志 |
| `s_dout_block` | input | 128 | 来自 `aes_ctrl` 的待输出 128-bit 数据块 |
| `s_dout_load` | input | 1 | 来自 `aes_ctrl` 的锁存输出数据脉冲 |
| `s_iv_we` | input | 1 | 来自 `aes_ctrl` 的更新 `AES_IVRx` 脉冲 |
| `s_iv_wdata` | input | 128 | 来自 `aes_ctrl` 的更新 `AES_IVRx` 数据 |
| `s_susp_we` | input | 1 | 来自 `aes_ctrl` 的更新 `AES_SUSPRx` 脉冲 |
| `s_susp_wdata` | input | 256 | 来自 `aes_ctrl` 的更新 `AES_SUSPRx` 数据 |
| `s_ctrl_fault` | input | 1 | 来自 `aes_ctrl` 的非法状态故障脉冲 |
| `m_key` | output | 256 | 当前 256-bit 原始密钥（128-bit 模式使用 `[127:0]`） |
| `m_key_clr` | output | 1 | 清除外部派生解密密钥脉冲 |

## 4. 接口协议

- **写握手**：`s_reg_wr_en` 拉高且 `m_reg_ready` 为高时，在时钟上升沿完成寄存器写入。
- **读握手**：`s_reg_rd_en` 拉高时组合或同步提供 `m_reg_rdata`，并在 `m_reg_ready` 为高时确认读操作生效（尤其对于 `AES_DOUTR` 读指针推进与 `RDERRF` 检测）。
- **4 字数据流**：`AES_DINR` 依次写 4 次后置位 `m_din_valid` 一拍；`s_dout_load` 拉高时锁存 `s_dout_block` 并复位读指针，4 次 `AES_DOUTR` 读取完成后置位 `m_dout_done` 一拍。

<!-- functional-spec: hand-owned below this line -->

## Functional Description

1. **寄存器空间译码**：实现 `AES_CR (0x000)`、`AES_SR (0x004)`、`AES_DINR (0x008)`、`AES_DOUTR (0x00C)`、`AES_KEYR0..3 (0x010..0x01C)`、`AES_IVR0..3 (0x020..0x02C)`、`AES_KEYR4..7 (0x030..0x03C)`、`AES_SUSPR0..7 (0x040..0x05C)`、`AES_IER (0x300)`、`AES_ISR (0x304)`、`AES_ICR (0x308)`；未映射偏移读返回 `32'h0` 且写忽略。
2. **软件复位与防篡改锁定**：
   - 写 `AES_CR.IPRST=1` 时置位 `m_sw_rst` 并立即复位除 `IPRST` 外的所有寄存器与内部状态（`IPRST` 保持写值直至软件清 0）；`IPRST=1` 期间写配置寄存器需保持 `IPRST=0` 约束。
   - 收到 `s_ctrl_fault` 或触发严重硬件故障时，拉高 `m_aes_itamp_out` 并锁存防篡改锁定状态，清空全部密钥寄存器、`KEYVALID` 并发出 `m_key_clr`，锁定整个外设直至外部硬件复位 `rst_n`（`IPRST` 无法绕过硬件复位要求）。
3. **写保护规则（`AES_CR` / `AES_IVRx` / `AES_SUSPRx`）**：
   - 当 `BUSY=1` 或 (`EN=1` 且当前写 `AES_CR` 未将 `EN` 清零) 时，忽略对 `KMOD`、`KEYSIZE`、`CHMOD`、`MODE`、`DATATYPE` 的修改。
   - 当 `MODE=0x1`（密钥派生）时，写入 `DMAINEN`/`DMAOUTEN` 无效（保持 0 或忽略置 1）。
   - 仅当 `KEYVALID=1` 时允许将 `EN` 置为 `1`；收到 `s_en_clr` 时硬件自动清零 `EN`。
   - 写 `AES_CR` 更新 `GCMPH` 时产生一拍 `m_gcmph_wr_pulse`，供 `aes_ctrl` 识别 `GCMPH=0x3`（尤其 CCM Final 无需写 `DINR`）的阶段切换。
   - 当 `EN=1` 时忽略软件对 `AES_IVRx` 的写操作；当 `EN=0`（被软件清零、硬件清零或处于禁用态）时将 `AES_SUSPR0..7` 清零（注意：恢复流程需先于置 `EN=1` 之前在特定模式下写入？注意 RM0481 39.8.17 说明 "Clearing EN bit of the AES_CR register clears this register to zero"，而在 39.4.11/13 恢复流程第 1 步 `Disable EN`，第 2 步 `Write AES_SUSPRx`，第 5 步 `Enable EN`！因此清零语义是指 `EN` 从 `1` 变 `0` 的下降沿清零，或软件复位时清零，而在 `EN=0` 期间软件可正常写入 `AES_SUSPRx` 为 Resume 做准备！这一点必须在实现中精确区分“清 EN 动作触发清零”而非“EN=0 电平持续强清”）。
4. **密钥加载与写序校验**：
   - `AES_KEYRx` 始终读返回 `0`，`EN=1` 时写操作忽略。
   - `KMOD=0x0` 时，监测写序状态机：支持 `KEYSIZE=0` 下的 `0→1→2→3` 或 `3→2→1→0`，以及 `KEYSIZE=1` 下的 `0→..→7` 或 `7→..→0`。首次写入清 `KEYVALID`；最后一次写入完成且无错（且 `KEIF=0`）时置位 `KEYVALID=1`。任何乱序写入（跳号、重复、反向、在 `KEYSIZE=0` 下写 `KEYR4..7`）立即置位 `KEIF=1`、清零 `KEYVALID`、清空 `AES_KEYRx` 并发出 `m_key_clr`。
   - `KMOD=0x2` 时，若 `KEYVALID=0` 且 `KEIF=0` 且未在加载中，自动置 `saes_busy`（反映到 `AES_SR.BUSY`）并拉高 `m_saes_key_req`；接收 `s_saes_key_valid` 写入对应 `AES_KEYRx`；收到 `s_saes_key_done` 时置 `KEYVALID=1` 并撤除请求；收到 `s_saes_key_err` 时清 `KEYVALID`、清空密钥并置 `KEIF=1`。在 `KMOD=0x2` 下任何软件写 `AES_KEYRx` 均忽略并置 `KEIF=1`。
   - `KEIF=1` 期间禁止 `KEYVALID` 置位，必须由软件向 `AES_ICR.KEIF` 写 1 清除。
5. **数据缓冲、交换与读写错误管理**：
   - 写 `AES_DINR`：仅当 `EN=1` 且 `s_in_phase=1` 时接收，按 `DATATYPE[1:0]`（当 `s_din_noswap=1` 时强制不交换）转换后依次填入 `[127:96]`→`[95:64]`→`[63:32]`→`[31:0]`；第 4 次写入完成后置高 `m_din_valid` 一拍。若连续写 `AES_DINR` 间隔过短或需等待状态，可通过拉低 `m_reg_ready` 插入 1 个等待周期以保证块加载稳健。若在 `EN=1` 且 `s_in_phase=0`（计算或输出阶段，且非 `MODE=0x1`）意外写 `AES_DINR`，忽略写入并置位 `WRERRF` 与 `RWEIF`，不禁用 AES。
   - 读 `AES_DOUTR`：仅当 `EN=1` 且 `s_out_phase=1`（且输出数据已装载）时依次按 `[127:96]`→`[95:64]`→`[63:32]`→`[31:0]` 经 `DATATYPE[1:0]` 交换后返回，第 4 次读完置高 `m_dout_done` 一拍。若在 `s_out_phase=0`（计算或输入阶段，且非 `MODE=0x1`）意外读 `AES_DOUTR`，返回 `32'h0` 并置位 `RDERRF` 与 `RWEIF`，不禁用 AES。
6. **中断与状态合成（W1C 置位优先于清零）**：
   - `AES_SR.BUSY = s_ctrl_busy | saes_busy`。
   - `CCF`、`RWEIF`、`KEIF` 遵守 `DesignPatterns P5`：硬件置位信号优先级严格高于软件 `AES_ICR` 写 1 清零；写 `AES_ICR.RWEIF=1` 同步清除 `RDERRF`、`WRERRF` 与 `RWEIF`。
   - `m_aes_it = (CCF & CCFIE) | (RWEIF & RWEIE) | (KEIF & KEIE)`。
