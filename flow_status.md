# Flow Status: aes

> 更新日期：2026-11-27

## 阶段状态表

| 阶段 | 状态 | 说明 |
|---|---|---|
| Phase 1 – 架构设计（Architecture） | ✓ DONE | `ddoc/aes_arch.md`、6 份 `ddoc/<module>_req.md`、`rtl/aes_top.v` |
| Phase 2 – 模块设计（Design） | ✓ DONE (6/6) | 6 份 `_proposal.md`、`doc/*.md` 与 RTL 骨架均已完成并批准 |
| Phase 3 – RTL 实现（Implementation） | ✓ DONE | 6/6 子模块已清除全部 `//@` 标记，通过 `iverilog -g2005 -Wall` 联编检查与 6/6 单元测试 `[FINISH] PASS` |
| Phase 4 – 逻辑综合（Synthesis） | ✗ BLOCKED (tool unavailable: vivado / dc_shell) | 本机未安装 `vivado` 与 `dc_shell`，未生成综合报告 |
| Phase 5 – IP 级测试（IP Testing） | ✓ DONE | 已构建 `tb/aes/` 32-bit AHB-Lite 测试平台与 10 条自检用例，`iverilog 12.0 + vvp` 实测 10/10 `[FINISH] PASS`（`issue/aes/run_summary.md`） |
| Phase 6 – 调试定位（Debug） | ✓ DONE | 回归 `Failed = 0`（初始 3 项脚本/期望值 `TC_BUG` 已定位修正并通过复测，零 `RTL_BUG`） |
| Phase 7 – 文档编写（Documentation） | ✓ DONE | 已生成完整 IP 集成手册 `doc/aes.md` |

## 工具可用性记录

- **可用工具（已授权）**：`iverilog` (12.0)、`vvp`、`gtkwave`、`git`、`node`
- **不可用工具**：`sg_shell`、`vlogan`/`vcs`、`vivado`、`dc_shell`、`verdi`、`verilator`、`yosys`、`make`、`mingw32-make`、有效 Python 解释器

## Next action

COMPLETED (Phase 4 Synthesis blocked due to missing Vivado/DC)
