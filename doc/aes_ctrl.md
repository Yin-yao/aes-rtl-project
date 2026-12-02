# 模块文档：aes_ctrl

## 1. 模块概述

`aes_ctrl` 是 AES 硬件加速器的主控调度引擎，统一编排 ECB、CBC、CTR、GCM、GMAC、CCM 六种链式模式、ECB/CBC 密钥派生、`AES_IVRx`/`AES_SUSPRx` 上下文自动维护、`NPBLB` 末块填充掩码以及双通道 DMA 单次请求握手。

## 3. 端口

| 名称 | 方向 | 位宽 | 复位值 | 说明 |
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
| `s_gcmph_wr_pulse` | input | 1 | — | 软件写 `AES_CR` 更新 `GCMPH` 脉冲 |
| `s_npblb` | input | 4 | — | `AES_CR.NPBLB[3:0]` 末块填充字节数 |
| `s_dmainen` | input | 1 | — | `AES_CR.DMAINEN` |
| `s_dmaouten` | input | 1 | — | `AES_CR.DMAOUTEN` |
| `s_din_block` | input | 128 | — | 128-bit 输入数据块 |
| `s_din_valid` | input | 1 | — | 4 字输入完成脉冲 |
| `s_dout_done` | input | 1 | — | 4 字输出完成脉冲 |
| `s_iv` | input | 128 | — | 当前 `AES_IVR3..0` 值 |
| `s_susp` | input | 256 | — | 当前 `AES_SUSPR7..0` 值 |
| `m_busy` | output | 1 | `1'b0` | 运算引擎忙碌标志 |
| `m_ccf_set` | output | 1 | `1'b0` | 置位 `CCF` 单周期脉冲 |
| `m_en_clr` | output | 1 | `1'b0` | 自动清零 `EN` 单周期脉冲 |
| `m_in_phase` | output | 1 | `1'b0` | 输入阶段允许标志 |
| `m_out_phase` | output | 1 | `1'b0` | 输出阶段允许标志 |
| `m_din_noswap` | output | 1 | `1'b0` | 禁止 `AES_DINR` 数据交换标志 |
| `m_dout_block` | output | 128 | `128'h0` | 待输出 128-bit 结果块 |
| `m_dout_load` | output | 1 | `1'b0` | 锁存输出块脉冲 |
| `m_iv_we` | output | 1 | `1'b0` | 更新 `AES_IVR3..0` 写使能脉冲 |
| `m_iv_wdata` | output | 128 | `128'h0` | 更新 `AES_IVR3..0` 数据 |
| `m_susp_we` | output | 1 | `1'b0` | 更新 `AES_SUSPR7..0` 写使能脉冲 |
| `m_susp_wdata` | output | 256 | `256'h0` | 更新 `AES_SUSPR7..0` 数据 |
| `m_fault` | output | 1 | `1'b0` | 非法状态机故障脉冲 |
| `m_core_start` | output | 1 | `1'b0` | 启动 `aes_core` 脉冲 |
| `m_core_op` | output | 2 | `2'd0` | `aes_core` 操作类型 |
| `m_core_din` | output | 128 | `128'h0` | 送入 `aes_core` 数据块 |
| `s_core_dout` | input | 128 | — | `aes_core` 输出数据块 |
| `s_core_done` | input | 1 | — | `aes_core` 完成脉冲 |
| `s_core_busy` | input | 1 | — | `aes_core` 忙碌标志 |
| `m_gh_start` | output | 1 | `1'b0` | 启动 `aes_ghash` 脉冲 |
| `m_gh_x` | output | 128 | `128'h0` | 送入 `aes_ghash` 的操作数 $X$ |
| `m_gh_h` | output | 128 | `128'h0` | 送入 `aes_ghash` 的子密钥 $H$ |
| `s_gh_z` | input | 128 | — | `aes_ghash` 乘法结果 $Z$ |
| `s_gh_done` | input | 1 | — | `aes_ghash` 完成脉冲 |
| `s_gh_busy` | input | 1 | — | `aes_ghash` 忙碌标志 |

## 4. 接口协议

