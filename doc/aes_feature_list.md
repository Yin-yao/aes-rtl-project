# AES 硬件加速器（`aes`）模块级详细功能点拆分文档

> **依据基线**：STM32 RM0481 Rev 5 第 39 章、NIST FIPS PUB 197、SP800-38A/C/D，以及项目 RTL 源码（`rtl/aes_top.v`、`rtl/aes_ahb_if.v`、`rtl/aes_regfile.v`、`rtl/aes_ctrl.v`、`rtl/aes_key_exp.v`、`rtl/aes_core.v`、`rtl/aes_ghash.v`）。

---

## 1. 文档概述与拆分说明

### 1.1 文档用途与合规标准

本文档面向设计评审、DV 验证计划（Verification Plan）映射及回归覆盖率追踪，将 `aes` IP 逐模块拆分为可独立核验、可追踪至 RTL 代码行与测试激励的原子功能点（Feature Point, FP）。

- **合规标准**：
  - **NIST FIPS PUB 197**：AES-128 / AES-256 分组密码算法及正向/逆向轮变换。
  - **NIST SP800-38A**：ECB、CBC、CTR 链式工作模式。
  - **NIST SP800-38C**：CCM（Counter with CBC-MAC）认证加密与解密模式。
  - **NIST SP800-38D**：GCM（Galois/Counter Mode）认证加密/解密与 GMAC 消息认证码模式。
  - **AMBA AHB-Lite**：32-bit 同步单周期从设备总线接口协议。
  - **STM32 RM0481 Rev 5 Ch.39**：寄存器偏移（`0x000–0x308`）、密钥写序校验、SAES 共享密钥、双通道单次 DMA、Suspend/Resume、读写错误与防篡改锁定。

### 1.2 编号规则与分类体系

所有原子功能点采用统一编号 **`FP-<MOD>-<CAT>-<NN>`**：

| 模块代码 `<MOD>` | 对应模块 | RTL 文件 |
|---|---|---|
| `TOP` | `aes_top` | [aes_top.v](../rtl/aes_top.v) |
| `AHB` | `aes_ahb_if` | [aes_ahb_if.v](../rtl/aes_ahb_if.v) |
| `RF` | `aes_regfile` | [aes_regfile.v](../rtl/aes_regfile.v) |
| `CTL` | `aes_ctrl` | [aes_ctrl.v](../rtl/aes_ctrl.v) |
| `KE` | `aes_key_exp` | [aes_key_exp.v](../rtl/aes_key_exp.v) |
| `COR` | `aes_core` | [aes_core.v](../rtl/aes_core.v) |
| `GH` | `aes_ghash` | [aes_ghash.v](../rtl/aes_ghash.v) |

功能域分类 `<CAT>` 涵盖四大维度：
- **核心功能**：`CFG`（参数配置）、`BUS`（总线协议）、`MAP`（寄存器映射）、`CR`（控制逻辑）、`CTX`（上下文）、`DAT`（数据通路）、`DRV`（密钥派生）、`STD`（基础模式）、`GCM`/`CCM`/`PAD`（认证模式）、`DMA`（DMA 握手）、`128`/`256`/`ENC`/`DEC`/`ALG`/`PIPE`（密码算子）。
- **边界与异常**：`CHK`（合法性校验）、`ERR`（总线错误）、`IRQ`（读写异常与中断）、`FLT`（配置故障）。
- **安全与容错**：`KEY`（密钥写序）、`SAES`（共享密钥）、`TMP`（防篡改锁定）、`RST`（硬件/软件复位）。
- **性能与时序**：`PERF`（系统延迟）、`PIP`（流水等待）、`FSM`（状态机节拍）、`INIT`/`OUT`（零等待握手）。

### 1.3 模块级功能点统计总览

| 序号 | 模块名 | 核心职责 | 子功能域数 | 功能点数量 | 单元测试入口 | IP 级集成文档 |
|---|---|---|---|---|---|---|
| 1 | `aes_top` | 顶层集成、时钟复位扇出、点对点互连与系统延迟 | 4 | 9 | `tb/aes/`（全量 10 用例） | [aes.md](aes.md) |
| 2 | `aes_ahb_if` | 32-bit AHB-Lite 从接口协议、合法性校验与两拍 ERROR | 5 | 12 | `tb/aes_ahb_if/` | [aes_ahb_if.md](aes_ahb_if.md) |
| 3 | `aes_regfile` | `0x000–0x308` 寄存器堆、写序/SAES、数据交换、中断与防篡改 | 9 | 34 | `tb/aes_regfile/` | [aes_regfile.md](aes_regfile.md) |
| 4 | `aes_ctrl` | 13 态主控 FSM、6 种链式模式、上下文维护与双通道 DMA | 8 | 24 | `tb/aes_ctrl/` | [aes_ctrl.md](aes_ctrl.md) |
| 5 | `aes_key_exp` | AES-128/256 在线正/逆向轮密钥扩展与派生缓存 | 5 | 11 | `tb/aes_key_exp/` | [aes_key_exp.md](aes_key_exp.md) |
| 6 | `aes_core` | NIST FIPS 197 单轮/周期 128-bit 加解密运算核心 | 5 | 11 | `tb/aes_core/` | [aes_core.md](aes_core.md) |
| 7 | `aes_ghash` | NIST SP800-38D 8-bit/周期 $GF(2^{128})$ 有限域乘法器 | 4 | 6 | `tb/aes_ghash/` | [aes_ghash.md](aes_ghash.md) |
| **合计** | **7 个模块** | **完整 32-bit AHB-Lite AES 硬件加速器** | **40** | **107** | **6 单元 + 10 IP 用例** | — |

### 1.4 模块互连与信号流架构

```mermaid
flowchart LR
    AHB["32-bit AHB-Lite 总线"] <-->|"s_ahb_* / m_ahb_*"| u_ahb["aes_ahb_if"]
    u_ahb -- "ahb2rf_wr/rd/addr/wdata" --> u_rf["aes_regfile"]
    u_rf -- "rf2ahb_rdata/ready" --> u_ahb

    SAES["SAES 协处理器接口"] <-->|"m_saes_* / s_saes_*"| u_rf
    u_rf --> IT["m_aes_it / m_aes_itamp_out"]

    u_rf -- "rf2ctl_* / rf_sw_rst / rf_keysize" --> u_ctl["aes_ctrl"]
    u_ctl -- "ctl2rf_busy/ccf/en_clr/dout/iv/susp/fault" --> u_rf
    u_ctl <-->|"m_dma_in/out_req / s_dma_in/out_ack"| DMA["双通道单次 DMA"]

    u_rf -- "rf2ke_key / rf2ke_key_clr / rf_sw_rst" --> u_ke["aes_key_exp"]
    u_ctl -- "ctl2cor_start/op/din" --> u_cor["aes_core"]
    u_cor -- "cor2ctl_dout/done/busy" --> u_ctl

    u_cor -- "cor2ke_init/mode/next/round" --> u_ke
    u_ke -- "ke2cor_rkey" --> u_cor

    u_ctl -- "ctl2gh_start/x/h" --> u_gh["aes_ghash"]
    u_gh -- "gh2ctl_z/done/busy" --> u_ctl
```

---

## 2. `aes_top`（顶层集成与系统级功能，共 9 个）

### 2.1 参数化与地址空间（`FP-TOP-CFG`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-TOP-CFG-01` | 参数化 AHB 地址位宽传播 | 顶层参数 `AHB_ADDR_W` 默认 `12`（合法范围 `10–32`），同步向下传递至 `u_aes_ahb_if` 与 `u_aes_regfile`，覆盖 `0x000–0x3FF` 窗口（有效寄存器 `0x000–0x308`）。 | `parameter AHB_ADDR_W = 12`、`s_ahb_haddr[AHB_ADDR_W-1:0]` | `tb_reset_basic`、`tb_error_inject_ahb_reg` |

### 2.2 单时钟域与复位架构（`FP-TOP-RST`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-TOP-RST-01` | 单时钟域与全局硬件复位扇出 | 全 IP 运行于单时钟域 `aes_hclk`（无内部 CDC）；外部异步复位低有效 `rst_n` 统一扇出至全部 6 个子模块，按异步复位同步释放约定工作。 | `aes_hclk`、`rst_n` | `tb_reset_basic`、全量用例 |
| `FP-TOP-RST-02` | 同步软复位广播与总线豁免 | `aes_regfile` 输出的同步高有效软复位 `rf_sw_rst` 广播至 `aes_ctrl`、`aes_key_exp`、`aes_core`、`aes_ghash`；**故意不接入 `aes_ahb_if`**，确保软件置 `IPRST=1` 后仍可通过 AHB 写 `0` 释放软复位。 | `rf_sw_rst` → `u_aes_ctrl`/`u_aes_key_exp`/`u_aes_core`/`u_aes_ghash` | `tb_reset_basic` |

