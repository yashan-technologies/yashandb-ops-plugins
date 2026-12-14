# YashanDB Trace/AWR 报告格式解析指南

本文档详细说明 YashanDB (Oracle 兼容模式) 中 10046、10053、AWR 和 SQLAWR 报告的格式，AI 应能根据这些格式正确解析和诊断。

---

## 1. 10046 Trace (SQL Trace) 格式解析

### 1.1 报告结构

```
================================================================================
= 10046 Trace 文件结构
================================================================================

【头部信息】
Oracle Database 19c Trace Output (YashanDB 兼容)
Trace file: /path/to/tracefile.trc
Oracle Database 19c Enterprise Edition Release 19.0.0.0.0 - Production
...

【会话信息】
*** 2024-10-10T15:30:00.123456+08:00
*** SESSION ID:(123.45) 2024-10-10 15:30:00.456
*** CLIENT ID:(...)  ...
*** SERVICE NAME:(...) ...
*** MODULE NAME:(...) ...
*** ACTION NAME:(...) ...

【绑定变量信息】
===================== PARSING IN CURSOR #1 =====================
len=120
dep=0
uid=0
oct=3   ← 操作码: 3=SELECT, 6=INSERT, 7=DELETE
lid=0
lon=1
hv=123456789
...

【SQL语句】
SELECT * FROM orders WHERE customer_id = :v AND status = :v2
END OF STMT
```

### 1.2 关键字段解读

| 字段 | 含义 | 诊断要点 |
|:---|:---|:---|
| `len` | SQL 语句长度 | 过长可能需优化 |
| `oct` | 操作码类型 | 3=SELECT, 6=INSERT, 7=DELETE, 7=UPDATE |
| `lid` | 解析用户 ID | 0=sys, 其他=普通用户 |
| `lon` | 是否开启绑定变量 | 1=是, 0=否 |
| `hv` | SQL 哈希值 | 用于匹配 V$SQL |
| `ad` | SQL 地址 | 用于匹配 V$SQL |

### 1.3 等待事件解析

```
WAIT #1: nam='db file sequential read' ela= 1234 file#=5 block#=456789 blocks=1 obj#=12345 tim=1234567890
WAIT #1: nam='db file scattered read' ela= 5678 file#=3 block#=100 blocks=20 obj#=54321 tim=1234567891
WAIT #1: nam='log file sync' ela= 90 file#=0 block#=0 blocks=0 tim=1234567892
```

**字段解析**:
- `nam` = 等待事件名称
- `ela` = 等待时间（微秒）
- `file#` = 数据文件号
- `block#` = 数据块号
- `blocks` = 读取块数
- `obj#` = 对象 ID（可通过 DBA_OBJECTS 查找）
- `tim` = 时间戳（微秒）

### 1.4 等待事件诊断速查

| 等待事件 | 含义 | 根因分析 | 优化方向 |
|:---|:---|:---|:---|
| `db file sequential read` | 单块读取（索引） | 索引扫描或回表 | 检查索引效率、覆盖索引 |
| `db file scattered read` | 多块读取（全表扫描） | 全表扫描 | 创建索引、统计信息 |
| `db file parallel read` | 并行读取 | 大表扫描 | 考虑分区、并行度 |
| `log file sync` | 日志同步等待 | 频繁提交 | 批量提交、减少 COMMIT |
| `log file parallel write` | 日志写入 | I/O 瓶颈 | 高速存储、日志归档 |
| `enq: TX - row lock` | 行锁争用 | 并发更新同一行 | 业务错峰、减少锁范围 |
| `enq: TM - index` | 索引锁 | DDL 操作 | 避免高峰期 DDL |
| `library cache pin` | 库缓存钉住 | 硬解析争用 | 绑定变量、共享池调优 |
| `buffer busy waits` | 缓冲区忙等待 | 热点块争用 | 减少并发、分区 |
| `direct path read` | 直接路径读 | 排序/临时表扫描 | 增加 PGA、SORT_AREA_SIZE |

