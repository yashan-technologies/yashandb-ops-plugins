# YMP 安装/卸载参考

本文件只在用户请求安装或卸载 YMP 时读取。主 `SKILL.md` 中的门禁规则优先级更高；若冲突，以主文件为准。

## 配置文件与脚本

| 类型 | 文件 |
|---|---|
| 配置 | `scripts/ymp_install_config.sh` |
| 环境检查 | `scripts/ymp_env_check.sh` |
| 安装 | `scripts/ymp_install.sh` |
| 卸载 | `scripts/ymp_uninstall.sh` |
| 远程执行 | `scripts/ssh_exec.py` |
| 上传 | `scripts/upload_packages.py` |

## 参数收集

| 参数 | 默认值 | 说明 |
|---|---|---|
| 服务器 IP | 用户输入 | 必填 |
| SSH 用户 | root | 可按用户输入修改 |
| SSH 密码 | 用户输入 | 必填 |
| 安装目录 | /home/ymp | `YMP_INSTALL_PATH` |
| Web 端口 | 8090 | `YMP_PORT` |
| 数据端口 | 8091 | `YMP_DATA_PORT` |
| 通信端口 | 8092 | `YMP_COMM_PORT` |
| YASOM 端口 | 8093 | `YMP_YASOM_PORT` |
| YASAGENT 端口 | 8094 | `YMP_YASAGENT_PORT` |
| JDK 版本 | 17 | `JDK_VERSION` |
| JDK 安装方式 | auto | `JDK_INSTALL_METHOD` |
| 是否安装 OCI | true | `INSTALL_OCI` |
| 是否使用内置数据库 | true | `USE_BUILTIN_DB` |
| 内置库 SYS 密码 | <请设置强密码> | `BUILTIN_DB_SYS_PASSWORD` |
| 运行用户 | ymp | `YMP_USER` |
| 运行用户密码 | <请设置强密码> | `YMP_PASSWORD` |

## 配置确认模板

在执行任何上传或安装前，先向用户展示以下信息并等待确认：

| 配置项 | 值 | 说明 |
|---|---|---|
| 产品 | YMP | Migration Platform |
| 服务器 IP | <SERVER_IP> | 目标机器 |
| SSH 用户 | <SSH_USER> | 登录用户 |
| 安装目录 | <YMP_INSTALL_PATH> | |
| Web 端口 | <YMP_PORT> | |
| 数据端口 | <YMP_DATA_PORT> | |
| 通信端口 | <YMP_COMM_PORT> | |
| YASOM 端口 | <YMP_YASOM_PORT> | |
| YASAGENT 端口 | <YMP_YASAGENT_PORT> | |
| JDK 版本 | <JDK_VERSION> | |
| JDK 安装方式 | <JDK_INSTALL_METHOD> | |
| 安装 OCI | <INSTALL_OCI> | |
| 内置数据库 | <USE_BUILTIN_DB> | |
| YMP 用户 | <YMP_USER> | |
| YMP 用户密码 | <YMP_PASSWORD> | |

必须询问：确认开始安装 / 修改配置 / 取消安装。

## 安装流程命令骨架

1. 修改本地 `scripts/ymp_install_config.sh`：至少填充 `SERVER_IP`、`SSH_USER`、`SSH_PASSWORD`；用户指定的端口、目录、密码等必须同步写入。
2. 上传脚本：
   ```bash
   python scripts/upload_packages.py --host <IP> --user <USER> --password <PASSWORD> --scripts-only
   ```
3. 执行环境检查并读取结果：
   ```bash
   python scripts/ssh_exec.py --host <IP> --user <USER> --password <PASSWORD> --command "cd /tmp/yashan_packages && bash ymp_env_check.sh"
   ```
4. 若检查结果显示已安装或冲突，必须中断询问用户。
5. 依据架构上传 YMP 安装包；缺包时遵循 `references/package-handling.md`。
6. 执行安装：
   ```bash
   python scripts/ssh_exec.py --host <IP> --user <USER> --password <PASSWORD> --command "cd /tmp/yashan_packages && bash ymp_install.sh -c /tmp/yashan_packages/ymp_install_config.sh 2>&1 | tee /tmp/ymp_install.log"
   ```

## 卸载流程命令骨架

1. 先确认目标和风险，得到用户确认。
2. 修改并上传配置文件。
3. 执行：
   ```bash
   python scripts/ssh_exec.py --host <IP> --user <USER> --password <PASSWORD> --command "cd /tmp/yashan_packages && bash ymp_uninstall.sh -c /tmp/yashan_packages/ymp_install_config.sh"
   ```

## 结果输出模板

| 项目 | 值 |
|---|---|
| 安装状态 | 成功 / 失败 |
| 访问地址 | `http://<SERVER_IP>:<YMP_PORT>` |
| 安装目录 | <YMP_INSTALL_PATH> |
| 运行用户 | <YMP_USER> |
| Web 端口 | <YMP_PORT> |
| 数据端口 | <YMP_DATA_PORT> |
| 通信端口 | <YMP_COMM_PORT> |
| 关键服务状态 | <检查结果> |
| 日志位置 | `/tmp/ymp_install.log` |

若失败，输出失败步骤、关键日志、根因判断和下一步建议。