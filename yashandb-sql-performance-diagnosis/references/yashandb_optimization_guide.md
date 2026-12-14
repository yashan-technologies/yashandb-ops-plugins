# YashanDB SQL 优化指南

## 概述

本指南提供YashanDB集中式版本的SQL优化完整方案，涵盖Hint使用、SQL改写、索引设计、统计信息管理和执行计划固化等核心优化技术。

---

## 1. Hint 完整指南

### 1.1 Hint 基础

**语法格式**:
```sql
/*+ hint_name([@query_block] [tablespec] [,tablespec...]) [hint] */
```

**注意**:
- Hint必须放在`/*+ ... */`注释中（不能有空格）
- Hint紧跟在SQL关键词后面（SELECT/UPDATE/INSERT/DELETE）
- Hint名称不区分大小写
- 表别名必须在Hint中引用，别名优先于表名

**常见错误**:
```sql
-- ❌ 错误：注释中有空格
SELECT /* + FULL(t) */ * FROM t;

/* ❌ 错误：Hint放在错误位置 */
SELECT * /*+ FULL(t) */ FROM t;

/* ❌ 错误：使用表名而未使用别名 */
SELECT /*+ FULL(my_table) */ * FROM my_table m;
```

---

### 1.2 访问路径 Hint

| Hint | 功能 | 示例 |
|:---|:---|:---|
| `FULL(t)` | 强制全表扫描 | `/*+ FULL(t) */` |
| `INDEX(t [idx])` | 强制使用索引 | `/*+ INDEX(t idx_name) */` |
| `INDEX_FFS(t [idx])` | 强制索引快速全扫描 | `/*+ INDEX_FFS(t idx_name) */` |
| `INDEX_SS(t [idx])` | 强制索引跳跃扫描 | `/*+ INDEX_SS(t idx_name) */` |
| `NO_INDEX(t [idx])` | 禁止使用索引 | `/*+ NO_INDEX(t idx_name) */` |
| `INDEX_COMBINE(t [idx])` | 强制使用位图索引组合 | `/*+ INDEX_COMBINE(t idx1 idx2) */` |
| `INDEX_ASC(t [idx])` | 强制索引升序扫描 | `/*+ INDEX_ASC(t idx_name) */` |
| `INDEX_DESC(t [idx])` | 强制索引降序扫描 | `/*+ INDEX_DESC(t idx_name) */` |

**使用示例**:

```sql
-- 强制使用指定索引
SELECT /*+ INDEX(orders IDX_ORDER_DATE) */ *
FROM orders WHERE order_date >= SYSDATE - 30;

-- 强制全表扫描（测试用）
SELECT /*+ FULL(orders) */ COUNT(*) FROM orders;

-- 禁止使用某索引（当索引有问题时）
SELECT /*+ NO_INDEX(orders IDX_OLD) */ * 
FROM orders WHERE status = 'ACTIVE';

-- 多个索引组合使用
SELECT /*+ INDEX_COMBINE(orders IDX_STATUS IDX_DATE) */ *
FROM orders WHERE status = 'PENDING' AND order_date > SYSDATE;
```

---

### 1.3 连接方式 Hint

| Hint | 功能 | 适用场景 |
|:---|:---|:---|
| `USE_NL(t)` | 强制嵌套循环连接 | 小表驱动、大表有索引 |
| `USE_HASH(t)` | 强制哈希连接 | 大表关联、内存充足 |
| `USE_MERGE(t)` | 强制排序合并连接 | 非等值连接、数据已排序 |
| `NO_USE_NL(t)` | 禁用嵌套循环 | 避免大驱动表问题 |
| `NO_USE_HASH(t)` | 禁用哈希连接 | 避免内存溢出 |
| `NO_USE_MERGE(t)` | 禁用排序合并 | 避免大排序 |
| `LEADING(t1 t2 ...)` | 指定连接顺序 | 控制驱动表 |
| `ORDERED` | 按FROM顺序连接 | 与LEADING配合 |

**连接方式选择决策树**:

```
开始
  ↓
等值连接?
  ├─ YES → 大数据量?
  │          ├─ YES → HASH JOIN (内存足够)
  │          └─ NO  → NL JOIN (有索引)
  └─ NO  → 排序合并或NL
```

**完整示例**:

```sql
-- 场景1: 小表驱动，大表有索引 → NL JOIN
SELECT /*+ LEADING(small big) USE_NL(big) INDEX(big IDX_FK) */
       s.name, b.order_total
FROM small_table s, big_table b
WHERE s.id = b.small_id;

-- 场景2: 两表都大 → HASH JOIN
SELECT /*+ LEADING(t1 t2) USE_HASH(t2) */
       *
FROM large_table1 t1, large_table2 t2
WHERE t1.id = t2.t1_id AND t1.status = 'ACTIVE';

-- 场景3: 非等值连接 → 排序合并
SELECT /*+ USE_MERGE(t1 t2) */
       *
FROM t1, t2
WHERE t1.amount BETWEEN t2.min_amt AND t2.max_amt;

-- 场景4: 按FROM顺序连接
SELECT /*+ ORDERED USE_NL(t2) */
       *
FROM t1, t2, t3
WHERE t1.id = t2.t1_id AND t2.id = t3.t2_id;
```

---

### 1.4 并行执行 Hint

| Hint | 功能 | 示例 |
|:---|:---|:---|
| `PARALLEL(n)` | 设置并行度 | `/*+ PARALLEL(4) */` |
| `PARALLEL_INDEX(n)` | 并行索引扫描 | `/*+ PARALLEL_INDEX(4) */` |
| `NO_PARALLEL` | 禁用并行 | `/*+ NO_PARALLEL(t) */` |
| `PQ_CONCAT(qry)` | 并行执行合并 | - |
| `NO_FACT_TABLE` | 禁止表作为事实表 | - |

**使用示例**:

```sql
-- 对大表启用并行
SELECT /*+ PARALLEL(orders, 8) */ COUNT(*)
FROM orders WHERE order_date >= SYSDATE - 365;

-- 并行索引扫描
SELECT /*+ PARALLEL_INDEX(orders, 8) */
       /*+ INDEX(orders IDX_DATE) */ *
FROM orders WHERE order_date >= SYSDATE - 30;

-- 禁用并行（避免资源争用）
SELECT /*+ NO_PARALLEL(orders) */ * FROM orders;
```

---

### 1.5 查询转换 Hint

| Hint | 功能 | 示例 |
|:---|:---|:---|
| `UNNEST` | 展开子查询 | `/*+ UNNEST */` |
| `NO_UNNEST` | 不展开子查询 | `/*+ NO_UNNEST */` |
| `FACT(t)` | 表作为星型转换事实表 | `/*+ FACT(t) */` |
| `MERGE` | 合并视图 | `/*+ MERGE */` |
| `NO_MERGE` | 不合并视图 | `/*+ NO_MERGE(v) */` |
| `PUSH_PRED` | 谓词推入 | `/*+ PUSH_PRED */` |
| `NO_PUSH_PRED` | 禁止谓词推入 | `/*+ NO_PUSH_PRED */` |
| `STAR_TRANSFORMATION` | 星型转换 | `/*+ STAR_TRANSFORMATION */` |

**使用示例**:

