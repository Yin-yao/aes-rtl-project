# 子模块需求：aes_ctrl

## 1. 模块概述

`aes_ctrl` 是 AES 加速器的主控调度引擎，负责协调 `aes_core` 与 `aes_ghash`，实现 ECB、CBC、CTR、GCM、GMAC、CCM 六种链式模式、密钥派生流程、`AES_IVRx`/`AES_SUSPRx` 自动更新、末块填充字节掩码（`NPBLB`）以及双通道 DMA 单次传输握手。

## 2. 参数

无。

## 3. 端口列表

| 端口名 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `aes_hclk` | input | 1 | 工作时钟 |
| `rst_n` | input | 1 | 异步复位，低电平有效（同步释放） |
| `s_sw_rst` | input | 1 | 同步软件复位（高有效） |
| `s_keysize` | input | 1 | 密钥长度（`0`=128-bit，`1`=256-bit） |
| `m_dma_in_req` | output | 1 | DMA 输入单次请求 |
| `s_dma_in_ack` | input | 1 | DMA 输入单次应答 |
| `m_dma_out_req` | output | 1 | DMA 输出单次请求 |
| `s_dma_out_ack` | input | 1 | DMA 输出单次应答 |
| `s_en` | input | 1 | `AES_CR.EN` 使能电平 |
| `s_mode` | input | 2 | `AES_CR.MODE[1:0]` 操作模式 |
| `s_chmod` | input | 3 | `AES_CR.CHMOD[2:0]` 链式模式 |
| `s_gcmph` | input | 2 | `AES_CR.GCMPH[1:0]` GCM/CCM 阶段 |
| `s_gcmph_wr_pulse` | input | 1 | 软件更新 `GCMPH` 的单周期脉冲 |
| `s_npblb` | input | 4 | `AES_CR.NPBLB[3:0]` 末块填充字节数 |
| `s_dmainen` | input | 1 | `AES_CR.DMAINEN` DMA 输入使能 |
| `s_dmaouten` | input | 1 | `AES_CR.DMAOUTEN` DMA 输出使能 |
| `s_din_block` | input | 128 | 拼装完成的 128-bit 输入数据块 |
| `s_din_valid` | input | 1 | 4 字输入就绪单周期脉冲 |
| `s_dout_done` | input | 1 | 4 字输出读完单周期脉冲 |
| `s_iv` | input | 128 | 当前 `AES_IVR3..0` 值 |
| `s_susp` | input | 256 | 当前 `AES_SUSPR7..0` 值 |
| `m_busy` | output | 1 | 运算引擎忙碌状态 |
| `m_ccf_set` | output | 1 | 置位 `CCF` 单周期脉冲 |
| `m_en_clr` | output | 1 | 硬件自动清零 `EN` 单周期脉冲 |
| `m_in_phase` | output | 1 | 输入阶段指示（允许写 `AES_DINR`） |
| `m_out_phase` | output | 1 | 输出阶段指示（允许读 `AES_DOUTR`） |
| `m_din_noswap` | output | 1 | 禁止对 `AES_DINR` 执行数据交换 |
| `m_dout_block` | output | 128 | 待输出 128-bit 结果块 |
| `m_dout_load` | output | 1 | 锁存输出块脉冲 |
| `m_iv_we` | output | 1 | 更新 `AES_IVR3..0` 写使能脉冲 |
| `m_iv_wdata` | output | 128 | 更新 `AES_IVR3..0` 数据 |
| `m_susp_we` | output | 1 | 更新 `AES_SUSPR7..0` 写使能脉冲 |
| `m_susp_wdata` | output | 256 | 更新 `AES_SUSPR7..0` 数据 |
| `m_fault` | output | 1 | 非法状态机故障脉冲 |
| `m_core_start` | output | 1 | 启动 `aes_core` 单周期脉冲 |
| `m_core_op` | output | 2 | `aes_core` 操作模式（`0`=加密，`1`=派生，`2`=解密） |
| `m_core_din` | output | 128 | 送入 `aes_core` 的 128-bit 数据块 |
| `s_core_dout` | input | 128 | 来自 `aes_core` 的 128-bit 输出块 |
| `s_core_done` | input | 1 | `aes_core` 完成单周期脉冲 |
| `s_core_busy` | input | 1 | `aes_core` 忙碌标志 |
| `m_gh_start` | output | 1 | 启动 `aes_ghash` 单周期脉冲 |
| `m_gh_x` | output | 128 | 送入 `aes_ghash` 的操作数 $X$ |
| `m_gh_h` | output | 128 | 送入 `aes_ghash` 的子密钥 $H$ |
| `s_gh_z` | input | 128 | 来自 `aes_ghash` 的乘法结果 $Z$ |
| `s_gh_done` | input | 1 | `aes_ghash` 完成单周期脉冲 |
| `s_gh_busy` | input | 1 | `aes_ghash` 忙碌标志 |