### 1.5 硬解析/软解析判断

```
===================== PARSE #1 =====================
SELECT * FROM orders WHERE customer_id = :v
...
XCTMC rls=0, incl=0

===================== EXEC #1 =====================
...
===================== FETCH #1 =====================
...
===================== CLOSE #1 =====================
```

**解析类型判断**:
- `PARSE #N` 只有一条 → 硬解析（第一次）
- 后续执行复用 → 软解析（跳过 PARSE）
- 检查 `PARSING IN CURSOR` 中的 `lon` 字段

### 1.6 10046 诊断流程

```
1. 定位高等待事件
   └─ 找出ela最大的WAIT记录

2. 关联对象
   └─ 根据obj#查找对象名: SELECT * FROM DBA_OBJECTS WHERE OBJECT_ID = :obj#;

3. 分析根因
   ├─ db file sequential/scattered read → 检查索引/全表扫描
   ├─ log file sync → 检查提交频率
   └─ TX row lock → 检查并发控制

4. 生成建议
   └─ 根据等待事件类型给出优化方案
```

---

## 2. 10053 Trace (Optimizer Trace) 格式解析

### 2.1 报告结构

```
================================================================================
= 10053 Trace 文件结构
================================================================================

*** 2024-10-10T15:30:00.123456+08:00
*** SERVICE NAME:(SYS$USERS)  CLIENT ID:(...)  ...
*** MODULE NAME:(SQL*Plus)  ACTION NAME:(...)

======================================
BEGIN SQL Statement Parsing
======================================
...
======================================
SQL PARSING: SQL_ID = abc123def456
======================================
...
```

### 2.2 代价模型参数

```
======================================
Cost Model: CBO (Cost-Based Optimizer)
======================================
...
  mysql_buffer = 10485760          -- Buffer Cache 大小
  mysql_blocks = 1280              -- Buffer Cache 块数
  cpu_costing_model = enabled      -- CPU 代价模型
  io_costing_model = enabled       -- I/O 代价模型
  ...
```

### 2.3 统计信息使用

```
------------------------------------
Parsing Schema: [SCOTT]
------------------------------------

************* Table Reference Context *************
...
-------------
Table: ORDERS
  Alias: O
  Database: SCOTT
 Owner: SCOTT
 Table: ORDERS
  Type: TABLE
  Rows(卡片性): 1000000
  Blocks: 15000
  Avg Row Len: 120
  ...
```

**关键字段**:
- `Rows(卡片性)` = 预估行数（基数）
- `Blocks` = 表块数
- `Avg Row Len` = 平均行长度

### 2.4 访问路径评估

```
-------------------------------------
Access Path: Table Scan
-------------------------------------
  Table: ORDERS
  Cost:  1500.00
  Resp:  1500.00
  Degree: 1
  *** 原因: 没有可用索引

-------------------------------------
Access Path: Index Scan
-------------------------------------
  Index: IDX_ORDERS_CUST
  Cost:  200.00
  Resp:  200.00
  Degree: 1
  Selectivity: 0.01 (1%)
```

### 2.5 连接顺序评估

```
====================================
Join Order[1]: ORDERS O, CUSTOMERS C
====================================

-------------------------------------
Nested Loop Join
-------------------------------------
  Cost:  500.00
  Cost:  500.00
  (inner table: CUSTOMERS)
  (outer table: ORDERS)

-------------------------------------
Hash Join
-------------------------------------
  Cost:  300.00
  Cost:  300.00
  (build input: CUSTOMERS)

*** 选择 Hash Join（代价最小）
```

### 2.6 10053 诊断要点

| 部分 | 关键信息 | 诊断问题 |
|:---|:---|:---|
| 统计信息 | Rows(卡片性) | 基数估算是否准确 |
| 访问路径 | Cost 值 | 是否选择最优路径 |
| 连接顺序 | Join Order | 小表是否先驱动 |
| 代价模型 | cpu_costing/io_costing | 参数是否合理 |