### 2.3 点对点互连与配置广播（`FP-TOP-INT`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-TOP-INT-01` | 六组无胶合点对点互连 | 纯结构化例化，在 `aes_top` 内部建立 `ahb↔rf`、`rf↔ctl`、`rf→ke`、`ctl↔cor`、`cor↔ke`、`ctl↔gh` 六组直连通道，无额外组合胶合逻辑。 | `ahb2rf_*`/`rf2ahb_*`、`rf2ctl_*`/`ctl2rf_*`、`ctl2cor_*`、`cor2ke_*`、`ctl2gh_*` | 全量 IP 用例 |
| `FP-TOP-INT-02` | 密钥长度广播与派生密钥联动清零 | `rf_keysize` 广播至 `aes_ctrl`、`aes_key_exp`、`aes_core` 保证三模块轮数与滑窗同步；`rf2ke_key_clr` 将乱序密钥、SAES 错误、软复位及防篡改联动至 `aes_key_exp` 清零派生缓存。 | `rf_keysize`、`rf2ke_key_clr`、`rf2ke_key[255:0]` | `tb_basic_ecb_cbc`、`tb_error_inject_ahb_reg` |
| `FP-TOP-INT-03` | SAES 协处理器端口及未启用约束 | 顶层透出完整 7 信号 SAES 共享密钥接口；若系统未集成 SAES，须将输入脉冲清 `0`（`valid/done/err=0`）、`data/idx=0` 且保持 `KMOD=2'b00`。 | `m_saes_key_req/keysize`、`s_saes_key_valid/data/idx/done/err` | `tb_edge_suspend_saes`、`tb_error_inject_ahb_reg` |

### 2.4 系统级性能与块处理延迟（`FP-TOP-PERF`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-TOP-PERF-01` | 基础模式与密钥派生块延迟 | `AES_SR.BUSY=1` 期间实测拍数（128-bit / 256-bit）：ECB 加解密、CBC 加解密、CTR 加解密、KeyDeriv 密钥派生均为 **13 拍 / 17 拍**。 | `AES_SR.BUSY`、`m_ccf_set` | `tb_basic_ecb_cbc`、`tb_basic_ctr_swap` |
| `FP-TOP-PERF-02` | GCM / GMAC 分阶段处理延迟 | `BUSY=1` 实测拍数（128-bit / 256-bit）：GCM Init 为 **13 / 17 拍**；GCM Header（仅 GHASH）固定 **18 拍**；GCM Payload 与 GCM Final（AES + GHASH）均为 **31 / 35 拍**。 | `CHMOD=3'd3`、`GCMPH=0..3` | `tb_basic_gcm_gmac`、`tb_edge_gcm256_empty` |
| `FP-TOP-PERF-03` | CCM 分阶段处理延迟 | `BUSY=1` 实测拍数（128-bit / 256-bit）：CCM Init、CCM Header、CCM Final（单次 AES）均为 **13 / 17 拍**；CCM Payload（CTR + CBC-MAC 两次 AES）为 **26 / 34 拍**。 | `CHMOD=3'd4`、`GCMPH=0..3` | `tb_basic_ccm` |

---

## 3. `aes_ahb_if`（32-bit AMBA AHB-Lite 从接口模块，共 12 个）

### 3.1 传输接收与非活动周期过滤（`FP-AHB-BUS`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-AHB-BUS-01` | 活动传输精确采样条件 | 仅当从设备被选中、总线输入就绪且传输类型 bit1 为 1（非 `IDLE`/`BUSY`）时判定为活动传输 `req_active`。 | `req_active = s_ahb_hsel && s_ahb_hready && s_ahb_htrans[1]` | `tb/aes_ahb_if/`、`tb_reset_basic` |
| `FP-AHB-BUS-02` | 非活动周期与未选中保持就绪 | 当 `!s_ahb_hsel` 或 `HTRANS=IDLE(2'b00)/BUSY(2'b01)` 时视为无操作，状态机回落或维持 `ST_IDLE`，输出 `m_ahb_hreadyout=1`、`m_ahb_hresp=0`（OKAY）且不发寄存器读写脉冲。 | `s_ahb_hsel`、`s_ahb_htrans`、`m_reg_wr_en=0`、`m_reg_rd_en=0` | `tb/aes_ahb_if/` |

### 3.2 四重合法性校验（`FP-AHB-CHK`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-AHB-CHK-01` | `HTRANS` 单次传输校验 | 仅接受 `HTRANS == NONSEQ(2'b10)`；若活动传输为 `SEQ(2'b11)` 则判定非法。 | `s_ahb_htrans == 2'b10` | `tb_error_inject_ahb_reg`、`tb/aes_ahb_if/` |
| `FP-AHB-CHK-02` | `HSIZE` 32-bit 位宽校验 | 仅接受 `HSIZE == WORD(3'b010)`；8-bit（`3'b000`）、16-bit（`3'b001`）或 `>=64-bit` 传输均判定非法。 | `s_ahb_hsize == 3'b010` | `tb_error_inject_ahb_reg`、`tb/aes_ahb_if/` |
| `FP-AHB-CHK-03` | `HBURST` 单发突发类型校验 | 仅接受 `HBURST == SINGLE(3'b000)`；任何 `INCR`/`WRAP` 突发传输均判定非法。 | `s_ahb_hburst == 3'b000` | `tb_error_inject_ahb_reg`、`tb/aes_ahb_if/` |
| `FP-AHB-CHK-04` | `HADDR[1:0]` 4 字节对齐校验 | 强制要求字节地址低两位为 `2'b00`；非 4 字节对齐访问立即判定非法。 | `s_ahb_haddr[1:0] == 2'b00` | `tb_error_inject_ahb_reg`、`tb/aes_ahb_if/` |

### 3.3 两周期 ERROR 响应与副作用抑制（`FP-AHB-ERR`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-AHB-ERR-01` | 标准两周期 AHB ERROR 响应 | 检测到 `req_active && !req_legal` 后进入 `ST_ERR1`（输出 `m_ahb_hresp=1, m_ahb_hreadyout=0`），下一拍无条件转入 `ST_ERR2`（输出 `m_ahb_hresp=1, m_ahb_hreadyout=1`）。 | `ST_ERR1` → `ST_ERR2`、`m_ahb_hresp`、`m_ahb_hreadyout` | `tb_error_inject_ahb_reg`、`tb/aes_ahb_if/` |
| `FP-AHB-ERR-02` | ERROR 期间寄存器副作用完全抑制 | 非法传输不锁存 `req_addr_ff`/`req_write_ff`，且 `ST_ERR1`/`ST_ERR2` 期间严格保持 `m_reg_wr_en=0`、`m_reg_rd_en=0`，绝不触发 `DINR` 写入、`DOUTR` 读指针推进或错误标志误置。 | `sample_new_phase && req_active && req_legal`、`m_reg_wr_en`、`m_reg_rd_en` | `tb_error_inject_ahb_reg` |

### 3.4 地址相/数据相流水线与等待态透传（`FP-AHB-PIP`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-AHB-PIP-01` | 四态流水线 FSM 与背靠背零气泡采样 | `ST_IDLE`/`ST_DATA`/`ST_ERR1`/`ST_ERR2` 四态机；通过 `sample_new_phase` 在 `ST_IDLE`、`ST_DATA && s_reg_ready` 及 `ST_ERR2` 尾拍同步锁存下一笔合法请求的 `s_ahb_haddr` 与 `s_ahb_hwrite`，实现背靠背每拍 1 笔 32-bit 事务。 | `sample_new_phase`、`req_addr_ff`、`req_write_ff` | `tb/aes_ahb_if/`、`tb_stress_back2back` |
| `FP-AHB-PIP-02` | `ST_DATA` 数据相透传驱动 | 在 `ST_DATA` 状态下组合驱动 `m_reg_wr_en = req_write_ff`、`m_reg_rd_en = !req_write_ff`、`m_reg_addr = req_addr_ff`，并直通 `m_reg_wdata = s_ahb_hwdata` 与 `m_ahb_hrdata = s_reg_rdata`。 | `ahb_state_ff == ST_DATA`、`m_reg_wdata`、`m_ahb_hrdata` | 全量 IP 用例 |
| `FP-AHB-PIP-03` | `s_reg_ready` 等待周期映射 | 在 `ST_DATA` 状态下将 `s_reg_ready` 直接映射至 `m_ahb_hreadyout`；当 `s_reg_ready=0` 时保持 `ST_DATA` 并阻塞地址锁存直至就绪（注：`aes_regfile` 当前 `m_reg_ready` 恒为 `1'b1`，接口层完整支持等待态扩展）。 | `m_ahb_hreadyout = (ST_DATA) ? s_reg_ready : ...` | `tb/aes_ahb_if/` |

### 3.5 复位与状态机自恢复（`FP-AHB-RST`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-AHB-RST-01` | 异步复位与异常状态自动恢复 | `rst_n=0` 时复位至 `ST_IDLE`、`req_addr_ff='0`、`req_write_ff=0`、`m_ahb_hreadyout=1`、`m_ahb_hresp=0`；组合次态逻辑含 `default: ST_IDLE`；不受软复位 `rf_sw_rst` 影响。 | `rst_n`、`ahb_state_ns` `default` 分支 | `tb_reset_basic`、`tb/aes_ahb_if/` |