## 4. 接口协议

- **阶段信号**：仅当 `s_en=1` 且等待输入数据时拉高 `m_in_phase`；运算完成后，需要软件/DMA 读出结果时拉高 `m_out_phase` 并发出 `m_dout_load`、`m_ccf_set`。
- **硬件清 EN**：在 `MODE=0x1`（密钥派生）以及 GCM/GMAC/CCM `GCMPH=0x0`（Init 阶段）完成时，同步输出 `m_ccf_set` 与 `m_en_clr`。
- **DMA 单次请求**：按每 128-bit 块 4 次单字请求的方式驱动 `m_dma_in_req` / `m_dma_out_req`，每次收到对应的 `s_dma_in_ack` / `s_dma_out_ack` 后撤销请求并递增字计数。

<!-- functional-spec: hand-owned below this line -->

## Functional Description

1. **总体状态机（Moore + 显式 `default` 故障恢复）**：
   - 复位或 `s_sw_rst=1` 或 `s_en=0` 时处于 `IDLE` 状态，撤除所有 DMA 请求、`m_in_phase`/`m_out_phase` 和 `m_busy`。
   - 当 `s_en` 由 0 变为 1 时，根据 `s_mode` 与 `s_chmod`、`s_gcmph` 路由进入对应操作流；若处于非法状态转移或检测到 `default` 非法编码，立即触发 `m_fault=1` 并返回 `IDLE`。
2. **密钥派生（`s_mode == 2'b01`）**：
   - 触发 `aes_core` 执行 `m_core_op = 2'b01`，完成后发出 `m_ccf_set` 与 `m_en_clr`，不进入输出阶段。
3. **ECB（`s_chmod == 3'd0`）与 CBC（`s_chmod == 3'd1`）**：
   - 拉高 `m_in_phase` 等待 `s_din_valid`。
   - ECB 加密/解密直接将 `s_din_block` 送入 `aes_core`（`m_core_op = s_mode`），完成后锁存结果至 `m_dout_block` 并拉高 `m_dout_load`、`m_ccf_set`、`m_out_phase`，待 `s_dout_done` 后返回输入阶段等待下一块。
   - CBC 加密：输入送 `aes_core` 前与 `s_iv` 异或；运算输出经 `m_iv_we` 写回 `AES_IVRx`，并输出至 `AES_DOUTR`。
   - CBC 解密：`aes_core` 输出与 `s_iv` 异或得明文输出至 `AES_DOUTR`，同时将原输入密文 `s_din_block` 写回 `AES_IVRx`。
4. **CTR（`s_chmod == 3'd2`）**：
   - `aes_core` 始终以 `m_core_op = 2'b00`（加密）对当前 `s_iv` 运算，结果与 `s_din_block` 异或输出；同时将 `{s_iv[127:32], s_iv[31:0] + 32'd1}` 写回 `AES_IVRx`。
