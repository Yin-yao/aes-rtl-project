# AES 硬件加速器（AES）顶层 IP 需求文档

## 1. 概述与合规标准

本 IP 为基于 STM32 RM0481 Rev 5 第 39 章《AES hardware accelerator (AES)》规格设计的 32 位 AMBA AHB-Lite 从设备 AES 硬件加速器（IP 名：`aes`），支持 128-bit 数据块加密、解密与认证加密/消息认证功能。

### 合规标准
- **NIST FIPS PUB 197**：Advanced Encryption Standard (AES)，支持 128-bit 与 256-bit 密钥长度。
- **NIST SP800-38A**：ECB、CBC、CTR 链式加解密模式。
- **NIST SP800-38C**：CCM 认证加密与解密模式。
- **NIST SP800-38D**：GCM 认证加密与解密模式、GMAC 消息认证码模式。

---

## 2. 顶层参数与端口规格

### 2.1 顶层参数

| 参数名 | 默认值 | 合法范围 | 说明 |
|---|---|---|---|
| `AHB_ADDR_W` | `12` | `10–32` | AHB-Lite 从接口字节地址位宽（寄存器空间覆盖偏移 `0x000–0x3FF`） |

### 2.2 顶层端口

| 端口名 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `aes_hclk` | input | 1 | AHB 总线时钟兼 AES 核心工作时钟 |
| `rst_n` | input | 1 | 异步复位，低电平有效（经顶层/外设同步释放后扇出） |
| `s_ahb_hsel` | input | 1 | AHB 从设备片选信号 |
| `s_ahb_haddr` | input | `AHB_ADDR_W` | AHB 字节地址 |
| `s_ahb_htrans` | input | 2 | AHB 传输类型（`2'b10` NONSEQ 有效；`IDLE`/`BUSY`/`SEQ` 处理详见 §3.10） |
| `s_ahb_hwrite` | input | 1 | AHB 写使能（`1`=写，`0`=读） |
| `s_ahb_hsize` | input | 3 | AHB 传输位宽（仅 `3'b010` 32-bit 字访问合法） |
| `s_ahb_hburst` | input | 3 | AHB 突发类型（仅 `3'b000` SINGLE 单次访问合法） |
| `s_ahb_hwdata` | input | 32 | AHB 写数据 |
| `s_ahb_hready` | input | 1 | AHB 总线输入就绪指示 |
| `m_ahb_hrdata` | output | 32 | AHB 读数据 |
| `m_ahb_hreadyout` | output | 1 | AHB 从设备就绪输出（低电平插入等待周期） |
| `m_ahb_hresp` | output | 1 | AHB 响应（`0`=OKAY，`1`=ERROR，符合 AHB-Lite 两周期错误响应） |
| `m_dma_in_req` | output | 1 | 输入数据 DMA 单次传输请求（向 `AES_DINR` 写字） |
| `s_dma_in_ack` | input | 1 | 输入数据 DMA 单次传输应答 |
| `m_dma_out_req` | output | 1 | 输出数据 DMA 单次传输请求（从 `AES_DOUTR` 读字） |
| `s_dma_out_ack` | input | 1 | 输出数据 DMA 单次传输应答 |
| `m_aes_it` | output | 1 | AES 聚合中断请求输出（高电平有效） |
| `m_aes_itamp_out` | output | 1 | 硬件异常防篡改事件输出（触发后自动清密钥并锁定，须复位恢复） |
| `m_saes_key_req` | output | 1 | 向 SAES 发起共享密钥加载请求 |
| `m_saes_keysize` | output | 1 | 向 SAES 声明的期望密钥长度（`0`=128-bit，`1`=256-bit） |
| `s_saes_key_valid` | input | 1 | SAES 返回单字密钥有效脉冲 |
| `s_saes_key_data` | input | 32 | SAES 返回的 32-bit 密钥字 |
| `s_saes_key_idx` | input | 3 | SAES 返回的密钥字索引（`0..7`） |
| `s_saes_key_done` | input | 1 | SAES 共享密钥传输完成脉冲 |
| `s_saes_key_err` | input | 1 | SAES 共享密钥传输错误/尺寸不匹配/异常脉冲 |

---

## 3. 核心功能需求

