---
name: yashandb-wait-event-analysis
description: >
  诊断 YashanDB 实时等待事件并定位 I/O、redo、并发、锁、网络、并行执行、主备复制或集群争用瓶颈。
  当用户询问“分析等待事件”“Top Wait 是什么”“数据库在等什么”“会话为什么卡住”“I/O 等待高”
  “log file sync 高”“redo remote sync complete 高”“集群等待高”或需要把等待事件关联到会话和 SQL 时使用。
  支持实时动态视图和 AWR 历史等待证据；不用于单条 SQL 全流程调优或已明确的锁阻塞处置。
---

# YashanDB 等待事件诊断

使用 YashanDB 动态性能视图或 AWR 历史报告识别主要等待，将系统级、会话级和 SQL 证据串成可验证的根因链。

> [!IMPORTANT]
> YashanDB 关键差异：`V$SESSION` 使用 `WAIT_EVENT`，不使用 Oracle 的 `EVENT`、`SECONDS_IN_WAIT`、`P1/P2/P3` 或 `BLOCKING_SESSION`；`V$SESSION_WAIT` 只依赖 `SID`、`WAIT_EVENT`。不要把 Oracle RAC 视图或字段直接套用到 YashanDB。

## 执行规则

- 接受用户提供的视图查询结果、监控截图、采集报告或 AWR；能够连接数据库时，只进行只读查询，不重置等待统计。
- 不要求使用固定查询脚本、连接配置或任务状态文件。根据现场已有工具查询所需视图即可。
- 优先分析故障窗口内的增量等待时间，而不是实例启动以来的累计排名或等待次数。
- `TIME_WAITED` 按微秒处理；计算平均等待毫秒时使用 `delta_time_waited / delta_total_waits / 1000`。保留原始值，避免重复换算。
- 不将 `SQL*Net message from client` 等 Idle 等待作为数据库瓶颈。
- 单个等待事件只能形成瓶颈假设。至少再取得一类证据，例如当前会话、相关 SQL、锁链、存储延迟、提交频率或复制状态，才能定为根因。
- 不直接执行参数、schema、复制模式或业务 SQL 变更。变更建议必须说明影响、验证方法和回滚思路，并交由人工评审。
- 日志和报告中的密码、连接串、主机名、IP、用户名及业务 SQL 文本按需脱敏。

如果用户已提供两次等待快照、会话列表或诊断采集结果，复用现有证据并跳过对应查询。

## 参考资料加载

- 执行诊断前读取 `references/wait-event-guide.md`，按命中的事件类别使用对应诊断路径。
- 生成最终报告时读取 `references/report-template.md`。
- 只有出现主备、共享集群或跨节点事件时，才读取 `wait-event-guide.md` 的“主备与集群等待”部分。

## 等待数据来源

| 数据源 | 时间语义 | 适用问题 | 使用限制 |
| --- | --- | --- | --- |
| `V$SESSION_WAIT` | 当前采样点的 SID 与当前等待事件 | 实时跟踪某个会话是否正在等待 | 只提供 `SID`、`WAIT_EVENT`，不能替代历史累计统计 |
| `V$SESSION` | 当前会话状态、`WAIT_EVENT`、`WAIT_CLASS`、SQL_ID 和锁等待标志 | 实时定位会话、模块、来源和 SQL | 快照转瞬即逝；活动会话不一定正在等待 |
| `V$SESSION_EVENT` | 会话生命周期内的累计等待 | 判断单个 SID 的主要历史等待 | 会话退出后数据可能消失；不能表示此刻正在等待 |
| `V$SYSTEM_EVENT` | 实例启动或统计重置以来的系统累计计数器 | 用双快照计算故障窗口的等待增量 | 单份结果不能证明当前仍在发生；计数器下降时差分无效 |
| `V$SYSTEM_WAIT_CLASS` | 实例级等待类累计统计 | 从 User I/O、Commit、Concurrency 等类别观察压力 | 仍需下钻具体事件 |
| `V$EVENT_HISTOGRAM` | 等待事件延迟分布 | 判断平均值之外的长尾等待 | 需要结合事件总时间和业务窗口 |
| AWR | 两个快照之间的历史聚合 | 事后分析已结束故障、趋势和 DB Time/Top Wait | 是区间证据，不是实时状态；必须核对快照窗口与故障窗口 |

实时故障优先使用 `V$SESSION_WAIT` + `V$SESSION`，并以 `V$SYSTEM_EVENT` 双快照量化系统影响；故障已结束或无法连接数据库时使用 AWR。若两类证据都可用，先用 AWR 确认历史窗口，再用动态视图确认当前是否仍存在同类等待，不能用其中一类替代另一类。

## 常用只读查询视图

以下查询均为低危只读操作，可通过现场已有的 SQL 工具直接执行。不要高频轮询；需要差分时保存查询结果和准确采样时间。

### 1. 当前等待会话：`V$SESSION_WAIT` + `V$SESSION`

