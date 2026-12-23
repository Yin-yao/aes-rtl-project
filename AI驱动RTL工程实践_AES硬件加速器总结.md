# AI 驱动的工业级 RTL 工程实践：AES-128/256 硬件加速器项目总结

> **配套演示文稿**：[AI驱动RTL工程实践_AES硬件加速器汇报.pptx](AI驱动RTL工程实践_AES硬件加速器汇报.pptx)（14 页 16:9 汇报稿，内置演讲备注）  
> **规格基线**：[AES hardware accelerator.pdf](AES%20hardware%20accelerator.pdf)（STM32 RM0481 Rev 5 第 39 章）、NIST FIPS PUB 197、SP800-38A/C/D、AMBA AHB-Lite

---

## 1. 项目定位与量化交付全景

### 1.1 项目定位：告别“玩具级 Prompt 写代码”

大模型写一个几十行、只支持单块 ECB 加密的 AES 模块并不困难，但真实芯片项目中的硬件加速器外设，难点往往不在核心算子本身，而在**复杂的总线协议、寄存器分层写保护、多模式上下文调度、异常注入以及可复用验证基础设施**。

本项目完整复刻了 45 页 **STM32 RM0481 Rev 5 Ch.39** 的 32-bit AMBA AHB-Lite 从设备 AES 硬件加速器，作为团队探索 **“AI-Native 工业级 RTL 工程化落地”** 的全链路标杆实践：从 PDF 规格解析、多智能体架构拆分、设计方案人工审查、`//@` 骨架填码、三层验证抓虫，一直延伸到面向芯片公司内网断网环境的零依赖 Verdi 波形桥接改造。

### 1.2 量化交付总览

| 交付维度 | 规模统计 | 质量门禁与代表产物 |
| :--- | :--- | :--- |
| **可综合 RTL（纯 Verilog-2005）** | **7 模块 / 2,107 行** | 通过 `iverilog -g2005 -Wall` 零警告检查，全数清除 `//@` 标记 |
| **三层验证平台（SystemVerilog）** | **27 文件 / 7,095 行** | 6 单元自测（1,152 行）+ 6 独立对抗深测（4,373 行 / 2,587 检查点）+ 15 文件 IP 级回归（1,570 行 / 10/10 PASS） |
| **架构与设计过程文档** | **14 份 / 860 行** | [aes_arch.md](ddoc/aes_arch.md)、[aes_req.md](ddoc/aes_req.md) 及 6 个子模块 `*_req.md` 与 `*_proposal.md` |
| **交付级手册与功能点追踪** | **8 份 / 1,047 行** | [doc/aes.md](doc/aes.md) 集成手册、[aes_feature_list.md](doc/aes_feature_list.md)（**7 模块 / 40 功能域 / 107 项原子功能点**） |
| **规格可视化时序波形** | **20 张 JSON + SVG** | [aes_pdf_expected_io_spec.md](aes_pdf_expected_io_spec.md)（637 行）+ [render_wavedrom_svg.mjs](waveforms/render_wavedrom_svg.mjs)（663 行） |
| **内网 AI 波形调试桥** | **v0.3.3 零依赖版** | [verdi_bridge/README.zh-CN.md](verdi_bridge/README.zh-CN.md)、543 行纯标准库 [stdio_mcp.py](verdi_bridge/src/verdi_bridge/stdio_mcp.py) |

### 1.3 七个 RTL 模块代码规模拆分