```sql
-- 强制展开子查询
SELECT /*+ UNNEST */ *
FROM t1 WHERE id IN (SELECT id FROM t2 WHERE status = 'A');

-- 禁止展开（子查询结果小）
SELECT /*+ NO_UNNEST */ *
FROM t1 WHERE EXISTS (SELECT 1 FROM t2 WHERE t2.id = t1.id);

-- 强制视图合并
SELECT /*+ MERGE */ *
FROM (SELECT * FROM t1 WHERE status = 'A') v, t2
WHERE v.id = t2.id;

-- 禁止视图合并
SELECT /*+ NO_MERGE */ *
FROM (SELECT * FROM large_table) v
WHERE v.id IN (SELECT id FROM small_table);
```

---

### 1.6 其他优化 Hint

| Hint | 功能 | 示例 |
|:---|:---|:---|
| `CACHE(t)` | 将表缓存于Keep Cache | `/*+ CACHE(t) */` |
| `NOCACHE(t)` | 不缓存表 | `/*+ NOCACHE(t) */` |
| `DRIVING_SITE` | 指定远程执行站点 | `/*+ DRIVING_SITE(t) */` |
| `DYNAMIC_SAMPLING(n)` | 动态采样级别 | `/*+ DYNAMIC_SAMPLING(4) */` |
| `OPT_PARAM(param val)` | 设置会话参数 | `/*+ OPT_PARAM('optimizer_index_cost_adj' 50) */` |
| `RESULT_CACHE` | 结果缓存 | `/*+ RESULT_CACHE */` |

**使用示例**:

```sql
-- 动态采样（统计信息缺失时）
SELECT /*+ DYNAMIC_SAMPLING(4) */ *
FROM t WHERE unindexed_col = 'value';

-- 设置优化器参数
SELECT /*+ OPT_PARAM('optimizer_index_cost_adj' 30) */ *
FROM orders WHERE status = 'PENDING';

-- 结果缓存（适合静态数据）
SELECT /*+ RESULT_CACHE */ COUNT(*) FROM dim_table;
```

---

## 2. Outline 执行计划固化

### 2.1 Outline 概念

Outline是数据库存储的执行计划提示集合，用于固化SQL的执行计划，防止因统计信息变化导致计划不稳定。

**适用场景**:
- 高频交易SQL，执行计划必须稳定
- 无法修改SQL，只能通过Outline干预
- 从生产环境导出计划到测试环境

### 2.2 创建 Outline

```sql
-- 方法1: 基于SQL文本创建
CREATE OUTLINE my_outline_name 
ON SELECT * FROM orders WHERE order_id = :1;

-- 方法2: 基于游标缓存创建（需先执行SQL）
-- Step 1: 执行SQL获取SQL_ID
SELECT SQL_ID, SQL_TEXT FROM V$SQL 
WHERE SQL_TEXT LIKE 'SELECT * FROM orders%';

-- Step 2: 创建Outline
CREATE OUTLINE my_outline_for_orders 
FROM CURSOR FOR SQL_ID 'abc123xyz';

-- 方法3: 复制已有Outline
CREATE OUTLINE copy_outline FROM SOURCE_OUTLINE;
```

### 2.3 Outline 管理

```sql
-- 查看Outline
SELECT NAME, SQL_TEXT, ENABLED, FORMAT
FROM USER_OUTLINES;

-- 启用/禁用Outline
ALTER OUTLINE my_outline DISABLE;
ALTER OUTLINE my_outline ENABLE;

-- 删除Outline
DROP OUTLINE my_outline;

-- 导出Outline到文件 (如果DBMS_OUTLN支持)
EXEC DBMS_OUTLN.DUMP_OUTLINE(
    user_name    => 'SCHEMA_NAME',
    outline_name => 'MY_OUTLINE',
    file_name    => '/path/to/file.txt'
);
-- 注: 如果DBMS_OUTLN不可用，请手动导出Outline定义
```

### 2.4 Outline 与 Categories

```sql
-- 创建不同Category的Outline
CREATE OUTLINE prod_outline 
CATEGORY 'PROD_PLAN'
ON SELECT * FROM orders WHERE status = :1;

-- 设置会话使用特定Category
ALTER SESSION SET USE_STORED_OUTLINES = 'PROD_PLAN';

-- 查看Category
SELECT NAME, CATEGORY, ENABLED 
FROM USER_OUTLINES WHERE CATEGORY = 'PROD_PLAN';
```

### 2.5 Outline 问题排查

```sql
-- 检查Outline是否生效
SELECT SQL_ID, PLAN_HASH_VALUE, OUTLINE_CATEGORY
FROM V$SQL WHERE SQL_ID = '&sql_id';

-- 查看Outline提示
SELECT HINT 
FROM DBMS_XPLAN.DISPLAY_OUTLINE('my_outline');

-- 对比Outline计划与实际计划
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_OUTLINE('my_outline'));
```

---

## 3. SQL 改写技巧

### 3.1 子查询改写

| 原写法 | 改写后 | 适用场景 |
|:---|:---|:---|
| `IN (subquery)` | `EXISTS (subquery)` | 子查询返回大量数据 |
| `NOT IN (subquery)` | `NOT EXISTS (subquery)` | NULL值处理 |
| `IN (list)` | `= ANY (list)` | 语义等价 |
| `NOT IN` | `NOT EXISTS` 或 `LEFT JOIN ... IS NULL` | NULL值问题 |

**改写示例**:

```sql
-- IN改写为EXISTS（推荐）
-- ❌ 低效: SELECT * FROM t1 WHERE id IN (SELECT id FROM t2 WHERE status = 'A');
-- ✅ 高效: 
SELECT * FROM t1 WHERE EXISTS (
    SELECT 1 FROM t2 WHERE t2.id = t1.id AND t2.status = 'A'
);

-- NOT IN改写为NOT EXISTS（处理NULL）
-- ❌ 危险: SELECT * FROM t1 WHERE id NOT IN (SELECT id FROM t2);
-- ✅ 安全: 
SELECT * FROM t1 WHERE NOT EXISTS (
    SELECT 1 FROM t2 WHERE t2.id = t1.id
);

-- NOT IN改写为LEFT JOIN + IS NULL
SELECT t1.* 
FROM t1 LEFT JOIN t2 ON t1.id = t2.id
WHERE t2.id IS NULL;
```

### 3.2 连接改写

```sql
-- 半连接 vs 反连接
-- ❌ 写法: SELECT * FROM t1 WHERE id IN (SELECT id FROM t2);
-- ✅ 等价: SELECT * FROM t1 WHERE EXISTS (SELECT 1 FROM t2 WHERE t2.id = t1.id);

-- 外连接改内连接
-- 当知道子查询保证非NULL时:
SELECT t1.*, t2.name
FROM t1 LEFT JOIN t2 ON t1.id = t2.t1_id
WHERE t2.t1_id IS NOT NULL;  -- 可改写为INNER JOIN
```

### 3.3 条件表达式改写

| 原写法 | 改写后 | 说明 |
|:---|:---|:---|
| `NVL(col, 0) = 0` | `col IS NULL OR col = 0` | 利用索引 |
| `NVL(col, 'X') = 'Y'` | `col = 'Y'` | 简化条件 |
| `DECODE(col, val, 1, 0) = 1` | `col = val` | 消除函数 |
| `CASE WHEN col = val THEN 1 ELSE 0 END` | `col = val` | 简化布尔 |

```sql
-- ❌ 低效: SELECT * FROM t WHERE NVL(indexed_col, 0) = 0;
-- ✅ 高效: SELECT * FROM t WHERE indexed_col IS NULL OR indexed_col = 0;
```

### 3.4 集合操作改写