---

## 4. `aes_regfile`（控制/状态/密钥/数据寄存器堆模块，共 34 个）

### 4.1 地址译码与寄存器空间管理（`FP-RF-MAP`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-RF-MAP-01` | `0x000–0x308` 完整寄存器地址译码 | 基于 `s_reg_addr[9:0]` 译码全部 27 个 32-bit 寄存器：`AES_CR(0x000)`、`AES_SR(0x004)`、`AES_DINR(0x008)`、`AES_DOUTR(0x00C)`、`AES_KEYR0..3(0x010–0x01C)`、`AES_IVR0..3(0x020–0x02C)`、`AES_KEYR4..7(0x030–0x03C)`、`AES_SUSPR0..7(0x040–0x05C)`、`AES_IER(0x300)`、`AES_ISR(0x304)`、`AES_ICR(0x308)`。 | `addr_off = s_reg_addr[9:0]` | `tb_reset_basic`、`tb/aes_regfile/` |
| `FP-RF-MAP-02` | 访问属性控制与单周期就绪 | 只写寄存器（`DINR`/`KEYR0..7`/`ICR`）、保留位段及未映射偏移读恒返回 `32'h0`；只读寄存器（`SR`/`DOUTR`/`ISR`）及未映射偏移写忽略；`m_reg_ready` 恒为 `1'b1` 实现单拍无等待读写。 | `m_reg_rdata`、`m_reg_ready = 1'b1` | `tb_reset_basic`、`tb_error_inject_ahb_reg` |

### 4.2 `AES_CR` 分层写保护与 `EN` 使能联锁（`FP-RF-CR`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-RF-CR-01` | `cr_prot` 核心配置分层写保护 | 当 `cr_prot = busy_all \|\| (en_ff && s_reg_wdata[0])` 为高时，写保护 `KMOD[25:24]`、`KEYSIZE[18]`、`CHMOD({[16],[6:5]})`、`MODE[4:3]`、`DATATYPE[2:1]`；若 `EN=1` 且 `BUSY=0` 时同拍写 `EN=0`（`s_reg_wdata[0]=0`），允许同拍修改上述配置。 | `cr_prot`、`cr_active` | `tb/aes_regfile/`、`tb_edge_suspend_saes` |
| `FP-RF-CR-02` | `NPBLB` 与 `GCMPH` 运行期免保护更新 | 在 `cr_active` 条件下，`NPBLB[23:20]` 与 `GCMPH[14:13]` 不受 `cr_prot` 阻塞，可在 `EN=1` 运行期直接更新（支持 GCM/CCM 不断 `EN` 切入 Final），同时拉高单周期脉冲 `m_gcmph_wr_pulse=1`。 | `npblb_ff`、`gcmph_ff`、`m_gcmph_wr_pulse` | `tb_basic_gcm_gmac`、`tb_basic_ccm` |
| `FP-RF-CR-03` | DMA 使能位动态开关与密钥派生屏蔽 | `DMAINEN[11]` 与 `DMAOUTEN[12]` 在当前非密钥派生模式（`mode_ff != 2'b01`，或无保护且写入 `MODE != 2'b01`）下可在运行期动态修改；处于 `MODE=2'b01` 时屏蔽更新。 | `dmainen_ff`、`dmaouten_ff`、`mode_ff` | `tb_backpressure_dma` |
| `FP-RF-CR-04` | `EN=1` 置位四重安全联锁 | 写 `AES_CR.EN=1` 须同时满足 `keyvalid_ff && !keif_ff && !cr_keysize_chg && !cr_kmod_to_saes`（且 `!iprst_ff && !tamper_lock_ff`），任一不满足均屏蔽 `en_ff` 置 `1`（例如切 `KEYSIZE` 或切入 SAES 同拍置 `EN=1` 会被安全拦截）。 | `en_ff`、`cr_keysize_chg`、`cr_kmod_to_saes` | `tb_error_inject_ahb_reg`、`tb/aes_regfile/` |
| `FP-RF-CR-05` | 硬件自动清 `EN` 与软件主动清 `EN` 仲裁 | 来自 `aes_ctrl` 的硬件自动清零脉冲 `s_en_clr` 优先级高于软件写 `CR` 置 `EN`；软件写 `CR[0]=0`（`sw_en_clr`）立即清零 `en_ff` 并作为挂起特征信号清除 `SUSPR`。 | `s_en_clr`、`sw_en_clr`、`en_ff` | `tb_basic_gcm_gmac`、`tb_basic_ccm`、`tb_edge_suspend_saes` |

### 4.3 `IPRST` 同步软件复位（`FP-RF-RST`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-RF-RST-01` | `AES_CR.IPRST` 同步软件复位清除范围 | 写 `AES_CR[31]=1`（`sw_rst_set`）置位 `iprst_ff=1`（驱动 `m_sw_rst=1`），同拍清除除 `iprst_ff` 与 `tamper_lock_ff` 外全部配置位、密钥寄存器、写序/SAES FSM、IV、SUSPR、收发缓冲及中断标志/使能，并拉高 `m_key_clr=1`。 | `sw_rst_set`、`iprst_ff`、`m_sw_rst`、`m_key_clr` | `tb_reset_basic` |
| `FP-RF-RST-02` | `IPRST=1` 期间写屏蔽与写 `0` 释放 | 在 `iprst_ff=1` 期间屏蔽所有非软复位释放的寄存器写操作（`cr_active`/`wr_keyr`/`wr_dinr`/`wr_ier`/`wr_icr` 等均要求 `!iprst_ff`）；仅当写 `AES_CR[31]=0` 时清除 `iprst_ff` 恢复正常运行。 | `iprst_ff`、`wr_cr && !s_reg_wdata[31] && iprst_ff` | `tb_reset_basic`、`tb/aes_regfile/` |
| `FP-RF-RST-03` | 硬件异步复位全寄存器归零 | 外部 `rst_n=0` 异步复位所有寄存器至 `0`（含 `iprst_ff`、`tamper_lock_ff` 及全部输出信号）。 | `rst_n` | `tb_reset_basic` |

### 4.4 正常密钥模式（`KMOD=2'b00`）写序校验 FSM（`FP-RF-KEY`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-RF-KEY-01` | 严格升序密钥加载（128b / 256b） | `KSEQ_IDLE` 写 `KEYR0` 进入 `KSEQ_ASC`（`kseq_idx_ff=0`），随后须严格按 `idx+1` 依次写入：128-bit 至 `KEYR3` 完成，256-bit 至 `KEYR7` 完成；首字写入即清 `KEYVALID=0`，末字完成置 `KEYVALID=1`。 | `KSEQ_ASC`、`kseq_first`、`kseq_done` | `tb_basic_ecb_cbc`、`tb_edge_gcm256_empty` |
| `FP-RF-KEY-02` | 严格降序密钥加载（128b / 256b） | `KSEQ_IDLE` 写 `KEYR3`（128-bit）或 `KEYR7`（256-bit）进入 `KSEQ_DESC`，随后须严格按 `idx-1` 依次写入至 `KEYR0` 完成并置 `KEYVALID=1`。 | `KSEQ_DESC`、`kseq_first`、`kseq_done` | `tb_basic_ecb_cbc` |
| `FP-RF-KEY-03` | 128-bit 模式屏蔽高位密钥寄存器 | `KEYSIZE=0` 下任意写入 `AES_KEYR4..7`（`wr_key_idx >= 3'd4`）立即判定为密钥序错误 `kseq_err=1`。 | `!keysize_ff && (wr_key_idx >= 3'd4)` | `tb_error_inject_ahb_reg` |
| `FP-RF-KEY-04` | 乱序/跳字/重复/反转错误处置 | 首字非端点（`0` 或 `3/7`）、跳字写、重复写同字或中途反转方向均触发 `kseq_err=1`：同拍置位 `KEIF=1`、清零全部 `key_ff0..7`、清 `KEYVALID=0`、复位写序 FSM 至 `KSEQ_IDLE` 并输出 `m_key_clr=1`。 | `kseq_err`、`keif_set_pulse`、`m_key_clr` | `tb_error_inject_ahb_reg` |
| `FP-RF-KEY-05` | `EN=1` 写忽略与 `KEYSIZE` 变更联动 | `EN=1` 时写 `AES_KEYRx` 被静默忽略（不修改密钥且不触发 `KEIF`）；修改 `KEYSIZE`（`cr_keysize_chg`）同拍清除 `KEYVALID=0` 并复位写序 FSM。 | `wr_keyr`（含 `!en_ff`）、`cr_keysize_chg` | `tb/aes_regfile/` |
| `FP-RF-KEY-06` | `KEIF=1` 联锁屏蔽 | 只要 `keif_ff=1`，禁止向 `key_ff0..7` 写入任何密钥字且禁止 `keyvalid_ff` 置 `1`；必须先通过写 `AES_ICR.KEIF=1` 清除标志后方可重新加载密钥。 | `(kmod_ff == 2'b00) && !keif_ff`、`!keif_ff` | `tb_error_inject_ahb_reg` |

