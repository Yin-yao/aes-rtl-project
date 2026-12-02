# Testcase List: aes

## Bench

基于 32-bit AMBA AHB-Lite 总线与 `iverilog 12.0 + vvp`（及兼容 Synopsys VCS 的 `Makefile` 结构）的测试工程位于 `tb/aes/`。使用 `powershell -ExecutionPolicy Bypass -File .\run_all.ps1` 运行全部测试用例；RTL 文件列表：`tb/aes/script/rtl.f`。

## Testcases

| # | File | Module | Category | Description | Status |
|---|---|---|---|---|---|
| 1 | tb_reset_basic.sv | tb_reset_basic | Reset | 核对全部可读寄存器上电复位值，验证 `AES_CR.IPRST` 软件复位清除配置/密钥/IV/SUSPR/中断 | OK |
| 2 | tb_basic_ecb_cbc.sv | tb_basic_ecb_cbc | Basic | FIPS 197 AES-128 & AES-256 ECB 加解密、密钥派生及 CBC-128 双块加密与降序写密钥解密 | OK |
| 3 | tb_basic_ctr_swap.sv | tb_basic_ctr_swap | Basic | CTR-128 多块加解密及全部 4 种 `DATATYPE`（无交换/16b/8b/1b）数据交换验证 | OK |
| 4 | tb_basic_gcm_gmac.sv | tb_basic_gcm_gmac | Basic | GCM-128（AAD + 非对齐末块 `NPBLB=12` + 认证解密 Tag）及 GMAC-128（跳过 Payload + 长度块不交换） | OK |
| 5 | tb_basic_ccm.sv | tb_basic_ccm | Basic | CCM-128 RM0481 C.1 样例加密与解密（`NPBLB=12`、自动 `CTR0/CTR1`、Final 免写 `DINR`） | OK |
| 6 | tb_edge_suspend_saes.sv | tb_edge_suspend_saes | Edge | GCM Payload 中途 Suspend/插播高优 ECB/Resume 恢复核对 Tag，及 SAES 共享密钥加载 256-bit 加密 | OK |
| 7 | tb_edge_gcm256_empty.sv | tb_edge_gcm256_empty | Edge | AES-256 GCM（跳过 Header 零 AAD + 全 0/全 1 块）及 CTR 32-bit 计数器 `0xFFFFFFFF->0` 回绕 | OK |
| 8 | tb_backpressure_dma.sv | tb_backpressure_dma | Back-pressure | 双通道单次 DMA 配合慢速反压节流（`RATE=5`）、DMA 读完保持 `CCF=1`、切回软件写 `ICR` 清 `CCF` 及清 `EN` 撤销请求 | OK |
| 9 | tb_error_inject_ahb_reg.sv | tb_error_inject_ahb_reg | Error inject | AHB 非法访问 2 周期 ERROR、密钥乱序/SAES 错误 `KEIF`、`WRERRF`/`RDERRF`、中断联动、防篡改锁定 | OK |
| 10 | tb_stress_back2back.sv | tb_stress_back2back | Stress | 连续背靠背 64 块（> 1000 周期）CBC-128 加密→密钥派生→解密全量闭环压测 | OK |
