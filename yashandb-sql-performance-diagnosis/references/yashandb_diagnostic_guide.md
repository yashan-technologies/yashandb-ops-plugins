# YashanDB SQL诊断指南

本文档是 YashanDB SQL 诊断的工作流程指南，包含诊断要点、常见问题和报告模板。

---

## 目录

1. [工作流程与诊断要点](#1-工作流程与诊断要点) - 分场景诊断入口
2. [常见性能问题速查](#2-常见性能问题速查) - 快速问题识别
3. [等待事件分析](#3-等待事件分析) - 等待事件详解
4. [根因分析矩阵](#4-根因分析矩阵) - 问题类型与优化方向对照
5. [SQL诊断报告模板](#5-sql诊断报告模板) - 标准诊断报告格式
6. [重要声明](#6-重要声明) - 使用规范与免责说明

---

## 1. 工作流程与诊断要点

### 1.1 分场景诊断要点

根据用户提供的材料类型，选择诊断入口：

| 材料类型 | 诊断入口 |
|:---|:---|
| 仅有SQL文本 | 执行计划分析 + 统计信息检查 |
| SQL + 执行计划 | 执行计划算子详解 + 基数估算偏差分析 |
| SQL + 10046 Trace | Trace/AWR格式解析 - 第1节 |
| SQL + 10053 Trace | Trace/AWR格式解析 - 第2节 |
| SQL + AWR报告 | Trace/AWR格式解析 - 第3节 |
| SQL + SQLAWR报告 | Trace/AWR格式解析 - 第4节 |

### 1.2 诊断关键指标

| 诊断维度 | 参考文档 |
|:---|:---|
| 执行计划分析 | `execution_plan_operators.md` |
| 等待事件解读 | `oracle_compatibility_ref.md` 第3节 或本文第3节 |
| 统计信息分析 | `yashandb_optimization_guide.md` 第5节 |
| SQL优化建议 | `yashandb_optimization_guide.md` |

### 1.3 诊断报告结构

每次诊断完成后，按以下结构输出报告:

1. **封面信息**: 诊断时间、SQL ID、执行统计
2. **执行计划分析**: 访问路径、连接方式、排序操作
3. **问题识别**: 按严重程度列出发现的问题
4. **根因分析**: 基于证据的根因推导
5. **优化建议**: 按优先级给出具体方案
6. **验证方法**: 如何验证优化效果

**问题严重程度标记**:
- 🔴 **严重**: 直接影响性能，需立即优化
- 🟠 **警告**: 潜在风险，建议优化
- 🟡 **注意**: 可优化项，根据场景决定
- 🟢 **正常**: 无问题或已优化

---

## 2. 常见性能问题速查

### 2.1 快速问题识别

| 问题类型 | 识别信号 | 参考文档 |
|:---|:---|:---|
| 全表扫描 | TABLE ACCESS FULL (大表) | execution_plan_operators.md |
| 索引未使用 | 有索引但执行计划无INDEX | execution_plan_operators.md |
| NL驱动表大 | NESTED LOOPS + 外层Rows大 | execution_plan_operators.md |
| Hash溢出 | HASH JOIN + TEMP | execution_plan_operators.md |
| 排序开销大 | SORT ORDER BY | execution_plan_operators.md |
| 硬解析过多 | PARSE_CALLS > EXECUTIONS | oracle_compatibility_ref.md |
| 统计信息陈旧 | LAST_ANALYZED > 7天 | oracle_compatibility_ref.md |
| 锁争用 | enq: TX - row lock | oracle_compatibility_ref.md |

### 2.2 优化方向速查

| 问题 | 优化方向 |
|:---|:---|
| 全表扫描 | 创建索引、统计信息 |
| 索引回表多 | 覆盖索引 |
| NL驱动表大 | 改用HASH JOIN、调整驱动顺序 |
| 硬解析多 | 绑定变量 |
| 统计信息陈旧 | DBMS_STATS.GATHER_*_STATS |

### 2.3 统计信息检查阈值

| 检查项 | 阈值 | 问题表现 |
|:---|:---:|:---|
| 统计信息陈旧 | > 7天 | `LAST_ANALYZED` 过期 |
| 统计信息缺失 | NULL | 表/列统计为空 |
| 预估行数偏差 | > 10x | 基数统计不准 |
| 直方图缺失 | 高频列无直方图 | 数据分布倾斜时偏差大 |

### 2.4 统计信息异常排查与解决方案

#### 异常类型识别

| 异常类型 | 特征 | 可能原因 | 排查SQL |
|:---|:---|:---|:---|
| NUM_ROWS = 0 | 表有数据但统计为0 | 统计信息未采集 | `SELECT COUNT(*) FROM table_name` |
| NUM_ROWS = NULL | 完全无统计信息 | 从未采集过统计 | 同上 + 检查LAST_ANALYZED |
| 分区表 NUM_ROWS = 0 | 分区表统计为空 | 分区级统计未采集 | `SELECT COUNT(*) FROM table_name PARTITION (...)` |
| 物化视图 NULL | MV统计缺失 | MV未刷新 | `SELECT COUNT(*) FROM MV_NAME` |

#### 排查步骤

```sql
-- Step 1: 确认表是否有实际数据
SELECT OWNER, TABLE_NAME, NUM_ROWS, LAST_ANALYZED
FROM DBA_TABLES 
WHERE OWNER = 'ARCHER' 
  AND TABLE_NAME IN ('ORDERS', 'ORDER_ITEMS', 'PRODUCTS');

-- Step 2: 实际行数对比
SELECT 'ORDERS' AS TABLE_NAME, COUNT(*) AS ACTUAL_ROWS FROM ORDERS
UNION ALL
SELECT 'ORDER_ITEMS', COUNT(*) FROM ORDER_ITEMS
UNION ALL
SELECT 'PRODUCTS', COUNT(*) FROM PRODUCTS;

-- Step 3: 检查分区统计 (如果是分区表)
SELECT PARTITION_NAME, NUM_ROWS, HIGH_VALUE
FROM DBA_TAB_PARTITIONS
WHERE TABLE_OWNER = 'ARCHER' 
  AND TABLE_NAME = 'ORDERS_PARTITIONED'
ORDER BY PARTITION_POSITION;

-- Step 4: 检查物化视图刷新状态
SELECT OWNER, MVIEW_NAME, REFRESH_MODE, REFRESH_STATUS, LAST_REFRESH_TYPE
FROM DBA_MVIEWS
WHERE OWNER = 'ARCHER';
```

#### 解决方案

**方案1: 普通表统计信息采集**
```sql
-- 采集单表统计
EXEC DBMS_STATS.GATHER_TABLE_STATS(
    ownname          => 'ARCHER',
    tabname          => 'ORDERS',
    estimate_percent  => DBMS_STATS.AUTO_SAMPLE_SIZE,
    method_opt       => 'FOR ALL COLUMNS SIZE AUTO',
    degree           => DBMS_STATS.AUTO_DEGREE,
    cascade          => TRUE
);

-- 采集整个Schema统计 (推荐)
EXEC DBMS_STATS.GATHER_SCHEMA_STATS(
    ownname          => 'ARCHER',
    estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
    degree           => DBMS_STATS.AUTO_DEGREE,
    cascade          => TRUE
);
```

**方案2: 分区表统计信息采集**
```sql
-- 采集表级统计 (包含分区聚合)
EXEC DBMS_STATS.GATHER_TABLE_STATS(
    ownname          => 'ARCHER',
    tabname          => 'ORDERS_PARTITIONED',
    estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
    granularity      => 'AUTO',  -- 自动采集表级和分区级
    cascade          => TRUE
);

-- 仅采集分区级统计
EXEC DBMS_STATS.GATHER_PARTITION_STATS(
    ownname      => 'ARCHER',
    tabname      => 'ORDERS_PARTITIONED',
    partname     => 'P2024_01'  -- 指定分区名
);
```

**方案3: 物化视图统计信息采集**
```sql
-- Step 1: 确认MV是否有数据
SELECT COUNT(*) FROM MV_ORDER_SUMMARY;

-- Step 2: 刷新物化视图 (如果需要)
EXEC DBMS_MVIEW.REFRESH('ARCHER', 'MV_ORDER_SUMMARY', 'C');

-- Step 3: 采集物化视图统计
EXEC DBMS_STATS.GATHER_TABLE_STATS(
    ownname          => 'ARCHER',
    tabname          => 'MV_ORDER_SUMMARY',
    estimate_percent => 100,  -- 物化视图建议100%采样
    cascade          => TRUE
);
```

**方案4: 排除异常 (空表无需统计)**
```sql
-- 如果确认表确实为空，可以锁定统计防止自动采集
EXEC DBMS_STATS.LOCK_TABLE_STATS('ARCHER', 'ORDERS');

-- 或删除统计信息 (针对从未使用过的空表)
EXEC DBMS_STATS.DELETE_TABLE_STATS('ARCHER', 'ORDERS');

-- 或者使用STALE_STATS筛选需要采集的表
SELECT TABLE_NAME, NUM_ROWS, STALE_STATS
FROM USER_TAB_STATISTICS
WHERE STALE_STATS = 'YES';
```

#### 统计信息异常诊断流程图

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                    统计信息异常诊断流程                                     │
└─────────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
                    ┌───────────────────────────────┐
                    │  检查 NUM_ROWS                │
                    └───────────────────────────────┘
                                    │
                ┌───────────────────┴───────────────────┐
                ▼                                       ▼
        ┌───────────────┐                       ┌───────────────┐
        │ NUM_ROWS = 0 │                       │ NUM_ROWS > 0  │
        │ 或 = NULL     │                       │ 但偏差大      │
        └───────────────┘                       └───────────────┘
                │                                       │
                ▼                                       ▼
        ┌───────────────┐                       ┌───────────────┐
        │ 实际有数据?   │                       │ 检查直方图    │
        │ COUNT(*) > 0  │                       │ 数据分布倾斜  │
        └───────────────┘                       └───────────────┘
                │                                       │
        ┌───────┴───────┐                               ▼
        ▼               ▼                       ┌───────────────┐
   ┌─────────┐    ┌─────────┐              重新采集含直方图    │
   │ 是      │    │ 否(空表) │              for columns size skewed │
   └─────────┘    └─────────┘              │
        │               │                  ▼
        ▼               ▼           ┌───────────────┐
   ┌─────────────┐  ┌───────────┐     │ 检查CBO参数   │
   │采集统计信息 │  │确认业务需求│     │ OPTIMIZER    │
   │GATHER_*    │  │是否需要表 │     │ FEATURES     │
   └─────────────┘  └───────────┘     └───────────────┘
```

#### 统计信息采集检查清单

| 检查项 | SQL | 正常状态 |
|:---|:---|:---|
| 表级统计 | `SELECT NUM_ROWS, LAST_ANALYZED FROM USER_TAB_STATISTICS` | NUM_ROWS > 0, LAST_ANALYZED 存在 |
| 分区统计 | `SELECT COUNT(*) FROM USER_TAB_PARTITIONS` | 每个分区都有统计 |
| 列统计 | `SELECT COLUMN_NAME, NUM_DISTINCT FROM USER_TAB_COL_STATISTICS` | 高频列有统计 |
| 直方图 | `SELECT * FROM USER_TAB_HISTOGRAMS WHERE TABLE_NAME = '?'` | 倾斜列有直方图 |
| 索引统计 | `SELECT BLEVEL, LEAF_BLOCKS FROM USER_IND_STATISTICS` | BLEVEL >= 1 |

---

## 3. 等待事件分析

### 3.1 I/O类等待

| 等待事件 | 含义 | 根因 | 优化方向 |
|:---|:---|:---|:---|
| `db file sequential read` | 单块顺序读 | 索引扫描、回表 | 减少回表、覆盖索引 |
| `db file scattered read` | 多块散列读 | 全表扫描 | 创建索引、统计信息 |
| `direct path read` | 直接路径读 | 排序溢出、并行扫描 | 内存优化、增加PGA |
| `direct path write` | 直接路径写 | 批量加载、排序溢出 | 批量操作 |
| `log file sync` | 日志同步 | 频繁COMMIT/ROLLBACK | 批量提交优化 |

### 3.2 锁类等待

| 等待事件 | 含义 | 根因 | 优化方向 |
|:---|:---|:---|:---|
| `enq: TX - row lock` | 行锁争用 | 多会话更新同一行 | 业务错峰、减少事务 |
| `enq: TX - index contention` | 索引叶块分裂 | 高并发索引插入 | 分区索引 |
| `enq: TM - DML lock` | DML锁等待 | 外键无索引 | 创建外键索引 |
| `buffer busy waits` | 缓冲区忙 | 热点块争用 | 减少并发、散列分区 |

### 3.3 内存类等待

| 等待事件 | 含义 | 根因 | 优化方向 |
|:---|:---|:---|:---|
| `latch: shared pool` | 共享池Latch | 硬解析过多 | 绑定变量、减少解析 |
| `latch: library cache` | 库缓存Latch | SQL未共享 | SQL规范化 |
| `latch: cache buffers chains` | CBC Latch | 热点数据访问 | 散列分区、逻辑读优化 |
| `vm buffer` | 排序溢出 | 内存不足 | 优化SQL、增加内存 |

### 3.4 网络与配置类等待

| 等待事件 | 含义 | 根因 | 优化方向 |
|:---|:---|:---|:---|
| `SQL*Net message from client` | 等待客户端 | 正常等待 | 检查应用响应 |
| `log file switch (archiving)` | 归档日志切换 | 归档I/O慢 | 优化归档存储 |
| `control file parallel write` | 控制文件写 | I/O争用 | 分散控制文件 |
| `checkpoint completed` | 检查点进行中 | Buffer满 | 增加Buffer Cache |

---

## 4. 根因分析矩阵

### 4.1 问题类型与优化方向对照

| 问题类型 | 根因 | 优化方向 |
|:---|:---|:---|
| 全表扫描 | 缺少索引/统计不准 | 创建索引/更新统计 |
| 索引未使用 | 函数/类型转换 | 改写SQL/函数索引 |
| NL驱动表大 | 连接顺序不当 | 调整驱动表/HASH JOIN |
| Hash溢出 | 内存不足 | 优化SQL/增加内存 |
| 硬解析 | 未使用绑定变量 | 改用绑定变量 |
| 排序开销大 | 无索引排序 | 利用索引消除排序 |
| 统计信息偏差 | 陈旧/缺失 | DBMS_STATS采集 |

### 4.2 问题算子识别速查

| 问题 | 特征 | 优先级 |
|:---|:---|:---:|
| TABLE ACCESS FULL (大表) | Cost高，无索引 | 🔴 |
| NESTED LOOPS (大驱动表) | 外层Rows大 | 🔴 |
| SORT (磁盘) | TEMP空间使用 | 🔴 |
| CARTESIAN PRODUCT | 无条件连接 | 🔴 |
| 多层视图嵌套 | VIEW算子过多 | 🟠 |
| 全索引扫描 | INDEX FULL/FAST FULL | 🟡 |

### 4.3 等待事件与根因对照

| 等待事件 | 主要根因 |
|:---|:---|
| `db file sequential read` | 索引回表过多 |
| `db file scattered read` | 全表扫描 |
| `latch: shared pool` | 硬解析过多 |
| `buffer busy waits` | 热点块争用 |
| `vm buffer` | 排序溢出 |

---

## 5. SQL诊断报告模板

### 5.1 诊断报告封面

```
╔══════════════════════════════════════════════════════════════════════════╗
║                     YashanDB SQL 诊断分析报告                              ║
╠══════════════════════════════════════════════════════════════════════════╣
║  诊断时间: {timestamp}                                                     ║
║  诊断类型: {diagnosis_type} (执行计划分析/Trace分析/AWR分析/综合诊断)      ║
║  SQL ID:   {sql_id}                                                       ║
╚══════════════════════════════════════════════════════════════════════════╝
```

### 5.2 SQL语句摘要

| 属性 | 值 |
|:---|:---|
| SQL ID | `{sql_id}` |
| 模块 | `{module_name}` |
| 执行次数 | `{executions}` |
| 平均执行时间 | `{avg_elapsed_sec}` 秒 |
| Buffer Gets/次 | `{buffer_gets_per_exec}` |
| 物理读/次 | `{disk_reads_per_exec}` |

**SQL文本**:
```sql
{actual_sql_text}
```

### 5.3 执行计划分析

#### 执行计划概览

| 指标 | 值 |
|:---|:---|
| PLAN_HASH_VALUE | `{plan_hash_value}` |
| 预估成本 | `{total_cost}` |
| 预估行数 | `{total_rows}` |
| 访问方式 | `{access_path_summary}` |

#### 关键问题识别

| 序号 | 问题类型 | 严重程度 | 位置 | 描述 |
|:---:|:---|:---:|:---:|:---|
| 1 | `{issue_type}` | 🔴严重/🟠警告/🟡注意 | `{location}` | `{description}` |

### 5.4 性能统计对比

| 指标 | 预估 | 实际 | 偏差率 |
|:---|---:|---:|---:|
| Rows (第1步) | `{estimated_rows}` | `{actual_rows}` | `{deviation}%` |
| Buffer Gets | - | `{buffer_gets}` | - |
| Elapsed Time | - | `{elapsed_us} μs` | - |

> ⚠️ 预估与实际偏差超过100%通常意味着统计信息不准确

### 5.5 等待事件分析

#### Top等待事件

| 排名 | 事件名 | 等待次数 | 总等待时间(μs) | 平均等待(μs) |
|:---:|:---|---:|---:|---:|
| 1 | `{event_name}` | `{count}` | `{total_time}` | `{avg_time}` |

> 等待事件详细解读见本文第3节

### 5.6 根因分析

**主要根因**: `{root_cause}`

**推导逻辑**:
1. `{logic_step_1}`
2. `{logic_step_2}`
3. `{logic_step_3}`

**影响范围评估**:
- 影响行数: `{affected_rows}`
- 执行频率: `{execution_frequency}`
- 性能损失: `{performance_loss}`

### 5.7 优化建议

#### 建议1: `{suggestion_title}` 🔴

**问题**: `{problem_description}`

**优化方案**:
```sql
{optimized_sql}
```

**预期收益**:
- 预计减少Buffer Gets: `{expected_buffer_reduction}%`
- 预计执行时间降低: `{expected_time_reduction}%`

**Hint方案** (如需要):
```sql
{/*+ HINT_EXAMPLE */}
```

---

#### 建议2: `{suggestion_title}` 🟠

... (同上格式)

### 5.8 索引与统计信息建议

> 详细方案见 `yashandb_optimization_guide.md`

#### 新增索引 (仅供参考，不执行)

```sql
-- 建议索引1: 覆盖索引，避免回表
CREATE INDEX IDX_{TABLE}_{COL1}_{COL2} ON {TABLE}({COL1}, {COL2}) TABLESPACE INDX;

-- 建议索引2: 函数索引
CREATE INDEX IDX_{TABLE}_{FUNC_COL} ON {TABLE}(UPPER({COL})) TABLESPACE INDX;
```

#### 统计信息采集 (仅供参考，不执行)

```sql
EXEC DBMS_STATS.GATHER_TABLE_STATS(
  ownname          => '{SCHEMA}',
  tabname          => '{TABLE_NAME}',
  estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
  method_opt       => 'FOR ALL COLUMNS SIZE AUTO',
  cascade          => TRUE
);
```

### 5.9 验证与监控

#### 优化效果验证

```sql
SELECT SQL_ID, EXECUTIONS, ELAPSED_TIME, BUFFER_GETS
FROM V$SQL WHERE SQL_TEXT LIKE '%{sql_signature}%';
```

#### 监控告警阈值建议

| 指标 | 告警阈值 | 建议操作 |
|:---|:---|:---|
| 单次执行时间 | > `{threshold_sec}` 秒 | 检查执行计划 |
| Buffer Gets/次 | > `{threshold_buffer}` | 检查访问路径 |
| 执行频率突变 | 变化 > 200% | 检查业务变更 |

---

## 6. 重要声明

```
═══════════════════════════════════════════════════════════════════════════
                              ⚠️  重要声明
═══════════════════════════════════════════════════════════════════════════
以上建议仅供参考，请在测试环境验证后由人工执行。
本工具严格遵守只读原则，不执行任何数据库变更操作。

如遇问题，请提供:
  1. 完整的SQL语句
  2. 执行计划 (DBMS_XPLAN.DISPLAY_CURSOR)
  3. AWR/ASH报告片段 (如适用)
  4. 问题发生时段的监控数据
═══════════════════════════════════════════════════════════════════════════
```
