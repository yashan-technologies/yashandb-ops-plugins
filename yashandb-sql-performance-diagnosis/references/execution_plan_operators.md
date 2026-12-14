# YashanDB 执行计划算子详解

## 概述

执行计划是优化器将SQL转换为可执行操作的蓝图。理解执行计划中的算子是诊断SQL性能的基础。本文档详细说明YashanDB集中式版本支持的执行计划算子。

---

## 1. 数据访问路径算子

### 1.1 TABLE ACCESS FULL (全表扫描)

```
| Id  | Operation            | Name     | Rows   | Cost | Bytes |
|-----|----------------------|----------|--------|------|-------|
|   0 | SELECT STATEMENT     |          |   1000 |  500 | 80000 |
|   1 |  TABLE ACCESS FULL   | ORDERS   |   1000 |  500 | 80000 |
```

**语义**: 读取表的所有数据块，从第一个块到最后一个块。

**何时出现**:
- WHERE条件无索引可用
- 查询返回表的大部分数据（>10-20%）
- 统计信息不准确导致优化器误判
- 全表扫描代价低于索引扫描（如小表）

**性能特征**:
- 多块I/O (`db file scattered read`)
- 顺序读取，I/O效率高
- CPU消耗相对较低

**诊断关注点**:
| 检查项 | 正常值 | 异常信号 |
|:---|:---|:---|
| Rows vs 表实际行数 | ~90% | 偏差>100% → 统计信息问题 |
| Cost vs 表大小 | 成比例 | 过高 → 可能是直方图问题 |
| 是否有INDEX可用 | - | 无索引 → 建议建索引 |

**优化方向**:
1. 检查WHERE条件的列是否有索引
2. 确认统计信息是否最新
3. 考虑使用覆盖索引减少回表
4. 业务允许时可使用分区裁剪

---

### 1.2 TABLE ACCESS BY INDEX ROWID

```
| Id  | Operation                     | Name     | Rows | Cost |
|-----|-------------------------------|----------|------|------|
|   0 | SELECT STATEMENT              |          |  100 |   50 |
|   1 |  TABLE ACCESS BY INDEX ROWID  | ORDERS   |  100 |   50 |
|   2 |   INDEX RANGE SCAN            | IDX_CUST |  100 |    5 |
```

**语义**: 通过ROWID回表读取数据行。ROWID来自索引扫描。

**性能特征**:
- 单块随机I/O (`db file sequential read`)
- 回表行数决定I/O次数
- 回表代价 = RowID数 × 单块I/O成本

**何时需要优化**:
```
回表行数 / 表总行数 > 5-10% 时，全表扫描可能更优
```

**优化方向**:
1. **创建覆盖索引**: 将SELECT和WHERE列都包含在索引中
   ```sql
   -- 原SQL: SELECT order_name, amount FROM orders WHERE customer_id = :v;
   -- 优化: 创建覆盖索引
   CREATE INDEX IDX_CUST_COVER ON orders(customer_id, order_name, amount);
   ```

2. **调整统计信息**: 确保基数(CARDINALITY)准确
   ```sql
   -- 检查列统计
   SELECT COLUMN_NAME, NUM_DISTINCT, DENSITY, NUM_NULLS
   FROM USER_TAB_COL_STATISTICS
   WHERE TABLE_NAME = 'ORDERS';
   ```

3. **使用Hint强制索引(临时)**:
   ```sql
   SELECT /*+ INDEX(orders IDX_CUST) */ * FROM orders WHERE customer_id = :v;
   ```

---

### 1.3 TABLE ACCESS BY LOCAL INDEX ROWID (分区表)

**语义**: 使用本地索引回表读取分区表数据。

**特征**: 计划中会显示分区操作符 `PARTITION LIST (ITERATOR/LIST/CANGE)`

```
| Id  | Operation                          | Name     |
|-----|------------------------------------|----------|
|   0 | SELECT STATEMENT                   |          |
|   1 |  TABLE ACCESS BY LOCAL INDEX ROWID | ORDERS   |
|   2 |   INDEX RANGE SCAN                 | IDX_PART |
|   3 |    PARTITION LIST (ITERATOR)       |          |
```

**优化关注点**:
- 确保查询能触发分区裁剪(Partition Pruning)
- 检查WHERE条件是否使用分区键

---

## 2. 索引扫描算子

### 2.1 INDEX UNIQUE SCAN (唯一索引扫描)

