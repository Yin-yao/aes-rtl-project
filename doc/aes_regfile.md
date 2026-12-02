# 模块文档：aes_regfile

## 1. 模块概述

`aes_regfile` 是 AES 硬件加速器的控制与状态寄存器堆，提供全部内存映射寄存器（字节偏移 `0x000–0x308`）、`AES_KEYRx` 写序与安全校验、SAES 共享密钥自动加载接口、128-bit 四字 `AES_DINR`/`AES_DOUTR` 缓冲与 `DATATYPE` 数据交换、`AES_IVRx`/`AES_SUSPRx` 状态维护、读写错误标志、防篡改锁定及聚合中断输出。

## 2. 参数

| 参数 | 默认值 | 合法范围 | 说明 |
|---|---|---|---|
| `AHB_ADDR_W` | `12` | `10–32` | 寄存器字节偏移地址位宽 |

## 3. 端口

| 名称 | 方向 | 位宽 | 复位值 | 说明 |
|---|---|---|---|---|
| `aes_hclk` | input | 1 | — | 工作时钟 |
| `rst_n` | input | 1 | — | 异步复位，低电平有效（同步释放） |
| `s_reg_wr_en` | input | 1 | — | 寄存器写使能 |
| `s_reg_rd_en` | input | 1 | — | 寄存器读使能 |
| `s_reg_addr` | input | `AHB_ADDR_W` | — | 寄存器字节偏移地址 |
| `s_reg_wdata` | input | 32 | — | 寄存器写数据 |
| `m_reg_rdata` | output | 32 | `32'h0` | 寄存器读数据 |
| `m_reg_ready` | output | 1 | `1'b1` | 寄存器访问就绪信号 |
| `m_aes_it` | output | 1 | `1'b0` | AES 聚合中断请求 |
| `m_aes_itamp_out` | output | 1 | `1'b0` | 硬件异常防篡改事件输出 |
| `m_saes_key_req` | output | 1 | `1'b0` | SAES 共享密钥请求 |
| `m_saes_keysize` | output | 1 | `1'b0` | 期望共享密钥长度 |
| `s_saes_key_valid` | input | 1 | — | SAES 密钥字有效脉冲 |
| `s_saes_key_data` | input | 32 | — | SAES 32-bit 密钥字 |
| `s_saes_key_idx` | input | 3 | — | SAES 密钥字索引（`0..7`） |
| `s_saes_key_done` | input | 1 | — | SAES 加载完成脉冲 |
| `s_saes_key_err` | input | 1 | — | SAES 加载错误脉冲 |
| `m_sw_rst` | output | 1 | `1'b0` | 同步软件复位（高有效） |
| `m_keysize` | output | 1 | `1'b0` | 当前 `KEYSIZE` |
| `m_en` | output | 1 | `1'b0` | 当前 `EN` |
| `m_mode` | output | 2 | `2'b00` | 当前 `MODE[1:0]` |
| `m_chmod` | output | 3 | `3'b000` | 当前 `CHMOD[2:0]` |
| `m_gcmph` | output | 2 | `2'b00` | 当前 `GCMPH[1:0]` |
| `m_gcmph_wr_pulse` | output | 1 | `1'b0` | 软件写 `AES_CR` 更新 `GCMPH` 脉冲 |
| `m_npblb` | output | 4 | `4'd0` | 当前 `NPBLB[3:0]` |
| `m_dmainen` | output | 1 | `1'b0` | 当前 `DMAINEN` |
| `m_dmaouten` | output | 1 | `1'b0` | 当前 `DMAOUTEN` |
| `m_din_block` | output | 128 | `128'h0` | 拼装与交换后的 128-bit 输入块 |
| `m_din_valid` | output | 1 | `1'b0` | 4 次 `AES_DINR` 写入完成脉冲 |
| `m_dout_done` | output | 1 | `1'b0` | 4 次 `AES_DOUTR` 读取完成脉冲 |
| `m_iv` | output | 128 | `128'h0` | 当前 `AES_IVR3..0` 值 |
| `m_susp` | output | 256 | `256'h0` | 当前 `AES_SUSPR7..0` 值 |
| `s_ctrl_busy` | input | 1 | — | 来自 `aes_ctrl` 的忙碌标志 |
| `s_ccf_set` | input | 1 | — | 来自 `aes_ctrl` 的置位 `CCF` 脉冲 |
| `s_en_clr` | input | 1 | — | 来自 `aes_ctrl` 的自动清 `EN` 脉冲 |
| `s_in_phase` | input | 1 | — | 输入阶段允许标志 |
| `s_out_phase` | input | 1 | — | 输出阶段允许标志 |
| `s_din_noswap` | input | 1 | — | 禁止 `AES_DINR` 交换标志 |
| `s_dout_block` | input | 128 | — | 来自 `aes_ctrl` 的输出块 |
| `s_dout_load` | input | 1 | — | 锁存输出块脉冲 |
| `s_iv_we` | input | 1 | — | 硬件更新 `AES_IVRx` 使能 |
| `s_iv_wdata` | input | 128 | — | 硬件更新 `AES_IVRx` 数据 |
| `s_susp_we` | input | 1 | — | 硬件更新 `AES_SUSPRx` 使能 |
| `s_susp_wdata` | input | 256 | — | 硬件更新 `AES_SUSPRx` 数据 |
| `s_ctrl_fault` | input | 1 | — | `aes_ctrl` 非法故障脉冲 |
| `m_key` | output | 256 | `256'h0` | 当前 256-bit 原始密钥 |
| `m_key_clr` | output | 1 | `1'b0` | 清除外部派生密钥脉冲 |