### 3.1 链式模式（`CHMOD[2:0]`）与操作模式（`MODE[1:0]`）
1. **链式模式**：
   - `0x0` **ECB**（Electronic Codebook）：无初始化向量，逐 128-bit 块独立加解密。
   - `0x1` **CBC**（Cipher Block Chaining）：加密时先将明文与当前 `IVI` 异或再送入 AES 核心，密文写回 `AES_IVRx`；解密时 AES 核心输出与 `IVI` 异或得明文，当前密文写回 `AES_IVRx`。
   - `0x2` **CTR**（Counter）：AES 核心始终运行加密模式，加密 `IVI`（96-bit Nonce || 32-bit 大端计数器，初值常设为 1）并与输入块异或；每次块运算完成后，`IVI[31:0]`（32-bit 大端计数器）加 1（在 32 位边界内回绕）并写回 `AES_IVR0`。解密无需密钥派生。
   - `0x3` **GCM / GMAC**（Galois Counter Mode / GMAC）：包含 4 个阶段（`GCMPH[1:0]`）：
     - `0x0` 初始化阶段（Init）：设置 `EN=1` 后，AES 核心对 `[0]128` 加密生成哈希子密钥 `H`，存入内部状态；完成后置 `CCF=1` 并硬件自动清 `EN=0`。
     - `0x1` 头部阶段（Header）：无输出读阶段，仅消费 AAD 块，通过 `GF(2^128)` 乘以 `H` 累加到 `GHASH` 状态（存于 `AES_SUSPRx` 影子空间）。若 `Len(A)=0` 可跳过。
     - `0x2` 载荷阶段（Payload）：使用内部计数器（首块使用软件写入 `AES_IVRx` 的 `CB1`，每块结束后 `IV[31:0]` 增 1）加密生成密钥流并与输入异或。加密时密文进入 GHASH；解密时输入密文直接进入 GHASH。末块加密若存在 `NPBLB[3:0] > 0`，先将密文低 `NPBLB` 字节（按 AES 内部字节序）清零后再送入 GHASH。若 `Len(P)=0` 可跳过（即 GMAC 模式）。
     - `0x3` 结束阶段（Final）：从 Header 或 Payload 阶段切换至此阶段时**不得关闭 `EN`**。软件写入 128-bit 长度块 `Len(A)_64 || Len(C)_64` 至 `AES_DINR`（该阶段写 `AES_DINR` **不做** `DATATYPE` 交换），经 GHASH 乘以 `H` 后与 `E(K, ICB_0)` 异或生成 128-bit 认证 Tag，经 `DATATYPE` 交换后从 `AES_DOUTR` 读出；其中 `ICB_0` 为初始 IV 的 32-bit 计数器设为 `0x0000_0001`（或等效记录于初始状态：`IVI[127:32] || 32'h0000_0001`）。
   - `0x4` **CCM**（Counter with CBC-MAC）：包含 4 个阶段（`GCMPH[1:0]`）：
     - `0x0` 初始化阶段（Init）：软件按 Table 389 将 `B0`（高 5 位和 `Q` 长度位按规范清零，仅 bit0 置 1）写入 `AES_IVRx`；置 `EN=1` 后计算 `E(K, B0)` 作为 CBC-MAC 初始链值 `X1`；完成后置 `CCF=1` 并自动清 `EN=0`。
     - `0x1` 头部阶段（Header）：无输出读阶段，仅消费关联数据块 `B1..Bu`，与当前 CBC-MAC 状态异或后经 `E(K, ·)` 迭代更新 CBC-MAC 状态。若 `Len(A)=0` 可跳过。
     - `0x2` 载荷阶段（Payload）：使用从初始 `B0` 构造的 `CTR1` 开始递增计数（`AES_IVRx` 对应 `CTRi`），与输入异或产生密文/明文；加密时输入明文参与 CBC-MAC 迭代，解密时输出明文参与 CBC-MAC 迭代（若解密末块 `NPBLB[3:0] > 0`，对明文低 `NPBLB` 字节清零后再参与 CBC-MAC）。若 `Len(P)=0` 可跳过。
     - `0x3` 结束阶段（Final）：从 Header 或 Payload 阶段切换至此阶段时**不得关闭 `EN`**，且该阶段无需再写 `AES_DINR`——软件将 `GCMPH` 写为 `0x3` 后直接计算 `EncTAG = MAC_T ^ E(K, CTR0)`，置 `CCF=1`，软件从 `AES_DOUTR` 读出 4 字认证 Tag（应用 `DATATYPE` 交换）。