```
| Id  | Operation           | Name      | Rows | Cost |
|-----|---------------------|-----------|------|------|
|   0 | SELECT STATEMENT    |           |    1 |    2 |
|   1 |  TABLE ACCESS BY... | EMPLOYEES |    1 |    2 |
|   2 |   INDEX UNIQUE SCAN | PK_EMP    |    1 |    1 |
```

**语义**: 通过唯一索引查找单行数据。

**何时使用**:
- 主键查询
- 唯一索引列的等值查询
- 返回最多1行的查询

**性能**: 最优，I/O次数 = 索引高度 + 1次回表

**Cost计算**:
```
Cost = BLEVEL + CEIL(NumLeafBlocks * selectivity) + CEIL(ClusteringFactor * selectivity)
```

---

### 2.2 INDEX RANGE SCAN (索引范围扫描)

```
| Id  | Operation          | Name      | Rows | Cost |
|-----|--------------------|-----------|------|------|
|   0 | SELECT STATEMENT   |           |  100 |   15 |
|   1 |  INDEX RANGE SCAN  | IDX_CUST  |  100 |   15 |
```

**语义**: 扫描索引键值在指定范围内的所有索引条目。

**适用条件**:
- 等值查询: `WHERE col = value`
- 范围查询: `WHERE col > value`, `WHERE col BETWEEN a AND b`
- 前导列等值 + 后继列范围: `WHERE col1 = v1 AND col2 > v2`

**性能特征**:
- 从索引起始点扫描到结束点
- 扫描范围 = 满足条件的索引条目数

**诊断关注点**:
| 现象 | 可能原因 | 解决方案 |
|:---|:---|:---|
| 返回行数远大于预期 | 统计信息陈旧 | 收集统计信息 |
| 范围很大但表很小 | 索引选择不当 | 检查索引列顺序 |
| 全索引扫描 | 非前导列查询 | 创建新索引或覆盖索引 |

---

### 2.3 INDEX RANGE SCAN DESCENDING

**语义**: 降序扫描索引，结果已排序。

```
| Id  | Operation                   | Name   |
|-----|-----------------------------|--------|
|   1 |  INDEX RANGE SCAN DESCENDING| IDX_1  |
```

**用途**:
- `ORDER BY col DESC`
- `MAX(col)` 查询
- `WHERE col < value ORDER BY col DESC`

**优化**: 索引本身已排序，避免额外SORT操作

---

### 2.4 INDEX FULL SCAN (索引全扫描)

```
| Id  | Operation      | Name   | Rows | Cost |
|-----|----------------|--------|------|------|
|   0 | SELECT STATEMENT|        | 1000 |  200 |
|   1 |  INDEX FULL SCAN| IDX_1 | 1000 |  200 |
```

**语义**: 从索引第一个叶块扫描到最后一个叶块。

**何时出现**:
- `SELECT col1, col2 FROM t ORDER BY col1` (覆盖索引可避免排序)
- 无合适索引时的替代方案

**特征**:
- 单块I/O (`db file sequential read`)
- 结果有序（索引键顺序）
- 可避免SORT ORDER BY

---

### 2.5 INDEX FAST FULL SCAN (索引快速全扫描)

```
| Id  | Operation           | Name   | Rows | Cost |
|-----|---------------------|--------|------|------|
|   0 | SELECT STATEMENT    |        | 1000 |   50 |
|   1 |  INDEX FAST FULL SCAN| IDX_1 | 1000 |   50 |
```

**语义**: 多块读取扫描整个索引结构（不按索引键顺序）。

**何时使用**:
- 查询列都在索引中（索引覆盖）
- `COUNT(*)`, `MIN()`, `MAX()` 查询
- 不需要结果排序

**与INDEX FULL SCAN区别**:
| 特性 | INDEX FULL SCAN | INDEX FAST FULL SCAN |
|:---|:---|:---|
| I/O方式 | 单块顺序读 | 多块随机读 |
| 结果有序 | 是 | 否 |
| 可避免回表 | 仅索引列 | 仅索引列 |
| 并行支持 | 是 | 是 |

---

### 2.6 INDEX SKIP SCAN (索引跳跃扫描)

```
| Id  | Operation       | Name   |
|-----|-----------------|--------|
|   1 |  INDEX SKIP SCAN| IDX_AB |
```

**语义**: 跳过索引前导列进行扫描。

