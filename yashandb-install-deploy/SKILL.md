---
name: yashandb-install-deploy
description: 一键部署和卸载 YashanDB 测试环境（YashanDB 数据库、YMP、YCM）。当用户要求安装、部署、卸载、重装、测试安装流程，或提供 Linux 服务器 IP/账号密码让你部署 YashanDB/YMP/YCM 时，必须使用本 Skill，并严格执行配置确认、环境检查、安装包处理和结果输出门禁。
metadata:
  - 用户请求安装 YashanDB、YMP、YCM 测试环境
  - 用户请求部署或卸载 YashanDB 数据库、YMP、YCM
  - 用户需要 Linux 服务器上的数据库安装指南或安装测试
---

# yashandb-install-deploy

本 Skill 用于在 Linux 服务器上一键安装或卸载以下产品：

| 产品 | 说明 | 默认端口 |
|---|---|---|
| YashanDB | 崖山数据库 | 1688 |
| YMP | Migration Platform | 8090-8094 |
| YCM | Cloud Manager | 9060-9064 |

主文件只保留执行纪律和关键门禁。产品参数、模板和命令细节按需读取 `references/`。

## 先读哪个 reference

| 用户意图 | 必读文件 |
|---|---|
| 安装/卸载 YashanDB | `references/yashandb.md` |
| 安装/卸载 YMP | `references/ymp.md` |
| 安装/卸载 YCM | `references/ycm.md` |
| 安装包缺失、下载、上传大文件 | `references/package-handling.md` |
| 执行 SSH/上传脚本前 | `references/python-dependencies.md` |
| 不确定脚本职责 | `references/scripts.md` |

只读取当前任务需要的 reference。不要一次性加载所有 reference，避免上下文过长。

## 通用流程

所有安装任务按这个顺序执行：

```text
识别产品 → 读取对应 reference → 参数收集 → 配置确认 → 修改本地配置 → 检查 Python 依赖 → 上传脚本 → 环境检查 → 读取检查结果 → 上传/下载安装包 → 执行安装 → 验证 → 输出结果
```

所有卸载任务按这个顺序执行：

```text
识别产品 → 读取对应 reference → 风险确认 → 修改本地配置 → 检查 Python 依赖 → 上传脚本 → 执行卸载 → 验证 → 输出结果
```

## 强制门禁

### 1. 配置确认不可跳过

执行任何上传、远程命令、安装或卸载之前，必须先展示配置确认表，并等待用户明确确认。

确认表必须来自：
- 用户输入的服务器 IP、SSH 用户、SSH 密码等参数
- 对应 `*_install_config.sh` 的默认值
- 用户指定的非默认参数
- 对应产品 reference 中的配置确认模板

用户确认前，不能上传脚本，不能执行环境检查，不能启动安装。

### 2. 必须先改本地配置再上传

上传前必须修改本地 `scripts/*_install_config.sh`，至少填充：

| 字段 | 来源 |
|---|---|
| `SERVER_IP` | 用户输入 |
| `SSH_USER` | 用户输入或默认值 |
| `SSH_PASSWORD` | 用户输入 |

用户指定的端口、路径、密码、集群名称、兼容模式等非默认参数，也必须同步写入本地配置文件。

不要上传空配置到远端后再用 `sed` 临时修补。

### 3. Python 依赖先检查

执行 `ssh_exec.py`、`upload_packages.py` 前，先读取 `references/python-dependencies.md` 并确认 `paramiko` 可导入。

### 4. 环境检查结果必须读取

安装前必须执行对应环境检查脚本，并读取远端检查结果文件。YashanDB 的结果文件为：

```text
/tmp/yashan_packages/env_check_result.txt
```

如果结果包含 `INSTALL_MODE=reinstall` 或其他已安装/冲突信号，必须中断安装并询问用户处理方式。不能自行继续覆盖安装。

询问选项建议：

| 选项 | 含义 |
|---|---|
| 先卸载再安装 | 先执行对应卸载流程，再重新安装 |
| 取消安装 | 停止本次任务 |
| 仅检查不处理 | 用户自行清理后再继续 |

### 5. 已安装检测要看证据

不要只根据一个结论判断“已安装”。需要结合：

- 环境检查结果文件
- 产品二进制是否存在
- 安装目录/数据目录是否存在
- 真实产品进程是否存在
- 产品状态命令输出

进程检测不能用宽泛字符串匹配脚本名。例如不能把 `yashandb_install.sh` 当作数据库进程。只接受真实产品进程命令名，如 `yasom`、`yashandb`、`yainst`。

### 6. 安装包缺失必须先网络预检

当本地和远端都没有安装包时，读取 `references/package-handling.md`。

不能直接 `wget`。必须先执行 5 秒超时的网络预检：

```bash
curl --connect-timeout 5 --head --silent --output /dev/null "<URL>"
```

远端无 `curl` 时使用：

```bash
wget --spider --connect-timeout=5 -q "<URL>"
```

预检失败时，明确告诉用户 URL 不可达，需要手动放包或提供可达 URL。不要让下载命令长时间卡住。

### 7. 长命令必须防卡死

安装脚本或远程命令中涉及以下操作时，应有超时或状态预检：

| 操作 | 要求 |
|---|---|
| `yum install` | 先 `rpm -q` 预检，只装缺失包，并加 `timeout` |
| `systemctl start sshd` | 先 `systemctl is-active sshd`，已运行则跳过；启动加 `timeout` |
| `wget`/下载 | 网络预检成功后再下载，并加 `timeout` |
| 大文件上传 | 若 `upload_packages.py` 在 Windows 上崩溃，告知用户并尝试其他上传方式 |

### 8. 结果输出不可省略

安装或卸载完成后，必须输出对应产品 reference 中的结果模板。

安装成功时至少包含：
- 安装状态
- 服务器地址和端口
- 安装目录
- 运行用户/密码（如果模板要求）
- 数据库 SYS 密码（仅 YashanDB 或内置库场景）
- 连接命令或访问地址
- 服务/集群状态

安装失败时至少包含：
- 失败步骤
- 关键日志
- 根因判断
- 已完成和未完成的动作
- 下一步建议

## 执行纪律

- 用户中途纠正流程时，立即回到对应门禁，不要沿着错误步骤继续。
- 用户连续追问“安装完成了吗”“卡在哪里”时，先查远端真实状态：进程、日志、目录、服务状态。
- 遇到 `INSTALL_MODE=reinstall`、依赖冲突、进程卡死、上传崩溃时，先说明证据和根因，再提出处理选项。
- 对远端执行破坏性操作（卸载、删除目录、杀进程）前，必须说明影响并获得用户确认；用户已明确要求清理某类进程时，只清理该范围。
- 任务完成后，将有长期价值的脚本修复、误判根因或安装测试结论记录到项目记忆。

## 文件结构

```text
yashandb-install-deploy/
├── SKILL.md
├── SKILL.full.md              # 重构前完整备份
├── scripts/
├── packages/
└── references/
    ├── yashandb.md
    ├── ymp.md
    ├── ycm.md
    ├── package-handling.md
    ├── python-dependencies.md
    └── scripts.md
```
