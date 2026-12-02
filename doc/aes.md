# IP 集成文档：AES 硬件加速器（aes）

## 1. IP 概述

`aes` 是依据 STM32 RM0481 Rev 5 第 39 章规格设计的 32 位 AMBA AHB-Lite 从设备硬件加密加速器。它符合 NIST FIPS PUB 197、SP800-38A、SP800-38C 及 SP800-38D 规范，支持 128-bit 与 256-bit 密钥长度、ECB/CBC/CTR/GCM/GMAC/CCM 六种链式模式、ECB/CBC 解密密钥派生、1/8/16/32-bit 数据交换、CPU 轮询/中断/双通道单次 DMA 传输、Suspend/Resume 上下文挂起恢复、SAES 共享密钥加载及硬件异常防篡改锁定。

### 子模块清单

- [`aes_ahb_if`](aes_ahb_if.md)：32-bit AMBA AHB-Lite 从接口协议适配、单次 32-bit 访问校验与两周期 ERROR 响应生成。
- [`aes_regfile`](aes_regfile.md)：偏移 `0x000–0x308` 寄存器堆、密钥写序检查、SAES 共享密钥加载、`DATATYPE` 交换、4 字收发缓冲与中断/防篡改控制。
- [`aes_ctrl`](aes_ctrl.md)：ECB/CBC/CTR/GCM/GMAC/CCM 六种模式主控调度、`AES_IVRx`/`AES_SUSPRx` 维护、末块 `NPBLB` 掩码与 DMA 单次握手控制。
- [`aes_key_exp`](aes_key_exp.md)：AES-128/256 在线正向/逆向轮密钥扩展与 ECB/CBC 末轮解密密钥派生缓存。
- [`aes_core`](aes_core.md)：NIST FIPS 197 128-bit 单轮/周期加解密核心引擎。
- [`aes_ghash`](aes_ghash.md)：NIST SP800-38D 8-bit/周期 $GF(2^{128})$ 有限域乘法器。

---

## 2. 架构

```mermaid
flowchart LR
    AHB["32-bit AHB-Lite 总线"] <--> u_ahb["aes_ahb_if"]
    u_ahb -- "ahb2rf_*" --> u_rf["aes_regfile"]
    u_rf -- "rf2ahb_*" --> u_ahb

    SAES["SAES 共享密钥接口"] <--> u_rf
    u_rf --> IT["m_aes_it / m_aes_itamp_out"]

    u_rf -- "rf2ctl_* / rf_sw_rst" --> u_ctl["aes_ctrl"]
    u_ctl -- "ctl2rf_*" --> u_rf
    u_ctl <--> DMA["DMA 单次请求/应答"]

    u_rf -- "rf2ke_*" --> u_ke["aes_key_exp"]
    u_ctl -- "ctl2cor_*" --> u_cor["aes_core"]
    u_cor -- "cor2ctl_*" --> u_ctl

    u_cor -- "cor2ke_*" --> u_ke
    u_ke -- "ke2cor_rkey" --> u_cor

    u_ctl -- "ctl2gh_*" --> u_gh["aes_ghash"]
    u_gh -- "gh2ctl_*" --> u_ctl
```

---

## 3. 顶层端口说明

顶层模块名：`aes_top`（位于 `rtl/aes_top.v`）。