**适用场景**:
```sql
-- 索引: (status, created_date)
-- 查询: WHERE created_date > '2024-01-01' (未使用status)
SELECT * FROM orders WHERE created_date > '2024-01-01';
```

**原理**: 将复合索引当作多个小索引使用

**何时有效**:
- 前导列唯一值少（如性别、状态）
- 后继列选择性好
- 返回数据量小

---

### 2.7 INDEX JOIN (索引连接)

```
| Id  | Operation       | Name   |
|-----|-----------------|--------|
|   1 |  VIEW           |        |
|   2 |   HASH JOIN     |        |
|   3 |    INDEX ...    | IDX_1  |
|   4 |    INDEX ...    | IDX_2  |
```

**语义**: 通过HASH JOIN连接多个索引，避免访问表数据。

**适用**: SELECT列都在索引中，可完全避免回表

---

## 3. 表连接算子

### 3.1 NESTED LOOPS (嵌套循环连接)

```
| Id  | Operation          | Name     | Rows | Cost |
|-----|-------------------|----------|------|------|
|   0 | SELECT STATEMENT  |          | 1000 |  150 |
|   1 |  NESTED LOOPS     |          | 1000 |  150 |
|   2 |   TABLE ACCESS ...| T1       |  100 |   10 |
|   3 |   TABLE ACCESS ...| T2       |   10 |    1 |
```

**执行逻辑**:
```python
for row_t1 in t1_rows:          # 外层循环
    for row_t2 in t2_rows:       # 内层循环
        if row_t1.join_col == row_t2.join_col:
            yield combine(row_t1, row_t2)
```

**成本公式**:
```
Total Cost = Cost(t1_access) + Rows(t1) × Cost(t2_index_access)
```

**最佳场景**:
| 条件 | 说明 | 影响 |
|:---|:---|:---|
| 驱动表小 | 驱动行数少，内层循环次数少 | 🔴 关键 |
| 被驱动表有索引 | 内层循环为索引查找O(log n) | 🔴 关键 |
| 返回少量数据 | 适合OLTP场景 | ✅ 适合 |
| 等值连接 | 支持所有索引类型 | ✅ 适合 |

**性能陷阱**:

1. **驱动表过大**:
```
驱动表100万行 × 被驱动表扫描 = 灾难性性能
```

2. **被驱动表无索引**:
```
NESTED LOOPS + TABLE ACCESS FULL = 退化为笛卡尔积
```

3. **错误驱动顺序**:
```
小表应作为驱动表，大表应有索引
```

**Hint控制**:
```sql
-- 强制NL连接
SELECT /*+ USE_NL(t1 t2) */ * FROM t1, t2 WHERE t1.id = t2.t1_id;

-- 指定驱动表
SELECT /*+ LEADING(t1 t2) */ * FROM t1, t2 WHERE t1.id = t2.t1_id;

-- 完整示例
SELECT /*+ LEADING(small big) USE_NL(big) INDEX(big IDX_JOIN_COL) */ 
       *
FROM small_table small, big_table big
WHERE small.id = big.small_id;
```

**优化建议**:
```
1. 确认驱动表数据量 (加FIRST_ROWS(n)观察)
2. 确认被驱动表连接列有索引
3. 使用NO_USE_NL强制禁用
4. 考虑改写为HASH JOIN
```

---

### 3.2 HASH JOIN (哈希连接)

```
| Id  | Operation          | Name     | Rows | Cost |
|-----|-------------------|----------|------|------|
|   0 | SELECT STATEMENT  |          | 1000 |  200 |
|   1 |  HASH JOIN        |          | 1000 |  200 |
|   2 |   TABLE ACCESS... | T1       |  100 |   20 |
|   3 |   TABLE ACCESS... | T2       |10000 |  180 |
```

**执行逻辑**:
```python
# Phase 1: Build - 读取小表，建立哈希表
hash_table = build_hash_table(small_table)

# Phase 2: Probe - 扫描大表，探测哈希表
for row_big in big_table:
    if match := hash_table.lookup(row_big.join_col):
        yield combine(match, row_big)
```

**最佳场景**:
| 条件 | 说明 |
|:---|:---|
| 等值连接 | `t1.col = t2.col` |
| 大表关联 | 内存无法容纳时自动溢出到磁盘 |
| 无合适索引 | 无法使用NESTED LOOPS |
| 小表可放入内存 | PGA充足时效率高 |

