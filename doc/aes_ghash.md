# 模块文档：aes_ghash

## 1. 模块概述

`aes_ghash` 实现符合 NIST SP800-38D 的 $GF(2^{128})$ 有限域乘法器，用于 GCM 与 GMAC 模式下的 GHASH 认证乘加运算，采用 8-bit/周期迭代架构在 17 个时钟周期内完成一次 128-bit 有限域乘法。

## 3. 端口

| 名称 | 方向 | 位宽 | 复位值 | 说明 |
|---|---|---|---|---|
| `aes_hclk` | input | 1 | — | 工作时钟 |
| `rst_n` | input | 1 | — | 异步复位，低电平有效（同步释放） |
| `s_sw_rst` | input | 1 | — | 同步软件复位（高有效） |
| `s_start` | input | 1 | — | 启动有限域乘法脉冲 |
| `s_x` | input | 128 | — | 操作数 $X$ |
| `s_h` | input | 128 | — | 哈希子密钥 $H$ |
| `m_z` | output | 128 | `128'h0` | 乘法输出 $Z = X \cdot H$ |
| `m_done` | output | 1 | `1'b0` | 完成单周期脉冲 |
| `m_busy` | output | 1 | `1'b0` | 忙碌标志 |

## 4. 接口协议

- 在 `m_busy == 1'b0` 时拉高 `s_start` 1 拍装载 `s_x` 与 `s_h`，经过 16 个迭代周期后输出有效 `m_z` 并拉高 `m_done` 1 拍。

### 典型事务周期表

| 周期 | `s_start` | 状态 | `cnt_ff` | `m_busy` | `m_done` | 说明 |
|---|---|---|---|---|---|---|
| T0 | 1 | `ST_IDLE` | 0 | 0 | 0 | 采样 `s_x`/`s_h` 启动乘法 |
| T1–T15 | 0 | `ST_RUN` | `0..14` | 1 | 0 | 每拍迭代 8-bit |
| T16 | 0 | `ST_RUN` | 15 | 1 | 0 | 完成最后 8-bit 迭代并锁存结果 |
| T17 | 0 | `ST_IDLE` | 0 | 0 | 1 | 输出 `m_z` 与 `m_done=1` |

## 5. 复位行为

- **复位机制**：异步复位、同步释放（低电平有效 `rst_n`），支持 `s_sw_rst=1` 同步清零；复位后内部状态与 `m_z`/`m_done` 均为 0。

## 6. 时序特性

- **工作时钟域**：`aes_hclk` 单时钟域。
- **固定延迟**：17 个时钟周期（1 拍装载 + 16 拍迭代）。

## 7. 功能描述

按 NIST SP800-38D 有限域多项式 $x^{128} + x^7 + x^2 + x + 1$ 执行 128-bit 乘加与右移异或 `0xE1` 约化运算。

## 8. 算法 / FSM

```mermaid
stateDiagram-v2
    [*] --> ST_IDLE
    ST_IDLE --> ST_RUN : s_start=1 (装载 s_x, s_h, z=0)
    ST_RUN --> ST_RUN : cnt_ff < 15 (8-bit迭代)
    ST_RUN --> ST_IDLE : cnt_ff == 15 (输出 m_z, m_done=1)
```

## 10. 使用约束

- 仅允许在 `m_busy == 1'b0` 时发起 `s_start`。

## 11. 例化模板

```verilog
aes_ghash u_aes_ghash (
    .aes_hclk (aes_hclk),
    .rst_n    (rst_n),
    .s_sw_rst (/* in */),
    .s_start  (/* in */),
    .s_x      (/* [127:0] in */),
    .s_h      (/* [127:0] in */),
    .m_z      (/* [127:0] out */),
    .m_done   (/* out */),
    .m_busy   (/* out */)
);
```