### 4.5 SAES 共享密钥模式（`KMOD=2'b10`）加载引擎（`FP-RF-SAES`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-RF-SAES-01` | SAES 自动请求与 `BUSY` 同步置位 | 当软件配置 `KMOD=2'b10`（或变更 `KEYSIZE`、或在 `KMOD=2'b10` 下 `KEYVALID=0 && !KEIF`）时同拍进入 `SAES_WAIT`，拉高 `m_saes_key_req=1`、`AES_SR.BUSY=1`（`busy_all`），并输出期望长度 `m_saes_keysize=keysize_ff`。 | `SAES_WAIT`、`cr_saes_retrig`、`saes_start_cond`、`m_saes_key_req` | `tb_edge_suspend_saes` |
| `FP-RF-SAES-02` | SAES 逐字接收与加载完成置 `KEYVALID` | `SAES_WAIT` 期间每拍采样 `s_saes_key_valid=1` 将 `s_saes_key_data` 写入 `s_saes_key_idx(0..7)` 对应密钥寄存器；收到 `s_saes_key_done=1` 返回 `SAES_IDLE` 并在 `!keif_ff` 时置位 `KEYVALID=1`。 | `s_saes_key_valid`、`s_saes_key_idx`、`s_saes_key_done` | `tb_edge_suspend_saes` |
| `FP-RF-SAES-03` | SAES 加载错误处置 | `SAES_WAIT` 期间收到 `s_saes_key_err=1` 时退出至 `SAES_IDLE`、清空全部 `key_ff0..7`、清 `KEYVALID=0`、拉高 `m_key_clr=1` 并置位 `KEIF=1`（注：RTL 实际实现将 `s_saes_key_err` 路由至 `KEIF` 而非 `tamper_lock_ff`，详见第 9.2 节差异说明）。 | `saes_err_pulse`、`keif_set_pulse` | `tb_error_inject_ahb_reg` |
| `FP-RF-SAES-04` | `KMOD=2'b10` 写保护与切离退出 | 在 `KMOD=2'b10` 模式下软件任何写 `AES_KEYRx` 操作均触发 `kseq_err` 置 `KEIF` 并清空密钥；等待 SAES 期间若 `KMOD` 被切离 `2'b10`（非活跃等待态下）状态机退回 `SAES_IDLE`。 | `kmod_ff == 2'b10`、`kseq_err` | `tb_error_inject_ahb_reg`、`tb/aes_regfile/` |

### 4.6 `AES_IVR0..3` 与 `AES_SUSPR0..7` 维护（`FP-RF-CTX`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-RF-CTX-01` | `AES_IVR0..3` 软硬件读写仲裁 | 硬件更新 `s_iv_we` 优先级高于软件写入；软件仅在 `!iprst_ff && !en_ff` 时可写，任意时刻可读；不受 `DATATYPE` 交换影响。 | `ivr_ff0..3`、`s_iv_we`、`m_iv[127:0]` | `tb_basic_ecb_cbc`、`tb_basic_ctr_swap` |
| `FP-RF-CTX-02` | `AES_SUSPR0..7` 上下文保存与恢复 | 硬件更新 `s_susp_we` 写入 256-bit 内部状态；软件可在任意时刻读取保存上下文，并在 `EN=0 && !iprst_ff` 时写回恢复（支持 Suspend/Resume）。 | `suspr_ff0..7`、`s_susp_we`、`m_susp[255:0]` | `tb_edge_suspend_saes` |
| `FP-RF-CTX-03` | `SUSPR` 清零与保留语义精确区分 | 仅当软件写 `CR` 将 `EN` 从 `1` 清 `0`（`sw_en_clr`）、软复位、硬复位或防篡改时清零 `AES_SUSPR0..7`；硬件自动清 `EN`（`s_en_clr`，如 GCM/CCM Init 完成）**保留** `SUSPR` 内容。 | `sw_en_clr` vs `s_en_clr` | `tb_basic_gcm_gmac`、`tb_edge_suspend_saes` |

### 4.7 四字 `DINR`/`DOUTR` 缓冲与 `DATATYPE` 交换（`FP-RF-DAT`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-RF-DAT-01` | `DATATYPE[1:0]` 四种位序交换 | 组合函数 `fn_swap` 支持：`2'b00` 无交换、`2'b01` 16-bit 半字交换、`2'b10` 8-bit 字节交换、`2'b11` 32-bit 逐比特镜像翻转；同步作用于 `DINR` 写入与 `DOUTR` 读出。 | `fn_swap`、`datatype_ff` | `tb_basic_ctr_swap` |
| `FP-RF-DAT-02` | `AES_DINR` 四字拼装与交换豁免 | 仅在 `en_ff && s_in_phase` 允许写入，2-bit 指针 `din_cnt_ff` 按 `[127:96]`→`[95:64]`→`[63:32]`→`[31:0]` 拼装；支持 `s_din_noswap=1` 豁免交换（GCM Final 长度块）；第 4 字写入后拉高 `m_din_valid=1` 1 拍。 | `din_buf_ff`、`din_cnt_ff`、`s_din_noswap`、`m_din_valid` | `tb_basic_gcm_gmac`、`tb_basic_ctr_swap` |
| `FP-RF-DAT-03` | `AES_DOUTR` 四字锁存与按序读出 | `s_dout_load=1` 锁存 `s_dout_block`、清零读指针并置 `dout_valid_ff=1`；仅在 `en_ff && s_out_phase && dout_valid_ff` 下按 `[127:96]..[31:0]` 经 `fn_swap` 读出；第 4 字读出后清 `dout_valid_ff` 并拉高 `m_dout_done=1` 1 拍。 | `dout_buf_ff`、`dout_cnt_ff`、`dout_valid_ff`、`m_dout_done` | `tb_basic_ecb_cbc`、`tb_basic_ctr_swap` |
| `FP-RF-DAT-04` | 使能关断与故障清缓冲 | 当发生 `sw_rst_set`、`tamper_lock_ff`、`s_ctrl_fault`、`sw_en_clr` 或 `s_en_clr` 时，同步清空 `din_buf_ff`/`dout_buf_ff`、计数指针与 `dout_valid_ff`。 | `din_cnt_ff`、`dout_cnt_ff`、`dout_valid_ff` | `tb_reset_basic`、`tb_edge_suspend_saes` |

### 4.8 读写错误、粘滞 W1C 中断与 DMA `CCF` 语义（`FP-RF-IRQ`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-RF-IRQ-01` | `WRERRF` 意外写 `DINR` 检测 | 非 `en_ff && s_in_phase` 状态下写 `AES_DINR` 且 `mode_ff != 2'b01` 时丢弃写入，同拍置位 `AES_SR.WRERRF=1` 与 `AES_ISR.RWEIF=1`；**不禁用 `EN`**。 | `wrerrf_pulse`、`wrerrf_ff` | `tb_error_inject_ahb_reg` |
| `FP-RF-IRQ-02` | `RDERRF` 意外读 `DOUTR` 检测 | 非 `en_ff && s_out_phase && dout_valid_ff` 状态下读 `AES_DOUTR` 且 `mode_ff != 2'b01` 时返回 `32'h0`，同拍置位 `AES_SR.RDERRF=1` 与 `AES_ISR.RWEIF=1`；**不禁用 `EN`**。 | `rderrf_pulse`、`rderrf_ff` | `tb_error_inject_ahb_reg` |
| `FP-RF-IRQ-03` | `RWEIF` 组合汇总与联动清除 | `AES_ISR.RWEIF` 由 `rderrf_ff \|\| wrerrf_ff` 组合产生；向 `AES_ICR.RWEIF`（bit 1）写 `1` 可同时清零 `rderrf_ff` 与 `wrerrf_ff`。 | `rweif_val`、`rweif_clr` | `tb_error_inject_ahb_reg` |
| `FP-RF-IRQ-04` | P5 粘滞 W1C 优先级与 DMA `CCF` 保持 | `s_ccf_set`、`rderrf_pulse`、`wrerrf_pulse`、`keif_set_pulse` 硬件置位优先级均严格高于同拍 `AES_ICR` W1C 清零；且 DMA 读完 4 字输出后不自动清 `CCF`，仅软件写 `AES_ICR.CCF=1` 可清。 | `ccf_ff`、`rderrf_ff`、`wrerrf_ff`、`keif_ff` | `tb_backpressure_dma`、`tb/aes_regfile/` |
| `FP-RF-IRQ-05` | 三路聚合中断输出 | 组合逻辑生成聚合中断请求：`m_aes_it = (ccf_ff && ccfie_ff) \|\| (rweif_val && rweie_ff) \|\| (keif_ff && keie_ff)`，分别受 `AES_IER[2:0]` 独立屏蔽。 | `m_aes_it`、`ccfie_ff`/`rweie_ff`/`keie_ff` | `tb_error_inject_ahb_reg`、`tb_basic_ecb_cbc` |