5. **GCM / GMAC（`s_chmod == 3'd3`）**：
   - 内部认证上下文通过 `AES_SUSPR0..7`（256-bit：`[127:0]` 存放当前 GHASH 累加值 `Y`，`[255:128]` 存放哈希子密钥 `H`）跨阶段与跨 Suspend/Resume 保持：
     - `GCMPH=0x0`（Init）：加密 `128'h0` 得 `H`，将 `{H, 128'h0}` 写回 `AES_SUSPRx`，置位 `m_ccf_set` 与 `m_en_clr`。
     - `GCMPH=0x1`（Header）：仅接收 `s_din_valid`（无 `m_out_phase`），计算 `Y_next = (Y ^ s_din_block) * H`（调用 `aes_ghash`），更新 `AES_SUSPRx[127:0]`，置位 `m_ccf_set`，随后切回 `m_in_phase` 接收下一 AAD 块或等待软件切换 `GCMPH`。
     - `GCMPH=0x2`（Payload）：拉高 `m_in_phase`，收到 `s_din_valid` 后对当前 `s_iv` 执行 AES 加密得密钥流 `S`，与 `s_din_block` 异或得输出块 `OUT`；同时使 `s_iv[31:0]` 递增 1 写回 `AES_IVRx`；随后选取密文块（加密选 `OUT`，解密选 `s_din_block`；加密末块若 `s_npblb != 0`，对低 `s_npblb` 字节清零）送入 `aes_ghash` 更新 `Y`。可与输出并行或顺序完成，确保退出时 `m_busy=0` 且 `AES_SUSPRx` 已更新，发出 `m_dout_load`、`m_ccf_set` 并进入 `m_out_phase`，待 `s_dout_done` 后返回等待下一块或切换阶段。
     - `GCMPH=0x3`（Final）：拉高 `m_in_phase` 与 `m_din_noswap=1` 等待软件写入 128-bit 长度块，收到 `s_din_valid` 后更新 `Y_final = (Y ^ len_block) * H`；同时对 `{s_iv[127:32], 32'h0000_0001}` 执行 AES 加密得 `E(K, J0)`，Tag = `Y_final ^ E(K, J0)`，输出至 `AES_DOUTR` 并置位 `m_ccf_set`。
6. **CCM（`s_chmod == 3'd4`）**：
   - `AES_SUSPR0..7` 存放 256-bit 内部状态：`[127:0]` 为 CBC-MAC 链值 `X`，`[255:128]` 为重构后的 `CTR0`（即按 `s_iv` 中写入的 `B0` 清除高 5 比特 flag 与低位 Q 计数字段后，仅置最低位为 0 的初始 `CTR0`，实际 `CTR0 = {3'b000, flags_q_minus1, Nonce, 0}`——由 Init 阶段从 `s_iv` 恢复记录，具体构造严格遵循 RM0481 Table 389 与 NIST SP800-38C：`s_iv` 中 bit[127:123] 清零、`s_iv[122:120]` 为 `q-1`、`s_iv[119:0]` 中含 `Nonce` 且最低字初始为 `0x0001`，故将 bit0 置 0 即得 `CTR0`，Payload 阶段 `s_iv` 直接递增计数 `CTR1, CTR2, ...`）。
   - `GCMPH=0x0`（Init）：对 `s_iv`（`B0`）执行 AES 加密得 `X1`，将 `{CTR0, X1}` 存入 `AES_SUSPRx`（并在 `s_iv` 中保留或供 Payload 初始化），置位 `m_ccf_set` 与 `m_en_clr`。
   - `GCMPH=0x1`（Header）：仅接收 `s_din_valid`（无 `m_out_phase`），对 `X ^ s_din_block` 执行 AES 加密更新 `X` 至 `AES_SUSPRx[127:0]`，置 `m_ccf_set`。
   - `GCMPH=0x2`（Payload）：对当前 `s_iv`（`CTRi`）加密并与 `s_din_block` 异或得 `OUT`，同时 `s_iv` 计数器（支持最高 64-bit 计数器递增）加 1 写回 `AES_IVRx`；再对明文块（加密取 `s_din_block`，解密取 `OUT` 且当 `s_npblb != 0` 时对低 `s_npblb` 字节清零）与 `X` 异或后执行 AES 加密更新 `X`；输出 `OUT` 至 `AES_DOUTR` 并置 `m_ccf_set`。
   - `GCMPH=0x3`（Final）：在 `s_en=1` 下检测到 `s_gcmph == 2'b11` 且收到 `s_gcmph_wr_pulse`（无需写 `DINR`），直接对 `CTR0`（取自 `AES_SUSPRx[255:128]`）执行 AES 加密得 `S0`，计算 `EncTAG = X ^ S0` 输出至 `AES_DOUTR` 并置 `m_ccf_set`。
7. **DMA 握手**：在允许 DMA 的输入/输出阶段（非 `MODE=0x1`），每次发出一拍单字请求直至收到 4 次对应 ack 脉冲；清 `s_en` 或清 `s_dmainen`/`s_dmaouten` 时立即撤销请求。