---

## 3. AWR 报告格式解析

### 3.1 报告结构

```
================================================================================
= AWR 报告结构
================================================================================

=============================================================
WORKLOAD REPOSITORY report for
DB Name         DB Id    Instance     Inst Num Option     Partition
------------ ----------- ------------ -------- ------------ ----------
YASHANDB       1234567890 yashandb              1           NO

Host Name        Platform             CPUs Cores Sockets
---------------- ------------------------ ---- ----- -------
db-server        Linux x86 64-bit        16    16       2

Snapshot       Id         Snap Time      Sessions Cursors/Session
----------- ---------- ------------------ ------- ---------------
Begin Snap: 12345  10-Oct-24 10:00:00       150    12.3
End Snap:   12346  10-Oct-24 11:00:00       155    13.1
Elapsed:                              60.00 (mins)
DB Time:                              125.00 (mins)
```

### 3.2 负载概览

```
=============================================================
Instance Efficiency Percentages (Target 100%)
=============================================================
Buffer Nowait %:   99.50   Redo NoWait %:  99.99
Buffer  Hit  %:   98.25   In-memory Sort %: 99.87
Library Hit   %:   95.30   Soft Parse %:   98.50
Execute to Parse %: 85.00  Latch Hit %:   99.90
Parse CPU to Parse Elapsd %:  90.00  % Non-Parse CPU: 95.00
```

**指标解读**:
| 指标 | 健康值 | 问题信号 |
|:---|:---:|:---|
| Buffer Nowait % | > 99% | 低值表示缓冲区争用 |
| Buffer Hit % | > 95% | 低值需增加 Buffer Cache |
| Library Hit % | > 95% | 低值需调优共享池 |
| Soft Parse % | > 85% | 低值表示硬解析过多 |
| Execute to Parse | > 50% | 低值表示频繁解析 |

### 3.3 Top SQL 列表

```
=============================================================
Top 10 Foreground Events by Total Wait Time
=============================================================
Event                                Waits    Total Wait(s)  Wait%
----------------------------------- ------ --------------- ------
db file sequential read              5,234          1,234    45.2%
log file sync                          890            567    20.8%
db file scattered read                  456            234     8.6%
enq: TX - row lock contention            89            123     4.5%
```

```
=============================================================
SQL ordered by Elapsed Time
============================================================
SQL Id          Duration(s)  Executions   Exec/min  %Total
--------------- ------------ ----------- ---------- ------
abc123def456           234.56           10        1.0   35.2%
def456ghi789            89.12           50        5.0   13.4%

-----------------------------------------------------------------------
SQL abc123def456 (Parent Cursor: abc123def456)
SQL Module: JDBC
SQL Text: SELECT * FROM orders WHERE customer_id = :1...

-----------------------------------------------------------------------
SQL Id: abc123def456
SQL Hash: 0x12345678
```

**关键指标**:
| 指标 | 含义 | 关注点 |
|:---|:---|:---|
| Elapsed Time | 总执行时间 | Top SQL 需优先优化 |
| Executions | 执行次数 | 高频 SQL 影响大 |
| %Total | 占 DB Time 比例 | > 5% 需重点关注 |
| Exec/min | 每分钟执行次数 | 高频需优化效率 |

### 3.4 段统计信息

```
=============================================================
Segments by Logical Reads
============================================================
Owner        Tablespace    Object Name      Subobject  Obj. Type  Logical Reads
----------- ------------- --------------- ---------- ------- ------------
SCOTT        USERS         ORDERS                        TABLE       5,234,567
SCOTT        USERS         SYS_C001234                   INDEX       1,234,567
```

### 3.5 AWR 诊断流程