### 4.9 防篡改事件输出与外设锁定（`FP-RF-TMP`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-RF-TMP-01` | 单次置位防篡改锁存输出 | 一旦收到 `s_ctrl_fault=1`（来自 `aes_ctrl` 非法模式/状态故障），立即置位 `tamper_lock_ff=1` 并永久驱动 `m_aes_itamp_out=1`。 | `s_ctrl_fault`、`tamper_lock_ff`、`m_aes_itamp_out` | `tb_error_inject_ahb_reg` |
| `FP-RF-TMP-02` | 防篡改清密钥、屏蔽写入与不可软复位解锁 | `tamper_lock_ff=1` 或 `s_ctrl_fault=1` 立即清零 `en_ff`、全部密钥/IV/SUSPR/数据缓冲并拉高 `m_key_clr=1`；锁定期间 `m_en=0` 且屏蔽全部寄存器写入（`IPRST` 无法解锁，仅外部硬件复位 `rst_n=0` 可恢复）。 | `tamper_lock_ff`、`m_en = en_ff && !tamper_lock_ff` | `tb_error_inject_ahb_reg` |

---

## 5. `aes_ctrl`（主控调度与多模式编排模块，共 24 个）

### 5.1 13 态主控 FSM 与使能边沿保护（`FP-CTL-FSM`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-CTL-FSM-01` | 13 态主控 FSM 调度与关使能复位 | 采用 13 态 FSM（`ST_IDLE`、`ST_KEY_DERIV`、`ST_GCM_INIT`、`ST_CCM_INIT`、`ST_WAIT_IN`、`ST_CORE_RUN`、`ST_GCM_HDR_GH`、`ST_GCM_PAY_GH`、`ST_GCM_FIN_GH`、`ST_GCM_FIN_AES`、`ST_CCM_PAY_MAC`、`ST_CCM_FINAL`、`ST_WAIT_OUT`）；当 `s_sw_rst \|\| !en_eff` 时立即回退 `ST_IDLE` 并清除所有输出控制脉冲。 | `ctrl_state_ff[3:0]`、`s_sw_rst`、`en_eff` | `tb/aes_ctrl/`、全量 IP 用例 |
| `FP-CTL-FSM-02` | `en_eff` 单拍假重入防护 | 通过组合门控 `en_eff = s_en && !m_en_clr` 及 `en_rise` 边沿检测，防止 KeyDeriv / GCM-Init / CCM-Init 完成当拍 `m_en_clr=1` 尚未反映到 `s_en` 时导致 FSM 假重入启动下一轮。 | `en_eff`、`en_rise`、`en_d1_ff`、`m_en_clr` | `tb_basic_gcm_gmac`、`tb_basic_ccm` |
| `FP-CTL-FSM-03` | 阶段允许与引擎忙碌指示 | `m_in_phase` 仅在 `ST_WAIT_IN && s_en` 拉高；`m_out_phase` 仅在 `ST_WAIT_OUT && s_en` 拉高；`m_busy` 在非 `IDLE`/`WAIT_IN`/`WAIT_OUT` 状态或 `s_core_busy`/`s_gh_busy` 为高时置 `1`。 | `m_in_phase`、`m_out_phase`、`m_busy` | 全量 IP 用例 |

### 5.2 密钥派生模式调度（`FP-CTL-DRV`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-CTL-DRV-01` | `MODE=01` 密钥派生与 `CHMOD` 无关性 | 在 `ST_IDLE` 检测到 `s_mode == MD_DRV(2'b01)` 且合法时（不校验 `CHMOD` 字段，对齐 RM0481 §39.4.9），立即进入 `ST_KEY_DERIV` 并启动 `aes_core` 执行 `MD_DRV`。 | `cfg_legal`、`s_mode == MD_DRV`、`ST_KEY_DERIV` | `tb_basic_ecb_cbc`、`tb_stress_back2back` |
| `FP-CTL-DRV-02` | 密钥派生完成自动清 `EN` 置 `CCF` | 在 `ST_KEY_DERIV` 收到 `s_core_done=1` 后不进入输出阶段，直接回到 `ST_IDLE`，同拍拉高 `m_ccf_set=1` 与 `m_en_clr=1`。 | `m_ccf_set`、`m_en_clr` | `tb_basic_ecb_cbc` |

### 5.3 ECB / CBC / CTR 链式模式调度（`FP-CTL-STD`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-CTL-STD-01` | ECB 独立块加解密直通调度 | `CH_ECB(3'd0)` 下直接将 `s_din_block` 送入 `aes_core` 执行 `s_mode` 加解密，结果直通装载 `m_dout_block`，不读写 `AES_IVRx`。 | `CH_ECB`、`m_core_din`、`m_dout_block` | `tb_basic_ecb_cbc` |
| `FP-CTL-STD-02` | CBC 加密链接与密文反馈更新 | `CH_CBC(3'd1)` 加密时将 `s_din_block ^ s_iv` 送入核心加密；完成后以输出密文 `s_core_dout` 经 `m_iv_we` 写回 `AES_IVRx` 并送出。 | `CH_CBC && MD_ENC`、`m_iv_we`、`m_iv_wdata` | `tb_basic_ecb_cbc`、`tb_stress_back2back` |
| `FP-CTL-STD-03` | CBC 解密链接与输入密文写回 | `CH_CBC(3'd1)` 解密时直接解密 `s_din_block`（同步暂存 `din_lat_ff`）；完成后输出 `s_core_dout ^ s_iv`，并将 `din_lat_ff` 经 `m_iv_we` 写回 `AES_IVRx`。 | `CH_CBC && MD_DEC`、`din_lat_ff`、`s_core_dout ^ s_iv` | `tb_basic_ecb_cbc`、`tb_stress_back2back` |
| `FP-CTL-STD-04` | CTR 恒加密密钥流与 32-bit 大端回绕 | `CH_CTR(3'd2)` 加解密均以 `MD_ENC` 加密 `s_iv`，输出 `s_core_dout ^ din_lat_ff`；每块完成按 `ctr_inc_comb = {s_iv[127:32], s_iv[31:0] + 32'd1}` 仅在低 32 位边界内回绕更新 `AES_IVR0`。 | `CH_CTR`、`ctr_inc_comb` | `tb_basic_ctr_swap`、`tb_edge_gcm256_empty` |

### 5.4 GCM / GMAC 四阶段认证加密编排（`FP-CTL-GCM`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-CTL-GCM-01` | GCM Init 阶段生成哈希子密钥 `H` | `GCMPH=PH_INIT` 时加密全零块 `128'h0` 得 `H`，写 `AES_SUSPR7..4 = H`（`[255:128]`）并清零 `AES_SUSPR3..0 = 0`（`Y0`），置 `CCF` 并自动清 `EN=0`。 | `ST_GCM_INIT`、`m_susp_wdata = {s_core_dout, 128'h0}` | `tb_basic_gcm_gmac`、`tb_edge_gcm256_empty` |
| `FP-CTL-GCM-02` | GCM Header 阶段 AAD 认证与零块跳过 | `GCMPH=PH_HDR` 无输出阶段，每输入 1 块 AAD 进入 `ST_GCM_HDR_GH` 计算 `(Y ^ din) * H` 更新 `SUSPR[127:0]` 并置 `CCF` 回 `ST_WAIT_IN`；允许软件跳过直接进入 Payload/Final。 | `ST_GCM_HDR_GH`、`m_gh_x = s_susp[127:0] ^ s_din_block` | `tb_basic_gcm_gmac`、`tb_edge_gcm256_empty` |
| `FP-CTL-GCM-03` | GCM Payload 阶段 CTR 运算与 GHASH 串联 | `GCMPH=PH_PAY` 先加密 `s_iv` 并与 `din_lat_ff` 异或暂存 `out_buf_ff`、32-bit 递增写回 `IV`；随后在 `ST_GCM_PAY_GH` 送入 GHASH（加密送 `fn_mask_npblb` 后密文，解密送原始输入密文）更新 `SUSPR[127:0]` 并置 `CCF`；可跳过（GMAC）。 | `ST_GCM_PAY_GH`、`out_buf_ff`、`m_gh_x` | `tb_basic_gcm_gmac`、`tb_edge_suspend_saes` |
| `FP-CTL-GCM-04` | GCM Final 阶段长度块免交换与 Tag 生成 | `GCMPH=PH_FIN` 组合拉高 `m_din_noswap=1` 禁止 `DINR` 交换；先在 `ST_GCM_FIN_GH` 乘加长度块更新 `Y`，再在 `ST_GCM_FIN_AES` 加密 `{s_iv[127:32], 32'h0000_0001}`（`ICB_0`）并与 `Y` 异或得 128-bit Tag 输出。 | `m_din_noswap`、`ST_GCM_FIN_GH`、`ST_GCM_FIN_AES` | `tb_basic_gcm_gmac`、`tb_edge_gcm256_empty` |

