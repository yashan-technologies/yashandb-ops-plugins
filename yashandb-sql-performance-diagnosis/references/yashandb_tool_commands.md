# YashanDB CLI工具命令参考

本文档提供YashanDB常用的命令行工具命令参考，包括连接工具、性能监控、集群管理等。

---

## 1. 连接工具

### 1.1 yasql - SQLPlus兼容工具

`yasql` 是YashanDB提供的SQL交互工具，兼容Oracle SQL*Plus语法。

**基本语法**:
```bash
yasql [username/password][@connect_identifier] [option]

# 示例
yasql sys/yashan@localhost:1521/yashandb as sysdba
yasql yashan/<password>@<database-host>:1521/prod
```

**常用选项**:

| 选项 | 说明 |
|:---|:---|
| `-S` | 不显示服务器反馈信息 |
| `-M <on|off>` | 开启/关闭 HTML输出 |
| `-silent` | 静默模式，减少输出 |
| `-prefetch <n>` | 预取行数 |

**yasql内部命令**:

```sql
-- 连接数据库
CONNECT username/password[@host:port/service] [AS SYSDBA];

-- 断开连接
DISCONNECT;

-- 执行脚本
@script.sql
@@sub_script.sql
START script.sql

-- 编辑SQL
EDIT [filename[.ext]]

-- 保存输出
SPOOL filename[.ext] [CREATE|REPLACE|APPEND]

-- 执行系统命令
HOST [command]

-- 退出
EXIT
EXIT n
QUIT
QUIT n

-- 显示对象结构
DESC[RIBE] object_name

-- 列格式化
COL[UMN] column_name [HEADING text] [FORMAT format]
BREAK ON column_name
BTITLE text
TTITLE text
```

**输出格式化**:

```sql
-- 设置页面大小
SET PAGESIZE 50
SET LINESIZE 200

-- 设置列格式
COL sql_id FORMAT A20
COL buffer_gets FORMAT 999,999,999
COL elapsed_sec FORMAT 999,999.99

-- 开启统计信息
SET AUTOTRACE ON
SET AUTOTRACE ON EXPLAIN
SET AUTOTRACE ON STATISTICS
SET AUTOTRACE TRACEONLY

-- 开启定时
SET TIMING ON
SET VERIFY ON

-- 开启执行计划
EXPLAIN PLAN FOR SELECT ...;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);
```

### 1.2 连接诊断

```sql
-- 检查连接信息
SHOW USER
SHOW SGA
SHOW PARAMETER

-- 检查版本
SELECT * FROM V$VERSION;
SELECT VERSION, VERSION_LEGACY, COMPATIBLE FROM V$INSTANCE;
```

---

## 2. 集群管理工具 (yactl)

`yactl` 是YashanDB集群管理工具，用于管理集群节点、实例、配置等。

**注意**: 集中式版本可能不包含此工具，请根据实际版本确认。

### 2.1 常用命令

```bash
# 检查集群状态
yactl status

# 检查节点状态
yactl node status

# 检查实例状态
yactl instance status

# 启动集群
yactl start cluster

# 停止集群
yactl stop cluster

# 启动实例
yactl start instance -n <node_name> -i <instance_id>

# 停止实例
yactl stop instance -n <node_name> -i <instance_id>
```

### 2.2 配置管理

```bash
# 查看配置
yactl config show

# 修改配置
yactl config set parameter=value

# 导出配置
yactl config export -f config.xml
```

---

## 3. 性能监控工具

### 3.1 V$ 动态性能视图

YashanDB提供丰富的动态性能视图用于监控：

```sql
-- 实例概览
SELECT * FROM V$INSTANCE;
SELECT * FROM V$SGA;
SELECT * FROM V$SGAINFO;
SELECT * FROM V$PGASTAT;

-- 会话监控
SELECT * FROM V$SESSION;
SELECT * FROM V$SESSION_WAIT;
SELECT * FROM V$SESSION_EVENT;
SELECT * FROM V$SESSION_LONGOPS;

-- SQL监控
SELECT * FROM V$SQL;
SELECT * FROM V$SQLAREA;
SELECT * FROM V$SQL_PLAN;
SELECT * FROM V$SQL_PLAN_STATISTICS_ALL;

-- 等待事件
SELECT * FROM V$SYSTEM_EVENT;
SELECT * FROM V$EVENT_NAME;

-- 锁监控
SELECT * FROM V$LOCK;
SELECT * FROM V$LOCKED_OBJECT;

-- Latch监控
SELECT * FROM V$LATCH;
SELECT * FROM V$LATCH_MISSES;
```

### 3.2 Top SQL监控

