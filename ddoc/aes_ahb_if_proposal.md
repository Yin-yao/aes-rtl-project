# 设计方案：aes_ahb_if

## Function Description

`aes_ahb_if` 实现 32 位 AMBA AHB-Lite 从接口协议适配器，在 `s_ahb_hsel` 选中且总线 `s_ahb_hready` 就绪时采样地址与控制相，校验访问合法性（仅允许 32-bit `HSIZE == 3'b010`、单次 `HBURST == 3'b000`、`HTRANS == 2'b10` NONSEQ 且 4 字节对齐 `HADDR[1:0] == 2'b00`）。合法请求转换为同步单周期寄存器读写脉冲并支持 `s_reg_ready` 等待周期插入；非法请求屏蔽内部读写使能并严格输出两周期 AHB `ERROR` 响应。

## Ports

| 端口名 | 方向 | 位宽 | 复位值 | 说明 |
|---|---|---|---|---|
| `aes_hclk` | input | 1 | — | AHB 总线时钟 |
| `rst_n` | input | 1 | — | 异步复位，低电平有效（同步释放） |
| `s_ahb_hsel` | input | 1 | — | AHB 从设备片选 |
| `s_ahb_haddr` | input | `AHB_ADDR_W` | — | AHB 字节地址 |
| `s_ahb_htrans` | input | 2 | — | AHB 传输类型 |
| `s_ahb_hwrite` | input | 1 | — | AHB 写使能 |
| `s_ahb_hsize` | input | 3 | — | AHB 传输位宽 |
| `s_ahb_hburst` | input | 3 | — | AHB 突发类型 |
| `s_ahb_hwdata` | input | 32 | — | AHB 写数据 |
| `s_ahb_hready` | input | 1 | — | AHB 总线输入就绪 |
| `m_ahb_hrdata` | output | 32 | `32'h0` | AHB 读数据 |
| `m_ahb_hreadyout` | output | 1 | `1'b1` | AHB 从设备就绪输出 |
| `m_ahb_hresp` | output | 1 | `1'b0` | AHB 响应（`0`=OKAY，`1`=ERROR） |
| `m_reg_wr_en` | output | 1 | `1'b0` | 寄存器单周期写使能 |
| `m_reg_rd_en` | output | 1 | `1'b0` | 寄存器单周期读使能 |
| `m_reg_addr` | output | `AHB_ADDR_W` | `'d0` | 对齐至数据相的寄存器字节地址 |
| `m_reg_wdata` | output | 32 | `32'h0` | 寄存器 32-bit 写数据 |
| `s_reg_rdata` | input | 32 | — | 来自 `aes_regfile` 的 32-bit 读数据 |
| `s_reg_ready` | input | 1 | — | 来自 `aes_regfile` 的就绪信号 |

## Parameters

| 参数名 | 默认值 | 合法范围 | 说明 |
|---|---|---|---|
| `AHB_ADDR_W` | `12` | `10–32` | AHB 字节地址位宽 |

## Architecture

### 数据通路与控制通路图

```mermaid
flowchart LR
    AHB_CTRL["AHB 地址/控制输入<br/>hsel/htrans/hsize/hburst/haddr/hwrite/hready"] --> CHK["合法性校验组合逻辑"]
    CHK --> FSM["协议 FSM (ahb_state_ff)"]
    FSM --> |"ST_DATA & write"| WR["m_reg_wr_en / m_reg_addr / m_reg_wdata"]
    FSM --> |"ST_DATA & read"| RD["m_reg_rd_en / m_reg_addr"]
    FSM --> |"ST_ERR1 / ST_ERR2"| RESP["m_ahb_hresp / m_ahb_hreadyout"]
    s_reg_rdata --> |"组合直通"| m_ahb_hrdata
    s_reg_ready --> RESP
```

### FSM 设计

- **状态列表（4 态，2-bit `localparam` 二进制编码，状态数少且译码规整）**：
  - `ST_IDLE` (`2'd0`)：复位默认态，空闲或上一笔完成且无新请求；`hreadyout=1`、`hresp=0`。
  - `ST_DATA` (`2'd1`)：合法访问的数据相，驱动 `m_reg_wr_en` 或 `m_reg_rd_en`，透传 `s_reg_ready` 至 `m_ahb_hreadyout`。
  - `ST_ERR1` (`2'd2`)：两周期 ERROR 响应第 1 拍，输出 `m_ahb_hresp=1`、`m_ahb_hreadyout=0`，抑制寄存器读写。
  - `ST_ERR2` (`2'd3`)：两周期 ERROR 响应第 2 拍，输出 `m_ahb_hresp=1`、`m_ahb_hreadyout=1`，允许采样流水下一地址相。
- **状态转移表**：