## 4. 接口协议

- **寄存器访问**：当 `s_reg_wr_en && m_reg_ready` 时执行写操作；当 `s_reg_rd_en && m_reg_ready` 时执行读操作（含 `AES_DOUTR` 读指针推进与 `RDERRF` 检测）。
- **4 字数据流**：`AES_DINR` 第 4 次写后拉高 `m_din_valid` 1 拍；`s_dout_load` 拉高锁存 `s_dout_block` 并允许读取，第 4 次读 `AES_DOUTR` 后拉高 `m_dout_done` 1 拍。
- **SAES 共享密钥**：`m_saes_key_req` 拉高后，在每个 `s_saes_key_valid` 拍写入 `s_saes_key_idx` 对应的密钥寄存器，直到收到 `s_saes_key_done` 或 `s_saes_key_err`。

### 典型事务周期表（128-bit 密钥加载与 4 字 DINR 写入）

| 周期 | `s_reg_wr_en` | `s_reg_addr` | `s_reg_wdata` | `s_in_phase` | `KEYVALID` | `m_din_valid` | 说明 |
|---|---|---|---|---|---|---|---|
| T1 | 1 | `0x010` (`KEYR0`) | `K0` | 0 | 0 | 0 | 升序写首字，清除 `KEYVALID` |
| T2–T4 | 1 | `0x014..0x01C` | `K1..K3` | 0 | 0→1 | 0 | T4 写完 `KEYR3` 置位 `KEYVALID=1` |
| T5 | 1 | `0x000` (`CR`) | `EN=1` | 0 | 1 | 0 | 使能 AES |
| T6–T9 | 1 | `0x008` (`DINR`) | `W0..W3` | 1 | 1 | 0→1 | T9 第 4 字写完后置位 `m_din_valid` 1 拍 |

## 5. 复位行为

- **复位机制**：异步复位、同步释放（低电平有效 `rst_n`）。外部 `rst_n=0` 清除全部寄存器与防篡改锁定 `m_aes_itamp_out`。
- **软件复位**：写 `AES_CR.IPRST=1` 拉高 `m_sw_rst` 并清除除 `IPRST` 位本身外全部寄存器，不清除由致命硬件故障触发的 `tamper_lock_ff`。
- **挂起寄存器清零语义**：仅当软件写 `AES_CR` 将 `EN` 从 `1` 清零为 `0`（或软件/硬件复位、防篡改）时清零 `AES_SUSPR0..7`；硬件自动清零 `EN`（`s_en_clr`，如 GCM/CCM Init 完成）会保留 `AES_SUSPR0..7` 中的上下文状态。
- **DMA 模式 `CCF` 语义**：遵循 RM0481 §39.6/§39.8.19，DMA 读完 4 字输出后硬件不自动清零 `CCF`，仅在切回软件模式写 `AES_ICR.CCF=1` 时清零。

## 6. 时序特性

- **工作时钟域**：`aes_hclk` 单时钟域。
- **延迟**：所有寄存器读写均为单周期就绪（1 拍）；第 4 字写 `AES_DINR` 次拍 `m_din_valid` 置位。

## 7. 功能描述

完整管理控制配置寄存器、密钥寄存器写序安全、SAES 共享密钥加载、`AES_DINR`/`AES_DOUTR` 字序与 `DATATYPE` 交换、状态错误标志（`RDERRF`/`WRERRF`/`KEIF`）、中断屏蔽与防篡改锁定。

