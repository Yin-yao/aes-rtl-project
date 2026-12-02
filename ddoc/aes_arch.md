# AES 硬件加速器架构设计文档（aes_arch）

## 1. IP 概述

- **IP 名称**：`aes`
- **设计意图**：实现符合 STM32 RM0481 Rev 5 第 39 章规格的 32 位 AMBA AHB-Lite 从设备 AES-128/256 硬件加速器，完整支持 ECB、CBC、CTR、GCM、GMAC、CCM 六种链式模式、密钥派生、数据交换、CPU/中断/单次 DMA 传输、Suspend/Resume、SAES 共享密钥加载以及防篡改故障锁定。

---

## 2. 顶层参数表与参数传播映射

| 参数名 | 默认值 | 合法范围 | 说明 | 传播目标子模块 |
|---|---|---|---|---|
| `AHB_ADDR_W` | `12` | `10–32` | AHB-Lite 从接口字节地址位宽 | `aes_ahb_if`、`aes_regfile` |

---

## 3. 顶层端口表

| 端口名 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `aes_hclk` | input | 1 | AHB 总线与 AES 核心时钟 |
| `rst_n` | input | 1 | 异步复位，低电平有效（同步释放） |
| `s_ahb_hsel` | input | 1 | AHB 从设备片选 |
| `s_ahb_haddr` | input | `AHB_ADDR_W` | AHB 字节地址 |
| `s_ahb_htrans` | input | 2 | AHB 传输类型 |
| `s_ahb_hwrite` | input | 1 | AHB 写使能 |
| `s_ahb_hsize` | input | 3 | AHB 传输大小 |
| `s_ahb_hburst` | input | 3 | AHB 突发类型 |
| `s_ahb_hwdata` | input | 32 | AHB 写数据 |
| `s_ahb_hready` | input | 1 | AHB 总线就绪输入 |
| `m_ahb_hrdata` | output | 32 | AHB 读数据 |
| `m_ahb_hreadyout` | output | 1 | AHB 从设备就绪输出 |
| `m_ahb_hresp` | output | 1 | AHB 传输响应（0=OKAY，1=ERROR） |
| `m_dma_in_req` | output | 1 | DMA 输入单次传输请求 |
| `s_dma_in_ack` | input | 1 | DMA 输入单次传输应答 |
| `m_dma_out_req` | output | 1 | DMA 输出单次传输请求 |
| `s_dma_out_ack` | input | 1 | DMA 输出单次传输应答 |
| `m_aes_it` | output | 1 | AES 中断请求输出 |
| `m_aes_itamp_out` | output | 1 | 硬件异常防篡改事件输出 |
| `m_saes_key_req` | output | 1 | SAES 共享密钥请求 |
| `m_saes_keysize` | output | 1 | SAES 请求密钥长度（0=128-bit，1=256-bit） |
| `s_saes_key_valid` | input | 1 | SAES 密钥字有效脉冲 |
| `s_saes_key_data` | input | 32 | SAES 32-bit 密钥字 |
| `s_saes_key_idx` | input | 3 | SAES 密钥字索引（0..7） |
| `s_saes_key_done` | input | 1 | SAES 密钥传输完成脉冲 |
| `s_saes_key_err` | input | 1 | SAES 密钥传输错误脉冲 |

---

## 4. 时钟与复位架构

- **时钟域**：全 IP 运行于单一时钟域 `aes_hclk`，无跨时钟域（CDC）边界。
- **硬件复位**：采用低电平有效、**异步复位同步释放**的 `rst_n`，扇出至全部 6 个子模块。
- **软件复位**：`aes_regfile` 根据 `AES_CR.IPRST` 生成高电平有效同步软件复位信号 `rf_sw_rst`，广播至 `aes_ctrl`、`aes_key_exp`、`aes_core` 与 `aes_ghash`，用于在不拉低硬件复位的前提下彻底清除运行态、派生密钥及中间认证状态。

---

## 5. 子模块清单

