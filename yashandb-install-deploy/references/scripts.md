# 脚本清单

本文件用于理解技能目录下各脚本职责。执行时仍以对应产品 reference 的流程为准。

## 通用脚本

| 文件 | 用途 |
|---|---|
| `scripts/ssh_exec.py` | 通过 SSH 在远端执行命令 |
| `scripts/upload_packages.py` | 上传脚本和安装包 |
| `scripts/ssh_exec.sh` | Shell 版远程执行辅助 |
| `scripts/upload_packages.sh` | Shell 版上传辅助 |

## YashanDB

| 文件 | 用途 |
|---|---|
| `scripts/yashandb_install_config.sh` | 安装/卸载配置 |
| `scripts/yashandb_env_check.sh` | 环境检查和已安装检测 |
| `scripts/yashandb_install.sh` | 安装 YashanDB |
| `scripts/yashandb_uninstall.sh` | 卸载 YashanDB |

## YMP

| 文件 | 用途 |
|---|---|
| `scripts/ymp_install_config.sh` | 安装/卸载配置 |
| `scripts/ymp_env_check.sh` | 环境检查 |
| `scripts/ymp_install.sh` | 安装 YMP |
| `scripts/ymp_uninstall.sh` | 卸载 YMP |

## YCM

| 文件 | 用途 |
|---|---|
| `scripts/ycm_install_config.sh` | 安装/卸载配置 |
| `scripts/ycm_env_check.sh` | 环境检查 |
| `scripts/ycm_install.sh` | 安装 YCM |
| `scripts/ycm_uninstall.sh` | 卸载 YCM |

## 维护提醒

- 修改配置字段时，同时检查对应 reference 的参数表和结果模板。
- 修改脚本名或参数时，同时更新 `SKILL.md` 与本文件。
- 安装流程出现卡死或误判时，应优先修脚本判据，再补充 reference 中的决策规则。