| 名称 | 方向 | 位宽 | 描述 |
|---|---|---|---|
| `aes_hclk` | input | 1 | AHB 总线与 AES 核心工作时钟 |
| `rst_n` | input | 1 | 异步复位，低电平有效（须经外部/系统时钟域异步复位同步释放） |
| `s_ahb_hsel` | input | 1 | AHB 从设备片选信号 |
| `s_ahb_haddr` | input | `AHB_ADDR_W` | AHB 字节偏移地址（有效范围 `0x000–0x3FF`） |
| `s_ahb_htrans` | input | 2 | AHB 传输类型（仅 `2'b10` NONSEQ 有效，`IDLE`/`BUSY` 为空操作，`SEQ` 触发 ERROR） |
| `s_ahb_hwrite` | input | 1 | AHB 写使能（`1`=写，`0`=读） |
| `s_ahb_hsize` | input | 3 | AHB 传输位宽（仅 `3'b010` 32-bit 合法） |
| `s_ahb_hburst` | input | 3 | AHB 突发类型（仅 `3'b000` SINGLE 合法） |
| `s_ahb_hwdata` | input | 32 | AHB 写数据（数据相有效） |
| `s_ahb_hready` | input | 1 | AHB 总线输入就绪信号 |
| `m_ahb_hrdata` | output | 32 | AHB 读数据 |
| `m_ahb_hreadyout` | output | 1 | AHB 从设备就绪输出（低电平插入等待状态） |
| `m_ahb_hresp` | output | 1 | AHB 传输响应（`0`=OKAY，`1`=ERROR） |
| `m_dma_in_req` | output | 1 | DMA 输入数据单次传输请求 |
| `s_dma_in_ack` | input | 1 | DMA 输入数据单次传输应答 |
| `m_dma_out_req` | output | 1 | DMA 输出数据单次传输请求 |
| `s_dma_out_ack` | input | 1 | DMA 输出数据单次传输应答 |
| `m_aes_it` | output | 1 | AES 聚合中断请求（高电平有效） |
| `m_aes_itamp_out` | output | 1 | 硬件异常防篡改事件输出（置高后锁定直至 `rst_n` 复位） |
| `m_saes_key_req` | output | 1 | 向 SAES 发起共享密钥加载请求 |
| `m_saes_keysize` | output | 1 | 向 SAES 声明的期望密钥长度（`0`=128-bit，`1`=256-bit） |
| `s_saes_key_valid` | input | 1 | SAES 返回单字密钥有效脉冲 |
| `s_saes_key_data` | input | 32 | SAES 返回的 32-bit 密钥字 |
| `s_saes_key_idx` | input | 3 | SAES 返回的密钥字索引（`0..7`） |
| `s_saes_key_done` | input | 1 | SAES 共享密钥加载完成脉冲 |
| `s_saes_key_err` | input | 1 | SAES 共享密钥加载错误脉冲 |

---

## 4. 模块间接口表

### 4.1 `aes_ahb_if` ↔ `aes_regfile`

| 信号名 | 方向（相对主端） | 位宽 | 描述 |
|---|---|---|---|
| `ahb2rf_wr_en` | output (`aes_ahb_if`→`aes_regfile`) | 1 | 寄存器单周期写使能 |
| `ahb2rf_rd_en` | output (`aes_ahb_if`→`aes_regfile`) | 1 | 寄存器单周期读使能 |
| `ahb2rf_addr` | output (`aes_ahb_if`→`aes_regfile`) | `AHB_ADDR_W` | 对齐至数据相的寄存器字节偏移地址 |
| `ahb2rf_wdata` | output (`aes_ahb_if`→`aes_regfile`) | 32 | 寄存器 32-bit 写数据 |
| `rf2ahb_rdata` | output (`aes_regfile`→`aes_ahb_if`) | 32 | 寄存器 32-bit 读数据 |
| `rf2ahb_ready` | output (`aes_regfile`→`aes_ahb_if`) | 1 | 寄存器访问就绪信号 |

### 4.2 `aes_regfile` ↔ `aes_ctrl` / 广播信号