| 模块文件 | 代码行数 | 核心职责 | 模块文档 |
| :--- | :---: | :--- | :--- |
| [aes_regfile.v](rtl/aes_regfile.v) | **636** | `0x000–0x308` 共 27 个寄存器、写保护、密钥写序校验、SAES 加载、4 字收发缓冲、Swap、中断与防篡改锁定 | [aes_regfile.md](doc/aes_regfile.md) |
| [aes_ctrl.v](rtl/aes_ctrl.v) | **481** | 13 态主控 FSM、ECB/CBC/CTR/GCM/GMAC/CCM 六模式编排、IV/SUSPR 维护、末块掩码与双通道 DMA 握手 | [aes_ctrl.md](doc/aes_ctrl.md) |
| [aes_core.v](rtl/aes_core.v) | **301** | NIST FIPS 197 128-bit 单轮/周期加解密核心（复用 `MixColumns` 面积优化 + `OP_DRV` 功耗门控） | [aes_core.md](doc/aes_core.md) |
| [aes_top.v](rtl/aes_top.v) | **247** | 纯结构化无胶合顶层集成、单时钟域与硬件/软件复位广播控制 | [aes.md](doc/aes.md) |
| [aes_key_exp.v](rtl/aes_key_exp.v) | **242** | AES-128/256 在线正/逆向轮密钥扩展（256-bit 滑窗 + 派生末轮解密密钥缓存） | [aes_key_exp.md](doc/aes_key_exp.md) |
| [aes_ahb_if.v](rtl/aes_ahb_if.v) | **105** | 32-bit AMBA AHB-Lite 从接口协议适配、四重合法性校验与标准两周期 ERROR 响应 | [aes_ahb_if.md](doc/aes_ahb_if.md) |
| [aes_ghash.v](rtl/aes_ghash.v) | **95** | NIST SP800-38D $GF(2^{128})$ 有限域乘法器（8-bit/拍展开迭代，固定 17 拍完成） | [aes_ghash.md](doc/aes_ghash.md) |
| **合计** | **2,107** | **控制与寄存器层占 53%（协议复杂度所在），数学原语高度精炼** | — |

---

## 2. 核心突破实验（四大 AI-Native 工程创新）

### 突破一：契约化多 Agent RTL 研发流水线（`rtl-skills-zh`）

单一对话窗口让大模型“自由发挥”写硬件，极易出现上下文遗忘、跨模块命名/复位风格漂移，甚至在缺少 EDA 工具时“编造”综合或仿真结果。本项目通过 [CLAUDE.md](CLAUDE.md) 与 [rtl-skills-zh](rtl-skills-zh/README.md) 体系，将开发流程拆解为 **10 个单一职责 Skill + 8 个角色 Agent** 的契约化流水线：

```mermaid
flowchart LR
    REQ["顶层需求 aes_req.md"] --> P1["P1 varch 架构拆分与顶层骨架"]
    P1 --> P2["P2 vdesign 方案与 //@ 骨架 (人工审批检查点)"]
    P2 --> P3["P3 vfill Verilog-2005 实现与单元自测 (6/6 PASS)"]
    P3 --> P4["P4 vsynth 逻辑综合 (缺 Vivado/DC 标为 BLOCKED)"]
    P3 --> P5["P5 vtestgen / vtestrun 10 用例 IP 回归 (10/10 PASS)"]
    P5 --> P6["P6 vdebug 根因诊断 (3 TC_BUG 闭环 / 0 RTL_BUG)"]
    P6 --> P7["P7 vdoc 汇总集成手册与 107 功能点清单"]
```

核心约束机制包括：
1. **角色职责物理隔离**：`rtl-architect`、`rtl-designer`、`rtl-coder`、`rtl-tester`、`rtl-debugger`、`rtl-synthesizer`、`rtl-documentation` 与 `rtl-orchestrator` 分阶段衔接；`vdesign` 方案未获批前不进入 `vfill`，`vdebug` 仅做信号追踪与根因诊断、不越权篡改 RTL。
2. **微模式裁定与 `//@` 握手协议**：通过 [DesignPatterns.md](.claude/skills/shared/DesignPatterns.md) 与 [CodingStyle.md](.claude/skills/shared/CodingStyle.md) 对反复出现的结构问题裁定**唯一实现形态**（如 `P3` 选通计数器、`P5` 粘滞 W1C 置位优先、`P7` 边沿检测）。`vdesign` 在方案中点名模式并在骨架写入自然语言 `//@` 指导标记，`vfill` 填码并清零全部 `//@` 标记，彻底解决跨模块风格漂移。
3. **零幻觉铁律与工具链优雅降级**：缺 SpyGlass / Vivado / Design Compiler 时严格按纪律停下并在 [flow_status.md](flow_status.md) 标为 `✗ BLOCKED`，绝不编造 PPA 数据；针对本机 Windows 缺乏 VCS / Make 的现状，平滑适配为 `iverilog 12.0 + vvp` 配合 [run_all.ps1](tb/aes/run_all.ps1) 执行自动化回归，所有用例以 `[FINISH] PASS` / `[FINISH] FAIL` 硬标记判定。

---

### 突破二：规格先行与自研零依赖 WaveDrom 波形管线

