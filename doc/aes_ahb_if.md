# 模块文档：aes_ahb_if

## 1. 模块概述

`aes_ahb_if` 是 AES 硬件加速器的 32 位 AMBA AHB-Lite 从接口协议适配模块，负责将 AHB-Lite 地址相/数据相流水协议转换为对 `aes_regfile` 的同步单周期读写握手，并在检测到非 32-bit、突发或非对齐传输时抑制写/读操作并返回标准两周期 AHB `ERROR` 响应。

## 2. 参数

| 参数 | 默认值 | 合法范围 | 说明 |
|---|---|---|---|
| `AHB_ADDR_W` | `12` | `10–32` | AHB-Lite 从接口字节地址位宽 |

## 3. 端口

| 名称 | 方向 | 位宽 | 复位值 | 说明 |
|---|---|---|---|---|
| `aes_hclk` | input | 1 | — | AHB 总线时钟 |
| `rst_n` | input | 1 | — | 异步复位，低电平有效（同步释放） |
| `s_ahb_hsel` | input | 1 | — | AHB 从设备片选 |
| `s_ahb_haddr` | input | `AHB_ADDR_W` | — | AHB 字节地址 |
| `s_ahb_htrans` | input | 2 | — | AHB 传输类型 |
| `s_ahb_hwrite` | input | 1 | — | AHB 写使能（`1`=写，`0`=读） |
| `s_ahb_hsize` | input | 3 | — | AHB 传输位宽 |
| `s_ahb_hburst` | input | 3 | — | AHB 突发类型 |
| `s_ahb_hwdata` | input | 32 | — | AHB 写数据 |
| `s_ahb_hready` | input | 1 | — | AHB 总线就绪输入 |
| `m_ahb_hrdata` | output | 32 | `32'h0` | AHB 读数据 |
| `m_ahb_hreadyout` | output | 1 | `1'b1` | AHB 从设备就绪输出 |
| `m_ahb_hresp` | output | 1 | `1'b0` | AHB 响应（`0`=OKAY，`1`=ERROR） |
| `m_reg_wr_en` | output | 1 | `1'b0` | 寄存器单周期写使能 |
| `m_reg_rd_en` | output | 1 | `1'b0` | 寄存器单周期读使能 |
| `m_reg_addr` | output | `AHB_ADDR_W` | `'d0` | 寄存器字节偏移地址 |
| `m_reg_wdata` | output | 32 | `32'h0` | 寄存器 32-bit 写数据 |
| `s_reg_rdata` | input | 32 | — | 来自 `aes_regfile` 的读数据 |
| `s_reg_ready` | input | 1 | — | 来自 `aes_regfile` 的就绪信号 |

## 4. 接口协议

- **AHB-Lite 侧**：遵循 AMBA AHB-Lite 从接口规范。仅当 `s_ahb_hsel && s_ahb_hready` 且 `s_ahb_htrans[1]==1` 时接收新传输；仅支持 `HTRANS=NONSEQ(2'b10)`、`HSIZE=WORD(3'b010)`、`HBURST=SINGLE(3'b000)` 且 `HADDR[1:0]=2'b00` 的访问，其余活动传输均返回两周期 `ERROR`。
- **寄存器侧**：在数据相拉高 `m_reg_wr_en` 或 `m_reg_rd_en`；当 `s_reg_ready==0` 时拉低 `m_ahb_hreadyout` 插入等待周期直至就绪。

### 典型事务周期表（合法写 + 等待态读 + 非法访问 ERROR）

| 周期 | `s_ahb_hsel` | `s_ahb_htrans` | `s_ahb_hwrite` | `s_ahb_hsize` | `s_reg_ready` | `m_reg_wr_en` | `m_reg_rd_en` | `m_ahb_hreadyout` | `m_ahb_hresp` | 说明 |
|---|---|---|---|---|---|---|---|---|---|---|
| T1 | 1 | `NONSEQ` | 1 | `3'b010` | 1 | 0 | 0 | 1 | 0 | 合法写地址相 |
| T2 | 1 | `NONSEQ` | 0 | `3'b010` | 1 | 1 | 0 | 1 | 0 | 写数据相完成；同时采样合法读地址相 |
| T3 | 1 | `NONSEQ` | 0 | `3'b001` | 0 | 0 | 1 | 0 | 0 | 读数据相，`s_reg_ready=0` 插入等待周期 |
| T4 | 1 | `NONSEQ` | 0 | `3'b001` | 1 | 0 | 1 | 1 | 0 | 读完成，返回 `s_reg_rdata`；采样到非法 16-bit 读 |
| T5 | 0 | `IDLE` | 0 | `3'b010` | 1 | 0 | 0 | 0 | 1 | ERROR 第 1 拍（抑制寄存器访问） |
| T6 | 0 | `IDLE` | 0 | `3'b010` | 1 | 0 | 0 | 1 | 1 | ERROR 第 2 拍完成，恢复空闲 |

