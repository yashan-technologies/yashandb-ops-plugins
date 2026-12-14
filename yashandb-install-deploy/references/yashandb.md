# YashanDB 安装/卸载参考

本文件只在用户请求安装或卸载 YashanDB 时读取。主 `SKILL.md` 中的门禁规则优先级更高；若冲突，以主文件为准。

## 配置文件与脚本

| 类型 | 文件 |
|---|---|
| 配置 | `scripts/yashandb_install_config.sh` |
| 环境检查 | `scripts/yashandb_env_check.sh` |
| 安装 | `scripts/yashandb_install.sh` |
| 卸载 | `scripts/yashandb_uninstall.sh` |
| 远程执行 | `scripts/ssh_exec.py` |
| 上传 | `scripts/upload_packages.py` |

## 参数收集

| 参数 | 默认值 | 说明 |
|---|---|---|
| 服务器 IP | 用户输入 | 必填 |
| SSH 用户 | root | 允许用户改为非 root；若非 root，需要 sudo 能力 |
| SSH 密码 | 用户输入 | 必填 |
| 集群名称 | yashandb | `CLUSTER_NAME` |
| Linux 用户 | yashan | 安装脚本创建 |
| Linux 用户密码 | <请设置强密码> | `YASHAN_USER_PASSWORD` |
| SYS 密码 | <请设置强密码> | 避免使用 `@`，防止连接串歧义 |
| 安装目录 | /data/yashan/yasdb_home | `INSTALL_PATH` |
| 数据目录 | /data/yashan/yasdb_data | `DATA_PATH` |
| 日志目录 | /data/yashan/log | `LOG_PATH` |
| 解压目录 | /home/yashan/install | `EXTRACT_PATH` |
| 数据库端口 | 1688 | `DB_PORT` |
| 兼容模式 | yashandb | `COMPAT_MODE` |
| 测试模式 | function | `TEST_MODE` |
| 内存比例 | 40 | `MEMORY_LIMIT` |

## 配置确认模板

在执行任何上传或安装前，先向用户展示以下信息并等待确认：

| 配置项 | 值 | 说明 |
|---|---|---|
| 产品 | YashanDB | |
| 服务器 IP | <SERVER_IP> | 目标机器 |
| SSH 用户 | <SSH_USER> | 登录用户 |
| 安装用户 | yashan | Linux 用户 |
| 集群名称 | <CLUSTER_NAME> | YashanDB 集群名称 |
| 兼容模式 | <COMPAT_MODE> | 默认 yashandb |
| 安装目录 | <INSTALL_PATH> | |
| 数据目录 | <DATA_PATH> | |
| 日志目录 | <LOG_PATH> | |
| 解压目录 | <EXTRACT_PATH> | |
| 数据库端口 | <DB_PORT> | |
| SYS 密码 | <SYS_PASSWORD> | 默认 `<请设置强密码>` |
| yashan 用户密码 | <YASHAN_USER_PASSWORD> | |
| 测试模式 | <TEST_MODE> | |
| 内存比例 | <MEMORY_LIMIT>% | |

必须询问：确认开始安装 / 修改配置 / 取消安装。

## 安装流程命令骨架

1. 修改本地 `scripts/yashandb_install_config.sh`：至少填充 `SERVER_IP`、`SSH_USER`、`SSH_PASSWORD`；用户指定的 `CLUSTER_NAME`、`DB_PORT`、`SYS_PASSWORD`、路径等也必须同步写入。
2. 上传脚本：
   ```bash
   python scripts/upload_packages.py --host <IP> --user <USER> --password <PASSWORD> --scripts-only
   ```
3. 执行环境检查：
   ```bash
   python scripts/ssh_exec.py --host <IP> --user <USER> --password <PASSWORD> --command "cd /tmp/yashan_packages && bash yashandb_env_check.sh"
   ```
4. 读取 `/tmp/yashan_packages/env_check_result.txt`。若 `INSTALL_MODE=reinstall`，必须中断询问用户；不能继续安装。
5. 依据架构上传安装包，缺包时遵循 `references/package-handling.md`。
6. 执行安装：
   ```bash
   python scripts/ssh_exec.py --host <IP> --user <USER> --password <PASSWORD> --command "cd /tmp/yashan_packages && bash yashandb_install.sh -c /tmp/yashan_packages/yashandb_install_config.sh 2>&1 | tee /tmp/yashandb_install.log"
   ```
7. 安装后验证：
   - `yasboot cluster status -d <DATA_PATH>/<CLUSTER_NAME>`
   - 优先使用 `127.0.0.1:<DB_PORT>` 验证连接，避免目标机 localhost 解析异常。

## 卸载流程命令骨架

1. 先确认目标和风险；卸载会删除数据库相关目录和用户，必须得到用户确认。
2. 修改并上传配置文件。
3. 执行：
   ```bash
   python scripts/ssh_exec.py --host <IP> --user <USER> --password <PASSWORD> --command "cd /tmp/yashan_packages && bash yashandb_uninstall.sh -c /tmp/yashan_packages/yashandb_install_config.sh"
   ```

## 结果输出模板

安装完成后必须输出：

| 项目 | 值 |
|---|---|
| 安装状态 | 成功 / 失败 |
| 集群名称 | <从配置或日志读取 CLUSTER_NAME> |
| 数据库端口 | <DB_PORT> |
| 兼容模式 | <COMPAT_MODE> |
| Linux 用户 | yashan |
| Linux 用户密码 | <YASHAN_USER_PASSWORD> |
| SYS 用户 | sys |
| SYS 密码 | <SYS_PASSWORD> |
| 本地连接 | 127.0.0.1:<DB_PORT> |
| 远程连接 | <SERVER_IP>:<DB_PORT> |
| 连接命令 | `yasql sys/<SYS_PASSWORD>@127.0.0.1:<DB_PORT>` |
| 集群状态 | <yasboot status 摘要> |

若失败，输出失败步骤、关键日志、根因判断和下一步建议。