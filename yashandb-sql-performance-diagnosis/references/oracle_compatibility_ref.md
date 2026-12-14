# YashanDB 与 Oracle 兼容性参考

## 1. 诊断视图完整映射

### 1.1 性能分析视图

| Oracle 视图 | YashanDB 视图 | 用途 | 关键字段 |
|:---|:---|:---|:---|
| `V$SQL` | `V$SQL` | 共享池SQL统计 | `SQL_ID`, `SQL_TEXT`, `EXECUTIONS`, `ELAPSED_TIME`, `BUFFER_GETS` |
| `V$SQLAREA` | `V$SQLAREA` | SQL汇总统计 | `BUFFER_GETS_PER_EXEC`, `ROWS_PROCESSED`, `PARSE_CALLS` |
| `V$SQL_PLAN` | `V$SQL_PLAN` | 执行计划信息 | `OPERATION`, `OPTIONS`, `OBJECT_NAME`, `CARDINALITY`, `COST` |
| `V$SQL_PLAN_STATISTICS_ALL` | `V$SQL_PLAN_STATISTICS_ALL` | 计划实际统计 | `LAST_OUTPUT_ROWS`, `LAST_CR_BUFFER_GETS` |
| `V$SQL_WORKAREA_HISTOGRAM` | `V$SQL_WORKAREA_HISTOGRAM` | 工作区直方图 | `LOW_OPTIMAL_SIZE`, `HIGH_OPTIMAL_SIZE`, `OPTIMAL_EXECUTIONS` |
| `V$SQL_OPTIMIZER_ENV` | `V$SQL_OPTIMIZER_ENV` | 优化器环境 | `NAME`, `VALUE` |

### 1.2 会话与等待事件

| Oracle 视图 | YashanDB 视图 | 用途 | 关键字段 |
|:---|:---|:---|:---|
| `V$SESSION` | `V$SESSION` | 会话信息 | `SID`, `SERIAL#`, `STATUS`, `SQL_ID`, `EVENT`, `USERNAME` |
| `V$SESSION_WAIT` | `V$SESSION_WAIT` | 当前等待 | `EVENT`, `P1TEXT`, `P2TEXT`, `P3TEXT`, `WAIT_TIME` |
| `V$SESSION_EVENT` | `V$SESSION_EVENT` | 会话历史等待 | `EVENT`, `TOTAL_WAITS`, `TIME_WAITED`, `AVERAGE_WAIT` |
| `V$SESSION_LONGOPS` | `V$SESSION_LONGOPS` | 长操作进度 | `OPNAME`, `SOFAR`, `TOTALWORK`, `ELAPSED_SECONDS` |
| `V$SESSION_WAIT_CLASS` | `V$SESSION_WAIT_CLASS` | 等待类别统计 | `WAIT_CLASS`, `TOTAL_WAITS`, `TIME_WAITED` |
| `V$PROCESS` | `V$PROCESS` | 进程信息 | `PID`, `SPID`, `PROGRAM`, `PGA_USED_MEM` |

### 1.3 系统级视图

| Oracle 视图 | YashanDB 视图 | 用途 | 关键字段 |
|:---|:---|:---|:---|
| `V$SYSTEM_EVENT` | `V$SYSTEM_EVENT` | 系统等待事件汇总 | `EVENT`, `TOTAL_WAITS`, `TOTAL_TIMEOUTS`, `TIME_WAITED` |
| `V$SYSTEM_PARAMETER` | `V$SYSTEM_PARAMETER` | 系统参数 | `NAME`, `VALUE`, `ISDEFAULT`, `ISSYS_MODIFIABLE` |
| `V$INSTANCE` | `V$INSTANCE` | 实例信息 | `INSTANCE_NUMBER`, `HOST_NAME`, `VERSION`, `STATUS` |
| `V$SGA` | `V$SGA` | SGA内存组件 | `NAME`, `VALUE`, `UNIT` |
| `V$SGAINFO` | `V$SGAINFO` | SGA详细信息 | `NAME`, `SIZE`, `RESIZEABLE` |
| `V$PGASTAT` | `V$PGASTAT` | PGA统计 | `NAME`, `VALUE` |
| `V$BUFFER_POOL_STATISTICS` | `V$BUFFER_POOL_STATISTICS` | Buffer Pool统计 | `NAME`, `SET_MSIZE`, `CNUM_REPL`, `CNUM_SET` |

### 1.4 锁与Latch

