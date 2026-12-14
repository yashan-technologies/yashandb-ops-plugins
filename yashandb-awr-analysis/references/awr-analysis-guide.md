# YashanDB AWR 分析指南

## 目录

- 核心指标
- 章节检查清单
- 瓶颈模式
- Top SQL 分析要点
- 常见误区

## 核心指标

以 DB Time 作为分析入口：

```text
DB Time = DB CPU + non-idle wait time
AAS = DB Time seconds / elapsed seconds
```

指标解读：

| 指标 | 关注点 |
| --- | --- |
| AAS 接近或超过 CPU count | 可能存在 CPU 饱和或并发效率问题 |
| DB CPU 主导 DB Time | CPU 型 SQL、解析开销或执行次数过多 |
| 非空闲等待主导 DB Time | I/O、redo、锁、内存或配置类瓶颈 |
| 单条 SQL 超过 5% DB Time | 需要分析，可能是主要调优目标 |
| 单条 SQL 超过 10% DB Time | 高优先级，除非这是预期内的批处理负载 |
| Hard parses 偏高 | 可能存在绑定变量缺失、SQL 文本抖动或 shared pool 压力 |
| 平均 elapsed 高且执行次数低 | 慢 SQL、重 SQL 或批处理任务 |
| 平均 elapsed 低但执行次数巨大 | 高频 OLTP SQL，应优化单次执行成本 |

如果故障持续时间很短，优先使用更窄的快照窗口。过长的 AWR 窗口会稀释短时尖峰。

## 章节检查清单

按以下顺序阅读报告：

1. 报告头：数据库、实例、版本、主机、CPU、开始/结束快照。
2. 时间模型：DB Time、DB CPU、elapsed time、AAS。
3. Load profile：executions、transactions、logical/physical reads、redo、parses。
4. Top foreground waits：等待时间、平均等待、DB Time 占比。
5. Top SQL：elapsed、CPU、buffer gets、disk reads、executions、parse calls。
6. Segment statistics：热点表/索引和 I/O 较重对象。
7. Instance efficiency：buffer/cache/parse 指标，只作为旁证，不单独下结论。
8. VM 和内存统计：必须显式检查 `swapping out vm block`、`VM SWAP OUT`、`VM SWAP IN`。这三项期望值为 0，任何非 0 值都属于异常，必须在报告中指出。
9. OS statistics：CPU、内存 paging、I/O latency、run queue。
10. Advisory 或参数章节：只有在证据已经定位到压力点之后再使用。

## 瓶颈模式

### CPU 型瓶颈

证据：

- DB CPU 是 DB Time 的最大组成部分。
- AAS 接近或超过可用 CPU。
- Top SQL by CPU 与 Top SQL by elapsed time 高度重合。
- OS CPU busy 高或 run queue 升高。

常见原因：

- SQL 低效、执行计划不佳、执行次数过多。
- Hard parse 开销。
- 缺少索引、统计信息陈旧、大量 hash/sort 操作。

建议：

- 对 Top CPU SQL 分析执行计划和对象统计信息。
- 检查绑定变量使用情况和解析频率。
- 如果有历史报告，比较 plan hash 是否变化。

### I/O 型瓶颈

证据：

- User I/O 或 System I/O 等待主导 DB Time。
- Physical reads/writes 每秒值较高。
- 平均读写延迟较高。
- Top SQL by disk reads 能解释等待画像。

常见原因：

- 全表扫描、索引范围扫描后回表过多、数据聚簇性差。
- 工作集无法被内存有效承载。
- 存储延迟或存储饱和。

建议：

- 将 Top read SQL 与对象/段统计关联。
- 检查执行计划、谓词、索引和统计信息新鲜度。
- 在归因到 SQL 之前，先验证 OS/存储层延迟。

### Commit 或 Redo 型瓶颈

证据：

- Commit 或 redo/log sync 等待较高。
- Redo size 每秒值较高。
- User commits 每秒值较高。
- Log write latency 较高。

常见原因：

- 小事务频繁提交。
- redo log 所在设备较慢。
- 批处理产生大量 redo。

建议：

- 检查提交频率和批处理事务设计。
- 检查 redo log 位置和写入延迟。
- 经应用验证后考虑批量提交。

### 竞争或锁瓶颈

证据：

- Application、Concurrency、lock、latch 或 buffer busy 等待主导。
- 单个等待事件占用大量 DB Time。
- Top SQL 或 segment 指向热点行、热点块或热点索引。

常见原因：

- 行锁冲突、热点块竞争、序列/索引热点。
- 多并发 DML 更新同一小范围数据。
- 解析压力下的 shared pool 或 library cache 竞争。

建议：

- 活跃故障时采集阻塞链和会话证据。
- 检查应用事务范围和提交时机。
- 检查对象设计、索引前导列和热点 key 模式。

### 内存或解析压力

证据：

- Soft parse 比例低或 hard parse rate 高。
- Library cache/dictionary cache miss 偏高。
- 出现 free buffer 或内存相关等待。
- sort/hash spill 或 temp 使用较高。
- Top Foreground Events 中出现非 0 的 `swapping out vm block`。
- System-level Information 中 `VM SWAP OUT` 或 `VM SWAP IN` 非 0。

常见原因：

- SQL 字面量抖动、共享内存不足、计划不稳定。
- workarea 对 join/sort 不足。
- 并发分析型负载过大。
- 发生 VM block swapping。对 AWR 分析而言这是异常，即使 DB Time 占比很小也需要跟进。

建议：

- 规范 SQL，尽可能使用绑定变量。
- 使用参数分析 skill 复核内存参数。
- 先调优发生 spill 的 Top SQL，再考虑扩大内存。
- 将非 0 的 `swapping out vm block`、`VM SWAP OUT`、`VM SWAP IN` 作为明确问题记录。排查内存压力、VM 配置、temporary buffer 使用和 SQL workarea 行为后，才能排除风险。

## Top SQL 分析要点

对每个候选 SQL 记录：

| 字段 | 原因 |
| --- | --- |
| SQL ID | 后续跟踪的稳定标识 |
| Plan hash | 判断执行计划是否变化 |
| Executions | 区分慢 SQL 和高频 SQL |
| Total elapsed | 总体影响 |
| Avg elapsed | 用户侧延迟 |
| CPU time | CPU 压力 |
| Buffer gets | 逻辑 I/O |
| Disk reads | 物理 I/O |
| Parse calls | 游标复用问题 |
| DB Time % | 优先级 |

优先处理总影响高，且能解释主要等待/资源瓶颈的 SQL。

## 常见误区

- 不要因为等待次数高就判断为问题，要看总等待时间和 DB Time 占比。
- 不要只因为 cache hit ratio 低于目标值就建议加内存。
- 不要用一小时报告直接证明五分钟故障，必须说明长窗口会稀释尖峰。
- 不要在未识别 SQL、谓词和预期收益前建议改 schema 或加索引。
- 不要只因为 SQL ordered by executions 排名靠前就认定高优先级，除非总耗时也高。
- 不要忽略业务负载类型；批处理报告中高 I/O 或高 CPU 可能是预期负载特征。