- **阶段控制**：处于 `ST_WAIT_IN` 时拉高 `m_in_phase`，处于 `ST_WAIT_OUT` 时拉高 `m_out_phase`。仅在输入阶段且 `s_dmainen=1`（非密钥派生）时逐字请求 `m_dma_in_req`；仅在输出阶段且 `s_dmaouten=1` 时逐字请求 `m_dma_out_req`。
- **硬件清 EN**：在密钥派生或 GCM/CCM Init 阶段完成当拍同步拉高 `m_ccf_set` 与 `m_en_clr`（内部使用 `en_eff = s_en && !m_en_clr` 防止 `EN` 清零前单拍假重入）。
- **CCM Init 上下文生成**：`CCM Init` 完成时自动由 `B0` 按 `q_m1 = B0[122:120]` 派生 `CTR0` 存入 `AES_SUSPR[255:128]`，并将 `CTR1 = CTR0 | 128'h1` 经 `m_iv_we` 写回 `AES_IVR3..0`。

### 典型事务周期表（ECB 单块加密与 DMA 单次请求）

| 周期 | 状态 | `s_en` | `m_in_phase` | `m_dma_in_req` | `s_din_valid` | `m_core_start` | `m_ccf_set` | `m_out_phase` | 说明 |
|---|---|---|---|---|---|---|---|---|---|
| T0 | `ST_IDLE` | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 检测到使能，进入输入阶段 |
| T1–T4 | `ST_WAIT_IN` | 1 | 1 | 1 (4次ack) | 0→1 | 0 | 0 | 0 | DMA 写满 4 字，T4 末置位 `s_din_valid` |
| T5 | `ST_CORE_RUN` | 1 | 0 | 0 | 0 | 1 | 0 | 0 | 触发 `aes_core` 加密 |
| T17 | `ST_CORE_RUN` | 1 | 0 | 0 | 0 | 0 | 1 | 0 | `s_core_done` 到达，装载输出并置位 `CCF` |
| T18 | `ST_WAIT_OUT` | 1 | 0 | 0 | 0 | 0 | 0 | 1 | 进入输出阶段等待 DMA/CPU 读完 4 字 |

## 5. 复位行为

- **复位机制**：异步复位、同步释放（低电平有效 `rst_n`），且受高电平有效同步软复位 `s_sw_rst` 控制。
- **复位状态**：回到 `ST_IDLE`，所有脉冲输出、阶段标志、忙碌信号与 DMA 请求均清零。

## 6. 时序特性

- **工作时钟域**：`aes_hclk` 单时钟域。
- **块处理延迟**：`BUSY=1` 实测拍数（128-bit / 256-bit）：ECB/CBC/CTR/KeyDeriv/GCM-Init/CCM-Init/CCM-Header/CCM-Final 为 13/17 拍；GCM-Header 为 18 拍；GCM-Payload/Final 为 31/35 拍；CCM-Payload 为 26/34 拍。

## 7. 功能描述

控制全流程多模式状态转移、维护认证上下文（`AES_SUSPR0..7` 存 `H`/`Y` 或 `CTR0`/`X`）、执行 IV 递增与 CBC 反馈更新、在末块认证前施加 `NPBLB` 低端零掩码，并在非法模式/状态编码时拉高 `m_fault`。

## 8. 算法 / FSM