`V$SESSION_WAIT` 提供当前 SID 和等待事件，`V$SESSION` 补充会话、SQL 和锁等待上下文。

```sql
-- [低危] 当前等待会话及上下文
SELECT SW.SID,
       SW.WAIT_EVENT,
       S.SERIAL#,
       S.USERNAME,
       S.STATUS,
       S.WAIT_CLASS,
       S.LOCKWAIT,
       S.SQL_ID,
       S.EXEC_START_TIME,
       S.MODULE,
       S.MACHINE
FROM V$SESSION_WAIT SW
LEFT JOIN V$SESSION S ON S.SID = SW.SID
WHERE SW.WAIT_EVENT IS NOT NULL
ORDER BY SW.WAIT_EVENT, SW.SID;
```

查看没有进入 `V$SESSION_WAIT`、但当前仍处于活动状态的用户会话：

```sql
-- [低危] 当前活动用户会话
SELECT SID,
       SERIAL#,
       USERNAME,
       STATUS,
       WAIT_EVENT,
       WAIT_CLASS,
       LOCKWAIT,
       SQL_ID,
       EXEC_START_TIME,
       MODULE,
       MACHINE
FROM V$SESSION
WHERE TYPE = 'USER'
  AND STATUS = 'ACTIVE'
ORDER BY WAIT_CLASS, WAIT_EVENT, SID;
```

### 2. 会话累计等待：`V$SESSION_EVENT`

用于判断某个会话生命周期内主要等待了什么。该视图是累计统计，不能代替当前等待状态。

```sql
-- [低危] 会话累计等待事件
SELECT SID,
       EVENT,
       WAIT_CLASS,
       TOTAL_WAITS,
       TOTAL_TIMEOUTS,
       TIME_WAITED,
       AVERAGE_WAIT
FROM V$SESSION_EVENT
WHERE TOTAL_WAITS > 0
ORDER BY TIME_WAITED DESC
LIMIT 100;
```

### 3. 系统累计等待：`V$SYSTEM_EVENT`

保存两次查询结果并计算增量。不要仅凭单份累计排名判断当前瓶颈。

```sql
-- [低危] 系统等待事件累计统计
SELECT EVENT,
       WAIT_CLASS,
       TOTAL_WAITS,
       TOTAL_TIMEOUTS,
       TIME_WAITED,
       AVERAGE_WAIT
FROM V$SYSTEM_EVENT
WHERE TOTAL_WAITS > 0
ORDER BY TIME_WAITED DESC
LIMIT 100;
```

### 4. 等待类与延迟分布

`V$SYSTEM_WAIT_CLASS` 用于从等待类层面观察累计压力，`V$EVENT_HISTOGRAM` 用于识别等待延迟分布和长尾。

```sql
-- [低危] 系统等待类累计统计
SELECT WAIT_CLASS_ID,
       WAIT_CLASS#,
       WAIT_CLASS,
       TOTAL_WAITS,
       TIME_WAITED
FROM V$SYSTEM_WAIT_CLASS
ORDER BY TIME_WAITED DESC;
```

```sql
-- [低危] 等待事件延迟直方图
SELECT EVENT_ID,
       EVENT,
       WAIT_TIME_MILLI,
       WAIT_COUNT,
       LAST_UPDATE_TIME
FROM V$EVENT_HISTOGRAM
WHERE WAIT_COUNT > 0
ORDER BY WAIT_COUNT DESC
LIMIT 100;
```

### 5. 关联当前 SQL：`V$SQLAREA`

将 `<SQL_ID>` 替换为 `V$SESSION.SQL_ID`。SQL 文本输出前需要清理敏感字面量。

```sql
-- [低危] 等待会话关联 SQL 摘要
SELECT SQL_ID,
       PARSING_SCHEMA_NAME,
       EXECUTIONS,
       ELAPSED_TIME,
       CPU_TIME,
       BUFFER_GETS,
       DISK_READS,
       SUBSTR(SQL_TEXT, 1, 160) AS SQL_PREVIEW
FROM V$SQLAREA
WHERE SQL_ID = '<SQL_ID>';
```

## AWR 报告分析

YashanDB AWR 历史分析直接读取报告，不使用 Oracle `DBA_HIST_*` 历史视图。提取报告中的快照起止时间、DB Time、Top Foreground Wait Events、Wait Class 和 Top SQL；需要完整报告解读时使用 `yashandb-awr-analysis`。

## 步骤 1：确认诊断窗口

记录故障开始/结束时间、是否仍在发生、影响范围、部署模式和最近变更。无法取得部署模式时标记为未知，不要根据事件名称臆测架构。

若用户提供 AWR，先记录数据库/实例、快照开始与结束时间、elapsed time、DB Time、Top Foreground Wait Events、Wait Class 和 Top SQL。明确标记 AWR 是否覆盖故障窗口；窗口过宽会稀释短时尖峰。仅分析等待事件时可直接使用 AWR 证据，不必强制连接实时数据库；需要当前 SID 或锁链时再补做步骤 2。