```sql
-- Top SQL by Buffer Gets
SELECT SQL_ID, SUBSTR(SQL_TEXT, 1, 80) AS SQL_TEXT,
       EXECUTIONS, BUFFER_GETS,
       ROUND(BUFFER_GETS/DECODE(EXECUTIONS,0,1,EXECUTIONS)) AS BG_PER_EXEC,
       ROUND(ELAPSED_TIME/1000000/DECODE(EXECUTIONS,0,1,EXECUTIONS),3) AS SEC_PER_EXEC
FROM V$SQLAREA
WHERE EXECUTIONS > 0
ORDER BY BG_PER_EXEC DESC
FETCH FIRST 20 ROWS ONLY;

-- Top SQL by Elapsed Time
SELECT SQL_ID, SUBSTR(SQL_TEXT, 1, 80) AS SQL_TEXT,
       EXECUTIONS, ELAPSED_TIME/1000000 AS ELAPSED_SEC
FROM V$SQLAREA
WHERE EXECUTIONS > 0
ORDER BY ELAPSED_TIME DESC
FETCH FIRST 20 ROWS ONLY;

-- Top SQL by Disk Reads
SELECT SQL_ID, SUBSTR(SQL_TEXT, 1, 80) AS SQL_TEXT,
       EXECUTIONS, DISK_READS,
       ROUND(DISK_READS/DECODE(EXECUTIONS,0,1,EXECUTIONS)) AS DR_PER_EXEC
FROM V$SQLAREA
WHERE EXECUTIONS > 0
ORDER BY DR_PER_EXEC DESC
FETCH FIRST 20 ROWS ONLY;
```

### 3.3 会话监控

```sql
-- 活动会话
SELECT SID, SERIAL#, USERNAME, STATUS, SQL_ID,
       EVENT, WAIT_CLASS, SECONDS_IN_WAIT
FROM V$SESSION
WHERE STATUS = 'ACTIVE' AND TYPE != 'BACKGROUND';

-- 等待事件汇总
SELECT EVENT, WAIT_CLASS, TOTAL_WAITS, TIME_WAITED,
       ROUND(TIME_WAITED/TOTAL_WAITS,2) AS AVG_WAIT_MS
FROM V$SYSTEM_EVENT
WHERE TOTAL_WAITS > 0
ORDER BY TIME_WAITED DESC;

-- 长操作进度
SELECT SID, OPNAME, SOFAR, TOTALWORK, UNITS,
       ROUND(SOFAR/TOTALWORK*100,2) AS PCT_COMPLETE
FROM V$SESSION_LONGOPS
WHERE SOFAR != TOTALWORK;
```

---

## 4. 统计信息管理

### 4.1 DBMS_STATS 使用

```sql
-- 收集表统计信息
EXEC DBMS_STATS.GATHER_TABLE_STATS(
    ownname          => 'SCHEMA_NAME',
    tabname          => 'TABLE_NAME',
    estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
    method_opt       => 'FOR ALL COLUMNS SIZE AUTO',
    degree           => DBMS_STATS.AUTO_DEGREE,
    cascade          => TRUE
);

-- 收集索引统计
EXEC DBMS_STATS.GATHER_INDEX_STATS(
    ownname => 'SCHEMA_NAME',
    indname => 'INDEX_NAME',
    estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE
);

-- 收集Schema统计
EXEC DBMS_STATS.GATHER_SCHEMA_STATS(
    ownname          => 'SCHEMA_NAME',
    estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
    degree           => DBMS_STATS.AUTO_DEGREE,
    cascade          => TRUE
);

-- 删除统计信息
EXEC DBMS_STATS.DELETE_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME');

-- 锁定/解锁统计
EXEC DBMS_STATS.LOCK_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME');
EXEC DBMS_STATS.UNLOCK_TABLE_STATS('SCHEMA_NAME', 'TABLE_NAME');
```

### 4.2 统计信息检查

```sql
-- 表统计信息
SELECT TABLE_NAME, NUM_ROWS, BLOCKS, SAMPLE_SIZE,
       LAST_ANALYZED, STALE_STATS
FROM USER_TAB_STATISTICS
WHERE NUM_ROWS IS NULL OR LAST_ANALYZED < SYSDATE - 7;

-- 列统计信息
SELECT TABLE_NAME, COLUMN_NAME, NUM_DISTINCT,
       DENSITY, NUM_NULLS, HISTOGRAM
FROM USER_TAB_COL_STATISTICS;

-- 索引统计信息
SELECT INDEX_NAME, TABLE_NAME, UNIQUENESS,
       NUM_ROWS, DISTINCT_KEYS, BLEVEL, LEAF_BLOCKS
FROM USER_IND_STATISTICS;
```

---

## 5. Trace与诊断

### 5.1 会话Trace

```sql
-- 启用Trace
ALTER SESSION SET EVENTS '10046 TRACE NAME CONTEXT FOREVER, LEVEL 12';

-- 或使用DBMS_MONITOR
EXEC DBMS_MONITOR.SESSION_TRACE_ENABLE(
    session_id => :sid,
    serial_num => :serial,
    waits => TRUE,
    binds => TRUE
);

-- 关闭Trace
ALTER SESSION SET EVENTS '10046 TRACE NAME CONTEXT OFF';
EXEC DBMS_MONITOR.SESSION_TRACE_DISABLE(session_id => :sid);
```

### 5.2 Trace文件位置