| 子模块名 | 职责简介 | 类型 | 来源（source） |
|---|---|---|---|
| `aes_ahb_if` | 32-bit AMBA AHB-Lite 从接口协议适配、单次 32-bit 访问校验与 AHB 错误响应生成 | `new` | — |
| `aes_regfile` | 寄存器堆管理、密钥写序检查、SAES 共享密钥加载、DATATYPE 数据交换、4 字收发缓冲与中断/防篡改控制 | `new` | — |
| `aes_ctrl` | ECB/CBC/CTR/GCM/GMAC/CCM 六种模式编排、IV/SUSP 维护、末块掩码与 DMA 单次请求调度 | `new` | — |
| `aes_key_exp` | AES-128/256 正向/逆向轮密钥扩展与 ECB/CBC 解密末轮密钥派生存储 | `new` | — |
| `aes_core` | NIST FIPS 197 128-bit 加密与逆向解密轮变换运算引擎（单轮/拍） | `new` | — |
| `aes_ghash` | NIST SP800-38D $GF(2^{128})$ 有限域乘法器（8-bit/拍迭代，16 拍完成） | `new` | — |

---

## 6. 系统框图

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

## 7. 模块间接口表

子模块简称映射：`ahb` = `aes_ahb_if`，`rf` = `aes_regfile`，`ctl` = `aes_ctrl`，`ke` = `aes_key_exp`，`cor` = `aes_core`，`gh` = `aes_ghash`。

