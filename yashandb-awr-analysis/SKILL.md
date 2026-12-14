---
name: yashandb-awr-analysis
description: 分析 YashanDB AWR 或 SQLAWR 性能报告，支持文本、HTML、Markdown、截图或粘贴片段。当需要诊断 YashanDB 系统级性能故障、比较快照窗口、识别 DB Time/AAS 压力、Top 等待事件、Top SQL、I/O、redo、内存、解析、竞争，或输出 DBA 级 AWR 分析报告和优化建议时使用。
---

# YashanDB AWR 分析

将 YashanDB AWR/SQLAWR 报告作为只读性能证据进行分析。分析从 DB Time 和快照范围开始，再结合负载画像、等待事件、Top SQL、资源章节和运维上下文建立根因链。

## 执行规则

- 将 AWR 视为区间证据，而不是实时状态真相。必须说明报告时间窗口，以及它是否匹配故障时间。
- 不执行任何变更。SQL、参数、schema 或运维建议都只能作为方案提出。
- 优先按时间贡献排序，而不是按次数排序。重点关注 DB Time、elapsed time、total wait time、CPU time、buffer gets、physical reads 和 executions。
- 不要过度相信命中率。cache 或 parse ratio 必须结合绝对负载、Top SQL 和等待事件交叉判断。
- 如果用户只提供片段，必须明确标记缺失章节，并避免依赖缺失数据下结论。
- 引用证据时，必须遮蔽密码、连接串、主机名和客户敏感标识。

## 参考资料加载规则

只加载当前任务需要的 reference：

| 参考资料 | 使用场景 |
| --- | --- |
| `references/awr-analysis-guide.md` | 解读 YashanDB AWR 章节、阈值、瓶颈模式和判断路径 |
| `references/report-template.md` | 生成最终 Markdown AWR 分析报告 |

如果用户提供的是 SQL 级 AWR 报告，或要求单条 SQL 调优，还要使用 `../yashandb-sql-performance-diagnosis/references/trace_awr_format_guide.md`，并将 SQL 专项问题升级到 `yashandb-sql-performance-diagnosis`。

## 工作流程

### 步骤 0：解码 HTML 报告

如果 AWR HTML 中的表格内容存放在 JavaScript `contentList` 对象，且表格 `body` 值为 base64 编码，优先使用工具解码为可读 Markdown：

```bash
node skills/yashandb-awr-analysis/scripts/decode-awr-html.js <awr.html> [decoded.md]
```

解码过程只读取 AWR 文件，不连接数据库，不修改源报告。

### 步骤 1：确认范围

提取并报告：

- 数据库/实例名、版本、部署模式（如果可用）
- 快照开始/结束时间和 elapsed duration
- DB Time、DB CPU、AAS = DB Time / elapsed time
- CPU count、instance count、host 或节点标识（如果可用）
- 判断这是单份 AWR、SQLAWR、RAC/global report，还是前后对比报告

如果故障持续时间短于报告窗口，需要提醒长窗口会稀释尖峰，并建议提供更窄窗口 AWR/ASH/trace。

### 步骤 2：构建负载画像

检查每秒和每事务负载指标：

- Transactions、executions、user calls、parses、hard parses
- Logical reads、physical reads、physical writes
- Redo size、commits/rollbacks、log switches（如果存在）
- Sorts、temporary usage、memory workarea spill 指标

将负载分类为 OLTP、OLAP、批处理、HTAP 或混合负载。说明该窗口是正常负载还是突增负载。

### 步骤 3：识别主要时间消耗

按以下顺序分析：

1. DB CPU 与非空闲等待的占比。
2. Top foreground wait events，按总等待时间和 DB Time 占比排序。
3. Wait class summary（如果可用）。
4. OS CPU、run queue、memory paging、disk latency、I/O throughput（如果存在）。
5. Instance efficiency 和 parse/cache 指标。

形成简短瓶颈假设，例如 CPU-bound、I/O-bound、commit-bound、lock/contention-bound、memory/shared-pool pressure、SQL plan regression 或 mixed。

### 步骤 4：关联 Top SQL

检查 Top SQL 章节：

- Elapsed Time
- CPU Time
- Buffer Gets / logical reads
- Disk Reads / physical reads
- Executions
- Parse Calls
- Cluster 或 interconnect 指标（如果相关）

对每条重要 SQL，记录 SQL ID、plan hash（如果可用）、executions、total/avg elapsed time、CPU、reads、gets 和 DB Time percentage。突出能解释主要等待类型或资源压力的 SQL。

### 步骤 5：检查对象和资源

如果报告中存在这些章节，使用 segment statistics、tablespace/temp、undo、redo/log、memory 和 advisory：

- 热点表或索引
- Temp spill 或大 sort/hash join
- Redo/log sync 或 log write 压力
- Buffer cache/shared pool/library cache 压力
- VM swap 指标：必须显式检查 `swapping out vm block`、`VM SWAP OUT`、`VM SWAP IN`；任何非 0 值都是异常，必须报告
- Blocking/row lock/contention 指标
- 按文件或表空间统计的存储延迟

每个发现都尽量关联到 Top SQL 或负载形态。

### 步骤 6：输出发现和建议

最终报告使用 `references/report-template.md`。每个发现都应包含：

- 证据：章节和指标
- 解读：指标意味着什么
- 影响：DB Time、延迟、吞吐或风险
- 建议：先给只读诊断步骤，再给调优选项
- 验证：如何证明优化有效
- 风险/回滚：仅对拟议变更说明

报告结尾必须包含：`以上建议仅供参考，请在测试环境验证后由人工执行。`

## 升级路径

- 单条高影响 SQL 需要执行计划/索引/改写分析时，使用 `yashandb-sql-performance-diagnosis`。
- 活跃等待/会话诊断需要连接实时数据库时，使用 `yashandb-wait-event-analysis`。
- 锁或阻塞链问题，转入锁诊断流程。
- 参数调优问题，转入参数诊断流程。