```sql
-- UNION ALL替代OR（利用索引）
-- ❌ 低效: SELECT * FROM t WHERE status = 'A' OR type = 'B';
-- ✅ 高效:
SELECT * FROM t WHERE status = 'A'
UNION ALL
SELECT * FROM t WHERE type = 'B' AND status <> 'A';

-- UNION改UNION ALL（确认无重复）
-- ❌ 昂贵: SELECT id FROM t1 UNION SELECT id FROM t2;
-- ✅ 快速: SELECT id FROM t1 UNION ALL SELECT id FROM t2; -- 确认无重复时
```

### 3.5 函数消除改写

```sql
-- ❌ 导致索引失效:
SELECT * FROM t WHERE UPPER(name) = 'JOHN';
SELECT * FROM t WHERE TRUNC(create_date) = TRUNC(SYSDATE);
SELECT * FROM t WHERE SUBSTR(phone, 1, 3) = '010';

-- ✅ 改写方案1: 函数索引
CREATE INDEX IDX_NAME_UPPER ON t(UPPER(name));
SELECT * FROM t WHERE UPPER(name) = 'JOHN';  -- 使用函数索引

-- ✅ 改写方案2: 函数消除（可能时）
SELECT * FROM t WHERE name = UPPER('john');  -- 应用传入前转换

-- ✅ 改写方案3: 范围改写
SELECT * FROM t WHERE create_date >= TRUNC(SYSDATE) 
                  AND create_date < TRUNC(SYSDATE) + 1;
```

### 3.6 分页查询优化

```sql
-- ❌ 低效: SELECT * FROM (SELECT rownum r, t.* FROM t ORDER BY id) WHERE r BETWEEN 1001 AND 2000;
-- ✅ 高效: 利用ROWID
SELECT * FROM (
    SELECT t.*, ROWID AS rid FROM t ORDER BY id
) WHERE rid IN (
    SELECT rid FROM (
        SELECT rid, ROWNUM r FROM (
            SELECT ROWID FROM t ORDER BY id
        ) WHERE ROWNUM <= 2000
    ) WHERE r > 1000
);

-- ✅ 另一种方式: OFFSET/FETCH (现代SQL)
SELECT * FROM t ORDER BY id OFFSET 1000 ROWS FETCH NEXT 1000 ROWS ONLY;
```

---

## 4. 索引设计策略

### 4.1 索引类型选择

| 索引类型 | 创建语法 | 适用场景 |
|:---|:---|:---|
| B-Tree索引(默认) | `CREATE INDEX` | 等值查询、范围查询 |
| 唯一索引 | `CREATE UNIQUE INDEX` | 主键、唯一约束 |
| 复合索引 | `CREATE INDEX(col1,col2)` | 多列条件 |
| 函数索引 | `CREATE INDEX ON t(FUNC(col))` | 函数条件 |
| 位图索引 | `CREATE BITMAP INDEX` | 低基数列(性别、状态) |
| 分区索引 | `CREATE INDEX ... LOCAL/GLOBAL` | 分区表 |

### 4.2 复合索引设计原则

**原则1: 列顺序 - 等值列在前，范围列在后**

```sql
-- 查询: WHERE status = 'A' AND created_date > '2024-01-01'
-- ✅ 正确: CREATE INDEX IDX1 ON t(status, created_date);
-- ❌ 错误: CREATE INDEX IDX2 ON t(created_date, status);
```

**原则2: 选择性高的列在前**

```sql
-- 列A: 100个不同值, 列B: 2个不同值(性别)
-- 查询: WHERE A = :a AND B = :b
-- ✅ 正确: CREATE INDEX IDX ON t(A, B);
```

**原则3: 覆盖索引减少回表**

```sql
-- 查询: SELECT name, email FROM t WHERE id = :1;
-- ✅ 覆盖索引: CREATE INDEX IDX_COVER ON t(id, name, email);
```

### 4.3 索引创建示例

```sql
-- 基础B-Tree索引
CREATE INDEX IDX_ORDER_CUST ON orders(customer_id);

-- 复合索引
CREATE INDEX IDX_ORDER_CUST_DATE ON orders(customer_id, order_date DESC);

-- 唯一索引
CREATE UNIQUE INDEX UK_EMP_EMAIL ON employees(email);

-- 函数索引
CREATE INDEX IDX_EMP_UPPER_NAME ON employees(UPPER(name));

-- 条件索引(部分索引)
CREATE INDEX IDX_ACTIVE_ORDERS ON orders(customer_id, order_date) 
WHERE status = 'ACTIVE';

-- 位图索引(数据仓库)
CREATE BITMAP INDEX BIX_STATUS ON orders(status);
```

### 4.4 索引维护

```sql
-- 检查索引使用情况
SELECT INDEX_NAME, TABLE_NAME, UNIQUENESS, NUM_ROWS, DISTINCT_KEYS
FROM USER_INDEXES WHERE TABLE_NAME = 'ORDERS';

-- 查看索引统计
SELECT INDEX_NAME, BLEVEL, LEAF_BLOCKS, CLUSTERING_FACTOR
FROM USER_IND_STATISTICS WHERE INDEX_NAME = 'IDX_ORDER_CUST';

-- 重建索引(当索引膨胀时)
ALTER INDEX IDX_ORDER_CUST REBUILD;

-- 监控索引使用 (如果V$OBJECT_USAGE支持)
ALTER INDEX IDX_ORDER_CUST MONITORING USAGE;

-- 查看是否被使用 (如果支持)
SELECT * FROM V$OBJECT_USAGE WHERE INDEX_NAME = 'IDX_ORDER_CUST';

-- 如果V$OBJECT_USAGE不支持，可通过V$SQL_PLAN检查索引是否被使用

-- 删除未使用索引
DROP INDEX IDX_ORDER_CUST;
```

---

## 5. 统计信息管理

### 5.1 统计信息类型

| 类型 | 说明 | 收集命令 |
|:---|:---|:---|
| 表统计 | 行数、块数、avg_row_len | GATHER_TABLE_STATS |
| 列统计 | 基数、NULL数、直方图 | GATHER_COLUMN_STATS |
| 索引统计 | BLEVEL、叶子块数、聚簇因子 | GATHER_INDEX_STATS |
| 系统统计 | CPU速度、I/O速度 | GATHER_SYSTEM_STATS |

### 5.2 统计信息采集

```sql
-- 标准采集
EXEC DBMS_STATS.GATHER_TABLE_STATS(
    ownname          => 'SCHEMA_NAME',
    tabname          => 'TABLE_NAME',
    estimate_percent  => DBMS_STATS.AUTO_SAMPLE_SIZE,  -- 推荐
    method_opt        => 'FOR ALL COLUMNS SIZE AUTO',   -- 自动直方图
    degree            => DBMS_STATS.AUTO_DEGREE,         -- 自动并行
    cascade           => TRUE                            -- 含索引
);

-- 快速采集(大表)
EXEC DBMS_STATS.GATHER_TABLE_STATS(
    ownname         => 'SCHEMA_NAME',
    tabname         => 'TABLE_NAME',
    estimate_percent => 10,    -- 10%采样
    cascade         => TRUE
);

-- 仅列统计(已知表统计)
EXEC DBMS_STATS.GATHER_COLUMN_STATS(
    ownname    => 'SCHEMA_NAME',
    tabname    => 'TABLE_NAME',
    colname    => 'COLUMN_NAME',
    method_opt => 'SIZE 254'  -- 直方图桶数
);

-- Schema级采集
EXEC DBMS_STATS.GATHER_SCHEMA_STATS(
    ownname          => 'SCHEMA_NAME',
    estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
    degree           => DBMS_STATS.AUTO_DEGREE,
    cascade          => TRUE,
    options          => 'GATHER AUTO'  -- 只采集过时对象
);

-- 仅采集过时对象
EXEC DBMS_STATS.GATHER_SCHEMA_STATS(
    ownname => 'SCHEMA_NAME',
    options => 'GATHER STALE'  -- 只采集有变更的对象
);
```