| 线网名（§3.3） | 主端口（Master.Port） | 从端口（Slave.Port） | 位宽 | 协议 / 说明 |
|---|---|---|---|---|
| `ahb2rf_wr_en` | `aes_ahb_if.m_reg_wr_en` | `aes_regfile.s_reg_wr_en` | 1 | 寄存器单周期写使能（AHB 数据相） |
| `ahb2rf_rd_en` | `aes_ahb_if.m_reg_rd_en` | `aes_regfile.s_reg_rd_en` | 1 | 寄存器单周期读使能（AHB 数据相，由地址相合法读触发锁存） |
| `ahb2rf_addr` | `aes_ahb_if.m_reg_addr` | `aes_regfile.s_reg_addr` | `AHB_ADDR_W` | 寄存器字节偏移地址（已对齐至当前数据相） |
| `ahb2rf_wdata` | `aes_ahb_if.m_reg_wdata` | `aes_regfile.s_reg_wdata` | 32 | 寄存器 32-bit 写数据 |
| `rf2ahb_rdata` | `aes_regfile.m_reg_rdata` | `aes_ahb_if.s_reg_rdata` | 32 | 寄存器 32-bit 读数据 |
| `rf2ahb_ready` | `aes_regfile.m_reg_ready` | `aes_ahb_if.s_reg_ready` | 1 | 寄存器访问就绪信号（拉低插入 AHB Wait State） |
| `rf_sw_rst` | `aes_regfile.m_sw_rst` | `aes_ctrl.s_sw_rst`, `aes_key_exp.s_sw_rst`, `aes_core.s_sw_rst`, `aes_ghash.s_sw_rst` | 1 | 同步软件复位电平（高有效，源自 `AES_CR.IPRST`） |
| `rf_keysize` | `aes_regfile.m_keysize` | `aes_ctrl.s_keysize`, `aes_key_exp.s_keysize`, `aes_core.s_keysize` | 1 | 密钥长度选择（`0`=128-bit，`1`=256-bit） |
| `rf2ctl_en` | `aes_regfile.m_en` | `aes_ctrl.s_en` | 1 | `AES_CR.EN` 当前使能电平 |
| `rf2ctl_mode` | `aes_regfile.m_mode` | `aes_ctrl.s_mode` | 2 | `AES_CR.MODE[1:0]` 操作模式 |
| `rf2ctl_chmod` | `aes_regfile.m_chmod` | `aes_ctrl.s_chmod` | 3 | `AES_CR.CHMOD[2:0]` 链式模式 |
| `rf2ctl_gcmph` | `aes_regfile.m_gcmph` | `aes_ctrl.s_gcmph` | 2 | `AES_CR.GCMPH[1:0]` GCM/CCM 阶段 |
| `rf2ctl_gcmph_wr_pulse` | `aes_regfile.m_gcmph_wr_pulse` | `aes_ctrl.s_gcmph_wr_pulse` | 1 | 软件写 `AES_CR` 触发 `GCMPH` 阶段更新的单周期脉冲 |
| `rf2ctl_npblb` | `aes_regfile.m_npblb` | `aes_ctrl.s_npblb` | 4 | `AES_CR.NPBLB[3:0]` 末块无效填充字节数 |
| `rf2ctl_dmainen` | `aes_regfile.m_dmainen` | `aes_ctrl.s_dmainen` | 1 | `AES_CR.DMAINEN` DMA 输入使能 |
| `rf2ctl_dmaouten` | `aes_regfile.m_dmaouten` | `aes_ctrl.s_dmaouten` | 1 | `AES_CR.DMAOUTEN` DMA 输出使能 |
| `rf2ctl_din_block` | `aes_regfile.m_din_block` | `aes_ctrl.s_din_block` | 128 | 拼装并按需交换后的 128-bit 输入数据块 |
| `rf2ctl_din_valid` | `aes_regfile.m_din_valid` | `aes_ctrl.s_din_valid` | 1 | 4 次 `AES_DINR` 写入完成单周期脉冲 |
| `rf2ctl_dout_done` | `aes_regfile.m_dout_done` | `aes_ctrl.s_dout_done` | 1 | 4 次 `AES_DOUTR` 读取完成单周期脉冲 |
| `rf2ctl_iv` | `aes_regfile.m_iv` | `aes_ctrl.s_iv` | 128 | 当前 `AES_IVR3..0` 值 |
| `rf2ctl_susp` | `aes_regfile.m_susp` | `aes_ctrl.s_susp` | 256 | 当前 `AES_SUSPR7..0` 值 |
| `ctl2rf_busy` | `aes_ctrl.m_busy` | `aes_regfile.s_ctrl_busy` | 1 | 控制与运算引擎忙碌状态（汇总入 `AES_SR.BUSY`） |
| `ctl2rf_ccf_set` | `aes_ctrl.m_ccf_set` | `aes_regfile.s_ccf_set` | 1 | 置位 `AES_ISR.CCF` 单周期脉冲 |
| `ctl2rf_en_clr` | `aes_ctrl.m_en_clr` | `aes_regfile.s_en_clr` | 1 | 硬件自动清零 `AES_CR.EN` 单周期脉冲 |
| `ctl2rf_in_phase` | `aes_ctrl.m_in_phase` | `aes_regfile.s_in_phase` | 1 | 输入阶段标志（允许写 `AES_DINR`） |
| `ctl2rf_out_phase` | `aes_ctrl.m_out_phase` | `aes_regfile.s_out_phase` | 1 | 输出阶段标志（允许读 `AES_DOUTR`） |
| `ctl2rf_din_noswap` | `aes_ctrl.m_din_noswap` | `aes_regfile.s_din_noswap` | 1 | 禁止对 `AES_DINR` 执行 `DATATYPE` 交换（GCM Final 长度块专用） |
| `ctl2rf_dout_block` | `aes_ctrl.m_dout_block` | `aes_regfile.s_dout_block` | 128 | 待输出至 `AES_DOUTR` 缓冲的 128-bit 数据块 |
| `ctl2rf_dout_load` | `aes_ctrl.m_dout_load` | `aes_regfile.s_dout_load` | 1 | 将 `ctl2rf_dout_block` 锁存至输出缓冲单周期脉冲 |
| `ctl2rf_iv_we` | `aes_ctrl.m_iv_we` | `aes_regfile.s_iv_we` | 1 | 硬件更新 `AES_IVR3..0` 写使能脉冲 |
| `ctl2rf_iv_wdata` | `aes_ctrl.m_iv_wdata` | `aes_regfile.s_iv_wdata` | 128 | 硬件更新 `AES_IVR3..0` 数据 |
| `ctl2rf_susp_we` | `aes_ctrl.m_susp_we` | `aes_regfile.s_susp_we` | 1 | 硬件更新 `AES_SUSPR7..0` 写使能脉冲 |
| `ctl2rf_susp_wdata` | `aes_ctrl.m_susp_wdata` | `aes_regfile.s_susp_wdata` | 256 | 硬件更新 `AES_SUSPR7..0` 数据 |
| `ctl2rf_fault` | `aes_ctrl.m_fault` | `aes_regfile.s_ctrl_fault` | 1 | 控制状态机非法故障脉冲（触发 `m_aes_itamp_out`） |
| `rf2ke_key` | `aes_regfile.m_key` | `aes_key_exp.s_key` | 256 | 原始 256-bit 密钥（128-bit 模式使用 `[127:0]`） |
| `rf2ke_key_clr` | `aes_regfile.m_key_clr` | `aes_key_exp.s_key_clr` | 1 | 清除派生解密密钥脉冲（防篡改/KEIF/软复位） |
| `ctl2cor_start` | `aes_ctrl.m_core_start` | `aes_core.s_start` | 1 | 启动 AES 核心单周期脉冲 |
| `ctl2cor_op` | `aes_ctrl.m_core_op` | `aes_core.s_op` | 2 | `0`=加密，`1`=密钥派生，`2`=解密 |
| `ctl2cor_din` | `aes_ctrl.m_core_din` | `aes_core.s_data_in` | 128 | 送入 AES 核心的 128-bit 数据块 |
| `cor2ctl_dout` | `aes_core.m_data_out` | `aes_ctrl.s_core_dout` | 128 | AES 核心输出的 128-bit 数据块 |
| `cor2ctl_done` | `aes_core.m_done` | `aes_ctrl.s_core_done` | 1 | AES 核心完成单周期脉冲 |
| `cor2ctl_busy` | `aes_core.m_busy` | `aes_ctrl.s_core_busy` | 1 | AES 核心忙碌状态 |
| `cor2ke_init` | `aes_core.m_ke_init` | `aes_key_exp.s_init` | 1 | 初始化密钥扩展单周期脉冲 |
| `cor2ke_mode` | `aes_core.m_ke_mode` | `aes_key_exp.s_mode` | 2 | `0`=正向加密，`1`=派生并锁存末轮密钥，`2`=逆向解密 |
| `cor2ke_next` | `aes_core.m_ke_next` | `aes_key_exp.s_next` | 1 | 推进至下一轮密钥单周期脉冲 |
| `cor2ke_round` | `aes_core.m_ke_round` | `aes_key_exp.s_round` | 4 | 当前轮序号（`0..14`） |
| `ke2cor_rkey` | `aes_key_exp.m_rkey` | `aes_core.s_rkey` | 128 | 当前轮 128-bit 轮密钥 |
| `ctl2gh_start` | `aes_ctrl.m_gh_start` | `aes_ghash.s_start` | 1 | 启动 $GF(2^{128})$ 乘法单周期脉冲 |
| `ctl2gh_x` | `aes_ctrl.m_gh_x` | `aes_ghash.s_x` | 128 | GHASH 乘法输入操作数 $X$ |
| `ctl2gh_h` | `aes_ctrl.m_gh_h` | `aes_ghash.s_h` | 128 | GHASH 哈希子密钥 $H$ |
| `gh2ctl_z` | `aes_ghash.m_z` | `aes_ctrl.s_gh_z` | 128 | GHASH 乘法输出结果 $Z = X \cdot H$ |
| `gh2ctl_done` | `aes_ghash.m_done` | `aes_ctrl.s_gh_done` | 1 | GHASH 乘法完成单周期脉冲 |
| `gh2ctl_busy` | `aes_ghash.m_busy` | `aes_ctrl.s_gh_busy` | 1 | GHASH 乘法器忙碌状态 |