**Cost计算**:
```
Build Cost = Cost(read small table) + Cost(build hash table)
Probe Cost = Cost(read big table) + Cost(probe hash table)
Total = Build + Probe
```

**性能陷阱**:

1. **小表过大，溢出到磁盘**:
```
症状: HASH JOIN + TEMP字样出现在执行计划中
解决: 增加HASH_AREA_SIZE或PGA_AGGREGATE_TARGET
```

2. **哈希冲突严重**:
```
症状: 大表重复扫描
原因: 连接列重复值多
```

3. **内存不足导致多轮溢出**:
```
监控: V$SQL_WORKAREA_HISTOGRAM
优化: 增加PGA或分批处理
```

**Hint控制**:
```sql
-- 强制HASH JOIN
SELECT /*+ USE_HASH(t1 t2) */ * FROM t1, t2 WHERE t1.id = t2.t1_id;

-- 指定Build表（通常是较小的）
SELECT /*+ LEADING(t1 t2) */ * FROM t1, t2 WHERE t1.id = t2.t1_id;

-- 禁用HASH JOIN
SELECT /*+ NO_USE_HASH(t1 t2) */ * FROM t1, t2 WHERE t1.id = t2.t1_id;

-- 完整示例
SELECT /*+ LEADING(small big) USE_HASH(small big) */
       *
FROM small_table small, big_table big
WHERE small.id = big.small_id;
```

**参数调优**:
```sql
-- 查看PGA使用
SELECT * FROM V$PGASTAT WHERE NAME LIKE '%workarea%';

-- 调整会话级PGA
ALTER SESSION SET PGA_AGGREGATE_TARGET = 2147483648;  -- 2GB
```

---

### 3.3 SORT MERGE JOIN (排序合并连接)

```
| Id  | Operation          | Name     | Rows | Cost |
|-----|-------------------|----------|------|------|
|   0 | SELECT STATEMENT  |          | 1000 |  300 |
|   1 |  MERGE JOIN       |          | 1000 |  300 |
|   2 |   SORT JOIN       | T1       |  100 |   50 |
|   3 |   SORT JOIN       | T2       |10000 |  250 |
|   4 |    TABLE ACCESS...| T1       |  100 |   20 |
|   5 |    TABLE ACCESS...| T2       |10000 |  180 |
```

**执行逻辑**:
```python
# Phase 1: 排序两表
sorted_t1 = sort(t1, on join_col)
sorted_t2 = sort(t2, on join_col)

# Phase 2: 合并
i, j = 0, 0
while i < len(sorted_t1) and j < len(sorted_t2):
    if sorted_t1[i].join_col < sorted_t2[j].join_col:
        i += 1
    elif sorted_t1[i].join_col > sorted_t2[j].join_col:
        j += 1
    else:
        # 值相等，产出所有匹配行
        yield combine_all_matches(sorted_t1[i], sorted_t2[j])
```

**适用场景**:
| 场景 | 说明 |
|:---|:---|
| 非等值连接 | `t1.col > t2.col`, `t1.col BETWEEN t2.a AND t2.b` |
| 数据已排序 | 连接列有索引，结果可能有序 |
| 内存充足 | 排序操作在内存中完成 |
| 两表都很大 | NL和HASH都不适合时的备选 |

**性能陷阱**:

1. **排序开销大**:
```
症状: SORT出现在执行计划中
原因: 连接列无索引，排序在内存或磁盘完成
```

2. **磁盘排序**:
```
症状: TEMP表空间使用高
监控: V$TEMPSEG_USAGE
```

3. **不适合不等值连接**:
```
等值连接通常HASH JOIN更优
```

**Hint控制**:
```sql
-- 强制MERGE JOIN
SELECT /*+ USE_MERGE(t1 t2) */ * FROM t1, t2 WHERE t1.id >= t2.t1_id;

-- 完整示例
SELECT /*+ LEADING(t1 t2) USE_MERGE(t1 t2) */
       *
FROM t1, t2
WHERE t1.id >= t2.id;
```

---

### 3.4 CARTESIAN PRODUCT (笛卡尔积)

```
| Id  | Operation           | Name   |
|-----|---------------------|--------|
|   1 |  MERGE JOIN CARTESIAN|        |
|   2 |   TABLE ACCESS FULL | T1     |
|   3 |   BUFFER SORT      | T2     |
```