### 5.3 增量统计信息

```sql
-- 分区表增量采集(只采集变化分区)
EXEC DBMS_STATS.GATHER_TABLE_STATS(
    ownname     => 'SCHEMA_NAME',
    tabname     => 'PARTITIONED_TABLE',
    partname    => 'PARTITION_NAME',
    granularity => 'PARTITION'
);

-- 查看增量统计支持
SELECT SUPPLEMENTAL_LOG_DATA_PK, SUPPLEMENTAL_LOG_DATA_FK
FROM DBA_TABLES WHERE TABLE_NAME = 'PARTITIONED_TABLE';
```

### 5.4 统计信息管理

```sql
-- 锁定统计信息(生产环境)
EXEC DBMS_STATS.LOCK_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME');

-- 解锁统计信息
EXEC DBMS_STATS.UNLOCK_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME');

-- 删除统计信息
EXEC DBMS_STATS.DELETE_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME');

-- 恢复统计信息
EXEC DBMS_STATS.RESTORE_TABLE_STATS(
    ownname      => 'SCHEMA_NAME',
    tabname      => 'TABLE_NAME',
    as_of_timestamp => SYSTIMESTAMP - 1  -- 恢复到1天前
);
```

### 5.5 统计信息导入导出

```sql
-- 创建统计信息表
EXEC DBMS_STATS.CREATE_STAT_TABLE(
    ownname  => 'SCHEMA_NAME',
    tblname  => 'STATS_TABLE'
);

-- 导出统计信息
EXEC DBMS_STATS.EXPORT_TABLE_STATS(
    ownname   => 'SCHEMA_NAME',
    tabname   => 'TABLE_NAME',
    statown   => 'SCHEMA_NAME',
    statid    => 'PROD_STATS_20241010'
);

-- 导入统计信息
EXEC DBMS_STATS.IMPORT_TABLE_STATS(
    ownname   => 'SCHEMA_NAME',
    tabname   => 'TABLE_NAME',
    statown   => 'SCHEMA_NAME',
    statid    => 'PROD_STATS_20241010'
);
```

### 5.6 统计信息诊断

```sql
-- 检查陈旧统计信息
SELECT TABLE_NAME, NUM_ROWS, BLOCKS, 
       LAST_ANALYZED,
       TRUNC(SYSDATE - LAST_ANALYZED) AS DAYS_OLD
FROM USER_TAB_STATISTICS
WHERE NUM_ROWS IS NULL 
   OR LAST_ANALYZED IS NULL
   OR LAST_ANALYZED < SYSDATE - 7
ORDER BY LAST_ANALYZED NULLS FIRST;

-- 检查直方图
SELECT COLUMN_NAME, NUM_DISTINCT, NUM_BUCKETS, DENSITY
FROM USER_TAB_COL_STATISTICS
WHERE TABLE_NAME = 'ORDERS'
  AND NUM_BUCKETS > 1;

-- 检查统计信息偏差
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'BASIC +ROWS'));
-- 对比E-Rows(预估)和A-Rows(实际)
```

---

## 6. 执行计划不稳定处理

### 6.1 常见原因

| 原因 | 表现 | 解决方案 |
|:---|:---|:---|
| 统计信息变化 | 某天起变慢 | 锁定统计信息/使用Outline |
| 绑定变量窥视 | 不同参数不同计划 | 调整参数/加Hint |
| 数据分布变化 | 某值变慢 | 直方图/分区 |
| 系统负载变化 | 高峰期变慢 | 资源隔离 |

### 6.2 解决方案

**方案1: 锁定统计信息**
```sql
EXEC DBMS_STATS.LOCK_TABLE_STATS('SCHEMA', 'TABLE');
-- 注意: 锁定后新数据不会更新统计，可能导致其他问题
```

**方案2: 使用Outline固化**
```sql
-- 从正常计划创建Outline
CREATE OUTLINE stable_plan FROM CURSOR FOR SQL_ID 'abc123';

-- 启用Outline
ALTER SESSION SET USE_STORED_OUTLINES = TRUE;
```

**方案3: SQL Tuning Advisor (如果支持DBMS_SQLTUNE)**
```sql
-- 使用SQL Tuning Advisor建议
DECLARE
  l_sql_id VARCHAR2(20) := '&sql_id';
BEGIN
  DBMS_SQLTUNE.CREATE_TUNING_TASK(
    sql_id => l_sql_id,
    task_name => 'my_tuning_task'
  );
  DBMS_SQLTUNE.EXECUTE_TUNING_TASK(task_name => 'my_tuning_task');
END;
/

-- 查看并接受建议
SELECT DBMS_SQLTUNE.REPORT_TUNING_TASK('my_tuning_task') FROM DUAL;

-- 注: 如果DBMS_SQLTUNE不可用，请使用Outline或Hint替代
```

**方案4: SQL Plan Baseline**
```sql
-- 捕获计划
ALTER SYSTEM SET OPTIMIZER_CAPTURE_SQL_PLAN_BASELINES = TRUE;

-- 演进计划(使用更优的新计划)
ALTER SYSTEM SET OPTIMIZER_USE_SQL_PLAN_BASELINES = TRUE;

-- 查看Baseline
SELECT SIGNATURE, SQL_TEXT, ENABLED, ACCEPTED
FROM DBA_SQL_PLAN_BASELINES;
```

---

## 7. 典型优化场景

### 场景1: 分页查询优化

```sql
-- 问题: 深分页导致性能差
-- ❌ 低效:
SELECT * FROM orders 
ORDER BY order_id 
OFFSET 100000 ROWS FETCH NEXT 100 ROWS ONLY;

-- ✅ 优化1: 利用主键索引
SELECT * FROM orders 
WHERE order_id > (SELECT MAX(order_id) FROM (SELECT order_id FROM orders ORDER BY order_id OFFSET 100000 ROWS))
ORDER BY order_id
FETCH NEXT 100 ROWS ONLY;

-- ✅ 优化2: 利用ROWID
SELECT * FROM orders
WHERE ROWID IN (
    SELECT r FROM (
        SELECT ROWNUM rn, ROWID r FROM (
            SELECT ROWID FROM orders ORDER BY order_id
        )
    ) WHERE rn BETWEEN 100001 AND 100100
);
```

### 场景2: 大表COUNT优化

```sql
-- ❌ 低效: SELECT COUNT(*) FROM big_table;
-- ✅ 优化1: 使用索引快速全扫描
SELECT /*+ INDEX_FFS(big_table PK_BIG) */ COUNT(*) FROM big_table;

-- ✅ 优化2: 统计表/物化视图 (如果支持)
CREATE MATERIALIZED VIEW LOG ON big_table;
CREATE MATERIALIZED VIEW mv_count BUILD IMMEDIATE REFRESH FAST ON COMMIT
AS SELECT COUNT(*) FROM big_table;
-- 注: 快速刷新需要物化视图日志，具体支持情况请参考YashanDB文档
```