### 5.5 CCM 四阶段认证加密编排（`FP-CTL-CCM`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-CTL-CCM-01` | CCM Init 阶段 `B0` 加密与 `CTR0`/`CTR1` 派生 | `GCMPH=PH_INIT` 加密写入 `IV` 的 `B0` 得 `X1`；`fn_ccm_ctr0(s_iv)` 按 `q_m1=B0[122:120]` 清高 5 位与低 `q_m1+1` 字节构造 `CTR0` 存入 `SUSPR[255:128]`、`X1` 存入 `SUSPR[127:0]`，`CTR1 = CTR0 \| 1` 写回 `IV`，置 `CCF` 并自动清 `EN`。 | `ST_CCM_INIT`、`fn_ccm_ctr0`、`ccm_ctr1_comb` | `tb_basic_ccm` |
| `FP-CTL-CCM-02` | CCM Header 阶段 CBC-MAC 迭代与跳过 | `GCMPH=PH_HDR` 无输出阶段，对每块 AAD 计算 `E(K, X ^ din)` 写回 `SUSPR[127:0]`，置 `CCF` 返回 `ST_WAIT_IN`；支持 0 块跳过。 | `s_gcmph == PH_HDR`、`m_core_din = s_susp[127:0] ^ s_din_block` | `tb_basic_ccm` |
| `FP-CTL-CCM-03` | CCM Payload 阶段变长 CTR 与明文 CBC-MAC | 先加密 `s_iv` 与 `din_lat_ff` 异或存 `out_buf_ff`，调用 `fn_ccm_inc_iv` 仅在低 `q_m1+1` 字节（最多 8 字节）加 1 写回 `IV`；次阶段 `ST_CCM_PAY_MAC` 计算 `E(K, X ^ P)`（加密用 `din_lat_ff`，解密用 `fn_mask_npblb` 后明文）更新 `SUSPR[127:0]` 并置 `CCF`。 | `fn_ccm_inc_iv`、`ST_CCM_PAY_MAC` | `tb_basic_ccm` |
| `FP-CTL-CCM-04` | CCM Final 阶段免写 `DINR` 双入口 Tag 生成 | 无需写 `DINR`；支持 `ST_WAIT_IN` 下捕捉 `s_gcmph_wr_pulse && s_gcmph==PH_FIN`（不断 `EN`）或 `ST_IDLE` 下直接使能（Resume 收尾）进入 `ST_CCM_FINAL`，计算 `E(K, CTR0) ^ X` 输出 128-bit EncTAG。 | `ST_CCM_FINAL`、`s_gcmph_wr_pulse`、`s_susp[255:128]` | `tb_basic_ccm` |

### 5.6 `NPBLB[3:0]` 末块填充掩码（`FP-CTL-PAD`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-CTL-PAD-01` | 低端无效填充字节清零掩码 | `fn_mask_npblb(blk, npblb)` 将低 `0..15` 个字节（字节 0 位于 `[7:0]`）清 `8'h00`，仅在 GCM 加密 Payload 进 GHASH 前及 CCM 解密 Payload 进 CBC-MAC 前生效；Header 阶段忽略 `s_npblb`。 | `fn_mask_npblb`、`s_npblb[3:0]` | `tb_basic_gcm_gmac`、`tb_basic_ccm` |

### 5.7 双通道单次 DMA 握手引擎（`FP-CTL-DMA`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-CTL-DMA-01` | 输入 DMA 单次请求与 4 字锁存 | 当 `dma_in_active` 有效时，每字拉高 `m_dma_in_req=1`，收到 `s_dma_in_ack=1` 后撤销并递增 `dma_in_cnt_ff`；满 4 字置 `dma_in_done_ff=1` 阻止在 `s_din_valid` 到来前多发第 5 次请求。 | `dma_in_active`、`m_dma_in_req`、`s_dma_in_ack`、`dma_in_done_ff` | `tb_backpressure_dma` |
| `FP-CTL-DMA-02` | 输出 DMA 单次请求与 4 字锁存 | 当 `dma_out_active` 有效时，每字拉高 `m_dma_out_req=1`，收到 `s_dma_out_ack=1` 后撤销并递增 `dma_out_cnt_ff`；满 4 字置 `dma_out_done_ff=1` 阻止在 `s_dout_done` 到来前多发请求。 | `dma_out_active`、`m_dma_out_req`、`s_dma_out_ack`、`dma_out_done_ff` | `tb_backpressure_dma` |
| `FP-CTL-DMA-03` | `MODE=01` 屏蔽与关使能实时撤销 | `s_mode == MD_DRV` 时强制屏蔽 `dma_in_active`/`dma_out_active`；一旦退出阶段、软件清 `EN`、关闭对应 DMA 使能位或发生软复位，同拍撤销 `m_dma_*_req` 并清零字计数。 | `s_mode != MD_DRV`、`!dma_in_active`、`!dma_out_active` | `tb_backpressure_dma` |
| `FP-CTL-DMA-04` | 慢速反压与 CPU/DMA 动态切换 | 请求信号维持高电平直至 `ack` 到达，自然适应任意周期慢速 DMA 反压；清零 `DMAINEN`/`DMAOUTEN` 后可无缝切回 CPU 读写及 `AES_ICR` 清除 `CCF`。 | `m_dma_in_req`、`m_dma_out_req` | `tb_backpressure_dma` |

### 5.8 非法配置与故障状态检测（`FP-CTL-FLT`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-CTL-FLT-01` | 非法保留 `MODE`/`CHMOD` 编码拦截 | `cfg_legal` 校验 `s_mode != 2'b11` 且（`s_mode == MD_DRV` 或 `s_chmod <= 3'd4`）；`ST_IDLE` 检测到 `!cfg_legal` 时立即拉高 `m_fault=1` 触发防篡改锁定。 | `cfg_legal`、`m_fault` | `tb_error_inject_ahb_reg` |
| `FP-CTL-FLT-02` | FSM 非法默认分支故障保护 | 主控 `case (ctrl_state_ff)` 的 `default` 分支及 `ST_CORE_RUN` 下 `case (s_chmod)` 的 `default` 分支均拉高 `m_fault=1` 并回退 `ST_IDLE`。 | `default: m_fault <= 1'b1` | `tb/aes_ctrl/` |

---

## 6. `aes_key_exp`（在线轮密钥扩展模块，共 11 个）

### 6.1 滑窗寄存器与初始化加载（`FP-KE-INIT`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-KE-INIT-01` | 256-bit 滑窗架构与初始密钥装载 | 维护 256-bit 工作滑窗 `cur_key_ff`、`mode_ff` 与 256-bit 派生缓存 `dec_key_ff`；`s_init=1` 且正向/派生模式时装载 `s_key`（128-bit 时高 128 位清零）。 | `cur_key_ff`、`dec_key_ff`、`s_init` | `tb/aes_key_exp/`、`tb_basic_ecb_cbc` |
| `FP-KE-INIT-02` | 逆向解密装载派生缓存 | `s_init=1` 且 `s_mode == MODE_INV(2'd2)` 时，将 `dec_key_ff` 装载至 `cur_key_ff`（128-bit 时取低 128 位、高 128 位清零）作为逆向解密第 0 轮密钥。 | `s_mode == MODE_INV`、`dec_key_ff` | `tb_basic_ecb_cbc`、`tb_stress_back2back` |

### 6.2 AES-128 在线正/逆向扩展（`FP-KE-128`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-KE-128-01` | 4 字节并行 S-Box LUT 与 `Rcon` 表 | 内置组合正向 S-Box 查找表 `fn_sbox`、4 路并行 `fn_subword` 与 FIPS 197 10 项轮常量表 `fn_rcon(0..9)`（`0x01`–`0x36`）。 | `fn_sbox`、`fn_subword`、`fn_rcon` | `tb/aes_key_exp/` |
| `FP-KE-128-02` | AES-128 单拍正向 4 字扩展 | `!s_keysize` 且正向/派生模式时，单拍完成 `g(lo_w3) = SubWord(RotWord(lo_w3)) ^ Rcon[s_round]` 及 `nw0..nw3` 级联异或更新低 128-bit 滑窗。 | `nw0..nw3`、`rcon_idx = s_round` | `tb_basic_ecb_cbc` |
| `FP-KE-128-03` | AES-128 单拍逆向 4 字倒推 | `!s_keysize` 且 `MODE_INV` 时，单拍逆推 `pw3..pw1`、计算 `g(pw3) ^ Rcon[9 - s_round]` 并倒推 `pw0 = lo_w0 ^ g_out` 更新低 128-bit 滑窗。 | `pw0..pw3`、`rcon_idx = 4'd9 - s_round` | `tb_basic_ecb_cbc` |