```sql
-- 查询Trace文件路径
SELECT VALUE FROM V$DIAG_INFO WHERE NAME = 'Default Trace File';

-- 或查询
SELECT TRACEFILE FROM V$PROCESS WHERE PID = (SELECT PID FROM V$SESSION WHERE SID = :sid);
```

### 5.3 CBO跟踪 (10053)

```sql
-- 启用CBO跟踪
ALTER SESSION SET EVENTS '10053 TRACE NAME CONTEXT FOREVER, LEVEL 1';

-- 执行SQL
SELECT ... ;

-- 关闭
ALTER SESSION SET EVENTS '10053 TRACE NAME CONTEXT OFF';
```

---

## 6. 常用系统检查

### 6.1 空间使用

```sql
-- 表空间使用
SELECT TABLESPACE_NAME, 
       ROUND(USED_SPACE/1024/1024, 2) AS USED_MB,
       ROUND(TOTAL_SPACE/1024/1024, 2) AS TOTAL_MB,
       ROUND(USED_SPACE/TOTAL_SPACE*100, 2) AS USED_PCT
FROM DBA_TABLESPACE_USAGE_METRICS;

-- 数据文件
SELECT FILE_NAME, TABLESPACE_NAME,
       BYTES/1024/1024 AS SIZE_MB,
       AUTOEXTENSIBLE
FROM DBA_DATA_FILES;

-- 临时表空间
SELECT TABLESPACE_NAME, 
       ROUND(USED_SPACE/1024/1024, 2) AS USED_MB,
       ROUND(TOTAL_SPACE/1024/1024, 2) AS TOTAL_MB
FROM DBA_TABLESPACE_USAGE_METRICS
WHERE TABLESPACE_NAME = 'TEMP';
```

### 6.2 对象状态

```sql
-- 无效对象
SELECT OWNER, OBJECT_NAME, OBJECT_TYPE, STATUS
FROM DBA_OBJECTS
WHERE STATUS = 'INVALID'
ORDER BY OWNER, OBJECT_TYPE;

-- 编译错误
SELECT LINE, POSITION, TEXT
FROM USER_ERRORS
WHERE TYPE = 'PACKAGE BODY'
ORDER BY SEQUENCE;
```

### 6.3 会话与连接

```sql
-- 连接数统计
SELECT USERNAME, COUNT(*) AS SESSION_COUNT
FROM V$SESSION
WHERE USERNAME IS NOT NULL
GROUP BY USERNAME;

-- 资源限制
SELECT * FROM V$RESOURCE_LIMIT;
```

---

## 7. 日志与文件位置

### 7.1 关键目录

| 目录 | 内容 |
|:---|:---|
| `$YASHAN_HOME/diag/` | 诊断文件目录 |
| `$YASHAN_HOME/diag/trace/` | Trace文件 |
| `$YASHAN_HOME/diag/log/` | 日志文件 |
| `$YASHAN_HOME/database/` | 数据文件 |
| `$YASHAN_HOME/arch/` | 归档日志 |

### 7.2 Alert日志

```sql
-- 获取Alert日志位置
SELECT VALUE FROM V$DIAG_INFO WHERE NAME = 'Diag Alert';
SELECT VALUE FROM V$DIAG_INFO WHERE NAME = 'Diag Trace';
```

### 7.3 参数文件

```sql
-- SPFILE位置
SELECT VALUE FROM V$PARAMETER WHERE NAME = 'spfile';

-- 静态参数文件
SHOW PARAMETER SPFILE
```

---

## 8. 快速命令参考

```sql
-- ═══════════════════════════════════════════════════════
--                    常用命令速查
-- ═══════════════════════════════════════════════════════

-- 实例状态
SELECT INSTANCE_NAME, HOST_NAME, VERSION, STATUS FROM V$INSTANCE;

-- Top SQL (Buffer Gets)
SELECT SQL_ID, EXECUTIONS, BUFFER_GETS 
FROM V$SQLAREA ORDER BY BUFFER_GETS DESC FETCH FIRST 10 ROWS ONLY;

-- 活动会话
SELECT SID, USERNAME, EVENT, WAIT_CLASS 
FROM V$SESSION WHERE STATUS='ACTIVE' AND TYPE!='BACKGROUND';

-- 执行计划
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&sql_id'));

-- 统计信息陈旧
SELECT TABLE_NAME, LAST_ANALYZED 
FROM USER_TAB_STATISTICS WHERE LAST_ANALYZED < SYSDATE - 7;

-- 阻塞会话
SELECT SID, SERIAL#, BLOCKING_SESSION 
FROM V$SESSION WHERE BLOCKING_SESSION IS NOT NULL;

-- 表空间使用
SELECT TABLESPACE_NAME, 
       ROUND(USED_SPACE/TOTAL_SPACE*100,2) AS USED_PCT
FROM DBA_TABLESPACE_USAGE_METRICS;

-- Trace文件
SELECT VALUE FROM V$DIAG_INFO WHERE NAME = 'Default Trace File';
```