```
1. 检查负载概览
   └─ Instance Efficiency 指标是否达标

2. 定位 Top 等待事件
   └─ 识别系统级瓶颈

3. 查找 Top SQL
   ├─ 按 Elapsed Time: 高耗时 SQL
   ├─ 按 Buffer Gets: 高逻辑读 SQL
   └─ 按 Disk Reads: 高物理读 SQL

4. 关联段统计
   └─ 定位热点表/索引

5. 生成优化建议
   └─ 针对 Top SQL 给出方案
```

---

## 4. SQLAWR 报告格式解析

### 4.1 报告结构

```
================================================================================
= SQLAWR 报告结构 (SQL Workload Analysis Report)
================================================================================

=============================================================
SQL ID: abc123def456
SQL Hash: 0x1234567890abcdef
=============================================================

SQL Statistics
--------------
                    Elapsed Time     CPU Time    I/O Time
                    --------------- ----------- -----------
Total:                    234.56s      198.34s      56.78s
Average:                    2.35s        1.98s       0.57s
Min:                        0.12s        0.10s       0.02s
Max:                       45.67s       38.90s      12.34s
Std Dev:                    8.90s        7.65s       3.21s

Buffer Gets         Disk Reads      Rows Processed     Executions
------------       ------------    ---------------   -----------
Total:         12,345,678         1,234,567          1,000,000           100
Average:            12,346              1,235              1,000            1
% of Total:             8.5%              6.2%
```

### 4.2 SQL 执行统计

```
=============================================================
Execution Plan History
=============================================================
Plan Hash  |  Timestamp   | Cost | Rows(Est)| Rows(Act) | Elapsed(s)
---------- | ------------ | ---- | -------- | --------- | ----------
0x12345678 | 2024-10-10   |  500 |   10,000 |   15,000  |     1.23
0x12345678 | 2024-10-09   |  500 |   10,000 |   12,000  |     0.98
0x12345678 | 2024-10-08   |  500 |   10,000 |   11,000  |     0.89

=============================================================
Buffer Gets by Plan Line
=============================================================
Id | Operation                      | A-Rows | A-Time   | Buffers
---|--------------------------------|--------|----------|----------
 0 | SELECT STATEMENT                |  15000 | 1.23s    |    12000
 1 |   HASH JOIN                    |  15000 | 0.89s    |    11000
 2 |     TABLE ACCESS FULL ORDERS   | 100000 | 0.45s    |    10000
 3 |     TABLE ACCESS FULL CUST     |  15000 | 0.23s    |     5000
```

### 4.3 关键指标解读

| 指标 | 含义 | 诊断要点 |
|:---|:---|:---|
| Elapsed Time (Avg) | 平均执行时间 | > 1s 需关注 |
| Elapsed Time (Max) | 最大执行时间 | 波动大需分析 |
| Buffer Gets (Avg) | 平均逻辑读 | 高值需优化访问路径 |
| Disk Reads (Avg) | 平均物理读 | 高值需检查缓存效率 |
| Rows Processed | 处理行数 | 与预估偏差大需检查统计 |

### 4.4 性能趋势分析

```
=============================================================
Performance Trend Analysis
=============================================================

Time Period        | Avg Elapsed(s) | Avg Buffers | Rows/Exec
------------------ | -------------- | ----------- | ---------
2024-10-10 00:00   |      2.35      |    12,346  |     1,000
2024-10-09 00:00   |      1.98      |    11,234  |     1,000
2024-10-08 00:00   |      0.89      |    10,567  |     1,000

⚠️  性能下降警告:
  - 执行时间增长: 164% (0.89s → 2.35s)
  - Buffer Gets 增长: 17% (10,567 → 12,346)
  
可能原因:
  1. 数据量增长导致统计信息陈旧
  2. 执行计划退化
  3. 系统负载增加
```

### 4.5 SQLAWR 诊断流程