| Oracle 视图 | YashanDB 视图 | 用途 | 关键字段 |
|:---|:---|:---|:---|
| `V$LOCK` | `V$LOCK` | 当前锁信息 | `ADDR`, `SID`, `TYPE`, `ID1`, `ID2`, `LMODE`, `REQUEST` |
| `V$LOCKED_OBJECT` | `V$LOCKED_OBJECT` | 被锁对象 | `SESSION_ID`, `ORACLE_USERNAME`, `OBJECT_NAME`, `LOCKED_MODE` |
| `V$LATCH` | `V$LATCH` | Latch统计 | `LATCH#`, `NAME`, `GETS`, `MISSES`, `SLEEPS` |
| `V$LATCH_MISSES` | `V$LATCH_MISSES` | Latch争用详情 | `PARENT_NAME`, `WHERE`, `NWFAIL_COUNT` |

### 1.5 统计信息与对象

| Oracle 视图 | YashanDB 视图 | 用途 | 关键字段 |
|:---|:---|:---|:---|
| `DBA_TAB_STATISTICS` | `DBA_TAB_STATISTICS` | 表统计信息 | `TABLE_NAME`, `NUM_ROWS`, `BLOCKS`, `LAST_ANALYZED` |
| `DBA_IND_STATISTICS` | `DBA_IND_STATISTICS` | 索引统计信息 | `INDEX_NAME`, `NUM_ROWS`, `DISTINCT_KEYS`, `BLEVEL` |
| `DBA_TAB_COL_STATISTICS` | `DBA_TAB_COL_STATISTICS` | 列统计信息 | `TABLE_NAME`, `COLUMN_NAME`, `NUM_DISTINCT`, `DENSITY` |
| `DBA_TAB_HISTOGRAMS` | `DBA_TAB_HISTOGRAMS` | 直方图信息 | `TABLE_NAME`, `COLUMN_NAME`, `ENDPOINT_VALUE` |
| `DBA_INDEXES` | `DBA_INDEXES` | 索引定义 | `INDEX_NAME`, `INDEX_TYPE`, `UNIQUENESS`, `TABLE_NAME` |
| `DBA_TABLES` | `DBA_TABLES` | 表定义 | `TABLE_NAME`, `NUM_ROWS`, `BLOCKS`, `PARTITIONED` |

### 1.6 AWR/ASH历史数据

| Oracle 视图 | YashanDB 视图 | 用途 | 关键字段 |
|:---|:---|:---|:---|
| `DBA_HIST_SNAPSHOT` | `DBA_HIST_SNAPSHOT` | 快照信息 | `SNAP_ID`, `BEGIN_INTERVAL_TIME`, `END_INTERVAL_TIME` |
| `DBA_HIST_SQLSTAT` | `DBA_HIST_SQLSTAT` | AWR SQL统计 | `SQL_ID`, `ELAPSED_TIME_DELTA`, `BUFFER_GETS_DELTA`, `DISK_READS_DELTA` |
| `DBA_HIST_SQL_PLAN` | `DBA_HIST_SQL_PLAN` | AWR执行计划 | `SQL_ID`, `PLAN_HASH_VALUE`, `OPERATION`, `OPTIONS` |
| `DBA_HIST_SYSTEM_EVENT` | `DBA_HIST_SYSTEM_EVENT` | 系统等待事件历史 | `EVENT`, `TOTAL_WAIT_TIME_DELTA`, `WAIT_COUNT_DELTA` |
| `DBA_HIST_BG_EVENT_SUMMARY` | `DBA_HIST_BG_EVENT_SUMMARY` | 后台事件历史 | `EVENT_ID`, `TOTAL_WAITS`, `TIME_WAITED` |
| `DBA_HIST_OSSTAT` | `DBA_HIST_OSSTAT` | 操作系统统计 | `STAT_NAME`, `VALUE` |
| `DBA_HIST_PARAMETER_NAME` | `DBA_HIST_PARAMETER_NAME` | 参数历史 | `PARAMETER_NAME`, `HASH_VALUE` |

### 1.7 SQLAWR相关视图

SQLAWR是针对单个SQL的性能历史报告，与AWR配合使用：