### 场景3: 频繁小批量更新

```sql
-- 问题: 频繁提交导致日志同步等待
-- ❌ 低效:
FOR rec IN (SELECT id, new_value FROM source) LOOP
  UPDATE target SET col = rec.new_value WHERE id = rec.id;
  COMMIT;  -- 每行提交一次!
END LOOP;

-- ✅ 优化: 批量提交
DECLARE
  CURSOR cur IS SELECT id, new_value FROM source;
  TYPE t_tab IS TABLE OF cur%ROWTYPE;
  v_tab t_tab;
  v_batch CONSTANT PLS_INTEGER := 1000;
BEGIN
  OPEN cur;
  LOOP
    FETCH cur BULK COLLECT INTO v_tab LIMIT v_batch;
    FORALL i IN 1..v_tab.COUNT
      UPDATE target SET col = v_tab(i).new_value WHERE id = v_tab(i).id;
    COMMIT;
    EXIT WHEN v_tab.COUNT < v_batch;
  END LOOP;
  CLOSE cur;
END;
/
```

### 场景4: 复杂OR条件

```sql
-- 问题: OR条件可能导致全表扫描
-- ❌ 低效:
SELECT * FROM orders WHERE status = 'A' OR region = 'EAST';

-- ✅ 优化1: UNION ALL(各条件可利用索引)
SELECT * FROM orders WHERE status = 'A'
UNION ALL
SELECT * FROM orders WHERE region = 'EAST' AND status <> 'A';

-- ✅ 优化2: INLIST + UNION
SELECT * FROM orders WHERE status IN ('A', 'B')
UNION ALL
SELECT * FROM orders WHERE region = 'EAST' AND status NOT IN ('A', 'B');

-- ✅ 优化3: DECODE/NVL改写
SELECT * FROM orders 
WHERE NVL(NULLIF(status, 'A'), 'X') = 'X' 
   OR region = 'EAST';
```

---

## 8. 优化验证清单

### 8.1 优化前后对比指标

| 指标 | 优化前 | 优化后 | 改善 |
|:---|---:|---:|---:|
| 执行时间(秒) | - | - | - |
| Buffer Gets | - | - | - |
| 物理读 | - | - | - |
| 临时空间 | - | - | - |
| 并行度 | - | - | - |

### 8.2 验证SQL

```sql
-- 1. 获取优化前执行计划
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&sql_id', NULL, 'ALL LAST'));

-- 2. 执行优化后SQL
-- (你的优化SQL)

-- 3. 获取优化后执行计划
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&sql_id', NULL, 'ALL LAST'));

-- 4. AWR对比(如可用)
SELECT SNAP_ID, SQL_ID, BUFFER_GETS_DELTA, ELAPSED_TIME_DELTA, DISK_READS_DELTA
FROM DBA_HIST_SQLSTAT
WHERE SQL_ID = '&sql_id'
ORDER BY SNAP_ID;
```

### 8.3 上线检查

```
□ 1. 测试环境验证通过
□ 2. 执行计划符合预期
□ 3. 性能提升达到目标
□ 4. 无副作用(其他SQL未变慢)
□ 5. 监控告警已配置
□ 6. 回滚方案已准备
```

---

## 9. 内存配置调优

### 9.1 内存参数概览

| 组件 | 说明 |
|:---|:---|
| SHARE_POOL_SIZE | 共享池大小，缓存 SQL、字典信息等 |
| DATA_BUFFER_SIZE | 数据缓冲区大小 |
| DB_BLOCK_SIZE | 数据块大小，建库时指定（8k/16k/32k） |
| VM_BUFFER_SIZE | 用于保存数据运算的中间结果，如order by、group by |
| MEX_POOL_SIZE | SQL批量执行和JSON使用的内存 |
| WORK_AREA_POOL_SIZE | 全局执行内存区大小 |
| WORK_AREA_STACK_SIZE | 会话内执行内存区（栈方式）大小 |
| WORK_AREA_HEAP_SIZE | 会话内执行内存区（私有内存）大小 |
| REDO_BUFFER_SIZE | redo刷盘的内存大小 |
| LARGE_POOL_SIZE | 大对象池 |
| DBWR_BUFFER_SIZE | DBWR线程私有buffer大小 |

### 9.2 查看当前内存配置

```sql
-- 查看 SGA 信息
SELECT * FROM v$SGA;

-- 查看所有参数（内存相关）
SELECT NAME, VALUE, DEFAULT_VALUE
FROM V$PARAMETER
WHERE NAME LIKE '%POOL%'
   OR NAME LIKE '%BUFFER%';
```

### 9.3 Data Buffer 调优

```sql
-- 查看 Buffer Cache 命中率
SELECT
    NAME,
    DB_BLOCK_GETS,
    PHYSICAL_READS,
    1- ROUND((PHYSICAL_READS / (DB_BLOCK_GETS + CONSISTENT_GETS ) ), 2) AS HIT_RATIO
FROM v$buffer_pool_statistics;

-- 调整 Data Buffer 大小（重启生效）
ALTER SYSTEM SET DATA_BUFFER_SIZE = '2G' SCOPE = SPFILE;
```

**调优建议**：
| 场景 | 建议配置 |
|:---|:---|
| OLTP 系统 | Data Buffer 占总内存 50-60% |
| OLAP 系统 | Data Buffer 占总内存 30-40% |
| 混合场景 | Data Buffer 占总内存 40-50% |

### 9.4 Shared Pool 调优

```sql
-- 查看共享池统计
SELECT * FROM V$SHARE_POOL;

-- 查看全局内存池
SELECT * FROM V$GLOBAL_MPOOL;

-- 增大共享池
ALTER SYSTEM SET SHARE_POOL_SIZE = '1G' SCOPE = BOTH;

-- 清理共享池（谨慎使用）
ALTER SYSTEM FLUSH SHARED_POOL;
```

### 9.5 VM Buffer 调优（排序溢出）

```sql
-- 查看等待事件
SELECT EVENT, TIME_WAITED, TOTAL_WAITS
FROM V$SYSTEM_EVENT
WHERE EVENT LIKE '%vm%'
ORDER BY TIME_WAITED DESC;

-- 查看 SQL 执行统计
SELECT
    SQL_ID,
    SQL_TEXT,
    SORTS,
    ROUND(ELAPSED_TIME / 1000000, 2) AS ELAPSED_SEC
FROM V$SQL
WHERE SORTS > 0
ORDER BY SORTS DESC
LIMIT 10;

-- 增大 VM_BUFFER_SIZE
ALTER SYSTEM SET VM_BUFFER_SIZE = '41282M' SCOPE = SPFILE;
```

### 9.6 内存参数调优建议

| 参数 | 默认值 | 调优建议 |
|:---|:---|:---|
| DATA_BUFFER_SIZE | 256M | OLTP: 物理内存50-60%, OLAP: 30-40% |
| SHARE_POOL_SIZE | 320M | 高并发、SQL重用率高的系统建议增大 |
| LARGE_POOL_SIZE | 128M | 大对象操作频繁场景建议配置合理大小 |
| VM_BUFFER_SIZE | 128M | 索引构建、大数据处理场景建议增大 |
| MEX_POOL_SIZE | 512M | 批量计算中的hash join、hash group by等建议调大 |

---

## 10. 性能监控视图

### 10.1 核心性能视图一览