**语义**: 两表无条件连接的产物。

**通常由错误SQL或中间结果产生**:
```sql
-- 错误: 忘记JOIN条件
SELECT * FROM t1, t2;  -- 笛卡尔积!

-- 正确
SELECT * FROM t1 JOIN t2 ON t1.id = t2.t1_id;
```

**性能**: 灾难性，通常应避免

---

## 4. 聚合与排序算子

### 4.1 SORT ORDER BY

```
| Id  | Operation       | Name      | Rows | Cost |
|-----|-----------------|-----------|------|------|
|   0 | SELECT STATEMENT|           | 1000 |  150 |
|   1 |  SORT ORDER BY  |           | 1000 |  150 |
|   2 |   TABLE ACCESS..| ORDERS    |10000 |   50 |
```

**语义**: 显式排序操作。

**何时出现**:
- `ORDER BY`子句
- `DISTINCT`
- `GROUP BY` (无索引时)
- `UNION/INTERSECT/MINUS`
- 集合操作

**排序类型**:
| 类型 | 内存 | 磁盘 |
|:---|:---|:---|
| MEMORY | SORT_AREA_SIZE内完成 | ❌ |
| DISK | 超出内存溢出到TEMP | 🔴 |

**诊断关注点**:
```
1. 观察执行计划中是否有P=或T=标记
   - P= : Parallel execution
   - T= : Temp space used

2. 检查排序行数 vs 可用内存
```

**优化方向**:

1. **利用索引消除排序**:
```sql
-- 已有索引: CREATE INDEX IDX_ORD ON orders(order_date, customer_id);

-- 查询利用索引有序性
SELECT * FROM orders WHERE order_date >= SYSDATE - 30 
ORDER BY order_date, customer_id;  -- 索引覆盖，无需排序
```

2. **调整排序内存**:
```sql
ALTER SESSION SET SORT_AREA_SIZE = 104857600;  -- 100MB
```

3. **Hint控制**:
```sql
-- 强制内存排序
SELECT /*+ORDERED*/ * FROM orders ORDER BY order_date;

-- NO_ORDER_DENSE_RANK, NO_ORDER_SUBQUERY 等优化
```

---

### 4.2 SORT GROUP BY

```
| Id  | Operation       | Name      | Rows | Cost |
|-----|-----------------|-----------|------|------|
|   0 | SELECT STATEMENT|           |   50 |  100 |
|   1 |  SORT GROUP BY  |           |   50 |  100 |
|   2 |   TABLE ACCESS..| ORDERS    |10000 |   50 |
```

**语义**: 先排序再分组聚合。

**何时出现**:
- `GROUP BY` 列无索引
- 聚合函数非标量聚集
- 混合聚合(`GROUP BY ROLLUP/CUBE`)

---

### 4.3 HASH GROUP BY

```
| Id  | Operation       | Name      | Rows | Cost |
|-----|-----------------|-----------|------|------|
|   0 | SELECT STATEMENT|           |   50 |   60 |
|   1 |  HASH GROUP BY  |           |   50 |   60 |
|   2 |   TABLE ACCESS..| ORDERS    |10000 |   50 |
```

**语义**: 使用哈希表进行分组聚合，无需排序。

**何时优化器选择HASH GROUP BY**:
- 数据量大
- 内存充足
- 无`ORDER BY`需求

**优化方向**:
```sql
-- 如需排序，可添加ORDER BY强制使用SORT
SELECT /*+SORT*/ department_id, COUNT(*) 
FROM employees 
GROUP BY department_id 
ORDER BY department_id;
```

---

### 4.4 WINDOW SORT (窗口函数排序)

```
| Id  | Operation       | Name      | Rows | Cost |
|-----|-----------------|-----------|------|------|
|   0 | SELECT STATEMENT|           | 1000 |  200 |
|   1 |  WINDOW SORT    |           | 1000 |  200 |
|   2 |   TABLE ACCESS..| ORDERS    |10000 |   50 |
```

**语义**: 窗口函数所需的排序操作。

**诊断**: 检查是否可利用索引消除排序

---

## 5. 子查询与视图算子

### 5.1 SUBQUERY SCALAR (标量子查询)

```
| Id  | Operation          | Name      |
|-----|-------------------|-----------|
|   1 |  TABLE ACCESS FULL| T1        |
|   2 |   SCALAR SUBQUERY |           |
|   3 |    TABLE ACCESS...| T2        |
```