| 当前状态 | 条件 | 下一状态 | 输出行为 |
|---|---|---|---|
| `ST_IDLE` | 选中且活动传输合法 | `ST_DATA` | 锁存地址/读写方向 |
| `ST_IDLE` | 选中且活动传输非法 | `ST_ERR1` | 禁止寄存器访问，准备 ERROR |
| `ST_IDLE` | 未选中或 `IDLE`/`BUSY` | `ST_IDLE` | `hreadyout=1, hresp=0` |
| `ST_DATA` | `!s_reg_ready` | `ST_DATA` | 保持地址/控制，`hreadyout=0` |
| `ST_DATA` | `s_reg_ready` 且新地址合法 | `ST_DATA` | 锁存新地址/方向 |
| `ST_DATA` | `s_reg_ready` 且新地址非法 | `ST_ERR1` | 切入错误响应 |
| `ST_DATA` | `s_reg_ready` 且无新传输 | `ST_IDLE` | 返回空闲 |
| `ST_ERR1` | 无条件 | `ST_ERR2` | `hresp=1, hreadyout=0` |
| `ST_ERR2` | 新地址合法 | `ST_DATA` | `hresp=1, hreadyout=1`，接纳新请求 |
| `ST_ERR2` | 新地址非法 | `ST_ERR1` | `hresp=1, hreadyout=1`，接纳下一错误 |
| `ST_ERR2` | 无新传输 | `ST_IDLE` | `hresp=1, hreadyout=1` |
| `default` | 任意非法状态 | `ST_IDLE` | 安全恢复空闲 |

- **输出归属**：`m_ahb_hresp`、`m_reg_wr_en`、`m_reg_rd_en` 由状态与锁存标志组合输出（带 Mealy 就绪门控）；`m_ahb_hreadyout` 在 `ST_DATA` 受 `s_reg_ready` 组合门控以实现零额外拍等待。

### 存储清单

| 寄存器名 | 位宽 | 复位值 | 说明 |
|---|---|---|---|
| `ahb_state_ff` | 2 | `ST_IDLE` | AHB 协议状态机当前状态 |
| `req_addr_ff` | `AHB_ADDR_W` | `'d0` | 锁存的当前数据相字节地址 |
| `req_write_ff` | 1 | `1'b0` | 锁存的当前数据相读写方向（`1`=写，`0`=读） |

### 决策说明

- 将读请求脉冲 `m_reg_rd_en` 放在数据相（`ST_DATA`）而非地址相发出，使读写均在同一周期向 `aes_regfile` 发起访问且 `m_reg_addr` 与 `req_addr_ff` 严格对齐；当 `s_reg_ready=0` 插入等待周期时，由 `aes_regfile` 仅在 `s_reg_rd_en && m_reg_ready` 时推进读指针或触发 `RDERRF`，避免多拍等待期间重复计数。
- 命中设计模式：无复杂流控模式，采用 `CodingStyle §16` 标准 4 态 FSM 即可完整覆盖。

## Algorithm

1. 组合检测当前总线请求：`req_active = s_ahb_hsel && s_ahb_hready && (s_ahb_htrans[1] == 1'b1)`（仅 `NONSEQ` 和 `SEQ` 置位 `htrans[1]`；`IDLE`/`BUSY` 为 0）。
2. 合法性条件：`req_legal = (s_ahb_htrans == 2'b10) && (s_ahb_hsize == 3'b010) && (s_ahb_hburst == 3'b000) && (s_ahb_haddr[1:0] == 2'b00)`。
3. 当 `req_active && req_legal` 时，在 `ST_IDLE`/`ST_DATA(&& s_reg_ready)`/`ST_ERR2` 上升沿锁存 `s_ahb_haddr` 与 `s_ahb_hwrite` 并转入 `ST_DATA`；当 `req_active && !req_legal` 时转入 `ST_ERR1`。

## Timing

- **正常读写延迟**：1 个时钟周期地址相 + 1 个时钟周期数据相（无等待时 `s_reg_ready=1` 下每拍可连续完成 1 笔 32-bit 单次传输，吞吐率 1 笔/周期）。
- **等待状态**：若 `s_reg_ready=0`，数据相延长对应周期数。
- **错误响应**：2 个时钟周期（`ST_ERR1` + `ST_ERR2`）。

## Implementation Notes (vfill)

- 已完成纯 Verilog-2005 RTL 实现（`rtl/aes_ahb_if.v`），移除全部 `//@` 标记。
- 使用 `iverilog -g2005 -Wall -Wno-timescale` 检查零警告零错误通过；`tb/aes_ahb_if/aes_ahb_if_tb.sv` 实测 32-bit 单次读写、等待周期透传、以及非 32-bit/突发/非对齐访问两周期 `ERROR` 响应全部通过（`[FINISH] PASS`）。
