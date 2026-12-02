# 设计方案：aes_ghash

## Function Description

`aes_ghash` 实现符合 NIST SP800-38D §6.3 的 $GF(2^{128})$ 有限域乘法器 $Z = X \cdot H \pmod{x^{128} + x^7 + x^2 + x + 1}$，采用 8-bit/周期迭代结构，在 17 个时钟周期内完成单次 128-bit 乘法供 GCM / GMAC 认证计算使用。

## Ports

| 端口名 | 方向 | 位宽 | 复位值 | 说明 |
|---|---|---|---|---|
| `aes_hclk` | input | 1 | — | 工作时钟 |
| `rst_n` | input | 1 | — | 异步复位，低电平有效（同步释放） |
| `s_sw_rst` | input | 1 | — | 同步软件复位（高有效） |
| `s_start` | input | 1 | — | 启动乘法单周期脉冲 |
| `s_x` | input | 128 | — | 输入操作数 $X$ |
| `s_h` | input | 128 | — | 输入哈希子密钥 $H$ |
| `m_z` | output | 128 | `128'h0` | 乘法输出 $Z = X \cdot H$ |
| `m_done` | output | 1 | `1'b0` | 计算完成单周期脉冲 |
| `m_busy` | output | 1 | `1'b0` | 运算忙碌标志 |

## Parameters

无。

## Architecture

### 数据通路与控制通路图

```mermaid
flowchart LR
    IN["s_start / s_x / s_h"] --> FSM["2态 FSM + cnt_ff[3:0] (P3)"]
    s_x --> XREG["x_ff[127:0] (每拍左移8位)"]
    s_h --> VREG["v_ff[127:0]"]
    XREG --> |"x_ff[127:120]"| STEP8["8-bit 有限域迭代步进组合网络"]
    VREG --> STEP8
    ZREG["z_ff[127:0]"] --> STEP8
    STEP8 --> ZREG
    STEP8 --> VREG
    ZREG --> m_z
```

### 命中设计模式

- **P3（带回绕与选通脉冲的计数器）**：4-bit `cnt_ff` 计数 `0..15` 共 16 拍，计满第 15 拍时将最终累加结果锁存至 `m_z` 并输出 `m_done=1` 一拍。

### FSM 设计

- `ST_IDLE` (`1'b0`)：空闲；`s_start == 1` 时锁存 `x_ff <= s_x`、`v_ff <= s_h`、`z_ff <= 128'h0`、`cnt_ff <= 4'd0` 并转入 `ST_RUN`。
- `ST_RUN` (`1'b1`)：每拍消耗 `x_ff[127:120]` 完成 8 步有限域乘加与约化，更新 `z_ff`/`v_ff` 并执行 `x_ff <= {x_ff[119:0], 8'h0}`；当 `cnt_ff == 4'd15` 时输出 `m_z` 与 `m_done=1` 回 `ST_IDLE`。包含 `default` 恢复至 `ST_IDLE`。

### 存储清单

| 寄存器名 | 位宽 | 复位值 | 说明 |
|---|---|---|---|
| `gh_state_ff` | 1 | `ST_IDLE` | 2 态乘法控制机 |
| `cnt_ff` | 4 | `4'd0` | 16 拍字节迭代计数（P3） |
| `x_ff` | 128 | `128'h0` | 移位消耗的操作数 $X$ |
| `v_ff` | 128 | `128'h0` | 当前幂次基向量 $V$ |
| `z_ff` | 128 | `128'h0` | 累加结果 $Z$ |
| `m_z` | 128 | `128'h0` | 输出寄存器 |
| `m_done` | 1 | `1'b0` | 完成脉冲寄存器 |

### 决策说明

- 选用 8-bit/拍（16 拍完成）而非 1-bit/拍（128 拍）或全并行 128-bit（组合逻辑过深），在面积、关键路径时序和 GCM 吞吐率（与 AES 核心 12–16 拍高度匹配）之间取得最佳平衡。

## Algorithm

依据 NIST SP800-38D §6.3 大端比特序定义（比特 `[127]` 为 $x^0$，比特 `[0]` 为 $x^{127}$）：
- 初始化 $Z_0 = 0^{128}, V_0 = H$。
- 每拍对 `x_ff[127:120]` 依 MSB 到 LSB 依次执行 8 步迭代（$k = 0 \dots 7$）：
  - 若当前比特为 `1`，`z = z ^ v`；
  - 若 `v[0] == 1`，`v = (v >> 1) ^ 128'hE100_0000_0000_0000_0000_0000_0000_0000`；否则 `v = v >> 1`。

## Timing

- 固定延迟：`s_start` 有效后第 17 个上升沿输出 `m_done=1` 与有效 `m_z`（1 拍装载 + 16 拍迭代）。

## Implementation Notes (vfill)

- 已完成纯 Verilog-2005 RTL 实现（`rtl/aes_ghash.v`），移除全部 `//@` 标记。
- 使用 `iverilog -g2005 -Wall -Wno-timescale` 检查零警告零错误通过；`tb/aes_ghash/aes_ghash_tb.sv` 实测零值、单位元、NIST SP800-38D 向量、约化边界及 `s_sw_rst` 中途打断全部通过（`[FINISH] PASS`）。