### 6.3 AES-256 在线正/逆向扩展（`FP-KE-256`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-KE-256-01` | AES-256 第 0 轮滑窗保持 | `s_keysize=1` 且 `s_round == 4'd0` 时保持 `cur_key_ff` 不变，确保先输出初始 256-bit 密钥的前 128 位与后 128 位而不提前覆写。 | `s_keysize && (s_round == 4'd0)` | `tb_basic_ecb_cbc`、`tb_edge_gcm256_empty` |
| `FP-KE-256-02` | AES-256 奇偶轮正向扩展与滑窗左移 | `s_round >= 1` 时，奇数轮应用 `RotWord + SubWord + Rcon[(s_round-1)>>1]`，偶数轮仅应用 `SubWord(lo_w3)`，与 `hi_w0..3` 异或得 `nw0..3` 并左移滑窗 `{cur_key_ff[127:0], nw0..3}`。 | `s_round[0]`、`{cur_key_ff[127:0], nw0..3}` | `tb_basic_ecb_cbc`、`tb_edge_gcm256_empty` |
| `FP-KE-256-03` | AES-256 奇偶轮逆向倒推与滑窗右移 | `s_round >= 1` 时，逆推 `pw3..pw1`，奇数轮应用 `RotWord + SubWord(hi_w3) + Rcon[6 - ((s_round-1)>>1)]`，偶数轮仅应用 `SubWord(hi_w3)`，右移滑窗 `{pw0..3, cur_key_ff[255:128]}`。 | `s_round[0]`、`{pw0..3, cur_key_ff[255:128]}` | `tb_basic_ecb_cbc` |

### 6.4 末轮解密密钥派生缓存（`FP-KE-DRV`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-KE-DRV-01` | 末轮解密起始状态精确锁存 | 在 `mode_ff == MODE_DRV && s_next` 条件下，当 AES-128 运行至 `s_round == 4'd9` 或 AES-256 运行至 `s_round == 4'd13` 时，将 `next_cur_key` 锁存至 `dec_key_ff` 供后续 ECB/CBC 解密复用。 | `dec_key_ff`、`s_round == 9 / 13` | `tb_basic_ecb_cbc`、`tb_stress_back2back` |

### 6.5 轮密钥输出与安全清零（`FP-KE-OUT`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-KE-OUT-01` | 零等待轮密钥输出多路选择 | 组合多路选择器依据 `s_keysize`、`mode_ff` 与 `s_round == 4'd0` 实时输出当前轮 128-bit `m_rkey`，与 `aes_core` 单轮/周期节拍零等待对齐。 | `m_rkey[127:0]` | `tb/aes_key_exp/` |
| `FP-KE-OUT-02` | 软硬件复位与防篡改密钥清零 | 在 `!rst_n`、`s_sw_rst` 或 `s_key_clr` 任一有效时，同步清零 `cur_key_ff`、`dec_key_ff` 与 `mode_ff`，消除密钥残余风险。 | `s_sw_rst`、`s_key_clr` | `tb_reset_basic`、`tb_error_inject_ahb_reg` |

---

## 7. `aes_core`（AES 128/256 单轮/周期运算核心，共 11 个）

### 7.1 两态 FSM、轮次控制与密钥扩展握手（`FP-COR-FSM`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-COR-FSM-01` | 两态 FSM 与 10/14 轮动态控制 | `ST_IDLE`/`ST_RUN` 两态机配合 4-bit 计数器 `round_ff`；依据 `s_keysize` 选择最大轮次 `max_round = 10`（128b）或 `14`（256b）。 | `core_state_ff`、`round_ff`、`max_round` | `tb/aes_core/` |
| `FP-COR-FSM-02` | 密钥扩展零等待驱动握手 | `ST_IDLE` 启动拍组合输出 `m_ke_init = s_start && !s_sw_rst` 及 `m_ke_mode = s_op`；`ST_RUN` 期间输出 `m_ke_round = round_ff` 并在 `!is_last_rnd` 时拉高 `m_ke_next=1`。 | `m_ke_init`、`m_ke_mode`、`m_ke_next`、`m_ke_round` | `tb/aes_core/` |
| `FP-COR-FSM-03` | 12/16 拍固定块延迟与完成脉冲 | 从 `s_start=1` 拍起算，128-bit 固定 **12 拍**、256-bit 固定 **16 拍** 完成全轮运算并回到 `ST_IDLE`，拉高 `m_done=1` 1 拍同时输出有效 `m_data_out`。 | `m_busy`、`m_done`、`m_data_out` | `tb/aes_core/`、`tb_basic_ecb_cbc` |

### 7.2 正向加密轮变换数据通路（`FP-COR-ENC`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-COR-ENC-01` | 第 0 轮初始轮密钥加 | `round_ff == 4'd0` 时执行 `din_ff ^ s_rkey` 并锁存至 `state_ff`。 | `din_ff ^ s_rkey` | `tb_basic_ecb_cbc` |
| `FP-COR-ENC-02` | 16×8-bit 并行正向 S-Box 与行移位 | 16 个并行组合正向 S-Box LUT（`fn_sbox`）与 FIPS 197 `ShiftRows` 字节重排合并布线输出 `sb_sr_state`。 | `fn_sbox`、`sb_sr_state` | `tb_basic_ecb_cbc` |
| `FP-COR-ENC-03` | 4 列并行 `MixColumns` 与末轮省略 | 基于 `fn_xtime`（约化多项式 `0x1b`）实现 4 列并行 `fn_mix_col`；第 `1..Nr-1` 轮执行 `enc_mc_state ^ s_rkey`，末轮 `is_last_rnd` 省略 `MixColumns` 直接执行 `sb_sr_state ^ s_rkey`。 | `fn_xtime`、`fn_mix_col`、`enc_next_state` | `tb_basic_ecb_cbc` |

### 7.3 标准逆向解密轮变换数据通路（`FP-COR-DEC`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-COR-DEC-01` | 解密第 0 轮初始轮密钥加 | `op_ff == OP_DEC` 且 `round_ff == 4'd0` 时执行 `din_ff ^ s_rkey`（配合 `aes_key_exp` 提供的末轮解密密钥）。 | `dec_next_state`、`din_ff ^ s_rkey` | `tb_basic_ecb_cbc` |
| `FP-COR-DEC-02` | 16×8-bit 逆向 S-Box、逆行移位与密钥加 | 16 个并行逆向 S-Box LUT（`fn_inv_sbox`）合并 `InvShiftRows` 字节重排输出 `isr_isb_state`，随后与逆向轮密钥异或得 `dec_ark_state`。 | `fn_inv_sbox`、`isr_isb_state`、`dec_ark_state` | `tb_basic_ecb_cbc` |
| `FP-COR-DEC-03` | 复用 `fn_mix_col` 的并行 `InvMixColumns` | `fn_inv_mix_col` 通过预处理 `u = xtime²(a0^a2)`、`v = xtime²(a1^a3)` 复用正向 `fn_mix_col` 降低组合逻辑面积；`1..Nr-1` 轮执行 `dec_imc_state`，末轮省略直接输出 `dec_ark_state`。 | `fn_inv_mix_col`、`dec_imc_state`、`dec_next_state` | `tb_basic_ecb_cbc` |

### 7.4 密钥派生协同与功耗抑制（`FP-COR-DRV`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-COR-DRV-01` | `OP_DRV` 密钥派生门控降功耗 | `op_ff == OP_DRV` 时复用 `ST_RUN` 轮次计数器驱动 `aes_key_exp` 完成全部轮次步进，同时禁止更新 `state_ff` 并于完成拍强制输出 `m_data_out = 128'h0`。 | `op_ff != OP_DRV` | `tb_basic_ecb_cbc`、`tb/aes_core/` |

### 7.5 复位与状态保护（`FP-COR-RST`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-COR-RST-01` | 软硬复位清除与异常态恢复 | `!rst_n` 或 `s_sw_rst` 同步清零状态、轮次、`din_ff`/`state_ff`/`m_data_out`/`m_done`；FSM `default` 分支自动回归 `ST_IDLE`。 | `rst_n`、`s_sw_rst` | `tb_reset_basic`、`tb/aes_core/` |

---

## 8. `aes_ghash`（$GF(2^{128})$ 有限域乘法引擎，共 6 个）

### 8.1 NIST SP800-38D 有限域乘法定义（`FP-GH-ALG`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-GH-ALG-01` | 规范不可约多项式与约化常量 | 严格遵循 NIST SP800-38D 定义的 $GF(2^{128})$ 多项式 $x^{128} + x^7 + x^2 + x + 1$，使用左端对齐约化常量 `GHASH_R = 128'hE100_0000_0000_0000_0000_0000_0000_0000`。 | `GHASH_R` | `tb/aes_ghash/`、`tb_basic_gcm_gmac` |
| `FP-GH-ALG-02` | MSB-first 位扫描乘加与约化步进 | 逐比特判断 `x_ff` 高位，为 `1` 时累加 `z_step ^= v_step`；随后 `v_step` 右移 1 位，若原 LSB `v_step[0]==1` 则异或 `GHASH_R`。 | `x_ff[127-k]`、`v_step[0]` | `tb/aes_ghash/` |

