# 模块文档：aes_core

## 1. 模块概述

`aes_core` 实现符合 NIST FIPS PUB 197 的 128-bit AES 加解密与密钥派生轮运算核心，采用单轮/周期迭代架构，配合 `aes_key_exp` 完成全部 10 轮（128-bit）或 14 轮（256-bit）运算。

## 3. 端口

| 名称 | 方向 | 位宽 | 复位值 | 说明 |
|---|---|---|---|---|
| `aes_hclk` | input | 1 | — | 工作时钟 |
| `rst_n` | input | 1 | — | 异步复位，低电平有效（同步释放） |
| `s_sw_rst` | input | 1 | — | 同步软件复位（高有效） |
| `s_keysize` | input | 1 | — | 密钥长度（`0`=128-bit，`1`=256-bit） |
| `s_start` | input | 1 | — | 启动运算脉冲 |
| `s_op` | input | 2 | — | 操作类型（`0`=加密，`1`=派生，`2`=解密） |
| `s_data_in` | input | 128 | — | 128-bit 输入数据块 |
| `m_data_out` | output | 128 | `128'h0` | 128-bit 输出数据块 |
| `m_done` | output | 1 | `1'b0` | 完成单周期脉冲 |
| `m_busy` | output | 1 | `1'b0` | 核心忙碌标志 |
| `m_ke_init` | output | 1 | `1'b0` | 初始化 `aes_key_exp` 脉冲 |
| `m_ke_mode` | output | 2 | `2'd0` | `aes_key_exp` 工作模式 |
| `m_ke_next` | output | 1 | `1'b0` | 推进下一轮密钥脉冲 |
| `m_ke_round` | output | 4 | `4'd0` | 当前轮序号（`0..14`） |
| `s_rkey` | input | 128 | — | 来自 `aes_key_exp` 的当前轮密钥 |

## 4. 接口协议

- 在 `m_busy == 1'b0` 时拉高 `s_start` 1 拍触发运算，当拍组合输出 `m_ke_init=1`；运算完成后 `m_done` 拉高 1 拍且 `m_busy` 归零。

### 典型事务周期表（AES-128 单块加密）

| 周期 | `s_start` | 状态 | `round_ff` | `m_ke_init` | `m_ke_next` | `m_busy` | `m_done` | 说明 |
|---|---|---|---|---|---|---|---|---|
| T0 | 1 | `ST_IDLE` | 0 | 1 | 0 | 0 | 0 | 采样启动，初始化密钥扩展 |
| T1 | 0 | `ST_RUN` | 0 | 0 | 1 | 1 | 0 | 第 0 轮初始轮密钥加 |
| T2–T10 | 0 | `ST_RUN` | `1..9` | 0 | 1 | 1 | 0 | 第 1..9 轮完整轮变换 |
| T11 | 0 | `ST_RUN` | 10 | 0 | 0 | 1 | 0 | 第 10 末轮变换，写回结果 |
| T12 | 0 | `ST_IDLE` | 0 | 0 | 0 | 0 | 1 | 输出有效 `m_data_out` 与完成脉冲 |

## 5. 复位行为

- **复位机制**：异步复位、同步释放（低电平有效 `rst_n`），且受高有效 `s_sw_rst` 控制；复位后回 `ST_IDLE`，所有状态寄存器、脉冲及 `m_data_out` 清零。

## 6. 时序特性

- **工作时钟域**：`aes_hclk` 单时钟域。
- **延迟**：128-bit 为 12 拍；256-bit 为 16 拍。
- **吞吐率**：非流水线块迭代模式，每 12 拍（128-bit）或 16 拍（256-bit）处理 1 块 128-bit 数据。

## 7. 功能描述

完成 FIPS 197 正向加密（`SubBytes`/`ShiftRows`/`MixColumns`/`AddRoundKey`）、标准逆向解密（`InvShiftRows`/`InvSubBytes`/`AddRoundKey`/`InvMixColumns`）以及驱动密钥派生循环。

## 8. 算法 / FSM

```mermaid
stateDiagram-v2
    [*] --> ST_IDLE
    ST_IDLE --> ST_RUN : s_start=1 (初始化轮次与密钥扩展)
    ST_RUN --> ST_RUN : round_ff < Nr
    ST_RUN --> ST_IDLE : round_ff == Nr (输出 m_done=1)
```

## 10. 使用约束

- 仅允许在 `m_busy == 1'b0` 时施加 `s_start`；运算期间保持 `s_keysize` 稳定。

## 11. 例化模板

```verilog
aes_core u_aes_core (
    .aes_hclk   (aes_hclk),
    .rst_n      (rst_n),
    .s_sw_rst   (/* in */),
    .s_keysize  (/* in */),
    .s_start    (/* in */),
    .s_op       (/* [1:0] in */),
    .s_data_in  (/* [127:0] in */),
    .m_data_out (/* [127:0] out */),
    .m_done     (/* out */),
    .m_busy     (/* out */),
    .m_ke_init  (/* out */),
    .m_ke_mode  (/* [1:0] out */),
    .m_ke_next  (/* out */),
    .m_ke_round (/* [3:0] out */),
    .s_rkey     (/* [127:0] in */)
);
```