2. **操作模式（`MODE[1:0]`）**：
   - `0x0`：加密（Encryption）。
   - `0x1`：密钥派生（Key derivation / preparation），**仅用于 ECB/CBC 解密**。置 `EN=1` 后立即执行正向轮密钥扩展并将末轮解密子密钥锁存至内部专用寄存器；完成后置 `CCF=1` 并硬件自动清 `EN=0`。禁止在 `CHMOD=0x3/0x4`（GCM/CCM）下写 `MODE=0x1`。
   - `0x2`：解密（Decryption）。在 ECB/CBC 模式下使用派生出的末轮解密子密钥配合等效逆向轮变换；在 CTR/GCM/CCM 模式下 AES 核心仍执行正向加密以产生密钥流。

### 3.2 数据输入/输出与数据交换（`DATATYPE[1:0]`）
- **4 字顺序**：128-bit 数据块通过连续 4 次 32-bit 写 `AES_DINR` 输入，依次对应 `[127:96]`、`[95:64]`、`[63:32]`、`[31:0]`；通过连续 4 次 32-bit 读 `AES_DOUTR` 读出，依次对应 `[127:96]`、`[95:64]`、`[63:32]`、`[31:0]`。
- **交换规则**：`DATATYPE[1:0]` 同时作用于输入和输出 32-bit 字：
  - `0x0`：无交换（32-bit 字原样传递）。
  - `0x1`：半字交换（16-bit 交换：`{w[15:0], w[31:16]}`）。
  - `0x2`：字节交换（8-bit 交换：`{w[7:0], w[15:8], w[23:16], w[31:24]}`）。
  - `0x3`：比特交换（32-bit 逐比特镜像翻转：`w[0]..w[31]`）。
- **豁免规则**：`AES_KEYRx` 与 `AES_IVRx` 不受 `DATATYPE` 影响；GCM Final 阶段向 `AES_DINR` 写入长度块时不做交换，但从 `AES_DOUTR` 读出 Tag 时执行交换。

### 3.3 末块填充字节数（`NPBLB[3:0]`）
- 用于 GCM 加密 Payload 阶段与 CCM 解密 Payload 阶段。
- 取值 `0..15` 表示末块中低端无效填充字节数（`0x0`=全 16 字节有效，`0x1`=最低 1 字节无效，`0xF`=低 15 字节无效）。在送入认证运算（GHASH / CBC-MAC）前对对应无效字节清零；Header 阶段忽略该字段。

### 3.4 密钥加载、写序校验与 SAES 共享密钥模式
- **正常密钥模式（`KMOD[1:0]=0x0`）**：
  - `AES_KEYRx` 只写，读恒返回 `0`。`EN=1` 时写 `AES_KEYRx` 被忽略。
  - 须先配置 `KEYSIZE`，再按严格连续升序或降序写入全部密钥寄存器：
    - `KEYSIZE=0`（128-bit）：`KEYR0→1→2→3` 或 `KEYR3→2→1→0`。
    - `KEYSIZE=1`（256-bit）：`KEYR0→1→...→7` 或 `KEYR7→6→...→0`。
  - 首次合法写入立即清除 `KEYVALID`；最后一次写入完成时置位 `KEYVALID=1`。
  - 若写入顺序错误（重复写、跳字写、方向中途反转或在 `KEYSIZE=0` 下写 `KEYR4..7`），立即置位 `KEIF=1`、清除 `KEYVALID` 并清空所有密钥寄存器。
- **共享密钥模式（`KMOD[1:0]=0x2`）**：
  - 当软件置 `KMOD[1:0]=0x2` 且 `KEYVALID=0` 时，硬件自动置 `BUSY=1` 并拉高 `m_saes_key_req` 向 SAES 请求加载共享密钥（输出 `m_saes_keysize`）。
  - 接收 `s_saes_key_valid` 写入对应 `AES_KEYRx`；收到 `s_saes_key_done` 时清除 `BUSY` 并置 `KEYVALID=1`；若收到 `s_saes_key_err` 或超时/异常，则清除 `BUSY`、`KEYVALID` 与密钥寄存器并置 `KEIF=1`。
  - 在 `KMOD[1:0]=0x2` 下，软件任何写 `AES_KEYRx` 的操作均被忽略并置 `KEIF=1`。