---

## 8. 模块边界划分决策说明

1. **总线协议层（`aes_ahb_if`）与寄存器堆（`aes_regfile`）分离**：AHB-Lite 具有严格的两周期错误响应（`HRESP=1` 时首拍 `HREADYOUT=0`、次拍 `HREADYOUT=1`）和地址相/数据相流水关系，将其独立后，`aes_regfile` 只需面对简洁的同步单相写/读握手，便于后续单独验证与总线移植。
2. **链式控制（`aes_ctrl`）与密码核心（`aes_core`/`aes_key_exp`/`aes_ghash`）分离**：将 6 种 NIST 链式模式的复杂状态调度、IV/SUSP 管理、末块掩码和 DMA 握手集中在 `aes_ctrl`，而将符合 FIPS 197 与 SP800-38D 的纯数学密码原语封装为独立模块，便于以 NIST 标准测试向量对算法核进行独立单元测试。
3. **在线轮密钥扩展 + 派生密钥缓存（`aes_key_exp`）**：采用每拍 1 轮在线扩展而非预存全部 15 组轮密钥（可节省约 1920-bit 触发器），仅额外缓存 256-bit 末轮解密密钥状态，兼顾 ECB/CBC 解密密钥派生协议与硬件面积效率。
4. **8-bit/拍 $GF(2^{128})$ 乘法器（`aes_ghash`）**：相比全组合 128×128 位有限域乘法，8-bit/拍迭代仅需 16 个周期即可完成一次 GHASH 乘法，大幅降低组合路径深度与面积，同时易于满足高频时序收敛要求。