| 视图 | 说明 |
|:---|:---|
| v$session | 当前会话信息 |
| v$sysstat | 系统统计信息 |
| v$system_event | 系统等待事件 |
| v$session_event | 会话等待事件 |
| v$session_wait | 当前会话等待 |
| v$sql | 所有的 SQL 执行统计信息 |
| v$sqlstats | SQL 统计信息 |
| v$sql_plan | SQL 执行计划 |
| v$sql_bind_capture | 捕获 SQL 语句中绑定变量的值 |
| v$buffer_pool | 数据缓存区信息 |
| v$buffer_pool_statistics | 数据缓存区统计 |
| v$sga | SGA 内存配置信息 |
| v$share_pool | 共享池使用情况 |
| v$global_mpool | 全局内存池统计 |
| v$large_pool | 大池使用情况 |
| v$lock | 当前数据库锁信息 |
| v$spinlock | 自旋锁统计 |

### 10.2 v$session 视图 - 会话信息

```sql
-- 查看当前所有会话
SELECT
    SID,
    SERIAL#,
    USERNAME,
    STATUS,
    WAIT_EVENT,
    SQL_ID,
    PROGRAM,
    MACHINE
FROM V$SESSION
WHERE USERNAME IS NOT NULL;

-- 查看会话等待的详细信息
SELECT
    sid,
    WAIT_EVENT
FROM v$session_wait
WHERE sid = (
    SELECT sid FROM v$session WHERE username = 'TEST_USER' AND status = 'ACTIVE'
);
```

### 10.3 v$sysstat 视图 - 系统统计项信息

```sql
-- 查看关键系统统计
SELECT
    NAME,
    VALUE
FROM V$SYSSTAT
ORDER BY NAME;
```

### 10.4 v$system_event 视图 - 等待事件分析

```sql
-- 查看系统级等待事件（按等待时间排序）
SELECT
    event,
    total_waits,
    time_waited,
    ROUND(time_waited / 1000, 2) AS time_waited_sec,
    average_wait,
    time_waited_micro / 1000000 AS time_waited_sec
FROM v$system_event
WHERE event NOT IN ('SQL*Net message from client', 'SQL*Net message to client')
ORDER BY time_waited DESC
LIMIT 20;

-- 查看等待事件占比
SELECT
    event,
    time_waited,
    ROUND(time_waited * 100.0 / SUM(time_waited) OVER(), 2) AS pct
FROM v$system_event
WHERE event NOT IN ('SQL*Net message from client')
ORDER BY time_waited DESC
LIMIT 10;
```

### 10.5 v$sql 视图 - SQL 分析

```sql
-- 查看最消耗资源的 SQL
SELECT
    sql_id,
    sql_text,
    executions,
    elapsed_time / 1000000 AS elapsed_sec,
    cpu_time / 1000000 AS cpu_sec,
    buffer_gets,
    disk_reads,
    rows_processed,
    fetches,
    ROUND(buffer_gets / DECODE(executions, 0, 1, executions), 2) AS gets_per_exec,
    ROUND(elapsed_time / 1000000 / DECODE(executions, 0, 1, executions), 2) AS sec_per_exec
FROM v$sql
ORDER BY elapsed_time DESC
LIMIT 20;
```

### 10.6 v$sqlstats 视图 - SQL 统计信息

```sql
-- 查看 SQL 统计信息
SELECT
    SQL_ID,
    SQL_TEXT,
    EXECUTIONS,
    ELAPSED_TIME,
    BUFFER_GETS,
    DISK_READS,
    ROWS_PROCESSED,
    CPU_TIME
FROM V$SQLSTATS
ORDER BY ELAPSED_TIME DESC
LIMIT 10;

-- 查看某 SQL 的执行历史
SELECT
    SQL_ID,
    PLAN_HASH_VALUE,
    EXECUTIONS,
    ROUND(ELAPSED_TIME / 1000000, 2) AS ELAPSED_SEC,
    BUFFER_GETS,
    LAST_ACTIVE_TIME
FROM V$SQLSTATS
WHERE SQL_ID = '123456'
ORDER BY LAST_ACTIVE_TIME DESC;
```

### 10.7 v$sql_plan 视图 - 执行计划

```sql
-- 查看 SQL 执行计划
SELECT
    ID,
    PARENT_ID,
    DEPTH,
    OPERATION,
    OBJECT_NAME,
    OPTIONS,
    COST,
    CARDINALITY,
    BYTES,
    ACCESS_PREDICATES
FROM V$SQL_PLAN
WHERE SQL_ID = '1234567890'
ORDER BY ID;
```

### 10.8 v$buffer_pool_statistics 视图 - 缓冲区统计

```sql
-- 查看数据缓存区统计信息
SELECT
    NAME,
    DB_BLOCK_GETS,
    CONSISTENT_GETS,
    PHYSICAL_READS,
    PHYSICAL_WRITES,
    ROUND((1 - PHYSICAL_READS / DECODE(DB_BLOCK_GETS + CONSISTENT_GETS, 0, 1, DB_BLOCK_GETS + CONSISTENT_GETS)) * 100, 2) AS HIT_RATIO
FROM V$BUFFER_POOL_STATISTICS;
```

### 10.9 v$lock 视图 - 锁信息

```sql
-- 查看当前持有的锁
SELECT
    SID,
    ID1,
    ID2,
    LMODE,
    REQUEST
FROM V$LOCK;

-- 查看锁等待详情
SELECT
    L.SID,
    L.ID1,
    L.ID2,
    L.REQUEST,
    S.USERNAME,
    S.SQL_ID,
    S.WAIT_EVENT,
    S.WAIT_CLASS
FROM V$LOCK L
JOIN V$SESSION S ON L.SID = S.SID;

-- 查看事务阻塞链（谁阻塞了谁）
-- 查行锁：
SELECT S1.USERNAME || ' ( THIS SID=' || S1.SID ||' )  IS BLOCKING ' || S2.USERNAME || ' ( SID=' || S2.SID || ' ) ' AS BLOCKING_STATUS
FROM V$SESSION S1, V$LOCK L2, V$SESSION S2
WHERE S2.SID = L2.SID 
   AND L2.REQUEST IS NOT NULL
   AND L2.ID1 = S1.XID;

-- 查表锁：
SELECT S1.USERNAME || ' ( THIS SID=' || S1.SID ||' )  IS BLOCKING ' || S2.USERNAME || ' ( SID=' || S2.SID || ' ) ' AS BLOCKING_STATUS
FROM V$LOCK L1, V$SESSION S1, V$LOCK L2, V$SESSION S2
WHERE S1.SID = L1.SID 
   AND S2.SID = L2.SID
   AND L2.REQUEST IS NOT NULL
   AND L1.REQUEST IS NULL 
   AND L1.ID1 = L2.ID1;
```

### 10.10 v$sql_bind_capture 视图 - 绑定变量分析