```
1. 整体评估
   └─ Elapsed Time、Buffer Gets、Disk Reads 是否异常

2. 执行计划历史
   ├─ Plan Hash 是否变化
   └─ Cost/行数偏差是否增大

3. 趋势分析
   ├─ 性能是否持续下降
   └─ 与数据量变化是否相关

4. 关联分析
   ├─ 与 AWR Top SQL 交叉验证
   └─ 检查对象统计信息

5. 根因定位
   ├─ 统计信息陈旧 → GATHER STATISTICS
   ├─ 执行计划退化 → 考虑 SQL Profile/Outline
   └─ 访问路径问题 → 索引/Hint 优化
```

---

## 5. 快速诊断对照表

### 5.1 根据报告类型选择分析入口

| 用户提供的材料 | 分析重点 | 关注指标 |
|:---|:---|:---|
| 10046 Trace | 等待事件、解析次数 | nam, ela, PARSE |
| 10053 Trace | 代价模型、统计信息 | Cost, Rows, Join Order |
| AWR 报告 | 系统瓶颈、Top SQL | DB Time, Wait Events |
| SQLAWR 报告 | SQL 性能趋势 | Elapsed Time, Buffer Gets |

### 5.2 问题症状速查

| 症状 | 可能原因 | 建议报告 |
|:---|:---|:---|
| 执行时间突然变长 | 统计信息陈旧、执行计划退化 | SQLAWR 趋势分析 |
| 高物理读 | 全表扫描、缓存不足 | AWR + 10046 |
| 高逻辑读 | 访问路径差、缺少索引 | 10053 + 执行计划 |
| 硬解析频繁 | 未使用绑定变量 | 10046 PARSE 次数 |
| 等待事件异常 | 系统资源瓶颈 | AWR Top Events |

### 5.3 优化优先级

```
🔴 P0 (立即处理)
└─ %Total > 10% 或 Avg Elapsed > 10s

🟠 P1 (本周处理)
├─ %Total 5-10% 或 Avg Elapsed 1-10s
└─ Buffer Gets 增长 > 50%

🟡 P2 (计划处理)
├─ %Total 1-5%
└─ 趋势分析显示性能下降

🟢 P3 (观察)
└─ 其他情况
```

---

## 6. 示例解读

### 6.1 10046 示例

```
WAIT #2: nam='db file sequential read' ela= 5000 file#=4 block#=12345 blocks=1 obj#=54321 tim=1234567890
WAIT #2: nam='db file scattered read' ela= 15000 file#=4 block#=20000 blocks=50 obj#=54322 tim=1234567891
```

**诊断**:
- obj#=54321: 单块读 5ms → 可能是索引扫描
- obj#=54322: 多块读 15ms，50块 → 全表扫描

### 6.2 10053 示例

```
Access Path: Index Scan
  Index: IDX_ORDERS_CUST
  Cost:  200.00
  Selectivity: 0.01 (1%)

Access Path: Table Scan
  Cost:  1500.00

*** 最终选择: Index Scan (成本更低)
```

**诊断**: 优化器正确选择了索引扫描

### 6.3 AWR 示例

```
Top 10 Foreground Events
Event                                Waits    Total Wait(s)
----------------------------------- ------ ---------------
db file sequential read              50,000          25,000
log file sync                         5,000          10,000
```

**诊断**: I/O 瓶颈，db file sequential read 占比最高

### 6.4 SQLAWR 示例

```
Performance Trend:
  2024-10-08: Avg 0.89s, Buffers 10,567
  2024-10-09: Avg 1.98s, Buffers 11,234
  2024-10-10: Avg 2.35s, Buffers 12,346

⚠️ 性能下降 164%
```

**诊断**: 性能持续下降，建议检查统计信息和数据量变化

---

## 7. 重要声明

```
═══════════════════════════════════════════════════════════════════════════
                              ⚠️  报告解读说明
═══════════════════════════════════════════════════════════════════════════
1. 以上解析基于 Oracle 兼容模式的 YashanDB
2. 字段名称和含义与 Oracle 基本一致
3. 如遇 YashanDB 特有格式，请参考官方文档
4. 所有优化建议仅供参考，请在测试环境验证后由人工执行
═══════════════════════════════════════════════════════════════════════════
```