| 视图 | 用途 | 关键字段 |
|:---|:---|:---|
| `DBA_HIST_SQLSTAT` | SQL历史统计 | `SQL_ID`, `ELAPSED_TIME_DELTA`, `BUFFER_GETS_DELTA`, `DISK_READS_DELTA`, `PLAN_HASH_VALUE` |
| `DBA_HIST_SQL_PLAN` | SQL历史执行计划 | `SQL_ID`, `PLAN_HASH_VALUE`, `TIMESTAMP` |
| `DBA_HIST_SQLTEXT` | SQL文本 | `SQL_ID`, `SQL_TEXT` |
| `DBA_HIST_SQL_BIND_VARIABLE` | 绑定变量历史 | `SQL_ID`, `NAME`, `POSITION`, `VALUE` |
| `V$SQL` | 当前共享池SQL | `SQL_ID`, `EXECUTIONS`, `ELAPSED_TIME`, `BUFFER_GETS` |

**SQLAWR vs AWR区别**:
- **AWR**: 系统级性能快照，包含Top SQL汇总
- **SQLAWR**: 单个SQL的详细历史，可追踪SQL性能变化趋势

---

## 2. Trace 事件详解

### 2.1 10046 SQL跟踪事件

**启用方式**:
```sql
-- 会话级启用
ALTER SESSION SET EVENTS '10046 TRACE NAME CONTEXT FOREVER, LEVEL 12';

-- 指定会话启用 (需DBA权限)
EXEC DBMS_MONITOR.SESSION_TRACE_ENABLE(SESSION_ID => :sid, SERIAL_NUM => :serial, WAITS => TRUE, BINDS => TRUE);

-- 关闭跟踪
ALTER SESSION SET EVENTS '10046 TRACE NAME CONTEXT OFF';
```

**Trace级别**:
| Level | 内容 | 适用场景 |
|:---:|:---|:---|
| 1 | 执行统计、错误信息 | 基础性能分析 |
| 4 | Level 1 + 绑定变量 | 绑定变量分析 |
| 8 | Level 1 + 等待事件 | 等待瓶颈分析 |
| 12 | Level 1 + 绑定变量 + 等待事件 | 完整诊断 |

**Trace文件位置**: 通常在 `$YASHAN_BASE/diag/trace/` 或通过 `V$DIAG_INFO` 查询

```sql
SELECT VALUE FROM V$DIAG_INFO WHERE NAME = 'Default Trace File';
```

### 2.2 10053 CBO优化器跟踪

**启用方式**:
```sql
-- 会话级启用
ALTER SESSION SET EVENTS '10053 TRACE NAME CONTEXT FOREVER, LEVEL 1';

-- 关闭跟踪
ALTER SESSION SET EVENTS '10053 TRACE NAME CONTEXT OFF';
```

**Trace内容解读**:
```
Stage: Parsing
  ↓
Stage: Query Transformation
  ↓
Stage: Cost Estimation
  ↓
Stage: Plan Generation
  ↓
Stage: Row Source Generation
```

**Level说明**:
- Level 1: 标准跟踪
- Level 2: 详细成本计算
- Level 4: 执行计划搜索过程

### 2.3 其他常用跟踪事件

| Event | 用途 | 示例 |
|:---|:---|:---|
| `10032` | 排序操作跟踪 | `ALTER SESSION SET EVENTS '10032 TRACE NAME CONTEXT FOREVER';` |
| `10033` | 排序内存分配 | 跟踪排序扩展到磁盘 |
| `10045` | 统计收集跟踪 | `DBMS_STATS` 采样跟踪 |
| `10051` | OPI调用跟踪 | 网络层调用 |
| `10200` | Consistent Read检查 | 检查CR块生成 |
| `10201` | Consistent Read视图跟踪 | CR维护 |
| `10704` | 锁获取信息 | 详细锁排队信息 |
| `10995` | 共享池引用计数错误 | 内存错误检测 |

---

## 3. 等待事件详解

### 3.1 I/O类等待

| 等待事件 | 含义 | 根因 | 优化方向 |
|:---|:---|:---|:---|
| `db file sequential read` | 单块顺序读 | 索引扫描、回表、在线重做 | 减少回表、I/O优化 |
| `db file scattered read` | 多块散列读 | 全表扫描、分区扫描 | 创建索引、统计信息 |
| `db file parallel read` | 多块并行读 | 并行查询 | 检查并行度 |
| `direct path read` | 直接路径读 | 排序溢出、并行扫描 | 内存优化、增加PGA |
| `direct path write` | 直接路径写 | 批量加载、排序溢出 | 批量操作 |
| `log file parallel write` | 日志并行写 | 频繁提交、I/O慢 | 减少提交频率 |
| `log file sync` | 日志同步 | 频繁COMMIT/ROLLBACK | 批量提交优化 |