### 8.2 8-bit/周期展开迭代网络（`FP-GH-PIPE`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-GH-PIPE-01` | 单周期 8-bit 组合展开与左移滑窗 | 单拍组合循环展开计算 8 个比特步进（`k=0..7`），同步更新 `z_ff <= z_step`、`v_ff <= v_step` 并将 `x_ff` 左移 8 位（`{x_ff[119:0], 8'h00}`），以 8x 吞吐平衡时序与面积。 | `z_step`、`v_step`、`x_ff` | `tb/aes_ghash/` |

### 8.3 两态 FSM 与 17 拍固定延迟握手（`FP-GH-FSM`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-GH-FSM-01` | 两态 FSM 与 4-bit 迭代计数 | `ST_IDLE`/`ST_RUN` 两态机配合 4-bit `cnt_ff(0..15)`；`s_start=1` 拍装载 `s_x`、`s_h` 并清零 `z_ff=0`，期间拉高 `m_busy=1`。 | `gh_state_ff`、`cnt_ff`、`m_busy` | `tb/aes_ghash/` |
| `FP-GH-FSM-02` | 固定 17 拍结果输出与完成脉冲 | 经 16 拍迭代至 `cnt_ff == 4'd15` 拍末返回 `ST_IDLE`，锁存输出 `m_z <= z_step` 并拉高单周期 `m_done=1`（从 `s_start` 采样起总延迟固定 17 拍）。 | `cnt_ff == 4'd15`、`m_z`、`m_done` | `tb/aes_ghash/`、`tb_basic_gcm_gmac` |

### 8.4 复位与中间态清零（`FP-GH-RST`）

| 编号 | 功能点 | 详细规格与 RTL 实现机制 | 关键信号 / 寄存器 / 条件 | 关联验证用例 |
|---|---|---|---|---|
| `FP-GH-RST-01` | 软硬复位清零与 `default` 恢复 | `!rst_n` 与 `s_sw_rst` 同步清零状态机、计数器、`x_ff`/`v_ff`/`z_ff`/`m_z`/`m_done`，防止认证中间值残留；FSM `default` 分支回到 `ST_IDLE`。 | `rst_n`、`s_sw_rst` | `tb_reset_basic`、`tb/aes_ghash/` |

---

## 9. 跨模块验证覆盖矩阵与设计核对备注

### 9.1 测试用例到模块级功能点映射表

| 测试工程 / 用例 | 文件路径 | 核心验证场景 | 覆盖的主要功能点域 |
|---|---|---|---|
| `tb_reset_basic` | [tb_reset_basic.sv](../tb/aes/tb_reset_basic.sv) | 全部寄存器复位默认值、`IPRST` 软复位清除与写 `0` 释放 | `FP-TOP-CFG/RST`、`FP-RF-MAP/RST`、`FP-CTL-FSM`、`FP-KE-OUT-02`、`FP-COR-RST`、`FP-GH-RST` |
| `tb_basic_ecb_cbc` | [tb_basic_ecb_cbc.sv](../tb/aes/tb_basic_ecb_cbc.sv) | FIPS 197 AES-128/256 ECB 加解密、密钥派生、CBC-128 双块加解密与降序写密钥 | `FP-TOP-PERF-01`、`FP-RF-KEY-01/02`、`FP-RF-CTX-01`、`FP-CTL-DRV/STD-01..03`、`FP-KE-128/256/DRV`、`FP-COR-ENC/DEC/DRV` |
| `tb_basic_ctr_swap` | [tb_basic_ctr_swap.sv](../tb/aes/tb_basic_ctr_swap.sv) | CTR-128 多块加解密及 4 种 `DATATYPE`（无/16b/8b/1b）交换 | `FP-RF-DAT-01..03`、`FP-CTL-STD-04` |
| `tb_basic_gcm_gmac` | [tb_basic_gcm_gmac.sv](../tb/aes/tb_basic_gcm_gmac.sv) | GCM-128（AAD + 非对齐末块 `NPBLB=12` + 解密 Tag）及 GMAC-128 | `FP-TOP-PERF-02`、`FP-RF-CR-02`、`FP-RF-DAT-02`、`FP-CTL-GCM-01..04`、`FP-CTL-PAD-01`、`FP-GH-*` |
| `tb_basic_ccm` | [tb_basic_ccm.sv](../tb/aes/tb_basic_ccm.sv) | CCM-128 RM0481 C.1 加解密（`NPBLB=12`、自动 `CTR0/1`、Final 免写 `DINR`） | `FP-TOP-PERF-03`、`FP-RF-CR-02/05`、`FP-CTL-CCM-01..04`、`FP-CTL-PAD-01` |
| `tb_edge_suspend_saes` | [tb_edge_suspend_saes.sv](../tb/aes/tb_edge_suspend_saes.sv) | GCM Payload 中途 Suspend/插播高优 ECB/Resume 核对 Tag + SAES 256-bit 加载 | `FP-TOP-INT-03`、`FP-RF-SAES-01/02`、`FP-RF-CTX-02/03`、`FP-CTL-GCM-03` |
| `tb_edge_gcm256_empty` | [tb_edge_gcm256_empty.sv](../tb/aes/tb_edge_gcm256_empty.sv) | AES-256 GCM（零 AAD 跳过 Header、全 0/全 1 块）与 CTR 32-bit `0xFFFFFFFF->0` 回绕 | `FP-CTL-STD-04`、`FP-CTL-GCM-02`、`FP-KE-256`、`FP-COR-FSM-03` |
| `tb_backpressure_dma` | [tb_backpressure_dma.sv](../tb/aes/tb_backpressure_dma.sv) | 双通道单次 DMA + `RATE=5` 慢反压、保持 `CCF=1`、切回 CPU 写 `ICR`、清 `EN` 撤请求 | `FP-RF-CR-03`、`FP-RF-IRQ-04`、`FP-CTL-DMA-01..04` |
| `tb_error_inject_ahb_reg` | [tb_error_inject_ahb_reg.sv](../tb/aes/tb_error_inject_ahb_reg.sv) | AHB 2 拍 ERROR、密钥乱序/SAES 错 `KEIF`、`WRERRF`/`RDERRF`、中断聚合、防篡改锁定 | `FP-AHB-CHK/ERR`、`FP-RF-CR-04`、`FP-RF-KEY-03..06`、`FP-RF-SAES-03/04`、`FP-RF-IRQ`、`FP-RF-TMP`、`FP-CTL-FLT` |
| `tb_stress_back2back` | [tb_stress_back2back.sv](../tb/aes/tb_stress_back2back.sv) | 连续背靠背 64 块（> 1000 周期）CBC-128 加密→密钥派生→解密闭环压测 | `FP-AHB-PIP-01`、`FP-CTL-STD-02/03`、`FP-KE-128/DRV` |
| 6 个模块级单元 TB | `tb/aes_*/` | 各子模块独立边界、AHB `s_reg_ready=0` 等待态、单拍时序与非法分支覆盖 | 全部对应子模块功能点（含 `FP-AHB-PIP-03`） |

### 9.2 已识别的设计边界与验证补充建议

1. **SAES 错误响应级别差异核对（`FP-RF-SAES-03`）**：
   - **现状**：[aes_regfile.v](../rtl/aes_regfile.v) 中 `s_saes_key_err` 触发 `saes_err_pulse` 进而置位 `KEIF=1` 并清空密钥，**不会**置位 `tamper_lock_ff`（`m_aes_itamp_out`）。
   - **建议**：在系统集成评审中确认是否维持“SAES 错误仅上报可恢复 `KEIF`，仅 `aes_ctrl` 致命故障触发不可逆 `m_aes_itamp_out`”的设计策略（当前与 `tb_error_inject_ahb_reg` 一致）。
2. **AHB 等待态在 IP 顶层的覆盖情况（`FP-AHB-PIP-03`）**：
   - **现状**：`aes_regfile` 当前将 `m_reg_ready` 固定为 `1'b1`，故 IP 级 10 条用例未在顶层触发 `m_ahb_hreadyout=0`（仅在 `tb/aes_ahb_if/` 单元测试覆盖）。若后续引入寄存器多拍延迟，须在 IP 级补充背靠背等待态用例。
3. **可扩展补充的边界场景**：
   - `CCM-256` 加密/解密与 `CCM` 零 AAD / 零 Payload 边界组合（当前 IP 用例已覆盖 `CCM-128` 与 `GCM-256`）。
   - SAES `SAES_WAIT` 过程中软件在 `EN=0` 下动态将 `KMOD` 切回 `2'b00` 的状态回退边界。
   - `AES_CR` 置 `EN=1` 同时修改 `KEYSIZE` 或切入 `KMOD=2'b10` 的同拍互斥拦截（`FP-RF-CR-04`）。