## 5. 复位行为

- **复位机制**：异步复位、同步释放（低电平有效 `rst_n`）。
- **复位状态**：状态机复位至 `ST_IDLE`，`m_ahb_hreadyout=1'b1`，`m_ahb_hresp=1'b0`，`m_reg_wr_en=1'b0`，`m_reg_rd_en=1'b0`，`m_reg_addr='d0`。

## 6. 时序特性

- **工作时钟域**：`aes_hclk` 单时钟域（无 CDC）。
- **延迟**：合法单次读写为 2 周期（地址相 1 拍 + 数据相 1 拍，含 `s_reg_ready=0` 等待状态时按实际等待拍数顺延）；ERROR 响应为地址相后 2 拍。
- **吞吐量**：流水线背靠背每拍 1 笔 32-bit 事务。

## 7. 功能描述

1. 对 AHB 总线的 `IDLE`/`BUSY` 传输保持就绪并返回 `OKAY`。
2. 对选中且活动的传输执行 32-bit、单次突发、4 字节对齐检查；任一不满足即屏蔽寄存器读写使能并发起两周期 `ERROR`。
3. 合法访问在数据相透传写数据或读数据，并将 `s_reg_ready` 映射为 `m_ahb_hreadyout` 阻塞信号。

## 8. 算法 / FSM

```mermaid
stateDiagram-v2
    [*] --> ST_IDLE
    ST_IDLE --> ST_DATA : 合法NONSEQ单次32位请求
    ST_IDLE --> ST_ERR1 : 非法活动请求
    ST_DATA --> ST_DATA : s_reg_ready=0 或 (就绪且下一合法请求)
    ST_DATA --> ST_ERR1 : s_reg_ready=1 且下一非法请求
    ST_DATA --> ST_IDLE : s_reg_ready=1 且无新请求
    ST_ERR1 --> ST_ERR2 : 下一拍
    ST_ERR2 --> ST_DATA : 下一合法请求
    ST_ERR2 --> ST_ERR1 : 下一非法请求
    ST_ERR2 --> ST_IDLE : 无新请求
```

## 10. 使用约束

- 输入信号须符合标准 AMBA AHB-Lite 主/从握手约定，数据相期间 `s_ahb_hwdata` 在 `m_ahb_hreadyout=0` 期间须保持稳定。

## 11. 例化模板

```verilog
aes_ahb_if #(
    .AHB_ADDR_W (12)
) u_aes_ahb_if (
    .aes_hclk        (aes_hclk),
    .rst_n           (rst_n),
    .s_ahb_hsel      (/* in */),
    .s_ahb_haddr     (/* [AHB_ADDR_W-1:0] in */),
    .s_ahb_htrans    (/* [1:0] in */),
    .s_ahb_hwrite    (/* in */),
    .s_ahb_hsize     (/* [2:0] in */),
    .s_ahb_hburst    (/* [2:0] in */),
    .s_ahb_hwdata    (/* [31:0] in */),
    .s_ahb_hready    (/* in */),
    .m_ahb_hrdata    (/* [31:0] out */),
    .m_ahb_hreadyout (/* out */),
    .m_ahb_hresp     (/* out */),
    .m_reg_wr_en     (/* out */),
    .m_reg_rd_en     (/* out */),
    .m_reg_addr      (/* [AHB_ADDR_W-1:0] out */),
    .m_reg_wdata     (/* [31:0] out */),
    .s_reg_rdata     (/* [31:0] in */),
    .s_reg_ready     (/* in */)
);
```