### 3.2 锁类等待

| 等待事件 | 含义 | 根因 | 优化方向 |
|:---|:---|:---|:---|
| `enq: TX - row lock contention` | 行锁争用 | 多会话更新同一行 | 业务错峰、减少事务 |
| `enq: TX - index contention` | 索引叶块分裂 | 高并发索引插入 | 分区索引 |
| `enq: TM - DML lock` | DML锁等待 | 外键无索引、锁定表 | 创建外键索引 |
| `enq: UL` | 用户锁 | 应用自定义锁 | 检查锁持有时间 |
| `buffer busy waits` | 缓冲区忙 | 热点块争用 | 减少并发、散列分区 |

### 3.3 内存类等待

| 等待事件 | 含义 | 根因 | 优化方向 |
|:---|:---|:---|:---|
| `latch: shared pool` | 共享池Latch | 硬解析过多 | 绑定变量、减少解析 |
| `latch: library cache` | 库缓存Latch | SQL未共享 | SQL规范化 |
| `latch: cache buffers chains` | CBC Latch | 热点数据访问 | 散列分区、逻辑读优化 |
| `latch: library cache pin` | 游标锁争用 | 频繁执行/解析 | 固定执行计划 |
| ` PGA memory operation` | PGA操作 | PGA不足 | 调整PGA_AGGREGATE_TARGET |

### 3.4 网络类等待

| 等待事件 | 含义 | 根因 | 优化方向 |
|:---|:---|:---|:---|
| `SQL*Net message from client` | 等待客户端 | 正常等待 | 检查应用响应 |
| `SQL*Net message to client` | 发送数据到客户端 | 返回数据量大 | 减少返回数据 |
| `SQL*Net break/reset to client` | 网络异常 | 连接问题 | 检查网络 |
| `remote db file read` | 远程文件读 | 数据库链路 | 优化分布式SQL |

### 3.5 配置类等待

| 等待事件 | 含义 | 根因 | 优化方向 |
|:---|:---|:---|:---|
| `log file switch (archiving)` | 归档日志切换 | 归档I/O慢 | 优化归档存储 |
| `log file switch (checkpoint)` | 检查点切换 | 检查点不足 | 调整检查点参数 |
| `control file parallel write` | 控制文件写 | I/O争用 | 分散控制文件 |
| `checkpoint completed` | 检查点进行中 | Buffer满 | 增加Buffer Cache |

---

## 4. 包兼容性

### 4.1 DBMS_STATS (统计信息管理)

**完全兼容**，常用存储过程：

```sql
-- 采集表统计信息
EXEC DBMS_STATS.GATHER_TABLE_STATS(
    ownname          => 'SCHEMA_NAME',
    tabname          => 'TABLE_NAME',
    estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,  -- 推荐
    method_opt       => 'FOR ALL COLUMNS SIZE AUTO',
    degree           => DBMS_STATS.AUTO_DEGREE,
    cascade          => TRUE
);

-- 采集索引统计信息
EXEC DBMS_STATS.GATHER_INDEX_STATS(
    ownname => 'SCHEMA_NAME',
    indname => 'INDEX_NAME',
    estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE
);

-- 采集schema统计
EXEC DBMS_STATS.GATHER_SCHEMA_STATS(
    ownname          => 'SCHEMA_NAME',
    estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
    degree           => DBMS_STATS.AUTO_DEGREE,
    cascade          => TRUE
);

-- 删除统计信息
EXEC DBMS_STATS.DELETE_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME');

-- 锁定/解锁统计信息
EXEC DBMS_STATS.LOCK_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME');
EXEC DBMS_STATS.UNLOCK_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME');

-- 导入/导出统计信息
EXEC DBMS_STATS.CREATE_STAT_TABLE('SCHEMA_NAME', 'STAT_TABLE');
EXEC DBMS_STATS.EXPORT_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME', statown => 'SCHEMA_NAME', statid => 'PROD_STATS');
EXEC DBMS_STATS.IMPORT_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME', statown => 'SCHEMA_NAME', statid => 'PROD_STATS');
```

### 4.2 DBMS_XPLAN (执行计划显示)

**完全兼容**，常用函数：