**语义**: 对每行执行一次子查询。

**性能陷阱**:
```
N行 × M行子查询 = N×M次子查询执行
```

**优化方向**:
1. 改写为JOIN
2. 使用LATERAL JOIN
3. 添加结果缓存

---

### 5.2 UNALL / UNION / MINUS

```
| Id  | Operation       | Name      |
|-----|-----------------|-----------|
|   0 | SELECT STATEMENT|           |
|   1 |  UNION-ALL      |           |
|   2 |   TABLE ACCESS..| T1        |
|   3 |   TABLE ACCESS..| T2        |
```

| 算子 | 说明 | 去重 |
|:---|:---|:---|
| `UNION-ALL` | 合并所有行 | ❌ 无 |
| `UNION` | 合并并去重 | ✅ 排序去重 |
| `MINUS` | 差集 | ✅ 排序去重 |

**优化建议**: 优先使用`UNION-ALL`，只在需要去重时使用`UNION`

---

### 5.3 VIEW

```
| Id  | Operation       | Name      |
|-----|-----------------|-----------|
|   1 |  VIEW           |           |
|   2 |   HASH JOIN     |           |
```

**语义**: 物化视图或复杂子查询的包装算子。

**优化关注**: 检查VIEW定义是否可合并/简化

---

## 6. 并行执行算子

### 6.1 PX COORDINATOR / PX SEND/RECEIVE

```
| Id  | Operation           | Name     | TQ |IN-OUT| Pstart| Pstop |
|-----|---------------------|----------|----|------|-------|-------|
|   0 | SELECT STATEMENT    |          |    |      |       |       |
|   1 |  PX COORDINATOR      |          |    |      |       |       |
|   2 |   PX SEND (QC)       | :TQ10000 | Q1 | P->S |       |       |
|   3 |    HASH JOIN         |          | Q1 | PCWP |       |       |
|   4 |     PX RECEIVE       |          | Q1 | PCWP |       |       |
|   5 |      PX SEND (PD)    | :TQ10001 | Q1 | S->P |       |       |
|   6 |       TABLE ACCESS F| T1       | Q1 | P->P |    1  |     4  |
```

**并行执行标记**:
| 标记 | 含义 |
|:---|:---|
| `IN-OUT: P->P` | 并行到并行 |
| `IN-OUT: P->S` | 并行到串行 |
| `IN-OUT: S->P` | 串行到并行 |
| `Pstart/Pstop` | 分区范围 |

**诊断关注点**:
```
1. Data Flow Operations (DFO)
   - 单DFO: 一个查询只需一轮并行
   - 多DFO: 多轮并行交换，开销大

2. 并行度是否均匀分布

3. 是否存在S->P转换 (性能瓶颈)
```

---

## 7. 执行计划诊断速查

### 7.1 问题算子识别

| 问题 | 特征 | 优先级 |
|:---|:---|:---:|
| TABLE ACCESS FULL (大表) | Cost高，无索引 | 🔴 |
| NESTED LOOPS (大驱动表) | 外层Rows大 | 🔴 |
| SORT (磁盘) | TEMP空间使用 | 🔴 |
| CARTESIAN PRODUCT | 无条件连接 | 🔴 |
| 多层视图嵌套 | VIEW算子过多 | 🟠 |
| 全索引扫描 | INDEX FULL/FAST FULL | 🟡 |

### 7.2 优化器决策检查清单

```
□ 1. 统计信息是否最新?
□ 2. 预估行数 vs 实际行数偏差?
□ 3. 索引是否可用?
□ 4. 连接顺序是否合理?
□ 5. 连接方式是否合适?
□ 6. 是否需要排序? 能否利用索引?
□ 7. 是否存在隐式类型转换?
□ 8. 绑定变量是否导致计划不优?
```

### 7.3 DBMS_XPLAN 格式化选项

```sql
-- 标准格式
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(sql_id, NULL, 'TYPICAL'));

-- 显示所有信息
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(sql_id, NULL, 'ALL'));

-- 显示最后执行统计
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(sql_id, NULL, 'ALL LAST'));

-- 显示peeked绑定变量
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(sql_id, NULL, 'ALL +PEEKED_BINDS'));

-- 显示备注信息
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(sql_id, NULL, 'BASIC +ROWS +COST +BYTES'));
```
