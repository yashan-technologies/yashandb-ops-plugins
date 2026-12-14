#!/bin/bash
# YMP 安装配置文件
# 由 Skill 自动生成

# 服务器配置
SERVER_IP=""
SSH_PORT=22
SSH_USER="root"
SSH_PASSWORD=""

# YMP 安装配置
YMP_INSTALL_PATH="/home/ymp"
YMP_PORT=8090
YMP_DATA_PORT=8091
YMP_COMM_PORT=8092
YMP_YASOM_PORT=8093
YMP_YASAGENT_PORT=8094

# JDK 配置
JDK_VERSION=17
JDK_INSTALL_METHOD="auto"

# OCI 配置
INSTALL_OCI=true

# 内置数据库配置
USE_BUILTIN_DB=true
BUILTIN_DB_SYS_PASSWORD=""

# 操作系统用户配置
YMP_USER="ymp"
YMP_PASSWORD=""

# 安装包目录（本地）
LOCAL_PKG_DIR="./packages"

# 远程目录
REMOTE_PKG_DIR="/tmp/yashan_packages"

# 安装包下载地址（留空则不提供自动下载选项）
YMP_DOWNLOAD_URL_X86="https://linked.yashandb.com/upload1010/yashan-migrate-platform-23.4.3.2-linux-x86-64.zip"
YMP_DOWNLOAD_URL_ARM="https://linked.yashandb.com/upload1010/yashan-migrate-platform-23.4.3.2-linux-aarch64.zip"
YASHANDB_FOR_YMP_DOWNLOAD_URL_X86="https://linked.yashandb.com/upload1010/yashandb-23.4.1.109-linux-x86_64.tar.gz"
YASHANDB_FOR_YMP_DOWNLOAD_URL_ARM="https://linked.yashandb.com/upload1010/yashandb-23.4.1.109-linux-aarch64.tar.gz"
OCI_DOWNLOAD_URL_X86="https://download.oracle.com/otn_software/linux/instantclient/2326200/instantclient-basic-linux.x64-23.26.2.0.0.zip"
OCI_DOWNLOAD_URL_ARM="https://download.oracle.com/otn_software/linux/instantclient/2326200/instantclient-basic-linux.arm64-23.26.2.0.0.zip"