在编写第一行 RTL 前，先将 45 页原厂 PDF 提炼为涵盖**硬件端口、寄存器编程模型、字节序与 Swap、密码学模式及精确延迟、交互模式与异常矩阵**五个维度的 [aes_pdf_expected_io_spec.md](aes_pdf_expected_io_spec.md)（637 行），并配套编写 **20 组标准 WaveDrom JSON**。

同时，自研了 663 行零第三方依赖的 Node.js 校验渲染器 [render_wavedrom_svg.mjs](waveforms/render_wavedrom_svg.mjs)：
- **强校验机制**：自动检查波串合法字符集与 `data` 标签数量是否严格匹配，防止波形标注错位；
- **中文高清渲染**：内置 CJK/ASCII 混排字符宽度估算与智能两行折行，一次性批产 20 张高精度矢量 SVG，把模糊文字规范变为直观的“图形化契约”。

![ECB/CBC 解密数据阶段与 IV 更新波形](waveforms/svg/fig05b_ecb_cbc_dec_data.svg)

![GCM Final 长度块免交换与认证 Tag 输出波形](waveforms/svg/fig07d_gcm_final.svg)

---

### 突破三：“双轨独立对抗验证”——实打实抓出隐蔽单拍竞争 Bug

AI 写代码最大的风险在于“用顺着自己代码思路写的测试去验自己的代码”。为此，本项目在 `vfill` 自带的 6 份基础单元 TB（1,152 行）之外，**独立重构了 6 份深度对抗验证平台 `*_verify_tb.sv`（4,373 行，近 4 倍代码体量）**，累计执行 **2,587 个自动化检查点全部 0 Error**：

| 独立深测平台 | 自动化检查点数 | 实测结果 | 核心对抗覆盖维度 |
| :--- | :---: | :---: | :--- |
| [aes_key_exp_verify_tb.sv](tb/aes_key_exp/aes_key_exp_verify_tb.sv) | **1,729** | `err_cnt=0` | FIPS 197 A.1/A.3 全轮密钥、20 组随机键正/派/逆闭环、128/256 交替及清零 |
| [aes_regfile_verify_tb.sv](tb/aes_regfile/aes_regfile_verify_tb.sv) | **327** | `Errors=0` | 写保护、密钥写序、SAES 错、P5 同拍竞争、**`[OBS]` 并发竞争探针** |
| [aes_ahb_if_verify_tb.sv](tb/aes_ahb_if/aes_ahb_if_verify_tb.sv) | **222** | `err_cnt=0` | 多拍 `s_reg_ready=0` 反压防重入、全非法类型 2 拍 ERROR、`ST_ERR2` 背靠背 |
| [aes_ghash_verify_tb.sv](tb/aes_ghash/aes_ghash_verify_tb.sv) | **127** | `err_cnt=0` | 50 组随机 128b 向量、**$GF(2^{128})$ 交换律/分配律/结合律代数验证**、中途复位 |
| [aes_ctrl_verify_tb.sv](tb/aes_ctrl/aes_ctrl_verify_tb.sv) | **102** | `err_cnt=0` | GCM/CCM 变长 `q=2/8`、多种 `NPBLB`、Suspend/Resume、多周期 DMA 反压与撤销 |
| [aes_core_verify_tb.sv](tb/aes_core/aes_core_verify_tb.sv) | **80** | `Errors=0` | 12/16 拍精确延迟校验、零间隔背靠背、`busy=1` 期间输入扰动防护 |

#### 实战抓虫案例：同周期并发写 `AES_CR` 竞争漏洞

在 [tb/aes_regfile/verify_sim.log](tb/aes_regfile/verify_sim.log) 中，独立验证平台通过 `[OBS]` 探针模拟“软件在同一周期修改 `KEYSIZE`（或将 `KMOD` 切为 SAES `2'b10`）的同时置位 `EN=1`”，直接命中隐藏漏洞：

```text
[OBS] Same-cycle KEYSIZE change (0->1) + EN=1: m_en=1, KEYVALID=0, m_keysize=1
[OBS] Same-cycle KMOD change (0->2) + EN=1: m_en=1, KEYVALID=1, m_saes_key_req=0
```

