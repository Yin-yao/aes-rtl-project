# 子模块需求：aes_core

## 1. 模块概述

`aes_core` 实现符合 NIST FIPS PUB 197 的 128-bit AES 核心运算引擎，采用单轮/周期架构完成加密轮变换、等效/标准逆向解密轮变换以及密钥派生调度，配合 `aes_key_exp` 完成全部 10 轮（128-bit）或 14 轮（256-bit）迭代。

## 2. 参数

无。

## 3. 端口列表

| 端口名 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `aes_hclk` | input | 1 | 工作时钟 |
| `rst_n` | input | 1 | 异步复位，低电平有效（同步释放） |
| `s_sw_rst` | input | 1 | 同步软件复位（高有效） |
| `s_keysize` | input | 1 | 密钥长度（`0`=128-bit，`1`=256-bit） |
| `s_start` | input | 1 | 启动块运算或密钥派生单周期脉冲 |
| `s_op` | input | 2 | 操作类型（`0`=加密，`1`=密钥派生，`2`=解密） |
| `s_data_in` | input | 128 | 128-bit 输入数据块 |
| `m_data_out` | output | 128 | 128-bit 输出数据块 |
| `m_done` | output | 1 | 运算完成单周期脉冲 |
| `m_busy` | output | 1 | 核心运算忙碌标志 |
| `m_ke_init` | output | 1 | 初始化 `aes_key_exp` 单周期脉冲 |
| `m_ke_mode` | output | 2 | 指示 `aes_key_exp` 模式（`0`=正向，`1`=派生，`2`=逆向） |
| `m_ke_next` | output | 1 | 推进 `aes_key_exp` 下一轮脉冲 |
| `m_ke_round` | output | 4 | 当前轮次计数（`0..14`） |
| `s_rkey` | input | 128 | 来自 `aes_key_exp` 的当前轮密钥 |

## 4. 接口协议

- 在 `m_busy == 1'b0` 时接收 `s_start == 1'b1` 锁存 `s_op` 与 `s_data_in`，同时发出 `m_ke_init = 1` 并拉高 `m_busy`。
- 随后在每一时钟周期执行 1 轮 AES 变换并驱动 `m_ke_next = 1` 与递增的 `m_ke_round`。
- 在最终轮（128-bit 第 10 轮 / 256-bit 第 14 轮）完成后锁存结果至 `m_data_out`，拉高 `m_done` 一拍并清除 `m_busy`。
- 若 `s_op == 2'b01`（密钥派生），仅执行 `aes_key_exp` 轮密钥派生迭代而不改变外部数据状态，完成后同样拉高 `m_done` 一拍。

<!-- functional-spec: hand-owned below this line -->

## Functional Description

1. **FIPS 197 加密通路（`s_op == 2'b00`）**：
   - 第 0 轮（初始轮密钥加）：`state <= s_data_in ^ s_rkey`。
   - 中间轮（`1 .. Nr-1`，`Nr=10` 或 `14`）：依次执行 `SubBytes`（16 个并行 8-bit 正向 S-Box）→ `ShiftRows` → `MixColumns`（$GF(2^8)$ 不可约多项式 $x^8+x^4+x^3+x+1$）→ `AddRoundKey`。
   - 末轮（第 `Nr` 轮）：跳过 `MixColumns`，执行 `SubBytes` → `ShiftRows` → `AddRoundKey`，输出至 `m_data_out`。
2. **FIPS 197 解密通路（`s_op == 2'b10`）**：
   - 采用标准逆向流程（直接使用逆向轮密钥序列 $K_{Nr}, K_{Nr-1}, \dots, K_0$，无需对轮密钥做 `InvMixColumns` 变换）：
   - 第 0 步：与末轮密钥 $K_{Nr}$ 异或：`state <= s_data_in ^ s_rkey`。
   - 中间轮（对应 $Nr-1 \dots 1$）：依次执行 `InvShiftRows` → `InvSubBytes`（16 个并行 8-bit 逆向 S-Box）→ `AddRoundKey` → `InvMixColumns`。
   - 末轮：执行 `InvShiftRows` → `InvSubBytes` → `AddRoundKey`（与 $K_0$ 异或），输出至 `m_data_out`。
3. **密钥派生通路（`s_op == 2'b01`）**：
   - 置位 `m_ke_mode = 2'b01` 并驱动 `aes_key_exp` 完成全部 `Nr` 轮扩展以生成并锁存解密首轮密钥，完成后拉高 `m_done` 一拍。
4. **软件复位**：`s_sw_rst == 1` 时立即中止当前运算，清零内部状态寄存器、`m_busy`、`m_done` 与 `m_data_out`。