```sql
-- 显示游标执行计划 (需先执行SQL)
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(sql_id => '&sql_id', cursor_child_no => 0, format => 'ALL'));

-- 显示AWR保存的执行计划
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_AWR(sql_id => '&sql_id'));

-- 显示SQL Tuning Set中的计划
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_SQLSET(sqlset_name => '&sqlset_name', sql_id => '&sql_id'));

-- 格式参数说明
-- BASIC: 基础信息
-- TYPICAL: 标准信息 (默认)
-- SERIAL: 去除并行信息
-- ALL: 所有信息
-- ADVANCED: 高级信息
-- LAST: 仅显示最后一次执行
```

### 4.3 DBMS_MONITOR (会话跟踪)

**兼容**，常用功能：

```sql
-- 会话级跟踪
EXEC DBMS_MONITOR.SESSION_TRACE_ENABLE(
    session_id   => :sid,
    serial_num   => :serial,
    waits        => TRUE,
    binds        => TRUE,
    plan_stat    => 'ALL_EXECUTIONS'
);

-- 关闭会话跟踪
EXEC DBMS_MONITOR.SESSION_TRACE_DISABLE(session_id => :sid, serial_num => :serial);

-- 服务级跟踪
EXEC DBMS_MONITOR.SERV_MOD_ACT_TRACE_ENABLE(
    service_name => 'SERVICE_NAME',
    module_name  => 'MODULE_NAME',
    action_name  => 'ACTION_NAME',
    waits        => TRUE,
    binds        => TRUE
);

-- 数据库级跟踪
EXEC DBMS_MONITOR.DATABASE_TRACE_ENABLE(waits => TRUE, binds => TRUE);
```

### 4.4 DBMS_UTILITY (工具包)

**部分兼容**，常用功能：

```sql
-- 分析SQL获取SQL_ID
SELECT DBMS_UTILITY.SQLID_TO_SQLHASH(sql_text) FROM DUAL;

-- 获取表统计信息表
EXEC DBMS_UTILITY.ANALYZE_SCHEMA('SCHEMA_NAME', 'COMPUTE');

-- 编译无效对象
EXEC DBMS_UTILITY.COMPILE_SCHEMA(schema => 'SCHEMA_NAME', compile_all => FALSE);
```

### 4.5 其他兼容包

| 包名 | 兼容性 | 备注 |
|:---|:---:|:---|
| `DBMS_SQL` | 兼容 | 动态SQL执行 |
| `DBMS_OUTPUT` | 兼容 | 输出缓冲 |
| `DBMS_ROWID` | 兼容 | ROWID操作 |
| `DBMS_LDAP` | 部分 | LDAP目录访问 |
| `DBMS_SCHEDULER` | 兼容 | 任务调度 |
| `DBMS_JOB` | 兼容 | 作业管理 |
| `UTL_FILE` | 兼容 | 文件操作 |
| `UTL_TCP` | 兼容 | TCP通信 |
| `DBMS_APPLICATION_INFO` | 兼容 | 应用信息注册 |
| `DBMS_SESSION` | 兼容 | 会话管理 |

---

## 5. 初始化参数对照

### 5.1 优化器相关参数

| 参数名 | 默认值 | 说明 | YashanDB建议 |
|:---|:---|:---|:---|
| `OPTIMIZER_MODE` | ALL_ROWS | 优化目标 | FIRST_ROWS_n / ALL_ROWS |
| `OPTIMIZER_INDEX_COST_ADJ` | 100 | 索引成本调整(1-10000) | 降低以优先使用索引 |
| `OPTIMIZER_INDEX_CACHE` | 0 | 索引块缓存比率 | 设为类似BUFFER_CACHE |
| `OPTIMIZER_FEATURES_ENABLE` | - | 优化器特性版本 | 保持默认 |
| `DB_FILE_MULTIBLOCK_READ_COUNT` | 8/16/32 | 全表扫描块数 | 影响全表扫描成本 |

### 5.2 内存相关参数

| 参数名 | 默认值 | 说明 | YashanDB建议 |
|:---|:---|:---|:---|
| `SGA_TARGET` | 自动 | SGA总大小 | 设置目标值 |
| `SHARED_POOL_SIZE` | 自动 | 共享池大小 | 足够避免ORA-04031 |
| `BUFFER_CACHE_SIZE` | 自动 | Buffer Cache大小 | 主要内存消耗 |
| `PGA_AGGREGATE_TARGET` | 自动 | PGA总目标 | 减少排序溢出 |
| `SORT_AREA_SIZE` | 65536 | 排序内存 | 适当增加 |
| `HASH_AREA_SIZE` | 1048576 | Hash Join内存 | 适当增加 |

### 5.3 会话与诊断参数