- **根因剖析**：旧版 RTL 在判断 `EN=1` 能否置位时，仅采样上一拍寄存的 `keyvalid_ff == 1`，导致同一时钟沿下密钥尺寸变更或切入共享密钥模式时，内核在密钥尚未就绪的危险状态下被强行启动。
- **闭环加固**：
  1. 在 [rtl/aes_regfile.v](rtl/aes_regfile.v) 新增组合前瞻信号 `cr_keysize_chg` 与 `cr_kmod_to_saes`，将 `EN=1` 置位加固为**四重安全联锁**：`keyvalid_ff && !keif_ff && !cr_keysize_chg && !cr_kmod_to_saes`；
  2. 同步在 [rtl/aes_ctrl.v](rtl/aes_ctrl.v) 引入组合门控 `en_eff = s_en && !m_en_clr`，根治 `KeyDeriv` / `Init` 完成拍硬件自动清 `EN` 跨拍导致的单拍假重入隐患。

---

### 突破四：面向内网断网环境的零依赖 Verdi AI 波形桥（`verdi-bridge-offline`）

芯片企业内网开发服务器通常无外网、无内网 PyPI、无 `uv`/`uvx` 且缺少 Rust 编译器，常规依赖 `mcp` 与 `pydantic-core` 的 MCP 工具无法安装部署。为此，本项目将开源工具 [verdi_bridge](verdi_bridge/README.zh-CN.md) 改造为**离线零依赖版（v0.3.3）**：

- **彻底去依赖化**：[pyproject.toml](verdi_bridge/pyproject.toml) 实现 `dependencies = []`，兼容 **Python 3.10+**；
- **纯标准库重构**：使用 543 行纯 Python 标准库手写 MCP over stdio 服务端（[stdio_mcp.py](verdi_bridge/src/verdi_bridge/stdio_mcp.py)），拷贝进内网执行 `./bin/verdi-bridge serve` 即可免安装启动；
- **18 个通用波形与源码工具**：支持递归搜信号、加入 nWave、精确沿对齐跳转、窗口跳变统计、按时钟沿采样（支持 `sample="pre"` 读取触发器捕获前值）、驱动溯源与 nTrace 带行号跳转，并支持 `csh`/`tcsh` 环境下的 SSH 一行穿透；
- **大波形性能实测**：内置无头 NPI 引擎与时间预算控制，在 Verdi T-2022.06-SP2-1 上针对 **2.7 GB FSDB** 执行 128 寄存器窗口查询仅耗时 **0.6–1.3 秒（内存占用 < 100 MB）**，已在 UART、AXI-Lite 与仲裁器 RTL 案例中验证。

![真实 Verdi nWave 波形追踪与 nTrace 驱动源码联动](verdi_bridge/docs/evidence/multidesign/uart-multidesign.png)

---

## 3. 顶层架构与关键工程决策（Why A, Not B?）

### 3.1 六模块解耦互连架构

```mermaid
flowchart LR
    AHB["32-bit AHB-Lite 总线"] <-->|"s_ahb_* / m_ahb_*"| u_ahb["aes_ahb_if (105 行)"]
    u_ahb -- "ahb2rf_*" --> u_rf["aes_regfile (636 行)"]
    u_rf -- "rf2ahb_*" --> u_ahb

    SAES["SAES 共享密钥接口"] <--> u_rf
    u_rf --> IT["m_aes_it / m_aes_itamp_out"]

    u_rf -- "rf2ctl_* / rf_sw_rst" --> u_ctl["aes_ctrl (481 行)"]
    u_ctl -- "ctl2rf_*" --> u_rf
    u_ctl <--> DMA["双通道单次 DMA"]

    u_rf -- "rf2ke_key / rf2ke_key_clr" --> u_ke["aes_key_exp (242 行)"]
    u_ctl -- "ctl2cor_*" --> u_cor["aes_core (301 行)"]
    u_cor -- "cor2ctl_*" --> u_ctl

    u_cor -- "cor2ke_*" --> u_ke
    u_ke -- "ke2cor_rkey" --> u_cor

    u_ctl -- "ctl2gh_*" --> u_gh["aes_ghash (95 行)"]
    u_gh -- "gh2ctl_*" --> u_ctl
```

- **单时钟域零内部 CDC**：全 IP 同步运行于 `aes_hclk`，`rst_n` 采用低有效异步复位同步释放扇出至全部 6 个子模块；
- **纯结构化无胶合顶层**：[aes_top.v](rtl/aes_top.v) 仅做 6 组点对点例化，使总线协议层与纯密码原语完全正交；
- **防死锁关键细节**：`rf_sw_rst` **刻意不接入 `aes_ahb_if`**，确保软件置 `AES_CR.IPRST=1` 复位内部状态机和密钥后，仍能通过 AHB 总线写 `0` 正常释放软复位，避免总线接口连带复位导致死锁。