## 8. 算法 / FSM

```mermaid
stateDiagram-v2
    [*] --> KSEQ_IDLE
    KSEQ_IDLE --> KSEQ_ASC : 写 KEYR0 (清KEYVALID)
    KSEQ_IDLE --> KSEQ_DESC : 写 KEYR3(128b) 或 KEYR7(256b)
    KSEQ_IDLE --> KSEQ_IDLE : 写其他KEYR -> 置KEIF并清密钥
    KSEQ_ASC --> KSEQ_ASC : 连续写 idx+1
    KSEQ_ASC --> KSEQ_IDLE : 完成末字(3/7)置KEYVALID 或 乱序置KEIF
    KSEQ_DESC --> KSEQ_DESC : 连续写 idx-1
    KSEQ_DESC --> KSEQ_IDLE : 完成KEYR0置KEYVALID 或 乱序置KEIF
```

## 9. 寄存器映射

本模块采用 **字节（byte）地址**，32-bit 4 字节对齐。

| 地址 | 名称 | 访问属性 | 复位值 | 说明 |
|---|---|---|---|---|
| `0x000` | `AES_CR` | RW | `0x0000_0000` | 控制寄存器 |
| `0x004` | `AES_SR` | RO | `0x0000_0000` | 状态寄存器 |
| `0x008` | `AES_DINR` | WO | `0x0000_0000` | 数据输入寄存器（读返回 0） |
| `0x00C` | `AES_DOUTR` | RO | `0x0000_0000` | 数据输出寄存器 |
| `0x010`–`0x01C` | `AES_KEYR0..3` | WO | `0x0000_0000` | 密钥寄存器 0..3（读返回 0） |
| `0x020`–`0x02C` | `AES_IVR0..3` | RW | `0x0000_0000` | 初始化向量寄存器 0..3 |
| `0x030`–`0x03C` | `AES_KEYR4..7` | WO | `0x0000_0000` | 密钥寄存器 4..7（读返回 0） |
| `0x040`–`0x05C` | `AES_SUSPR0..7` | RW | `0x0000_0000` | 挂起状态寄存器 0..7 |
| `0x300` | `AES_IER` | RW | `0x0000_0000` | 中断使能寄存器 |
| `0x304` | `AES_ISR` | RO | `0x0000_0000` | 中断状态寄存器 |
| `0x308` | `AES_ICR` | W1C | `0x0000_0000` | 中断清除寄存器（写 1 清零对应状态位，读返回 0） |

### 逐寄存器位域表

#### `AES_CR` (`0x000`)

| 位段 | 字段名 | 访问属性 | 复位值 | 含义 |
|---|---|---|---|---|
| `[31]` | `IPRST` | RW | `1'b0` | 软件复位（1=复位除自身外全部寄存器） |
| `[25:24]` | `KMOD` | RW | `2'b00` | `00`=正常密钥；`10`=SAES 共享密钥；受 `BUSY`/`EN` 写保护 |
| `[23:20]` | `NPBLB` | RW | `4'd0` | 末块无效填充字节数（`0..15`） |
| `[18]` | `KEYSIZE` | RW | `1'b0` | `0`=128-bit；`1`=256-bit；受 `BUSY`/`EN` 写保护 |
| `[16],[6:5]` | `CHMOD` | RW | `3'd0` | `0`=ECB, `1`=CBC, `2`=CTR, `3`=GCM/GMAC, `4`=CCM；受 `BUSY`/`EN` 写保护 |
| `[14:13]` | `GCMPH` | RW | `2'b00` | `0`=Init, `1`=Header, `2`=Payload, `3`=Final |
| `[12]` | `DMAOUTEN` | RW | `1'b0` | DMA 输出使能（`MODE=0x1` 时忽略） |
| `[11]` | `DMAINEN` | RW | `1'b0` | DMA 输入使能（`MODE=0x1` 时忽略） |
| `[4:3]` | `MODE` | RW | `2'b00` | `0`=加密, `1`=密钥派生, `2`=解密；受 `BUSY`/`EN` 写保护 |
| `[2:1]` | `DATATYPE` | RW | `2'b00` | `0`=无交换, `1`=16b, `2`=8b, `3`=1b 交换；受 `BUSY`/`EN` 写保护 |
| `[0]` | `EN` | RW | `1'b0` | 外设使能（仅 `KEYVALID=1` 可置 1；清 EN 脉冲清零 `SUSPRx`） |

