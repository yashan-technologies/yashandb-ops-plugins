# YashanDB Ops Plugins

运维类 Agent Skills，覆盖 YashanDB 部署和性能诊断。每项 Skill 都可单独安装。

## Skills

| Skill | 用途 |
| --- | --- |
| [`yashandb-install-deploy`](yashandb-install-deploy/SKILL.md) | YashanDB、YMP 和 YCM 测试环境的安装与卸载 |
| [`yashandb-sql-performance-diagnosis`](yashandb-sql-performance-diagnosis/SKILL.md) | 单条 SQL 性能诊断 |
| [`yashandb-sql-index-diagnosis`](yashandb-sql-index-diagnosis/SKILL.md) | 单条 SQL 的现有索引比较与诊断 |
| [`yashandb-wait-event-analysis`](yashandb-wait-event-analysis/SKILL.md) | 实时及历史等待事件分析 |
| [`yashandb-awr-analysis`](yashandb-awr-analysis/SKILL.md) | YashanDB AWR/SQLAWR 报告分析 |

## 安装

安装单个 Skill：

```bash
npx skills add yashan-technologies/yashandb-ops-plugins --skill yashandb-sql-performance-diagnosis
```

将 `--skill` 参数替换为上表中的其他 Skill 名称。安装所有 Skill：

```bash
npx skills add yashan-technologies/yashandb-ops-plugins --skill '*'
```

也可以在安装命令中指定目标 Agent，例如 `--agent codex`。详细选项见 [skills CLI 文档](https://github.com/vercel-labs/skills)。

## 使用

安装后，在对话中描述目标任务并提供相关证据。例如：

- “分析这份 YashanDB AWR 报告，并按时间贡献排序列出主要瓶颈。”
- “根据下面的 SQL 和完整执行计划，逐操作比较可用索引。”
- “帮我部署 YashanDB 测试环境，先收集参数并展示确认项。”

部署 Skill 中包含远程执行与安装/卸载脚本。使用前请阅读对应 Skill 和参考文档，确认目标环境、安装包来源与参数。仓库不分发数据库产品安装包或第三方二进制依赖。

## 发布说明

此目录按评审意见准备，项目目录采用目标 GitHub 仓库名 `yashandb-ops-plugins`。评审表将 `db-ops-data-simulator-yashandb` 映射为安装部署，但该内部目录实际是数据模拟器；本次根据实际用途选择内部仓库中的 `db-ops-yashan-env-deploy`，并发布为 `yashandb-install-deploy`。

## License

本项目以 Apache-2.0 许可发布，详见 [LICENSE](LICENSE)。
