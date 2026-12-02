# 设计方案：aes_key_exp

## Function Description

`aes_key_exp` 实现符合 NIST FIPS PUB 197 §5.2 的 AES-128 与 AES-256 在线轮密钥扩展，支持正向加密顺序扩展、ECB/CBC 解密密钥派生（计算并锁存末轮解密密钥状态）以及逆向解密逐轮倒推，同时支持软件复位与防篡改脉冲即时清零全部密钥状态。

## Ports

| 端口名 | 方向 | 位宽 | 复位值 | 说明 |
|---|---|---|---|---|
| `aes_hclk` | input | 1 | — | 工作时钟 |
| `rst_n` | input | 1 | — | 异步复位，低电平有效（同步释放） |
| `s_sw_rst` | input | 1 | — | 同步软件复位（高有效） |
| `s_keysize` | input | 1 | — | 密钥长度（`0`=128-bit，`1`=256-bit） |
| `s_key` | input | 256 | — | 原始 256-bit 密钥（128-bit 模式用 `[127:0]`） |
| `s_key_clr` | input | 1 | — | 清除派生密钥脉冲（防篡改/KEIF） |
| `s_init` | input | 1 | — | 初始化扩展状态单周期脉冲 |
| `s_mode` | input | 2 | — | `0`=正向加密，`1`=密钥派生，`2`=逆向解密 |
| `s_next` | input | 1 | — | 推进至下一轮单周期脉冲 |
| `s_round` | input | 4 | — | 当前轮序号（`0..14`） |
| `m_rkey` | output | 128 | `128'h0` | 当前轮 128-bit 轮密钥 |

## Parameters

无。

## Architecture

### 数据通路与控制通路图

```mermaid
flowchart LR
    KEY_IN["s_key[255:0] & dec_key_ff[255:0]"] --> INIT_MUX["s_init 装载选择<br/>(正向/派生选s_key; 解密选dec_key_ff)"]
    INIT_MUX --> CUR["cur_key_ff[255:0]"]
    CUR --> STEP_FWD["正向单步扩展<br/>(SubWord + RotWord + Rcon)"]
    CUR --> STEP_INV["逆向单步倒推"]
    STEP_FWD --> NEXT_MUX["次态选择 (s_next)"]
    STEP_INV --> NEXT_MUX
    NEXT_MUX --> CUR
    CUR --> |"派生完成"| DEC["dec_key_ff[255:0]"]
    CUR --> OUT_MUX["m_rkey 输出多路选择"]
```

### 存储清单

| 寄存器名 | 位宽 | 复位值 | 说明 |
|---|---|---|---|
| `cur_key_ff` | 256 | `256'h0` | 当前轮密钥扩展 256-bit 滑动窗口 |
| `dec_key_ff` | 256 | `256'h0` | 派生模式锁存的解密起始末轮密钥状态 |
| `mode_ff` | 2 | `2'd0` | 锁存当前扩展模式 |

### 决策说明

- **在线轮扩展（1 轮/拍）**：仅保留 256-bit 滑动窗口寄存器与 4 个共享 8-bit 正向 S-Box，避免存储 15 组共 1920-bit 轮密钥寄存器，大幅节省面积。
- **标准逆向轮密钥配合标准逆向轮变换**：解密模式直接从 `dec_key_ff` 逐轮倒推产生 $K_{Nr}, K_{Nr-1}, \dots, K_0$，与 `aes_core` 的标准逆向解密数据通路完美匹配，无需额外的 `InvMixColumns(RoundKey)` 电路。

## Algorithm

### 字序映射（对照 RM0481 Table 391 与 FIPS 197）
- 128-bit 模式：`s_key[127:0]` 对应 4 个 32-bit 密钥字 $\{w_0, w_1, w_2, w_3\}$，即 `w0 = s_key[127:96]`，`w3 = s_key[31:0]`。
- 256-bit 模式：`s_key[255:0]` 对应 8 个 32-bit 密钥字 $\{w_0 \dots w_7\}$，即 `w0 = s_key[255:224]`，`w7 = s_key[31:0]`。

### 扩展与输出规则
1. **AES-128 正向 / 派生**：
   - `s_init=1`：`cur_key_ff[127:0] <= s_key[127:0]`。每拍 `cur_key_ff[127:0]` 即为当前轮密钥 $K_r$（第 0..10 轮）。
   - `s_next=1`（`r < 10`）：计算 `w0' = w0 ^ SubWord(RotWord(w3)) ^ Rcon[r]`、`w1' = w1 ^ w0'`、`w2' = w2 ^ w1'`、`w3' = w3 ^ w2'`；在派生模式第 10 轮结束时将 `cur_key_ff[127:0]`（即 $K_{10}$）锁存入 `dec_key_ff[127:0]`。
2. **AES-128 逆向**：
   - `s_init=1`：`cur_key_ff[127:0] <= dec_key_ff[127:0]`（$K_{10}$）。
   - `s_next=1`（对应倒数轮次 `idx = 9 - s_round`，当 `s_round = 0..9`）：计算 `w3' = w3 ^ w2`、`w2' = w2 ^ w1`、`w1' = w1 ^ w0`、`w0' = w0 ^ SubWord(RotWord(w3')) ^ Rcon[idx]`。
3. **AES-256 正向 / 派生**：
   - `s_init=1`：`cur_key_ff <= s_key`。第 0 轮输出 `cur_key_ff[255:128]`（$K_0$）；第 1 轮输出 `cur_key_ff[127:0]`（$K_1$）；从第 2 轮起每次 `s_next=1`（当 `s_round >= 1`）或按偶数/奇数轮推进一半窗口：为使接口最简规整，规定第 0 轮输出 `[255:128]`，第 1 轮输出 `[127:0]`，从第 1 轮跳至第 2 轮起每拍执行 4 字推进（偶数轮用 `SubWord(RotWord(w7)) ^ Rcon[r/2 - 1]`，奇数轮用 `SubWord(w7)`）并移位滑窗 `{cur[127:0], next4words}`，使后续每轮固定输出 `cur_key_ff[127:0]`！派生第 14 轮结束时 `cur_key_ff` 正好保存 `{K_13, K_14}` 存入 `dec_key_ff`。
4. **AES-256 逆向**：
   - `s_init=1`：`cur_key_ff <= dec_key_ff`（`{K_13, K_14}`）。第 0 拍输出 `cur_key_ff[127:0]`（$K_{14}$），第 1 拍输出 `cur_key_ff[255:128]`（$K_{13}$），从第 1 拍跳至第 2 拍起每拍执行 4 字逆推并右移滑窗 `{prev4words, cur[255:128]}`，始终输出 `cur_key_ff[255:128]`。

## Timing

- 组合输出 `m_rkey` 在 `s_init` 后下一拍即可稳定输出目标轮密钥，与 `aes_core` 单轮/拍完全同步（0 拍额外等待）。

## Implementation Notes (vfill)

- 已完成纯 Verilog-2005 RTL 实现（`rtl/aes_key_exp.v`），移除全部 `//@` 标记。
- 使用 `iverilog -g2005 -Wall -Wno-timescale` 检查零警告零错误通过；`tb/aes_key_exp/aes_key_exp_tb.sv` 实测 FIPS 197 AES-128 与 AES-256 正向扩展、末轮密钥派生锁存、逆向逐轮倒推及 `s_key_clr` 清零全部通过（`[FINISH] PASS`）。