```sql
-- 查看指定 SQL 的绑定变量
SELECT
    NAME,
    POSITION,
    DATATYPE_STRING,
    VALUE_STRING,
    LAST_CAPTURED
FROM V$SQL_BIND_CAPTURE
WHERE SQL_ID = '1234567890'
ORDER BY POSITION;

-- 查看某个 SQL 的所有执行历史绑定值
SELECT
    SQL_ID,
    NAME,
    VALUE_STRING,
    TO_CHAR(LAST_CAPTURED, 'YYYY-MM-DD HH24:MI:SS') AS CAPTURED_TIME
FROM V$SQL_BIND_CAPTURE
WHERE SQL_ID = '1234567890'
ORDER BY LAST_CAPTURED DESC;

-- 查看绑定变量捕获相关参数
SHOW PARAMETER cursor_sharing;

---

## 11. 诊断问题优化

### 11.1 诊断问题与优化SQL对照表

| 报告问题 | 严重程度 | 优化方向 | 参考章节 |
|:---|:---:|:---|:---|
| 全表扫描 (TABLE ACCESS FULL) | 🔴严重 | 创建索引 | 11.2 |
| 索引未使用 | 🔴严重 | 修复统计信息/Hint | 11.3 |
| NL驱动表大 | 🟠警告 | 改用HASH JOIN | 11.4 |
| Hash溢出 | 🟠警告 | 增大VM_BUFFER | 11.5 |
| 排序开销大 | 🟠警告 | 覆盖索引/分页优化 | 11.6 |
| 硬解析过多 | 🟡注意 | 绑定变量 | 11.7 |
| 统计信息陈旧 | 🟠警告 | 重新采集统计 | 11.8 |
| 锁争用/阻塞 | 🔴严重 | 检查并处理 | 11.9 |
| Buffer Cache命中率低 | 🟠警告 | 优化SQL/调整内存 | 11.10 |

### 11.2 全表扫描问题

**问题特征**: 执行计划中出现 `TABLE ACCESS FULL (表名)`，且表数据量较大

**诊断SQL**:
```sql
-- 查看当前SQL执行计划
SELECT SQL_ID, SQL_TEXT FROM V$SQL WHERE SQL_TEXT LIKE '%你的SQL片段%';

-- 获取执行计划
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&sql_id', NULL, 'ALL LAST'));

-- 查看表大小和索引情况
SELECT TABLE_NAME, NUM_ROWS, BLOCKS, LAST_ANALYZED
FROM USER_TAB_STATISTICS WHERE TABLE_NAME = '表名';

SELECT INDEX_NAME, COLUMN_NAME, INDEX_TYPE
FROM USER_INDEXES WHERE TABLE_NAME = '表名';
```

**优化建议**:

| 场景 | 优化SQL |
|:---|:---|
| 等值查询缺索引 | `CREATE INDEX IDX_TAB_COL ON TAB(COL);` |
| 范围查询缺索引 | `CREATE INDEX IDX_TAB_COL ON TAB(COL);` |
| 复合条件 | `CREATE INDEX IDX_TAB_C1_C2 ON TAB(COL1, COL2);` |
| 覆盖索引(减少回表) | `CREATE INDEX IDX_TAB_C1_C2 ON TAB(COL1, COL2) INCLUDE(SELECT_COL1, SELECT_COL2);` |

### 11.3 索引未使用问题

**问题特征**: 有索引但执行计划未使用，或 Hint 强制使用后性能反而下降

**诊断SQL**:
```sql
-- 查看索引状态和统计
SELECT INDEX_NAME, NUM_ROWS, DISTINCT_KEYS, BLEVEL, LEAF_BLOCKS, CLUSTERING_FACTOR
FROM USER_IND_STATISTICS WHERE TABLE_NAME = '表名';

-- 检查列统计信息
SELECT COLUMN_NAME, NUM_DISTINCT, DENSITY, NUM_NULLS, HISTOGRAM
FROM USER_TAB_COL_STATISTICS WHERE TABLE_NAME = '表名';

-- 查看绑定变量窥视
SELECT SQL_ID, PLAN_HASH_VALUE, EXECUTIONS, BUFFER_GETS
FROM V$SQL WHERE SQL_ID = '&sql_id';
```

**优化建议**:

| 问题原因 | 解决方案 |
|:---|:---|
| 统计信息缺失 | `EXEC DBMS_STATS.GATHER_TABLE_STATS('SCHEMA', '表名', CASCADE => TRUE);` |
| 选择性低 | 使用复合索引或位图索引 |
| 列上有函数 | `CREATE INDEX IDX_TAB_FUNC ON TAB(UPPER(COL));` |
| 隐式类型转换 | 改写SQL确保类型一致 |

### 11.4 NL驱动表过大问题

**问题特征**: `NESTED LOOPS` 连接，但外层(驱动表)返回大量行

**诊断SQL**:
```sql
-- 查看连接方式
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&sql_id', NULL, 'ALL LAST'));

-- 查看各表行数
SELECT TABLE_NAME, NUM_ROWS FROM USER_TAB_STATISTICS;

-- 查看执行统计
SELECT SQL_ID, EXECUTIONS, BUFFER_GETS, ROWS_PROCESSED
FROM V$SQL WHERE SQL_ID = '&sql_id';
```

**优化建议**:
```sql
-- 方案1: 强制HASH JOIN
SELECT /*+ USE_HASH(t1 t2) LEADING(t1 t2) */ *
FROM t1, t2 WHERE t1.id = t2.t1_id;

-- 方案2: 调整驱动顺序(小表在前)
SELECT /*+ LEADING(small large) USE_NL(large) */ *
FROM small_table s, large_table l WHERE s.id = l.small_id;

-- 方案3: 确保内表有索引
SELECT /*+ LEADING(t1 t2) USE_NL(t2) INDEX(t2 IDX_T2_ID) */ *
FROM t1, t2 WHERE t1.id = t2.t1_id;
```

### 11.5 Hash Join 溢出问题

**问题特征**: 执行计划中有 `TEMP` 表空间使用，`HASH JOIN` 大数据量

**诊断SQL**:
```sql
-- 查看SQL排序/Hash统计
SELECT SQL_ID, SORTS, DISK_READS, BUFFER_GETS
FROM V$SQL WHERE SQL_ID = '&sql_id';

-- 查看VM缓冲区等待
SELECT EVENT, TOTAL_WAITS, TIME_WAITED
FROM V$SYSTEM_EVENT WHERE EVENT LIKE '%vm%';

-- 查看内存参数
SHOW PARAMETER VM_BUFFER_SIZE;
```

**优化建议**:
```sql
-- 方案1: Hint减少并行度或数据量
SELECT /*+ USE_HASH(t) NO_SWAP_JOIN_INPUTS(t) */ *
FROM large_table t WHERE t.status = 'A';

-- 方案2: 分批处理
SELECT * FROM (
    SELECT t.*, ROW_NUMBER() OVER(ORDER BY id) AS rn FROM large_table t
) WHERE rn BETWEEN 1 AND 1000;

-- 方案3: 创建分区(如果是大表)
```

### 11.6 排序开销大问题

**问题特征**: `SORT ORDER BY` 或 `SORT GROUP BY` 成本高

**诊断SQL**:
```sql
-- 查看执行计划中的排序成本
SELECT ID, OPERATION, OPTIONS, COST, CARDINALITY, BYTES
FROM V$SQL_PLAN WHERE SQL_ID = '&sql_id' AND OPERATION LIKE '%SORT%';