```mermaid
stateDiagram-v2
    [*] --> ST_IDLE
    ST_IDLE --> ST_KEY_DERIV : EN=1 & MODE=01
    ST_IDLE --> ST_GCM_INIT : EN=1 & GCM & GCMPH=00
    ST_IDLE --> ST_CCM_INIT : EN=1 & CCM & GCMPH=00
    ST_IDLE --> ST_CCM_FINAL : EN=1 & CCM & GCMPH=11
    ST_IDLE --> ST_WAIT_IN : EN=1 & 其他工作模式
    ST_KEY_DERIV --> ST_IDLE : core_done (清EN+置CCF)
    ST_GCM_INIT --> ST_IDLE : core_done (存H+清EN+置CCF)
    ST_CCM_INIT --> ST_IDLE : core_done (存CTR0/X1+清EN+置CCF)
    ST_WAIT_IN --> ST_CCM_FINAL : CCM & GCMPH写为11
    ST_WAIT_IN --> ST_GCM_HDR_GH : din_valid & GCM Header
    ST_WAIT_IN --> ST_GCM_FIN_GH : din_valid & GCM Final
    ST_WAIT_IN --> ST_CORE_RUN : din_valid & 其他模式
    ST_CORE_RUN --> ST_WAIT_IN : CCM Header 完成
    ST_CORE_RUN --> ST_GCM_PAY_GH : GCM Payload 需GHASH
    ST_CORE_RUN --> ST_CCM_PAY_MAC : CCM Payload 需CBC-MAC
    ST_CORE_RUN --> ST_WAIT_OUT : ECB/CBC/CTR 完成
    ST_GCM_HDR_GH --> ST_WAIT_IN : gh_done
    ST_GCM_PAY_GH --> ST_WAIT_OUT : gh_done
    ST_GCM_FIN_GH --> ST_GCM_FIN_AES : gh_done
    ST_GCM_FIN_AES --> ST_WAIT_OUT : core_done
    ST_CCM_PAY_MAC --> ST_WAIT_OUT : core_done
    ST_CCM_FINAL --> ST_WAIT_OUT : core_done
    ST_WAIT_OUT --> ST_WAIT_IN : dout_done
```

## 10. 使用约束

- 处于 `GCM` 或 `CCM` 模式从 Header/Payload 切换至 Final 时，必须保持 `s_en=1`（不得先清零 `EN`）。
- 收到非法保留配置编码（`MODE=2'b11` 或非密钥派生模式下 `CHMOD > 3'd4`）将触发 `m_fault=1` 并导致防篡改锁定；`MODE=0x1`（密钥派生）下 `CHMOD[2:0]` 无关（对齐 RM0481 §39.4.9）。

## 11. 例化模板

```verilog
aes_ctrl u_aes_ctrl (
    .aes_hclk         (aes_hclk),
    .rst_n            (rst_n),
    .s_sw_rst         (/* in */),
    .s_keysize        (/* in */),
    .m_dma_in_req     (/* out */),
    .s_dma_in_ack     (/* in */),
    .m_dma_out_req    (/* out */),
    .s_dma_out_ack    (/* in */),
    .s_en             (/* in */),
    .s_mode           (/* [1:0] in */),
    .s_chmod          (/* [2:0] in */),
    .s_gcmph          (/* [1:0] in */),
    .s_gcmph_wr_pulse (/* in */),
    .s_npblb          (/* [3:0] in */),
    .s_dmainen        (/* in */),
    .s_dmaouten       (/* in */),
    .s_din_block      (/* [127:0] in */),
    .s_din_valid      (/* in */),
    .s_dout_done      (/* in */),
    .s_iv             (/* [127:0] in */),
    .s_susp           (/* [255:0] in */),
    .m_busy           (/* out */),
    .m_ccf_set        (/* out */),
    .m_en_clr         (/* out */),
    .m_in_phase       (/* out */),
    .m_out_phase      (/* out */),
    .m_din_noswap     (/* out */),
    .m_dout_block     (/* [127:0] out */),
    .m_dout_load      (/* out */),
    .m_iv_we          (/* out */),
    .m_iv_wdata       (/* [127:0] out */),
    .m_susp_we        (/* out */),
    .m_susp_wdata     (/* [255:0] out */),
    .m_fault          (/* out */),
    .m_core_start     (/* out */),
    .m_core_op        (/* [1:0] out */),
    .m_core_din       (/* [127:0] out */),
    .s_core_dout      (/* [127:0] in */),
    .s_core_done      (/* in */),
    .s_core_busy      (/* in */),
    .m_gh_start       (/* out */),
    .m_gh_x           (/* [127:0] out */),
    .m_gh_h           (/* [127:0] out */),
    .s_gh_z           (/* [127:0] in */),
    .s_gh_done        (/* in */),
    .s_gh_busy        (/* in */)
);
```