| 参数名 | 默认值 | 说明 | YashanDB建议 |
|:---|:---|:---|:---|
| `MAX_DUMP_FILE_SIZE` | UNLIMITED | 跟踪文件大小 | 适当限制 |
| `TIMED_STATISTICS` | FALSE | 计时统计 | TRUE便于诊断 |
| `STATISTICS_LEVEL` | TYPICAL | 统计级别 | TYPICAL / ALL |
| `CURSOR_SHARING` | EXACT | 游标共享 | FORCE (慎用) |
| `OPEN_CURSORS` | 50 | 打开游标数 | 根据应用调整 |
| `SESSION_CACHED_CURSORS` | 50 | 会话缓存游标 | 增加减少解析 |

---

## 6. SQL/SQL*Plus 兼容性

### 6.1 常用诊断SQL模板

```sql
-- Top SQL (按Buffer Gets)
SELECT SQL_ID, SUBSTR(SQL_TEXT, 1, 100) AS SQL_TEXT,
       EXECUTIONS, BUFFER_GETS,
       ROUND(BUFFER_GETS / DECODE(EXECUTIONS, 0, 1, EXECUTIONS)) AS BG_PER_EXEC,
       ROUND(ELAPSED_TIME / 1000000 / DECODE(EXECUTIONS, 0, 1, EXECUTIONS), 3) AS SEC_PER_EXEC
FROM V$SQLAREA
WHERE EXECUTIONS > 0
ORDER BY BG_PER_EXEC DESC
FETCH FIRST 20 ROWS ONLY;

-- Top SQL (按Elapsed Time)
SELECT SQL_ID, SUBSTR(SQL_TEXT, 1, 80) AS SQL_TEXT,
       EXECUTIONS, ELAPSED_TIME,
       ROUND(ELAPSED_TIME / 1000000, 2) AS ELAPSED_SEC,
       ROUND(ELAPSED_TIME / 1000000 / DECODE(EXECUTIONS, 0, 1, EXECUTIONS), 3) AS SEC_PER_EXEC
FROM V$SQLAREA
WHERE EXECUTIONS > 0
ORDER BY ELAPSED_TIME DESC
FETCH FIRST 20 ROWS ONLY;

-- 会话等待分析
SELECT S.SID, S.SERIAL#, S.USERNAME, S.STATUS,
       S.EVENT, S.WAIT_TIME, S.SECONDS_IN_WAIT,
       SW.P1TEXT, SW.P1, SW.P2TEXT, SW.P2
FROM V$SESSION S
LEFT JOIN V$SESSION_WAIT SW ON S.SID = SW.SID
WHERE S.TYPE != 'BACKGROUND'
  AND S.STATUS = 'ACTIVE'
ORDER BY S.SECONDS_IN_WAIT DESC;

-- 阻塞会话分析
SELECT S1.SID AS BLOCKING_SID, S1.USERNAME AS BLOCKING_USER,
       S2.SID AS WAITING_SID, S2.USERNAME AS WAITING_USER,
       S2.EVENT, S2.SECONDS_IN_WAIT,
       O.OBJECT_NAME, O.OBJECT_TYPE,
       DECODE(L.TYPE, 'TX', 'Row Lock', 'TM', 'DML Lock', L.TYPE) AS LOCK_TYPE
FROM V$LOCK L
JOIN V$SESSION S1 ON L.SID = S1.SID
JOIN V$SESSION S2 ON L.ID1 = S2.SID
LEFT JOIN DBA_OBJECTS O ON L.ID1 = O.OBJECT_ID
WHERE L.BLOCK = 1;

-- 执行计划 (指定SQL_ID)
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&SQL_ID', 0, 'ALL +PEEKED_BINDS'));

-- 执行计划 (AWR)
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_AWR('&SQL_ID'));

-- 统计信息陈旧检查
SELECT TABLE_NAME, NUM_ROWS, BLOCKS,
       TRUNC(SYSDATE - LAST_ANALYZED) AS DAYS_STALE,
       SAMPLE_SIZE
FROM USER_TAB_STATISTICS
WHERE LAST_ANALYZED IS NULL OR LAST_ANALYZED < SYSDATE - 7
ORDER BY LAST_ANALYZED NULLS FIRST;

-- 索引使用分析
SELECT I.INDEX_NAME, I.TABLE_NAME, I.UNIQUENESS,
       S.NUM_ROWS, S.DISTINCT_KEYS,
       ROUND(S.DISTINCT_KEYS / DECODE(S.NUM_ROWS, 0, 1, S.NUM_ROWS) * 100, 2) AS SELECTIVITY_PCT,
       S.BLEVEL, S.LEAF_BLOCKS
FROM USER_INDEXES I
JOIN USER_IND_STATISTICS S ON I.INDEX_NAME = S.INDEX_NAME
WHERE I.TABLE_NAME NOT LIKE '%$%';

-- PGA使用分析
SELECT NAME, VALUE / 1024 / 1024 AS VALUE_MB
FROM V$PGASTAT
WHERE NAME IN ('total PGA allocated', 'total PGA inuse', 'aggregate PGA target parameter');
```

