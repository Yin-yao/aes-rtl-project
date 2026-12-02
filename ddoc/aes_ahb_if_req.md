# 子模块需求：aes_ahb_if

## 1. 模块概述

`aes_ahb_if` 为 AES 硬件加速器的 AMBA AHB-Lite 32 位从接口协议适配模块，负责将 AHB-Lite 地址相/数据相流水协议转换为同步单周期寄存器读写握手，并强制执行 RM0481 第 39.2 / 39.8 节规定的“仅允许 32 位单次访问”安全约束。

## 2. 参数

| 参数名 | 默认值 | 合法范围 | 说明 |
|---|---|---|---|
| `AHB_ADDR_W` | `12` | `10–32` | AHB 字节地址位宽 |

## 3. 端口列表

| 端口名 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `aes_hclk` | input | 1 | AHB 总线时钟 |
| `rst_n` | input | 1 | 异步复位，低电平有效（同步释放） |
| `s_ahb_hsel` | input | 1 | AHB 从设备片选 |
| `s_ahb_haddr` | input | `AHB_ADDR_W` | AHB 字节地址 |
| `s_ahb_htrans` | input | 2 | AHB 传输类型（`2'b00` IDLE, `2'b01` BUSY, `2'b10` NONSEQ, `2'b11` SEQ） |
| `s_ahb_hwrite` | input | 1 | AHB 写使能（`1`=写，`0`=读） |
| `s_ahb_hsize` | input | 3 | AHB 传输位宽（`3'b010` 为 32-bit 字） |
| `s_ahb_hburst` | input | 3 | AHB 突发类型（`3'b000` 为 SINGLE 单次访问） |
| `s_ahb_hwdata` | input | 32 | AHB 写数据（数据相有效） |
| `s_ahb_hready` | input | 1 | AHB 总线输入就绪指示 |
| `m_ahb_hrdata` | output | 32 | AHB 读数据 |
| `m_ahb_hreadyout` | output | 1 | AHB 从设备就绪输出（低电平插入等待状态） |
| `m_ahb_hresp` | output | 1 | AHB 响应（`0`=OKAY，`1`=ERROR） |
| `m_reg_wr_en` | output | 1 | 寄存器单周期写使能（数据相有效） |
| `m_reg_rd_en` | output | 1 | 寄存器单周期读使能 |
| `m_reg_addr` | output | `AHB_ADDR_W` | 对齐至寄存器访问相的字节偏移地址 |
| `m_reg_wdata` | output | 32 | 寄存器 32-bit 写数据 |
| `s_reg_rdata` | input | 32 | 来自 `aes_regfile` 的 32-bit 读数据 |
| `s_reg_ready` | input | 1 | 来自 `aes_regfile` 的就绪信号（拉低插入等待周期） |

## 4. 接口协议

- **AHB-Lite 采样**：仅当 `s_ahb_hsel && s_ahb_hready && (s_ahb_htrans[1] == 1'b1)` 时采样一笔新的 AHB 传输请求进入数据相。
- **合法传输判定**：合法传输须同时满足 `s_ahb_htrans == 2'b10`（NONSEQ）、`s_ahb_hsize == 3'b010`（32-bit）、`s_ahb_hburst == 3'b000`（SINGLE）且地址低 2 位 `s_ahb_haddr[1:0] == 2'b00`（4 字节对齐）。
- **错误响应**：非法访问不触发 `m_reg_wr_en`/`m_reg_rd_en`，并严格执行标准 AMBA AHB-Lite 两周期 ERROR 响应（第 1 拍 `m_ahb_hresp=1, m_ahb_hreadyout=0`；第 2 拍 `m_ahb_hresp=1, m_ahb_hreadyout=1`）。
- **等待状态传递**：在合法寄存器访问的数据相期间，若 `s_reg_ready == 1'b0`，则拉低 `m_ahb_hreadyout` 直至 `s_reg_ready` 恢复高电平。

<!-- functional-spec: hand-owned below this line -->

## Functional Description

1. 监听 AMBA AHB-Lite 总线传输，在 `s_ahb_hsel` 选中且 `s_ahb_hready` 为高时捕获地址与控制信号。
2. 对 `IDLE`（`2'b00`）和 `BUSY`（`2'b01`）传输返回单周期 `OKAY`（`m_ahb_hresp=0, m_ahb_hreadyout=1`），不触发内部寄存器读写。
3. 严格检查非 `IDLE`/`BUSY` 传输的合法性：若出现非 32-bit 传输（`s_ahb_hsize != 3'b010`）、突发传输（`s_ahb_hburst != 3'b000` 或 `s_ahb_htrans == 2'b11` SEQ）或非 4 字节对齐地址（`s_ahb_haddr[1:0] != 2'b00`），必须抑制内部寄存器读写使能（确保不破坏或误触发寄存器及副作用），并在数据相发出标准两周期 AHB `ERROR` 响应。
4. 对于合法的 32-bit 单次写传输，锁存地址并在数据相将 `m_reg_wr_en` 置高、`m_reg_addr` 与 `m_reg_wdata` 送往 `aes_regfile`，待 `s_reg_ready` 为高时完成写传输。
5. 对于合法的 32-bit 单次读传输，在数据相驱动 `m_reg_rd_en` 与 `m_reg_addr`（或提前在地址相向 `aes_regfile` 发起读请求并在数据相锁存/直通 `s_reg_rdata`），确保读副作用（如 `AES_DOUTR` 读计数递增或 `RDERRF` 检测）每笔合法读仅触发一次，即使插入了 `s_reg_ready=0` 等待周期也不会重复计数。
6. 当 `s_reg_ready` 拉低时，拉低 `m_ahb_hreadyout` 阻塞总线直至就绪。