| 信号名 | 方向（相对主端） | 位宽 | 描述 |
|---|---|---|---|
| `rf_sw_rst` | output (`aes_regfile`→all) | 1 | 同步软件复位电平（高有效，源自 `AES_CR.IPRST`） |
| `rf_keysize` | output (`aes_regfile`→`ctrl`/`ke`/`cor`) | 1 | 密钥长度（`0`=128-bit，`1`=256-bit） |
| `rf2ctl_en` | output (`aes_regfile`→`aes_ctrl`) | 1 | `AES_CR.EN` 当前使能电平 |
| `rf2ctl_mode` | output (`aes_regfile`→`aes_ctrl`) | 2 | `AES_CR.MODE[1:0]` |
| `rf2ctl_chmod` | output (`aes_regfile`→`aes_ctrl`) | 3 | `AES_CR.CHMOD[2:0]` |
| `rf2ctl_gcmph` | output (`aes_regfile`→`aes_ctrl`) | 2 | `AES_CR.GCMPH[1:0]` |
| `rf2ctl_gcmph_wr_pulse` | output (`aes_regfile`→`aes_ctrl`) | 1 | 写 `AES_CR` 更新 `GCMPH` 的单周期脉冲 |
| `rf2ctl_npblb` | output (`aes_regfile`→`aes_ctrl`) | 4 | `AES_CR.NPBLB[3:0]` |
| `rf2ctl_dmainen` / `rf2ctl_dmaouten` | output (`aes_regfile`→`aes_ctrl`) | 1 / 1 | DMA 输入/输出使能 |
| `rf2ctl_din_block` / `rf2ctl_din_valid` | output (`aes_regfile`→`aes_ctrl`) | 128 / 1 | 拼装交换后的输入块与完成脉冲 |
| `rf2ctl_dout_done` | output (`aes_regfile`→`aes_ctrl`) | 1 | 4 字 `AES_DOUTR` 读完单周期脉冲 |
| `rf2ctl_iv` / `rf2ctl_susp` | output (`aes_regfile`→`aes_ctrl`) | 128 / 256 | 当前 `AES_IVR3..0` 与 `AES_SUSPR7..0` 值 |
| `ctl2rf_busy` / `ctl2rf_ccf_set` / `ctl2rf_en_clr` | output (`aes_ctrl`→`aes_regfile`) | 1 / 1 / 1 | 忙碌状态、置位 `CCF`、硬件自动清 `EN` |
| `ctl2rf_in_phase` / `ctl2rf_out_phase` / `ctl2rf_din_noswap` | output (`aes_ctrl`→`aes_regfile`) | 1 / 1 / 1 | 输入/输出阶段标志及 GCM Final 禁交换标志 |
| `ctl2rf_dout_block` / `ctl2rf_dout_load` | output (`aes_ctrl`→`aes_regfile`) | 128 / 1 | 输出结果块与锁存脉冲 |
| `ctl2rf_iv_we` / `ctl2rf_iv_wdata` | output (`aes_ctrl`→`aes_regfile`) | 1 / 128 | 硬件更新 `AES_IVRx` |
| `ctl2rf_susp_we` / `ctl2rf_susp_wdata` | output (`aes_ctrl`→`aes_regfile`) | 1 / 256 | 硬件更新 `AES_SUSPRx` |
| `ctl2rf_fault` | output (`aes_ctrl`→`aes_regfile`) | 1 | 状态机非法故障脉冲 |

### 4.3 运算核心互连（`aes_ctrl` / `aes_core` / `aes_key_exp` / `aes_ghash`）

| 信号名 | 方向（相对主端） | 位宽 | 描述 |
|---|---|---|---|
| `rf2ke_key` / `rf2ke_key_clr` | output (`aes_regfile`→`aes_key_exp`) | 256 / 1 | 原始密钥及防篡改/复位清派生密钥脉冲 |
| `ctl2cor_start` / `ctl2cor_op` / `ctl2cor_din` | output (`aes_ctrl`→`aes_core`) | 1 / 2 / 128 | AES 核心启动脉冲、操作模式与 128-bit 输入 |
| `cor2ctl_dout` / `cor2ctl_done` / `cor2ctl_busy` | output (`aes_core`→`aes_ctrl`) | 128 / 1 / 1 | AES 核心输出、完成脉冲与忙碌标志 |
| `cor2ke_init` / `cor2ke_mode` / `cor2ke_next` / `cor2ke_round` | output (`aes_core`→`aes_key_exp`) | 1 / 2 / 1 / 4 | 轮密钥扩展控制与轮次号 |
| `ke2cor_rkey` | output (`aes_key_exp`→`aes_core`) | 128 | 当前轮 128-bit 轮密钥 |
| `ctl2gh_start` / `ctl2gh_x` / `ctl2gh_h` | output (`aes_ctrl`→`aes_ghash`) | 1 / 128 / 128 | GHASH 乘法启动脉冲及操作数 $X, H$ |
| `gh2ctl_z` / `gh2ctl_done` / `gh2ctl_busy` | output (`aes_ghash`→`aes_ctrl`) | 128 / 1 / 1 | GHASH 结果、完成脉冲与忙碌标志 |

---

## 5. 子模块说明