### 6.2 EXPLAIN PLAN 用法

```sql
-- 标准执行计划
EXPLAIN PLAN SET STATEMENT_ID = 'TEST' FOR
SELECT * FROM employees WHERE department_id = 50;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY('TEST', NULL, 'TYPICAL'));

-- 查看详细计划
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY('TEST', NULL, 'ALL'));
```

---

## 7. 兼容性注意事项

### 7.1 差异说明

| 方面 | Oracle | YashanDB | 处理建议 |
|:---|:---|:---|:---|
| AWR采样间隔 | 固定 | 可能不同 | 查看DBA_HIST_SNAPSHOT |
| 并行查询 | 自动DOP | 可能差异 | 测试验证 |
| 自适应查询 | Adaptive Plans | 部分支持 | 检查执行计划 |
| SQL Plan Management | SPM | 功能差异 | 手动管理计划 |

### 7.2 常见兼容性问题排查

```sql
-- 1. 检查版本和兼容性
SELECT VERSION, VERSION_LEGACY, COMPATIBLE FROM V$INSTANCE;

-- 2. 检查无效对象
SELECT OWNER, OBJECT_NAME, OBJECT_TYPE, STATUS
FROM DBA_OBJECTS
WHERE STATUS = 'INVALID';

-- 3. 检查组件状态
SELECT COMPONENT, STATUS, VERSION FROM DBA_REGISTRY;

-- 4. 检查参数差异
SELECT NAME, VALUE, ISDEFAULT
FROM V$SYSTEM_PARAMETER
WHERE ISDEFAULT = 'FALSE';
```

---

## 9. 系统视图快速参考

### 9.1 核心视图速查

#### SQL性能分析

| 视图名 | 用途 | 关键字段 |
|:---|:---|:---|
| `V$SQL` | 共享池SQL统计 | `SQL_TEXT`, `EXECUTIONS`, `ELAPSED_TIME`, `BUFFER_GETS` |
| `V$SQLAREA` | SQL汇总统计 | `BUFFER_GETS_PER_EXEC`, `ROWS_PROCESSED` |
| `V$SQL_PLAN` | 执行计划信息 | `OPERATION`, `OPTIONS`, `CARDINALITY`, `COST` |
| `V$SQL_PLAN_STATISTICS_ALL` | 计划实际统计 | `LAST_OUTPUT_ROWS`, `LAST_CR_BUFFER_GETS` |

#### 会话与等待

| 视图名 | 用途 | 关键字段 |
|:---|:---|:---|
| `V$SESSION` | 会话信息 | `SID`, `SERIAL#`, `STATUS`, `SQL_ID`, `EVENT` |
| `V$SESSION_WAIT` | 当前等待 | `EVENT`, `P1TEXT`, `P2TEXT`, `WAIT_TIME` |
| `V$SESSION_LONGOPS` | 长操作进度 | `OPNAME`, `SOFAR`, `TOTALWORK` |

#### 统计信息与对象

| 视图名 | 用途 | 关键字段 |
|:---|:---|:---|
| `USER_TAB_STATISTICS` | 用户表统计 | `TABLE_NAME`, `NUM_ROWS`, `BLOCKS`, `LAST_ANALYZED` |
| `USER_IND_STATISTICS` | 用户索引统计 | `INDEX_NAME`, `NUM_ROWS`, `DISTINCT_KEYS`, `BLEVEL` |
| `USER_INDEXES` | 索引定义 | `INDEX_NAME`, `INDEX_TYPE`, `UNIQUENESS` |

#### AWR历史数据

| 视图名 | 用途 | 关键字段 |
|:---|:---|:---|
| `DBA_HIST_SQLSTAT` | AWR SQL统计 | `SQL_ID`, `ELAPSED_TIME_DELTA`, `BUFFER_GETS_DELTA` |
| `DBA_HIST_SQL_PLAN` | AWR执行计划 | `SQL_ID`, `PLAN_HASH_VALUE` |
| `DBA_HIST_SNAPSHOT` | 快照信息 | `SNAP_ID`, `BEGIN_INTERVAL_TIME` |

