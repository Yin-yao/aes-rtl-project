# 设计方案：aes_core

## Function Description

`aes_core` 实现符合 NIST FIPS PUB 197 的 128-bit AES 加解密与密钥派生轮运算核心，采用单轮/周期迭代架构，配合 `aes_key_exp` 完成全部 10 轮（128-bit）或 14 轮（256-bit）变换。

## Ports

| 端口名 | 方向 | 位宽 | 复位值 | 说明 |
|---|---|---|---|---|
| `aes_hclk` | input | 1 | — | 工作时钟 |
| `rst_n` | input | 1 | — | 异步复位，低电平有效（同步释放） |
| `s_sw_rst` | input | 1 | — | 同步软件复位（高有效） |
| `s_keysize` | input | 1 | — | 密钥长度（`0`=128-bit，`1`=256-bit） |
| `s_start` | input | 1 | — | 启动块运算或密钥派生脉冲 |
| `s_op` | input | 2 | — | 操作类型（`0`=加密，`1`=密钥派生，`2`=解密） |
| `s_data_in` | input | 128 | — | 128-bit 输入数据块 |
| `m_data_out` | output | 128 | `128'h0` | 128-bit 输出数据块 |
| `m_done` | output | 1 | `1'b0` | 运算完成单周期脉冲 |
| `m_busy` | output | 1 | `1'b0` | 核心运算忙碌标志 |
| `m_ke_init` | output | 1 | `1'b0` | 初始化 `aes_key_exp` 脉冲 |
| `m_ke_mode` | output | 2 | `2'd0` | `aes_key_exp` 工作模式 |
| `m_ke_next` | output | 1 | `1'b0` | 推进 `aes_key_exp` 下一轮脉冲 |
| `m_ke_round` | output | 4 | `4'd0` | 当前轮序号（`0..14`） |
| `s_rkey` | input | 128 | — | 来自 `aes_key_exp` 的当前轮密钥 |

## Parameters

无。

## Architecture

### 数据通路与控制通路图

```mermaid
flowchart LR
    CTRL["s_start / s_op / s_data_in"] --> FSM["2态 FSM + round_ff (P3)"]
    FSM --> |"m_ke_init / m_ke_next / m_ke_round"| KE["aes_key_exp"]
    KE --> |"s_rkey"| ENC["正向加密轮变换<br/>(SubBytes->ShiftRows->MixCol->AddKey)"]
    KE --> |"s_rkey"| DEC["逆向解密轮变换<br/>(InvShiftRows->InvSubBytes->AddKey->InvMixCol)"]
    s_data_in --> STATE["state_ff[127:0]"]
    ENC --> STATE
    DEC --> STATE
    STATE --> m_data_out
```

### 命中设计模式

- **P3（带回绕与选通脉冲的计数器）**：`round_ff[3:0]` 追踪当前轮次 `0 .. Nr`（`Nr = s_keysize ? 4'd14 : 4'd10`），到达末轮时输出 `m_done` 并归零。

### FSM 设计

- **状态列表（2 态，1-bit 二进制编码，含 `default` 恢复至 `ST_IDLE`）**：
  - `ST_IDLE` (`1'b0`)：空闲等待；收到 `s_start == 1'b1` 时组合拉高 `m_ke_init=1, m_ke_mode=s_op`，锁存 `op_ff <= s_op`、`din_ff <= s_data_in`，复位 `round_ff <= 4'd0`，下一拍进入 `ST_RUN`。
  - `ST_RUN` (`1'b1`)：
    - 第 `round_ff == 0` 拍：执行初始轮密钥加 `state_ff <= din_ff ^ s_rkey`（派生模式不写入/不依赖数据），`m_ke_next=1`，`round_ff <= round_ff + 1`。
    - 第 `1 .. Nr-1` 拍：执行完整中间轮变换并更新 `state_ff`，`m_ke_next=1`，`round_ff <= round_ff + 1`。
    - 第 `round_ff == Nr` 拍：执行末轮变换（跳过 `MixColumns`/`InvMixColumns`），将结果锁存至 `m_data_out`（派生模式保持 0），拉高 `m_done=1` 一拍，返回 `ST_IDLE`。

### 存储清单

| 寄存器名 | 位宽 | 复位值 | 说明 |
|---|---|---|---|
| `core_state_ff` | 1 | `ST_IDLE` | 2 态运算控制 FSM |
| `round_ff` | 4 | `4'd0` | 轮次计数器（P3） |
| `op_ff` | 2 | `2'd0` | 锁存当前操作类型 |
| `din_ff` | 128 | `128'h0` | 锁存输入块（受 `s_start` 限定） |
| `state_ff` | 128 | `128'h0` | AES 128-bit 状态矩阵 |
| `m_data_out` | 128 | `128'h0` | 输出数据寄存器 |
| `m_done` | 1 | `1'b0` | 完成脉冲寄存器 |

### 决策说明

- 选用 16 个并行 8-bit 正向 S-Box 与 16 个并行 8-bit 逆向 S-Box 实现单轮/周期计算，可在 12 拍（128-bit）/ 16 拍（256-bit）内完成单块加解密，相比 32-bit 4 周期折衷方案大幅降低整体块延迟并简化 `aes_ctrl` 调度。

## Algorithm

- **字节矩阵映射**：`state[127:0]` 按大端列优先对应 16 字节 $s_0 \dots s_{15}$（`s0 = state[127:120]`, ..., `s15 = state[7:0]`），即第 $c$ 列第 $r$ 行对应字节索引 $4c + r$。
- **有限域常数乘（`xtime`）**：在 $GF(2^8)$ 上以不可约多项式 `0x1B` 执行 `{b[6:0], 1'b0} ^ (b[7] ? 8'h1b : 8'h00)`，供 `MixColumns`（×2, ×3）与 `InvMixColumns`（×9, ×11, ×13, ×14）复用。

## Timing

- **128-bit 加解密 / 密钥派生**：`s_start` 拉高后第 12 个上升沿输出 `m_done=1` 与有效 `m_data_out`（1 拍装载 + 11 拍第 0..10 轮）。
- **256-bit 加解密 / 密钥派生**：`s_start` 拉高后第 16 个上升沿输出 `m_done=1` 与有效 `m_data_out`（1 拍装载 + 15 拍第 0..14 轮）。

## Implementation Notes (vfill)

- 已完成纯 Verilog-2005 RTL 实现（`rtl/aes_core.v`），移除全部 `//@` 标记。
- 使用 `iverilog -g2005 -Wall -Wno-timescale` 检查零警告零错误通过；`tb/aes_core/aes_core_tb.sv` 联编 `aes_key_exp.v` 实测 FIPS 197 AES-128 与 AES-256 加密、密钥派生及标准逆向解密全部通过（`[FINISH] PASS`）。