#### `AES_SR` (`0x004`)

| 位段 | 字段名 | 访问属性 | 复位值 | 含义 |
|---|---|---|---|---|
| `[7]` | `KEYVALID` | RO | `1'b0` | 密钥加载有效标志 |
| `[3]` | `BUSY` | RO | `1'b0` | AES 核心或 SAES 密钥传输忙碌 |
| `[2]` | `WRERRF` | RO | `1'b0` | 意外写 `AES_DINR` 粘滞错误标志（由 `AES_ICR.RWEIF` 清除） |
| `[1]` | `RDERRF` | RO | `1'b0` | 意外读 `AES_DOUTR` 粘滞错误标志（由 `AES_ICR.RWEIF` 清除） |

#### `AES_IER` (`0x300`) / `AES_ISR` (`0x304`) / `AES_ICR` (`0x308`)

| 位段 | 字段名 | 访问属性（`IER` / `ISR` / `ICR`） | 复位值 | 含义 |
|---|---|---|---|---|
| `[2]` | `KEIE` / `KEIF` / `KEIF` | RW / RO / W1C | `1'b0` | 密钥错误中断使能/状态/清除 |
| `[1]` | `RWEIE` / `RWEIF` / `RWEIF` | RW / RO / W1C | `1'b0` | 读写错误中断使能/状态/清除 |
| `[0]` | `CCFIE` / `CCF` / `CCF` | RW / RO / W1C | `1'b0` | 计算完成中断使能/状态/清除 |

## 10. 使用约束

- `KMOD=0x0` 下，必须先设置 `KEYSIZE`，再按连续升序或降序写入全部密钥寄存器；乱序写入将触发 `KEIF` 并清空密钥。切入 `KMOD=0x2` 时同拍清零 `KEYVALID` 并立即置位 `BUSY`（支持 Suspend/Resume 重载）。
- `KEIF=1` 时禁止写入内部密钥寄存器且锁死 `KEYVALID=0`；`KEYVALID=0` 时无法置位 `EN=1`。
- 写配置寄存器时须保持 `IPRST=0`。

## 11. 例化模板

```verilog
aes_regfile #(
    .AHB_ADDR_W (12)
) u_aes_regfile (
    .aes_hclk         (aes_hclk),
    .rst_n            (rst_n),
    .s_reg_wr_en      (/* in */),
    .s_reg_rd_en      (/* in */),
    .s_reg_addr       (/* [AHB_ADDR_W-1:0] in */),
    .s_reg_wdata      (/* [31:0] in */),
    .m_reg_rdata      (/* [31:0] out */),
    .m_reg_ready      (/* out */),
    .m_aes_it         (/* out */),
    .m_aes_itamp_out  (/* out */),
    .m_saes_key_req   (/* out */),
    .m_saes_keysize   (/* out */),
    .s_saes_key_valid (/* in */),
    .s_saes_key_data  (/* [31:0] in */),
    .s_saes_key_idx   (/* [2:0] in */),
    .s_saes_key_done  (/* in */),
    .s_saes_key_err   (/* in */),
    .m_sw_rst         (/* out */),
    .m_keysize        (/* out */),
    .m_en             (/* out */),
    .m_mode           (/* [1:0] out */),
    .m_chmod          (/* [2:0] out */),
    .m_gcmph          (/* [1:0] out */),
    .m_gcmph_wr_pulse (/* out */),
    .m_npblb          (/* [3:0] out */),
    .m_dmainen        (/* out */),
    .m_dmaouten       (/* out */),
    .m_din_block      (/* [127:0] out */),
    .m_din_valid      (/* out */),
    .m_dout_done      (/* out */),
    .m_iv             (/* [127:0] out */),
    .m_susp           (/* [255:0] out */),
    .s_ctrl_busy      (/* in */),
    .s_ccf_set        (/* in */),
    .s_en_clr         (/* in */),
    .s_in_phase       (/* in */),
    .s_out_phase      (/* in */),
    .s_din_noswap     (/* in */),
    .s_dout_block     (/* [127:0] in */),
    .s_dout_load      (/* in */),
    .s_iv_we          (/* in */),
    .s_iv_wdata       (/* [127:0] in */),
    .s_susp_we        (/* in */),
    .s_susp_wdata     (/* [255:0] in */),
    .s_ctrl_fault     (/* in */),
    .m_key            (/* [255:0] out */),
    .m_key_clr        (/* out */)
);
```