### 3.2 六项核心架构与工程决策对比

| 决策领域 | 采取方案（Option A） | 放弃方案（Option B） | 工程权衡与实测收益 |
| :--- | :--- | :--- | :--- |
| **1. AES 核心吞吐** | **128-bit 单轮/拍**（12 / 16 拍完成） | 原厂 32-bit 折叠核（51 / 75 拍） | RM0481 驱动按 `CCF`/`BUSY`/DMA 事件握手，100% 软件兼容；吞吐提升约 **4×** 且状态机大幅简化 |
| **2. 轮密钥存储** | **256-bit 在线滑窗** + `dec_key_ff` 缓存 | 预存全部 15 组轮密钥（1,920-bit FF） | 节省约 **1,400+ bit 触发器**；解密每拍逆推轮密钥配合标准逆向轮变换，免去 `InvMixColumns(RoundKey)` 硬件开销 |
| **3. GHASH 乘法器** | **8-bit/拍展开迭代**（固定 17 拍完成） | 1-bit/拍（128 拍）或全并行 128×128 组合 | 仅 95 行代码；17 拍延迟与 AES 核心 12/16 拍高度匹配，兼顾面积与高频时序收敛 |
| **4. 认证同步与防重入** | Payload 算完 GHASH/MAC 再置 `CCF` + `en_eff` 门控 | 先置 `CCF` 后台异步算哈希或直接采样 `s_en` | 确保软件读到 `CCF=1` 时 `BUSY` 已严格清零且 `SUSPR` 落盘，天然满足 Suspend 规则；`en_eff` 根治单拍假重入 |
| **5. IP 级验证范式** | **全内存映射 CPU BFM 驱动**（`0x8000`/`8400`/`8800`） | Testbench 直接 `force`/操纵内部信号 | 零后门强拉，SAES/DMA/引脚监视全挂于 AHB 地址空间，无缝贴近真实 SoC 固件视角 |
| **6. 代码与审计底线** | RTL 严守 **纯 Verilog-2005**；缺工具标 `BLOCKED` | RTL 混写 SV 语法或估算编造综合报告 | 兼容任何老版本 ASIC/FPGA 综合器与 SpyGlass（`-g2005 -Wall` 零警告），工程交付可信可审计 |

### 3.3 密码算子微架构优化与实测延迟对比

- **[aes_core.v](rtl/aes_core.v)**：16 路并行 S-Box / InvS-Box；`fn_inv_mix_col` 通过数学预处理 `u = xtime²(a0^a2)`、`v = xtime²(a1^a3)` **直接复用正向 `fn_mix_col`** 降低组合面积；`OP_DRV` 密钥派生阶段门控 `state_ff` 抑制无效翻转功耗。
- **[aes_key_exp.v](rtl/aes_key_exp.v)**：AES-256 第 0 轮保持滑窗依次输出初始高低半区，第 1 轮起奇偶轮分别应用 `RotWord+SubWord+Rcon` 与纯 `SubWord`；派生末轮（128b 第 9 轮 / 256b 第 13 轮）精确锁入 `dec_key_ff`。
- **[aes_ghash.v](rtl/aes_ghash.v)**：遵循 SP800-38D §6.3 大端约化常量 `GHASH_R = 128'hE100...0`，每拍 MSB-first 展开 8 位乘加并将操作数左移 8 位，固定 17 拍输出。

| 工作模式 / 阶段（`BUSY=1` 周期数） | ECB / CBC / CTR | KeyDeriv (派生) | GCM Init | GCM Header | GCM Pay / Final | CCM Init / Hdr / Fin | CCM Payload (双 AES) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **本设计实测（128b / 256b）** | **13 / 17** | **13 / 17** | **13 / 17** | **18** | **31 / 35** | **13 / 17** | **26 / 34** |
| RM0481 原厂参考（128b / 256b） | 51 / 75 | 59 / 82 | 64 / 88 | 35 | 51–59 / 75 | 55–63 / 79–87 | 114 / 162 |

---

## 4. 工业级“魔鬼细节”清单

