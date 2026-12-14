# Python 依赖与执行环境

本文件在执行 `ssh_exec.py` 或 `upload_packages.py` 前读取。

## 依赖说明

这些脚本依赖 `paramiko` 及其传递依赖。依赖应在运行环境中安装，本仓库不分发第三方 wheel。

| 包名 | 说明 |
|---|---|
| paramiko | SSH/SFTP 核心库 |
| bcrypt | 密码哈希 |
| cryptography | 加密基础库 |
| pynacl | 加密扩展 |
| cffi | C 接口 |
| pycparser | C 解析器 |
| invoke | 命令执行辅助 |

## 执行前检查

在执行任何远程连接或上传脚本前，先确认 `paramiko` 可导入：

```bash
python -c "import paramiko; print(paramiko.__version__)"
```

若当前环境有托管 Python，优先使用托管 Python 的绝对路径。

## 在线安装

```bash
pip install paramiko
```

## 离线安装

离线安装时，请从可信软件源准备与目标操作系统、Python 版本和架构匹配的 wheel。使用：

```bash
pip install --no-index --find-links=packages/python paramiko
```

安装完成后重新执行导入检查。

## 远程执行注意事项

1. `ssh_exec.py` 推荐使用 `--command` 参数传入命令。
2. 如果使用分隔符 `--`，脚本必须正确跳过分隔符；若报 `bash: --: invalid option`，检查 `ssh_exec.py` 的参数处理。
3. 命令输出可能很长时，优先写入远端日志，再读取日志尾部判断状态。
4. 长时间运行的安装命令应使用后台任务；完成后必须回查远端进程、日志和服务状态。