### 9.2 常用诊断SQL（精简版）

```sql
-- Top SQL (按Buffer Gets)
SELECT SQL_ID, SUBSTR(SQL_TEXT,1,80) AS SQL_TEXT,
       EXECUTIONS, BUFFER_GETS,
       ROUND(BUFFER_GETS/DECODE(EXECUTIONS,0,1,EXECUTIONS)) AS BG_PER_EXEC
FROM V$SQLAREA WHERE EXECUTIONS > 0
ORDER BY BG_PER_EXEC DESC FETCH FIRST 20 ROWS ONLY;

-- 会话等待分析
SELECT S.SID, S.EVENT, S.SECONDS_IN_WAIT
FROM V$SESSION S
WHERE S.STATUS = 'ACTIVE' AND S.TYPE != 'BACKGROUND'
ORDER BY S.SECONDS_IN_WAIT DESC;

-- 统计信息陈旧检查
SELECT TABLE_NAME, NUM_ROWS, BLOCKS, LAST_ANALYZED,
       TRUNC(SYSDATE - LAST_ANALYZED) AS DAYS_STALE
FROM USER_TAB_STATISTICS
WHERE LAST_ANALYZED IS NULL OR LAST_ANALYZED < SYSDATE - 7;

-- 阻塞会话
SELECT SID, SERIAL#, STATUS, EVENT, BLOCKING_SESSION
FROM V$SESSION WHERE BLOCKING_SESSION IS NOT NULL;
```

### 9.3 关键初始化参数

| 参数名 | 默认值 | 说明 |
|:---|:---|:---|
| `OPTIMIZER_MODE` | ALL_ROWS | 优化器目标 |
| `OPTIMIZER_INDEX_COST_ADJ` | 100 | 索引成本调整 |
| `DB_FILE_MULTIBLOCK_READ_COUNT` | 8/16/32 | 多块读取大小 |
| `SORT_AREA_SIZE` | 65536 | 排序内存 |
| `HASH_AREA_SIZE` | 1048576 | Hash Join内存 |
| `PGA_AGGREGATE_TARGET` | - | PGA内存目标 |
| `TIMED_STATISTICS` | FALSE | 计时统计 |
| `CURSOR_SHARING` | EXACT | 游标共享模式 |

---

## 附录: 快速参考卡片

### 启用Trace三步曲

```sql
-- Step 1: 查找会话
SELECT SID, SERIAL#, USERNAME FROM V$SESSION WHERE USERNAME = 'YOUR_USER';

-- Step 2: 启用跟踪
EXEC DBMS_MONITOR.SESSION_TRACE_ENABLE(SESSION_ID => :sid, SERIAL_NUM => :serial, WAITS => TRUE, BINDS => TRUE);

-- Step 3: 执行SQL后关闭
EXEC DBMS_MONITOR.SESSION_TRACE_DISABLE(SESSION_ID => :sid, SERIAL_NUM => :serial);
```

### 获取执行计划四法

```sql
-- 方法1: 实时游标 (需先执行SQL)
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(sql_id => '&SQL_ID'));

-- 方法2: AWR历史 (SQL已执行过)
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_AWR(sql_id => '&SQL_ID'));

-- 方法3: EXPLAIN PLAN
EXPLAIN PLAN FOR SELECT ...;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

-- 方法4: V$SQL_PLAN
SELECT * FROM V$SQL_PLAN WHERE SQL_ID = '&SQL_ID';
```

### 统计信息采集清单

```sql
-- 检查需要采集的对象
SELECT 'TABLE: ' || TABLE_NAME || ' - LAST: ' || 
       NVL(TO_CHAR(LAST_ANALYZED, 'YYYY-MM-DD'), 'NEVER')
FROM USER_TAB_STATISTICS
WHERE NUM_ROWS IS NULL OR LAST_ANALYZED < SYSDATE - 7
UNION ALL
SELECT 'INDEX: ' || INDEX_NAME || ' - LAST: ' ||
       NVL(TO_CHAR(LAST_ANALYZED, 'YYYY-MM-DD'), 'NEVER')
FROM USER_IND_STATISTICS
WHERE LAST_ANALYZED IS NULL OR LAST_ANALYZED < SYSDATE - 7;
```