1. **寄存器分层写保护与密钥写序 FSM**：
   - 完整实现 `0x000–0x308` 共 27 个寄存器与分散位域 `CHMOD`（Bit 16 + Bits 6:5）。
   - `cr_prot` 在 `EN=1` 或 `BUSY=1` 时保护静态配置，但运行期放行 `GCMPH` 与 `NPBLB` 更新（满足 GCM/CCM **不断 `EN` 切入 Final** 的硬约束）；同拍写 `EN=0` 解锁修改。
   - 普通模式下强制严格升序（`KEYR0→3/7`）或降序（`KEYR3/7→0`）写入，128-bit 禁止写 `KEYR4..7`，任何跳字、重复或改向立即置 `KEIF`、清全密钥并清 `KEYVALID`；`KEIF=1` 期间死锁 `KEYVALID` 直到写 `AES_ICR.KEIF=1` 清除。
2. **`DATATYPE` 四种交换与 `NPBLB` 末块掩码**：
   - `fn_swap` 支持 32b 无交换 / 16b 半字 / 8b 字节 / 1b 逐比特镜像双向交换，`AES_KEYRx` 与 `AES_IVRx` 豁免交换；
   - 精确落实 **GCM Final 阶段特例**：`aes_ctrl` 拉高 `m_din_noswap=1` 豁免长度块交换，但从 `AES_DOUTR` 读出认证 Tag 时仍正常执行交换；
   - `NPBLB[3:0]` 低端无效填充字节清零掩码仅在 **GCM 加密 Payload** 与 **CCM 解密 Payload** 送入认证计算前生效，Header 阶段自动忽略。
3. **Suspend/Resume 与 CCM 复杂编排**：
   - 精确区分软件主动清 `EN`（`sw_en_clr` 清零 `AES_SUSPR0..7` 防泄露）与硬件自动清 `EN`（`s_en_clr`，Init 完成自清 `EN` 时保留 `SUSPR` 延续子密钥 `H` 或 `{CTR0, X1}`）；
   - CCM Init 按 `B0[122:120]` 自动清高位和低 `q` 字节派生 `CTR0`（存 `SUSPR[255:128]`）与 `CTR1`（写回 `IV`）；Payload 变长计数器递增严格隔离高位 Nonce；Final 支持**免写 `DINR`** 的双入口触发。
4. **AHB 异常防护、W1C 优先级与防篡改锁死**：
   - AHB 四重校验（`NONSEQ` / 32-bit `WORD` / `SINGLE` / 4 字节对齐）违规时进入 `ST_ERR1 → ST_ERR2` 两周期 `ERROR` 响应，期间绝不产生寄存器副作用；
   - 误读 `DOUTR` / 误写 `DINR` 置 `RDERRF` / `WRERRF`（汇总 `RWEIF`）但不禁用外设 `EN`；`P5` 粘滞位保证硬件置位脉冲优先级严格高于同拍 `AES_ICR` 清零；
   - 检测到非法故障时 `tamper_lock_ff` 单次置位拉高 `m_aes_itamp_out`，立即清全密钥并永久锁死，**软件 `IPRST` 无法解锁，仅外部硬件复位 `rst_n` 可恢复**。

---

## 5. 三层验证体系与 107 功能点追溯

### 5.1 三层递进验证架构

1. **L1 基础单元自测（6 TB / 1,152 行）**：随 `vfill` 编码阶段在 `tb/aes_*/` 同步构建与闭环，6/6 模块全部 `[FINISH] PASS`；
2. **L2 独立深度对抗验证（6 TB / 4,373 行）**：独立于代码实现视角编写高对抗激励（随机向量、有限域代数律、同拍并发探针），累计 **2,587 个自动化检查点 0 Error**；
3. **L3 IP 级全系统回归（15 文件 / 1,570 行）**：基于 [tb/aes/dut.vh](tb/aes/dut.vh) 构建纯总线 CPU BFM 激励环境，将外设模型全部内存映射挂载：
   - `0x000–0x308`：`aes_top` DUT 全部 27 寄存器
   - `0x8000`：[sti_saes.sv](tb/aes/sti_saes.sv)（可编程密钥字、响应延迟及密钥尺寸错误注入）
   - `0x8400`：[sti_dma.sv](tb/aes/sti_dma.sv)（内置 AHB 主机仲裁器，支持 `RATE` 慢速反压节流）
   - `0x8800`：[sti_mon.sv](tb/aes/sti_mon.sv)（只读监视中断、`m_aes_itamp_out` 粘滞位与握手引脚）

### 5.2 IP 级 10 条全模式回归测试用例清单（实测 10/10 PASS）