-- 查看大排序SQL
SELECT SQL_ID, SORTS, BUFFER_GETS, ELAPSED_TIME
FROM V$SQL WHERE SORTS > 0 ORDER BY SORTS DESC FETCH FIRST 10 ROWS ONLY;
```

**优化建议**:

| 场景 | 优化SQL |
|:---|:---|
| 深分页排序 | 改用游标分页或ID范围分页 |
| 减少排序列 | 只查询需要的列 |
| 利用索引排序 | `SELECT /*+ INDEX(t IDX_COL) */ * FROM t ORDER BY col;` |
| 避免函数排序 | 改写SQL消除函数 |

```sql
-- 分页优化示例
-- 低效: SELECT * FROM t ORDER BY id OFFSET 100000 ROWS FETCH NEXT 100 ROWS;
-- 优化: 利用主键
SELECT * FROM t WHERE id > :last_id ORDER BY id FETCH NEXT 100 ROWS ONLY;
```

### 11.7 硬解析过多问题

**问题特征**: `PARSE_CALLS` 接近或等于 `EXECUTIONS`

**诊断SQL**:
```sql
-- 查看硬解析比例
SELECT SQL_ID, EXECUTIONS, PARSE_CALLS, ROUND(PARSE_CALLS/EXECUTIONS, 2) AS PARSE_RATIO
FROM V$SQL WHERE EXECUTIONS > 100
ORDER BY PARSE_RATIO DESC FETCH FIRST 20 ROWS ONLY;

-- 查看绑定变量配置
SHOW PARAMETER CURSOR_SHARING;
```

**优化建议**:
```sql
-- 方案1: 使用绑定变量
-- 避免: SELECT * FROM t WHERE id = 123;
-- 推荐: SELECT * FROM t WHERE id = :1;

-- 方案2: 设置CURSOR_SHARING(需谨慎)
ALTER SESSION SET CURSOR_SHARING = 'SIMILAR';  -- 或 'FORCE'

-- 方案3: 避免谓词中类型转换
-- 避免: SELECT * FROM t WHERE id = '123';  -- 字符串
-- 推荐: SELECT * FROM t WHERE id = 123;    -- 数字
```

### 11.8 统计信息陈旧问题

**问题特征**: 报告 `04_statistics.txt` 中 `LAST_ANALYZED` 超过7天或为NULL

**诊断SQL**:
```sql
-- 查看陈旧统计信息
SELECT TABLE_NAME, NUM_ROWS, BLOCKS, LAST_ANALYZED, STALE_STATS
FROM USER_TAB_STATISTICS
WHERE LAST_ANALYZED IS NULL 
   OR LAST_ANALYZED < SYSDATE - 7 
   OR STALE_STATS = 'YES';

-- 查看直方图情况
SELECT COLUMN_NAME, NUM_DISTINCT, NUM_BUCKETS, DENSITY
FROM USER_TAB_COL_STATISTICS 
WHERE TABLE_NAME = '表名' AND NUM_BUCKETS > 1;
```

**优化建议**:
```sql
-- 方案1: 采集表统计信息
EXEC DBMS_STATS.GATHER_TABLE_STATS(
    ownname          => 'SCHEMA_NAME',
    tabname          => 'TABLE_NAME',
    estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
    method_opt       => 'FOR ALL COLUMNS SIZE AUTO',
    cascade          => TRUE
);

-- 方案2: 采集Schema统计
EXEC DBMS_STATS.GATHER_SCHEMA_STATS(
    ownname          => 'SCHEMA_NAME',
    estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
    cascade          => TRUE
);

-- 方案3: 增量采集(只采过时的)
EXEC DBMS_STATS.GATHER_SCHEMA_STATS(
    ownname => 'SCHEMA_NAME',
    options => 'GATHER STALE'
);

-- 方案4: 锁定统计(生产稳定环境)
EXEC DBMS_STATS.LOCK_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME');
```

### 11.9 锁争用/阻塞问题

**问题特征**: 报告 `05_wait_events.txt` 中有长时间等待会话

**诊断SQL**:
```sql
-- 查看当前阻塞会话
SELECT s.SID, s.SERIAL#, s.USERNAME, s.STATUS, s.SQL_ID,
       l.TYPE AS LOCK_TYPE, l.LMODE AS LOCK_MODE, l.REQUEST AS REQUEST_MODE
FROM V$LOCK l
JOIN V$SESSION s ON l.SID = s.SID
WHERE l.REQUEST > 0 OR l.LMODE > 0;

-- 查看阻塞链
SELECT 
    BLOCKING_SESSION, SID, SERIAL#, WAIT_CLASS, EVENT, SECONDS_IN_WAIT
FROM V$SESSION 
WHERE BLOCKING_SESSION IS NOT NULL 
   OR SID IN (SELECT SID FROM V$LOCK WHERE REQUEST > 0);

-- 查看具体锁类型
SELECT ADDR, SID, TYPE, ID1, ID2, LMODE, REQUEST, BLOCK
FROM V$LOCK WHERE REQUEST > 0 OR LMODE > 0;
```

**优化建议**:
```sql
-- 方案1: 查看阻塞者执行的SQL
SELECT S.SQL_ID, S.SQL_TEXT
FROM V$SESSION S
WHERE S.SID IN (
    SELECT L1.SID FROM V$LOCK L1, V$LOCK L2
    WHERE L1.ID1 = L2.ID1 AND L1.ID2 = L2.ID2
      AND L2.REQUEST > 0 AND L1.REQUEST = 0 AND L1.BLOCK > 0
);

-- 方案2: 确认是否可以终止阻塞会话(谨慎!)
-- ALTER SYSTEM KILL SESSION 'SID,SERIAL#' IMMEDIATE;

-- 方案3: 优化长时间事务
SELECT SID, SERIAL#, SQL_ID, STATUS, START_TIME
FROM V$SESSION WHERE STATUS = 'ACTIVE' ORDER BY LOGON_TIME;

-- 方案4: 调整锁模式(应用层优化)
```

### 11.10 Buffer Cache 命中率低问题

**问题特征**: 报告 `04_statistics.txt` 中 `PHYSICAL_READS` 过高

**诊断SQL**:
```sql
-- 查看Buffer Cache命中率
SELECT NAME, DB_BLOCK_GETS, CONSISTENT_GETS, PHYSICAL_READS,
       1 - ROUND(PHYSICAL_READS / DECODE(DB_BLOCK_GETS + CONSISTENT_GETS, 0, 1, DB_BLOCK_GETS + CONSISTENT_GETS), 2) AS HIT_RATIO
FROM V$BUFFER_POOL_STATISTICS;

-- 查看物理读Top SQL
SELECT SQL_ID, DISK_READS, BUFFER_GETS, EXECUTIONS,
       ROUND(DISK_READS/DECODE(EXECUTIONS,0,1,EXECUTIONS)) AS DISK_READS_PER_EXEC
FROM V$SQL ORDER BY DISK_READS DESC FETCH FIRST 20 ROWS ONLY;
```

**优化建议**:
```sql
-- 方案1: 查看数据缓冲区大小
SHOW PARAMETER DATA_BUFFER_SIZE;

-- 方案2: 热表缓存(小表频繁访问)
SELECT /*+ CACHE(t) */ * FROM small_table t WHERE ...;

-- 方案3: 预热Buffer Cache
SELECT SQL_ID, EXECUTIONS, DISK_READS 
FROM V$SQL 
WHERE DISK_READS > 1000 
ORDER BY DISK_READS DESC;

-- 方案4: 增大Data Buffer(需重启)
-- ALTER SYSTEM SET DATA_BUFFER_SIZE = '4G' SCOPE = SPFILE;

-- 方案5: 检查SQL是否需要优化(减少不必要读取)
SELECT /*+ INDEX(t IDX_COL) */ * FROM t WHERE col = :1;
```

### 11.11 相关参考

- 执行计划分析: `execution_plan_operators.md`
- 等待事件分析: `oracle_compatibility_ref.md` 第3节
- 优化执行指南: `optimization_execution_guide.md`
```