- **`KEYVALID` / `KEIF` 联锁**：`KEIF=1` 时 `KEYVALID` 不得置位（必须先通过 `AES_ICR.KEIF` 清除）；`KEYVALID=0` 时写 `AES_CR.EN=1` 被屏蔽。

### 3.5 CPU 轮询、中断与双通道 DMA 单次请求模式
- **CPU 轮询 / 中断**：每 128-bit 块（或初始化阶段）处理完毕后置 `CCF=1`，若 `CCFIE=1` 则拉高中断。软件读取 4 字 `AES_DOUTR` 并写 `AES_ICR.CCF=1` 清除标志，随后写入下一块输入。
- **DMA 单次传输（Single Transfer）**：
  - `DMAINEN=1` 且 `EN=1` 且处于输入阶段（需等待输入 4 字）时，每需要 1 个 32-bit 输入字拉高 `m_dma_in_req`，收到 `s_dma_in_ack`（或 AHB 写 `AES_DINR`）后撤销并推进字计数；连续 4 字完成即进入运算阶段。
  - `DMAOUTEN=1` 且 `EN=1` 且处于输出阶段（运算结果就绪）时，每等待读出 1 个 32-bit 输出字拉高 `m_dma_out_req`，收到 `s_dma_out_ack`（或 AHB 读 `AES_DOUTR`）后撤销；4 字读完自动切回下一块输入阶段（自动清除内部输出完成状态，无需软件清 `CCF`）。
  - `MODE=0x1`（密钥派生）时忽略 `DMAINEN`/`DMAOUTEN`；清 `EN` 或清除对应 DMA 使能位时立即撤销 DMA 请求；DMA 模式下不支持 Suspend/Resume。

### 3.6 Suspend / Resume（挂起与恢复）
- 仅支持 CPU 模式：
  - **ECB/CBC/CTR**：软件等待 `CCF=1`、读出结果并清 `CCF`，保存 `AES_IVR0..3`（CBC/CTR）与 `AES_CR`，清 `EN=0` 后即可切去处理高优先级消息；恢复时重配 `AES_CR`、`AES_KEYRx`（ECB/CBC 解密须重做密钥派生）与 `AES_IVRx`，再置 `EN=1`。
  - **GCM/GMAC/CCM**：软件等待 `CCF=1`、读出 Payload 结果（若有）并清 `CCF`、确认 `BUSY=0`，读取并保存 `AES_SUSPR0..7`（256-bit 完整内部认证/计数器状态，含 GHASH 累加器、`H`/Hash 状态、或 CCM CBC-MAC 链值与初始计数器上下文）及 `AES_IVR0..3`，然后清 `EN=0`（注意：硬件会在 `EN` 清零时清零 `AES_SUSPRx`）。恢复时在 `EN=0` 下先写回 `AES_SUSPR0..7`、`AES_IVR0..3`、`AES_CR` 与 `AES_KEYRx`，再置 `EN=1` 继续后续块处理。

### 3.7 错误管理、中断与防篡改
- **`RDERRF`**：在运算阶段或输入阶段意外读取 `AES_DOUTR` 时，返回 `32'h0` 并置 `AES_SR.RDERRF=1` 与 `AES_ISR.RWEIF=1`（`MODE=0x1` 下无意义）；**不禁用 AES**。
- **`WRERRF`**：在运算阶段或输出阶段意外写入 `AES_DINR` 时，写入被忽略并置 `AES_SR.WRERRF=1` 与 `AES_ISR.RWEIF=1`（`MODE=0x1` 下无意义）；**不禁用 AES**。
- **清除 `RWEIF`**：写 `AES_ICR.RWEIF=1` 同时清除 `AES_ISR.RWEIF`、`AES_SR.RDERRF` 和 `AES_SR.WRERRF`。
- **中断聚合**：`m_aes_it = (CCF & CCFIE) | (RWEIF & RWEIE) | (KEIF & KEIE)`。
- **防篡改输出 `m_aes_itamp_out`**：当检测到非法硬件状态机故障或共享密钥异常故障时触发 `m_aes_itamp_out=1`，硬件立即清空所有密钥寄存器、清除 `KEYVALID` 与内部派生密钥，并锁定外设直至外部硬件复位 `rst_n`。