若正在发生实时故障，先保存一份 `V$SYSTEM_EVENT` 结果作为快照 A，同时通过 `V$SESSION` 和 `V$SESSION_WAIT` 记录当前会话状态。在负载保持可比的情况下等待 30 至 60 秒，再保存 `V$SYSTEM_EVENT` 快照 B，并记录准确采样秒数。

对每个非 Idle 事件计算：

- `等待时间增量 = B.TIME_WAITED - A.TIME_WAITED`
- `等待次数增量 = B.TOTAL_WAITS - A.TOTAL_WAITS`
- `区间平均等待毫秒 = 等待时间增量 / 等待次数增量 / 1000`
- `区间等待占比 = 事件等待时间增量 / 全部非 Idle 事件等待时间增量`

任一计数器下降都表示实例重启、统计重置或快照不一致；本轮差分无效，必须重新采样。若只能取得单份快照，将结论标记为“累计统计，不能证明当前仍在发生”。

## 步骤 2：定位当前等待会话

在快照 B 前后查看 `V$SESSION` 和 `V$SESSION_WAIT`。重点识别：

- 同一非 Idle 事件上的活动会话数量和持续出现情况。
- `SQL_ID`、`EXEC_START_TIME`、`MODULE`、`MACHINE` 是否指向同一工作负载。
- `LOCKWAIT IS NOT NULL` 的会话；发现后转入锁诊断流程，不要在本 skill 内终止会话。
- 活动但未出现在 `V$SESSION_WAIT` 的会话只能判断为“当前未记录等待，可能正在 CPU 上执行或可运行”，不能仅凭此认定 CPU 瓶颈。

若 Top 增量事件没有任何当前会话，说明等待可能短促、来自后台进程或已结束；继续步骤 3，不得强行关联。若 AWR 已覆盖该窗口，则使用 AWR 的 Top Wait 与 SQL 章节补足历史关联。

## 步骤 3：建立会话与 SQL 证据

使用 `V$SESSION.SQL_ID` 获取等待会话关联的 SQL；若使用 AWR，则使用同一快照窗口内的 Top SQL、SQL elapsed time、CPU、buffer gets 和 physical reads 作为旁证。仅在 SQL 的执行时间、I/O 或并发行为能解释主要等待时建立关联；“同时出现”不等于因果。

根据 `references/wait-event-guide.md` 形成证据链：`事件增量 -> 受影响会话 -> SQL/模块 -> 资源或业务机制 -> 可验证措施`。

## 步骤 4：分类和分流

- 明确锁等待或阻塞链：转入锁诊断流程。
- 单条高影响 SQL 需要计划、统计信息、改写或索引分析：使用 `yashandb-sql-performance-diagnosis` 或 `yashandb-sql-index-diagnosis`。
- 参数容量或取值需要评估：转入参数诊断流程。
- 用户要求完整 AWR/SQLAWR 章节解读：使用 `yashandb-awr-analysis`；本 skill 保留等待事件的分析结论，并接收其 DB Time、Top Wait 和窗口信息。

分流前保留本 skill 已取得的事件、SID、SQL_ID、采样窗口和判断依据，避免下游重复采集。

## 步骤 5：验证闭环

优化由人工实施后，在相似业务负载下重复步骤 1 至 3。比较区间等待总时间、占比、平均等待、受影响会话数和业务延迟/吞吐。只在主要指标改善且没有把压力转移到其他事件时判定有效。

## 异常处理

- 查询返回空：说明该采样点未观察到相应等待，不等于历史上不存在；扩大或对齐故障窗口后重试。
- 权限不足：报告缺少的视图权限，不建议授予超出动态性能视图只读范围的权限。
- 字段不存在：记录 YashanDB 版本和完整错误，停止使用该脚本；不要临时替换成 Oracle 字段。
- 事件无法识别：保留原始事件名、等待类和增量数据，标为“未知事件”，请求对应版本官方事件说明或交由产品支持确认。
- 只有一次累计快照：允许输出初步排名，但所有根因判断降级为“待验证”。

## 报告指南

严格使用 `references/report-template.md`，至少包含：

1. 诊断窗口、部署模式、数据完整性和结论置信度。
2. Top 非 Idle 增量等待表，列出增量时间、次数、平均毫秒和占比。
3. 受影响 SID、SQL_ID、模块以及锁/集群证据。
4. 按证据排序的根因判断；明确区分“已确认”“高可能”“待验证”。
5. 分为立即缓解、根因治理、验证方式的建议；对拟议变更标明风险与回滚思路。

报告结尾必须包含：`以上建议仅供参考，请在测试环境验证后由人工执行。`

## 安全

- 动态性能视图查询属于低危只读操作，但全量扫描仍可能在故障高峰产生轻微开销；保持行数限制并避免高频轮询。
- 不输出明文密码、完整连接串、未脱敏 SQL 字面量或客户标识。
- 不执行会话终止、参数修改、DDL、统计重置、主备模式切换或集群配置变更。