结果记录见 [issue/aes/run_summary.md](issue/aes/run_summary.md) 与 [tb/aes/tc_list.md](tb/aes/tc_list.md)，并与 [doc/aes_feature_list.md](doc/aes_feature_list.md) 中 107 个原子功能点完成双向追溯：

| # | 测试用例 | 类别 | 核心验证场景 | 状态 |
| :---: | :--- | :--- | :--- | :---: |
| 1 | [tb_reset_basic.sv](tb/aes/tb_reset_basic.sv) | Reset | 全部可读寄存器复位默认值、`IPRST` 清除范围与写 `0` 释放 | `PASS` |
| 2 | [tb_basic_ecb_cbc.sv](tb/aes/tb_basic_ecb_cbc.sv) | Basic | FIPS 197 AES-128/256 ECB 加解密、密钥派生及 CBC 降序写密钥 | `PASS` |
| 3 | [tb_basic_ctr_swap.sv](tb/aes/tb_basic_ctr_swap.sv) | Basic | CTR-128 多块加解密及全部 4 种 `DATATYPE` 双向交换 | `PASS` |
| 4 | [tb_basic_gcm_gmac.sv](tb/aes/tb_basic_gcm_gmac.sv) | Basic | GCM-128（AAD + 非对齐末块 `NPBLB=12`）认证解密与 GMAC-128 | `PASS` |
| 5 | [tb_basic_ccm.sv](tb/aes/tb_basic_ccm.sv) | Basic | CCM-128 RM0481 C.1 样例（`NPBLB=12`、自动 `CTR0/1`、Final 免写 `DINR`） | `PASS` |
| 6 | [tb_edge_suspend_saes.sv](tb/aes/tb_edge_suspend_saes.sv) | Edge | GCM Payload 中途挂起 → 插播高优 ECB → 恢复核对 Tag + SAES 256b 加载 | `PASS` |
| 7 | [tb_edge_gcm256_empty.sv](tb/aes/tb_edge_gcm256_empty.sv) | Edge | AES-256 GCM（零 AAD 跳过 Header）及 CTR 32-bit `0xFFFFFFFF→0` 回绕 | `PASS` |
| 8 | [tb_backpressure_dma.sv](tb/aes/tb_backpressure_dma.sv) | BackPress | 双通道单次 DMA + `RATE=5` 慢反压、保持 `CCF=1`、清 `EN` 撤销请求 | `PASS` |
| 9 | [tb_error_inject_ahb_reg.sv](tb/aes/tb_error_inject_ahb_reg.sv) | Error Inj | AHB 2 拍 ERROR、密钥乱序/SAES 错 `KEIF`、`WR/RDERRF`、防篡改永久锁定 | `PASS` |
| 10 | [tb_stress_back2back.sv](tb/aes/tb_stress_back2back.sv) | Stress | 连续背靠背 64 块（> 1,000 周期）CBC-128 加密 → 派生 → 解密闭环压测 | `PASS` |

---

## 6. 现场可演示剧本（8 分钟 Live Demo Playbook）

向同事汇报时，建议按以下四步现场切屏演示：

1. **Step 1 · 波形校验与批产（1 分钟）**：
   ```powershell
   node waveforms/render_wavedrom_svg.mjs
   ```
   展示毫秒级完成 20 份 WaveDrom JSON 语法校验并批量生成中文高清矢量 SVG。重点剖析下方 `fig12_suspend_resume_gcm.svg` 的挂起与恢复时序：

   ![GCM Payload 挂起、插播 ECB 与恢复续算完整波形](waveforms/svg/fig12_suspend_resume_gcm.svg)

2. **Step 2 · 全链路工程可追溯性展示（2 分钟）**：
   依次打开 [flow_status.md](flow_status.md)（阶段完成看板）、[ddoc/aes_arch.md](ddoc/aes_arch.md)（系统框图与信号契约）及 [doc/aes_feature_list.md](doc/aes_feature_list.md)（107 功能点追溯与 §9.2 诚实边界列表）。
3. **Step 3 · 一键跑通全量 IP 级回归（3 分钟）**：
   ```powershell
   Set-Location tb\aes
   powershell -ExecutionPolicy Bypass -File .\run_all.ps1
   ```
   十余秒内大屏实时滚动输出 `10/10 PASS`，随后打开 [tb/aes_regfile/verify_sim.log](tb/aes_regfile/verify_sim.log) 与 [tb/aes_key_exp/verify_sim.log](tb/aes_key_exp/verify_sim.log) 复盘“独立对抗验证抓真虫”案例。