### 3.8 软件复位 `IPRST` 与连续写等待状态
- **`AES_CR.IPRST`（bit 31）**：写 1 将除 `IPRST` 位本身外的所有寄存器及内部子模块状态复位为默认值；写其他配置寄存器时 `IPRST` 须保持为 0。
- **AHB Wait State**：连续向 `AES_DINR` 写入（或第 4 字触发计算并需要等待安全握手 / 密钥传递）时，可通过拉低 `m_ahb_hreadyout` 插入最多 3 个周期的等待状态；同时非 32-bit 访问（`HSIZE != 3'b010`）或突发访问（`HBURST != 3'b000`）必须返回 AHB `ERROR` 响应（`m_ahb_hresp=1` 两拍）且绝不修改寄存器状态。

---

## 4. 完整寄存器映射（字节偏移 `0x000–0x308`）

| 偏移 | 寄存器名 | 访问属性 | 复位值 | 说明 |
|---|---|---|---|---|
| `0x000` | `AES_CR` | RW | `0x0000_0000` | 控制寄存器 |
| `0x004` | `AES_SR` | RO | `0x0000_0000` | 状态寄存器 |
| `0x008` | `AES_DINR` | WO | `0x0000_0000` | 数据输入寄存器（读返回 0） |
| `0x00C` | `AES_DOUTR` | RO | `0x0000_0000` | 数据输出寄存器 |
| `0x010–0x01C` | `AES_KEYR0..3` | WO | `0x0000_0000` | 密钥寄存器 0..3（`KEY[127:0]`，读返回 0） |
| `0x020–0x02C` | `AES_IVR0..3` | RW | `0x0000_0000` | 初始化向量寄存器 0..3（`IVI[127:0]`） |
| `0x030–0x03C` | `AES_KEYR4..7` | WO | `0x0000_0000` | 密钥寄存器 4..7（`KEY[255:128]`，读返回 0） |
| `0x040–0x05C` | `AES_SUSPR0..7` | RW | `0x0000_0000` | 挂起状态寄存器 0..7（`EN=0` 时硬件清零） |
| `0x300` | `AES_IER` | RW | `0x0000_0000` | 中断使能寄存器（`[2] KEIE`, `[1] RWEIE`, `[0] CCFIE`） |
| `0x304` | `AES_ISR` | RO | `0x0000_0000` | 中断状态寄存器（`[2] KEIF`, `[1] RWEIF`, `[0] CCF`） |
| `0x308` | `AES_ICR` | W1C/WO | `0x0000_0000` | 中断清除寄存器（`[2] KEIF`, `[1] RWEIF`, `[0] CCF`） |

### 4.1 关键位域说明
- **`AES_CR` (`0x000`)**：`[31] IPRST`, `[25:24] KMOD[1:0]`, `[23:20] NPBLB[3:0]`, `[18] KEYSIZE`, `[16] CHMOD[2]`, `[14:13] GCMPH[1:0]`, `[12] DMAOUTEN`, `[11] DMAINEN`, `[6:5] CHMOD[1:0]`, `[4:3] MODE[1:0]`, `[2:1] DATATYPE[1:0]`, `[0] EN`。
- **`AES_SR` (`0x004`)**：`[7] KEYVALID`, `[3] BUSY`, `[2] WRERRF`, `[1] RDERRF`。
- **`AES_IER` (`0x300`) / `AES_ISR` (`0x304`) / `AES_ICR` (`0x308`)**：`[2] KEIE/KEIF`, `[1] RWEIE/RWEIF`, `[0] CCFIE/CCF`。

---

## 5. 架构性能与延迟说明

- 本实现采用 **128-bit 单轮/周期 AES 核心**（128-bit 密钥 11 拍，256-bit 密钥 15 拍）配合 **8-bit/周期 $GF(2^{128})$ 乘法器**（16 拍完成），在保持与 STM32 RM0481 寄存器、状态标志（`CCF`/`BUSY`）、中断及 DMA 握手协议 100% 兼容的前提下，提供高吞吐、低面积开销的硬件实现。（注：RM0481 原厂参考实现典型延迟为 128-bit ECB 51 拍 / 256-bit ECB 75 拍，本设计所有握手流控完全遵循标准事件驱动时序，不依赖硬编码固定周期数。）
