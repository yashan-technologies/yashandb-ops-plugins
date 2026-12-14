#!/bin/bash
#=============================================================================
# YCM 安装配置文件
# 版本: 1.0
#=============================================================================

# 服务器配置
SERVER_IP=""
SSH_PORT=22
SSH_USER="root"
SSH_PASSWORD=""

# YCM 安装配置
YCM_HOME="/opt/ycm"
REMOTE_PKG_DIR="/tmp/yashan_packages"

# 运行用户
RUN_USER="yashan"
RUN_USER_PASSWORD=""

# 后端数据库类型 (sqlite/yashan)
DB_BACKEND="sqlite3"

# YashanDB 后端（仅当 DB_BACKEND=yashan 时使用）
YDB_HOST="localhost"
YDB_PORT="1688"
YDB_SYS_PASSWORD=""

# 日志
LOG_FILE="/tmp/ycm_install.log"

# 安装包下载地址（留空则不提供自动下载选项）
YCM_DOWNLOAD_URL_X86="https://linked.yashandb.com/upload1010/yashandb-cloud-manager-23.4.1.3-linux-x86_64.tar.gz"
YCM_DOWNLOAD_URL_ARM="https://linked.yashandb.com/upload1010/yashandb-cloud-manager-23.4.1.3-linux-aarch64.tar.gz"