- **`aes_ahb_if`**（详见 [aes_ahb_if.md](aes_ahb_if.md)）：将 32-bit AHB-Lite 地址/数据相协议转换为单周期寄存器访问，严格拦截非 32-bit（`HSIZE != 3'b010`）、突发（`HBURST != 3'b000` / `SEQ`）或非对齐访问并返回标准两周期 `ERROR` 响应。
- **`aes_regfile`**（详见 [aes_regfile.md](aes_regfile.md)）：管理偏移 `0x000–0x308` 的全部控制、状态、密钥、IV、挂起及中断寄存器，执行升/降序密钥写序校验、SAES 共享密钥自动加载、`DATATYPE[1:0]` 数据交换、`RDERRF`/`WRERRF`/`KEIF` 粘滞状态管理及防篡改锁定。
- **`aes_ctrl`**（详见 [aes_ctrl.md](aes_ctrl.md)）：以 13 态 FSM 调度 6 种链式模式与密钥派生；自动更新 `AES_IVRx`/`AES_SUSPRx`，在 CCM Init 自动构造 `CTR0`/`CTR1`，对末块施加 `NPBLB` 低端清零掩码，并控制双通道单次 DMA 握手。
- **`aes_key_exp`**（详见 [aes_key_exp.md](aes_key_exp.md)）：通过 256-bit 滑窗在线计算 AES-128/256 正向及逆向轮密钥，并在密钥派生末轮缓存解密起始密钥状态。
- **`aes_core`**（详见 [aes_core.md](aes_core.md)）：采用 16×8-bit 并行 S-Box/逆 S-Box 实现单轮/周期加解密核心（128-bit 12 拍、256-bit 16 拍）。
- **`aes_ghash`**（详见 [aes_ghash.md](aes_ghash.md)）：采用 8-bit/周期迭代网络在固定 17 拍内完成符合 SP800-38D 的 $GF(2^{128})$ 乘法。

---

## 6. 集成指南

### 6.1 例化示例

```verilog
aes_top #(
    .AHB_ADDR_W (12)
) u_aes_top (
    .aes_hclk         (hclk),
    .rst_n            (hresetn_sync),
    .s_ahb_hsel       (ahb_hsel_aes),
    .s_ahb_haddr      (ahb_haddr[11:0]),
    .s_ahb_htrans     (ahb_htrans),
    .s_ahb_hwrite     (ahb_hwrite),
    .s_ahb_hsize      (ahb_hsize),
    .s_ahb_hburst     (ahb_hburst),
    .s_ahb_hwdata     (ahb_hwdata),
    .s_ahb_hready     (ahb_hready),
    .m_ahb_hrdata     (aes_hrdata),
    .m_ahb_hreadyout  (aes_hreadyout),
    .m_ahb_hresp      (aes_hresp),
    .m_dma_in_req     (aes_dma_in_req),
    .s_dma_in_ack     (aes_dma_in_ack),
    .m_dma_out_req    (aes_dma_out_req),
    .s_dma_out_ack    (aes_dma_out_ack),
    .m_aes_it         (aes_irq),
    .m_aes_itamp_out  (aes_tamp_ev),
    .m_saes_key_req   (aes_saes_req),
    .m_saes_keysize   (aes_saes_keysize),
    .s_saes_key_valid (saes_key_valid),
    .s_saes_key_data  (saes_key_data),
    .s_saes_key_idx   (saes_key_idx),
    .s_saes_key_done  (saes_key_done),
    .s_saes_key_err   (saes_key_err)
);
```

### 6.2 参数说明

- `AHB_ADDR_W`：默认 `12`（支持 `10–32`），内部寄存器占用 `0x000–0x308` 字节偏移空间，建议至少保留 10 位地址线（1 KB 窗口）。

### 6.3 集成约束与操作要点

1. **时钟与复位**：全模块运行于 `aes_hclk` 单时钟域；`rst_n` 须经异步复位同步释放处理后接入；若未接入 SAES 协处理器，请将 `s_saes_key_valid`/`s_saes_key_done`/`s_saes_key_err` 置 `1'b0`、`s_saes_key_data`/`s_saes_key_idx` 置 `0`，且保持 `KMOD=2'b00`。
2. **总线约束**：AHB 主设备仅允许发起 32-bit（`HSIZE=3'b010`）单次（`HBURST=3'b000`）4 字节对齐传输。
3. **软件序列规范**：
   - 须先配置 `KEYSIZE`，再按严格升序（`KEYR0..3/7`）或降序（`KEYR3/7..0`）写入密钥，直至 `AES_SR.KEYVALID=1` 方可置位 `EN=1`。
   - ECB/CBC 解密前须先运行一次 `MODE=0x1` 密钥派生；GCM/GMAC/CCM 从 Header/Payload 切换至 Final 时不得关闭 `EN`；GCM 加密或 CCM 解密的非对齐末块须在输入前正确配置 `NPBLB[3:0]`。
   - 当发生 `m_aes_itamp_out=1` 防篡改锁定时，必须由系统复位（拉低 `rst_n`）方可恢复使用。