4. **Step 4 · 工业级代码质感走查（2 分钟）**：
   打开仅 95 行的 [rtl/aes_ghash.v](rtl/aes_ghash.v)，对照 [DesignPatterns.md](.claude/skills/shared/DesignPatterns.md) 的 `P3` 规范，直观检验 AI 生成 RTL 的命名一致性、分节横幅、注释与可综合质量。

---

## 7. 透明边界、未做项与内网三步落地路线

### 7.1 主动交代的未做项与已知边界

- **工具受限项（[flow_status.md](flow_status.md)）**：本机 Windows 环境未安装 `vivado`、`dc_shell` 与 SpyGlass `sg_shell`，因此 Phase 4 综合与静态 Lint/CDC 如实标记为 `✗ BLOCKED`，绝不编造面积、Fmax 或功耗数据；全仓已按纯 Verilog-2005、零内部 CDC、完整 [rtl.f](tb/aes/script/rtl.f) 与 VCS [Makefile](tb/aes/Makefile) 备妥，拷入 Linux 集群即可直接运行。
- **已登记的设计边界（[doc/aes_feature_list.md](doc/aes_feature_list.md) §9.2）**：
  1. `s_saes_key_err` 当前触发可恢复的 `KEIF` 清密钥，未联动永久锁死的 `m_aes_itamp_out`，可在系统安全评审时按安全等级拍板；
  2. `aes_regfile` 当前将 `m_reg_ready` 固定为 `1'b1`，AHB 等待态仅在 `aes_ahb_if` 单元验证覆盖，若未来引入多拍寄存器延迟须补充 IP 级背靠背等待态用例；
  3. 后续可扩展 `CCM-256` IP 级用例与 `SAES_WAIT` 过程中在 `EN=0` 下动态切回 `KMOD=0` 的状态回退边界用例。

### 7.2 团队内网落地三步走路线

1. **Step 1 · 接入内网 Linux EDA 闭环**：将仓库移至公司 Linux 服务器，运行 SpyGlass Lint/CDC、VCS 回归与 DC/Vivado `vsynth`，补齐真实 PPA（面积/频率/功耗）签核数据；
2. **Step 2 · 挂载 `verdi-bridge-offline` 打通波形闭环**：拷贝零依赖版 [verdi_bridge](verdi_bridge/README.zh-CN.md) 至内网，将 `vdebug` 技能接入真实 FSDB，遇到复杂协议故障时让 AI 直接查波形、对齐时钟沿并跳转驱动源码；
3. **Step 3 · 沉淀团队规范库并复制到下一颗业务 IP**：把团队自身的编码习惯与架构微模式偏好固化进 `CodingStyle` 与 `DesignPatterns`，将这套工作流复制到 SPI/DMA/NoC 等真实业务模块。

---

## 8. 高频讨论预案（Q&A Cheat Sheet）

- **Q1：本设计 12/16 拍延迟与 STM32 原厂 51/75 拍不同，软件驱动能兼容吗？**  
  完全兼容。RM0481 的软件编程模型严格基于事件驱动（轮询 `CCF`/`BUSY` 或中断/DMA 握手），不依赖硬编码固定周期数；128-bit 单轮核是有意做出的吞吐（约 4× 加速）与调度简化权衡。
- **Q2：为什么 RTL 严禁使用 SystemVerilog 而仅在 Testbench 允许？**  
  遵循团队混合工具链基线，确保任意老版本 ASIC/FPGA 综合器、SpyGlass 与形式验证工具无痛导入纯 IEEE 1364-2005 代码，同时在 `tb/` 中充分享受 SV 验证便利。
- **Q3：还没有跑出综合面积和主频，如何评估工程可信度？**  
  严格坚持“缺工具不造假”原则如实标注 `BLOCKED`；源码已完成单时钟域设计、零内部 CDC、`iverilog -g2005 -Wall` 零警告及 2,587+10 全绿回归，具备直接上内网集群跑 `vsynth` 的全部前提。
- **Q4：AI 写了这么多代码，如何保证不会因为风格差异或暗坑拖累后续维护？**  
  一方面通过 `DesignPatterns.md` 统一裁定编码结构（如统一 `_ff`、标准 `P5` W1C 优先级、`P3` 选通计数）；另一方面靠近 4 倍体量的独立对抗验证把并发竞争问题在签核前彻底暴露并固化进回归用例。
