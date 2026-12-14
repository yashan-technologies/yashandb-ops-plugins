# 安装包处理规则

本文件在以下场景读取：安装包缺失、本地/远端包不一致、需要通过配置 URL 下载、需要判断内网无法下载。

## 总原则

1. 先判断目标产品和 CPU 架构，再确定需要的包名。
2. 先检查本地包，再检查远端包。
3. 本地和远端都没有包时，不能直接下载；必须先做远端网络预检。
4. 所有网络预检和下载都必须加超时，避免任务卡死。
5. 如果网络预检失败，明确告知用户无法从配置 URL 下载，并要求用户手动放置安装包或提供可达 URL。

## 包名识别

| 产品 | x86 包 | ARM 包 |
|---|---|---|
| YashanDB | `yashandb-*-linux-x86_64.tar.gz` | `yashandb-*-linux-aarch64.tar.gz` |
| YMP | `yashan-migrate-platform-*-linux-x86-64.zip` | `yashan-migrate-platform-*-linux-aarch64.zip` |
| YCM | `yashandb-cloud-manager-*-linux-x86_64.tar.gz` | `yashandb-cloud-manager-*-linux-aarch64.tar.gz` |

优先使用环境检查结果中的架构：`x86_64` 对应 x86，`aarch64`/`arm64` 对应 ARM。

## 检查顺序

1. 读取环境检查结果，确定 `ARCH`。
2. 查本地技能目录下的安装包位置，通常在 `packages/` 或技能根目录。
3. 查远端 `REMOTE_PKG_DIR`，默认 `/tmp/yashan_packages`。
4. 若本地有包但远端没有，上传对应包。
5. 若远端已有正确包，可直接复用，不重复上传。
6. 若本地和远端都没有，执行网络预检。

## 网络预检

优先使用 `curl`，5 秒连接超时：

```bash
curl --connect-timeout 5 --head --silent --output /dev/null "<URL>"
```

若远程无 `curl`，使用 `wget --spider`：

```bash
wget --spider --connect-timeout=5 -q "<URL>"
```

| 预检结果 | 处理 |
|---|---|
| 成功 | 允许进入下载步骤 |
| 失败/超时 | 不下载，告知用户 URL 不可达，需要手动放包或提供可达 URL |
| 无 URL | 告知配置未提供下载地址，需要手动放包 |

## 下载命令

只有网络预检成功后才执行下载，并使用超时：

```bash
timeout 600 wget -O "/tmp/yashan_packages/<package-name>" "<URL>"
```

下载后检查文件存在且大小非 0。若失败，输出失败原因和下一步建议。

## 大文件上传

普通上传优先使用 `upload_packages.py`。

若 Windows 上 Paramiko SFTP 上传大文件崩溃或返回访问冲突，告知用户当前环境存在上传稳定性问题，建议将安装包手动放置到远端 `/tmp/yashan_packages/` 目录。