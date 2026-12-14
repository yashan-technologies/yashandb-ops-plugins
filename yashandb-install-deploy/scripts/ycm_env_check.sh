#!/bin/bash
#=============================================================================
# YCM 安装前环境检查脚本
# 版本: 1.0
#=============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

echo "=========================================="
echo "YCM 安装前环境检查"
echo "=========================================="

# 加载配置
source /tmp/yashan_packages/ycm_install_config.sh

ERRORS=0
WARNINGS=0

#------------------------------------------------------------------------------
# 1. 操作系统检查
#------------------------------------------------------------------------------
log_info "检查操作系统..."
OS=$(cat /etc/os-release 2>/dev/null | grep "^NAME=" | cut -d'"' -f2)
if [[ "$OS" == *"CentOS"* ]] || [[ "$OS" == *"Red Hat"* ]] || [[ "$OS" == *"Rocky"* ]] || [[ "$OS" == *"Kylin"* ]]; then
    log_info "操作系统: $OS ✓"
else
    log_warn "操作系统: $OS (不在官方支持列表中)"
    WARNINGS=$((WARNINGS + 1))
fi

#------------------------------------------------------------------------------
# 2. CPU 架构检查
#------------------------------------------------------------------------------
log_info "检查 CPU 架构..."
ARCH=$(uname -m)
if [[ "$ARCH" == "x86_64" ]]; then
    CPU_ARCH="x86"
    log_info "CPU 架构: x86_64 ✓"
elif [[ "$ARCH" == "aarch64" ]]; then
    CPU_ARCH="arm"
    log_info "CPU 架构: aarch64 (ARM) ✓"
else
    log_error "不支持的 CPU 架构: $ARCH"
    ERRORS=$((ERRORS + 1))
fi

#------------------------------------------------------------------------------
# 3. CPU 核心数检查
#------------------------------------------------------------------------------
log_info "检查 CPU 核心数..."
CPU_CORES=$(nproc)
if [ "$CPU_CORES" -ge 4 ]; then
    log_info "CPU 核心数: $CPU_CORES ✓"
else
    log_warn "CPU 核心数: $CPU_CORES (建议 4 核及以上)"
    WARNINGS=$((WARNINGS + 1))
fi

#------------------------------------------------------------------------------
# 4. 内存检查
#------------------------------------------------------------------------------
log_info "检查内存..."
MEM_TOTAL=$(free -g | awk '/^Mem:/{print $2}')
if [ "$MEM_TOTAL" -ge 8 ]; then
    log_info "内存: ${MEM_TOTAL}GB ✓"
else
    log_warn "内存: ${MEM_TOTAL}GB (建议 8G 及以上)"
    WARNINGS=$((WARNINGS + 1))
fi

#------------------------------------------------------------------------------
# 5. 磁盘空间检查
#------------------------------------------------------------------------------
log_info "检查磁盘空间..."
# 检查 /opt 目录所在磁盘
if [ -d /opt ]; then
    DISK_FREE=$(df -BG /opt 2>/dev/null | tail -1 | awk '{print $4}' | sed 's/G//')
else
    DISK_FREE=$(df -BG / 2>/dev/null | tail -1 | awk '{print $4}' | sed 's/G//')
fi

if [ -z "$DISK_FREE" ]; then
    DISK_FREE=0
fi

if [ "$DISK_FREE" -ge 20 ]; then
    log_info "磁盘可用空间: ${DISK_FREE}GB ✓"
else
    log_error "磁盘可用空间: ${DISK_FREE}GB (需要 20G 及以上)"
    ERRORS=$((ERRORS + 1))
fi

#------------------------------------------------------------------------------
# 6. 端口检查
#------------------------------------------------------------------------------
log_info "检查端口占用..."
for port in 9060 9061 9062 9063 9064; do
    if lsof -i:$port &>/dev/null; then
        log_warn "端口 $port 已被占用"
        WARNINGS=$((WARNINGS + 1))
    else
        log_info "端口 $port 可用 ✓"
    fi
done

#------------------------------------------------------------------------------
# 7. YCM 安装状态检查（目录 + systemd 服务 + 进程）
#------------------------------------------------------------------------------
log_info "检查 YCM 安装状态..."
YCM_INSTALLED=0

# 检查安装目录
if [ -d "/home/yashan/ycm" ]; then
    log_warn "解压目录 /home/yashan/ycm 已存在"
    YCM_INSTALLED=1
fi

if [ -d "$YCM_HOME" ]; then
    log_warn "YCM 安装目录 $YCM_HOME 已存在"
    YCM_INSTALLED=1
fi

# 检查 YCM 进程
YCM_PROCS=$(ps aux 2>/dev/null | grep -E "ycm|ycm-init" | grep -v grep | grep -v "ycm_env_check" | wc -l)
if [ "$YCM_PROCS" -gt 0 ]; then
    log_warn "发现 $YCM_PROCS 个 YCM 相关进程运行中"
    ps aux 2>/dev/null | grep -E "ycm|ycm-init" | grep -v grep | head -5
    YCM_INSTALLED=1
fi

if [ $YCM_INSTALLED -eq 1 ]; then
    echo "INSTALL_MODE=reinstall" > $REMOTE_PKG_DIR/env_check_result.txt
    log_error "YCM 已安装（目录或进程存在），请先执行卸载再重新安装"
else
    echo "INSTALL_MODE=new" > $REMOTE_PKG_DIR/env_check_result.txt
    log_info "YCM 未安装 ✓"
fi

#------------------------------------------------------------------------------
# 8. yashan 用户检查
#------------------------------------------------------------------------------
log_info "检查 yashan 用户..."
if id "yashan" &>/dev/null; then
    log_warn "用户 yashan 已存在"
else
    log_info "用户 yashan 不存在，将创建 ✓"
fi

#------------------------------------------------------------------------------
# 返回 CPU 架构信息
#------------------------------------------------------------------------------
echo "CPU_ARCH=$CPU_ARCH" >> $REMOTE_PKG_DIR/env_check_result.txt

#------------------------------------------------------------------------------
# 检查结果汇总
#------------------------------------------------------------------------------
echo ""
echo "=========================================="
echo "环境检查结果汇总"
echo "=========================================="
echo "错误: $ERRORS"
echo "警告: $WARNINGS"
echo "CPU 架构: $CPU_ARCH"

if [ $ERRORS -gt 0 ]; then
    echo ""
    log_error "环境检查未通过，请修复上述错误后重试"
    exit 1
else
    echo ""
    log_info "环境检查通过，可以继续安装"
    exit 0
fi
