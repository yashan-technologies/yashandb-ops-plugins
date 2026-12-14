# YCM 安装/卸载参考

本文件只在用户请求安装或卸载 YCM 时读取。主 `SKILL.md` 中的门禁规则优先级更高；若冲突，以主文件为准。

## 配置文件与脚本

| 类型 | 文件 |
|---|---|
| 配置 | `scripts/ycm_install_config.sh` |
| 环境检查 | `scripts/ycm_env_check.sh` |
| 安装 | `scripts/ycm_install.sh` |
| 卸载 | `scripts/ycm_uninstall.sh` |
| 远程执行 | `scripts/ssh_exec.py` |
| 上传 | `scripts/upload_packages.py` |

## 参数收集

| 参数 | 默认值 | 说明 |
|---|---|---|
| 服务器 IP | 用户输入 | 必填 |
| SSH 用户 | root | 可按用户输入修改 |
| SSH 密码 | 用户输入 | 必填 |
| 安装目录 | /opt/ycm | `YCM_HOME` |
| 运行用户 | yashan | `RUN_USER` |
| 运行用户密码 | <请设置强密码> | `RUN_USER_PASSWORD` |
| 后端数据库 | sqlite3 | `DB_BACKEND` |
| YashanDB 地址 | localhost | `YDB_HOST`，仅 `DB_BACKEND=yashan` 时使用 |
| YashanDB 端口 | 1688 | `YDB_PORT` |
| YashanDB SYS 密码 | <请设置强密码> | `YDB_SYS_PASSWORD` |
| 日志文件 | /tmp/ycm_install.log | `LOG_FILE` |

## 配置确认模板

在执行任何上传或安装前，先向用户展示以下信息并等待确认：

| 配置项 | 值 | 说明 |
|---|---|---|
| 产品 | YCM | Cloud Manager |
| 服务器 IP | <SERVER_IP> | 目标机器 |
| SSH 用户 | <SSH_USER> | 登录用户 |
| 安装目录 | <YCM_HOME> | |
| 运行用户 | <RUN_USER> | |
| 运行用户密码 | <RUN_USER_PASSWORD> | |
| 后端数据库 | <DB_BACKEND> | sqlite3 / yashan |
| YDB 地址 | <YDB_HOST>:<YDB_PORT> | 仅后端为 YashanDB 时使用 |
| 日志文件 | <LOG_FILE> | |

必须询问：确认开始安装 / 修改配置 / 取消安装。

## 安装流程命令骨架

1. 修改本地 `scripts/ycm_install_config.sh`：至少填充 `SERVER_IP`、`SSH_USER`、`SSH_PASSWORD`；用户指定的目录、用户、后端库配置等必须同步写入。
2. 上传脚本：
   ```bash
   python scripts/upload_packages.py --host <IP> --user <USER> --password <PASSWORD> --scripts-only
   ```
3. 执行环境检查并读取结果：
   ```bash
   python scripts/ssh_exec.py --host <IP> --user <USER> --password <PASSWORD> --command "cd /tmp/yashan_packages && bash ycm_env_check.sh"
   ```
4. 若检查结果显示已安装或冲突，必须中断询问用户。
5. 依据架构上传 YCM 安装包；缺包时遵循 `references/package-handling.md`。
6. 执行安装：
   ```bash
   python scripts/ssh_exec.py --host <IP> --user <USER> --password <PASSWORD> --command "cd /tmp/yashan_packages && bash ycm_install.sh -c /tmp/yashan_packages/ycm_install_config.sh 2>&1 | tee /tmp/ycm_install.log"
   ```

## 卸载流程命令骨架

1. 先确认目标和风险，得到用户确认。
2. 修改并上传配置文件。
3. 执行：
   ```bash
   python scripts/ssh_exec.py --host <IP> --user <USER> --password <PASSWORD> --command "cd /tmp/yashan_packages && bash ycm_uninstall.sh -c /tmp/yashan_packages/ycm_install_config.sh"
   ```

## 结果输出模板

| 项目 | 值 |
|---|---|
| 安装状态 | 成功 / 失败 |
| 安装目录 | <YCM_HOME> |
| 运行用户 | <RUN_USER> |
| 后端数据库 | <DB_BACKEND> |
| 访问地址 | <从安装日志或配置读取> |
| 关键服务状态 | <检查结果> |
| 日志位置 | <LOG_FILE> |

若失败，输出失败步骤、关键日志、根因判断和下一步建议。