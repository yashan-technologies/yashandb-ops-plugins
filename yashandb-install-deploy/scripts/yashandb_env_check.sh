#!/bin/bash
#=============================================================================
# YashanDB 环境检查脚本
# 版本: 1.0
# 依据: YashanDB 官方知识库 MCP
#   - YDB-KU-guide-deployment_environment_verification
#   - YDB-KU-guide-pre_installation_preparation
#=============================================================================

set -o pipefail

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# 日志函数
log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_step() { echo -e "${BLUE}[CHECK]${NC} $1"; }

# 检查类型：install | uninstall
CHECK_TYPE="${1:-install}"

# 输出 JSON 格式结果
OUTPUT_JSON="${2:-false}"

#------------------------------------------------------------------------------
# 检查函数
#------------------------------------------------------------------------------

check_architecture() {
    log_step "检查 CPU 架构..."
    ARCH=$(uname -m)
    if [[ "$ARCH" == "x86_64" ]]; then
        PLATFORM="x86"
        log_info "CPU 架构: $ARCH (x86_64) -> 平台: $PLATFORM"
        echo "OK"
    elif [[ "$ARCH" == "aarch64" ]]; then
        PLATFORM="arm"
        log_info "CPU 架构: $ARCH (aarch64) -> 平台: $PLATFORM"
        echo "OK"
    else
        log_error "不支持的 CPU 架构: $ARCH"
        echo "FAIL"
        return 1
    fi
}

check_memory() {
    log_step "检查内存..."
    MEM_TOTAL=$(free -g | awk '/^Mem:/{print $2}')
    MEM_AVAILABLE=$(free -g | awk '/^Mem:/{print $7}')

    log_info "总内存: ${MEM_TOTAL}GB, 可用: ${MEM_AVAILABLE}GB"

    if [ "$MEM_TOTAL" -ge 8 ]; then
        log_info "内存检查: OK (>= 8GB)"
        echo "OK"
    elif [ "$MEM_TOTAL" -ge 4 ]; then
        log_warn "内存小于 8GB，可能影响性能"
        echo "WARN"
    else
        log_error "内存小于 4GB，不满足安装要求"
        echo "FAIL"
        return 1
    fi
}

check_disk_space() {
    log_step "检查磁盘空间..."
    INSTALL_PATH="${INSTALL_PATH:-/data/yashan}"

    # 检查父目录是否存在
    if [ ! -d "$INSTALL_PATH" ]; then
        log_warn "安装目录不存在: $INSTALL_PATH"
        echo "WARN"
        return 0
    fi

    df_output=$(df -BG "$INSTALL_PATH" 2>/dev/null | tail -1)
    if [ -n "$df_output" ]; then
        FREE_GB=$(echo "$df_output" | awk '{print $4}' | sed 's/G//')
        log_info "安装路径可用空间: ${FREE_GB}GB"

        if [ "$FREE_GB" -ge 50 ]; then
            log_info "磁盘空间检查: OK (>= 50GB)"
            echo "OK"
        elif [ "$FREE_GB" -ge 20 ]; then
            log_warn "可用空间小于 50GB，建议至少 50GB"
            echo "WARN"
        else
            log_error "可用空间小于 20GB，不满足安装要求"
            echo "FAIL"
            return 1
        fi
    else
        log_error "无法检查磁盘空间"
        echo "FAIL"
        return 1
    fi
}

check_firewalld() {
    log_step "检查防火墙状态..."
    # 依据: YDB-KU-guide-deployment_environment_verification
    # 期望: firewalld inactive
    if systemctl is-active --quiet firewalld 2>/dev/null; then
        log_warn "防火墙 firewalld 正在运行，建议关闭"
        echo "WARN"
    else
        log_info "防火墙检查: OK (未运行或已关闭)"
        echo "OK"
    fi
}

check_hugepage() {
    log_step "检查大页配置..."
    # 依据: YDB-KU-guide-deployment_environment_verification
    # 期望: hugepage always (表示已启用)
    hugepage_status=$(cat /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null | grep -o '\[always\]' || echo '[never]')
    if [[ "$hugepage_status" == "[always]" ]]; then
        log_info "透明大页检查: OK (已启用 [always])"
        echo "OK"
    else
        log_warn "透明大页未启用，建议启用以提升性能"
        echo "WARN"
    fi
}

check_sysctl_params() {
    log_step "检查内核参数..."
    # 依据: YDB-KU-guide-deployment_environment_verification
    # 期望: swappiness=0, max_map_count>=2000000

    local errors=0

    # 检查 swappiness
    swappiness=$(cat /proc/sys/vm/swappiness 2>/dev/null || echo "unknown")
    if [ "$swappiness" == "0" ]; then
        log_info "swappiness=0: OK"
    else
        log_warn "swappiness=$swappiness (建议设为 0)"
    fi

    # 检查 max_map_count
    max_map_count=$(cat /proc/sys/vm/max_map_count 2>/dev/null || echo "0")
    if [ "$max_map_count" -ge 2000000 ]; then
        log_info "max_map_count=$max_map_count: OK (>= 2000000)"
    else
        log_warn "max_map_count=$max_map_count (建议 >= 2000000)"
        errors=$((errors + 1))
    fi

    # 检查 ip_local_port_range
    port_range=$(cat /proc/sys/net/ipv4/ip_local_port_range 2>/dev/null | awk '{print $1" "$2}')
    log_info "ip_local_port_range: $port_range"

    if [ $errors -eq 0 ]; then
        echo "OK"
    else
        echo "WARN"
    fi
}

check_ulimit() {
    log_step "检查资源限制..."
    # 依据: YDB-KU-guide-deployment_environment_verification
    # 期望: open files>=1048576, max user processes>=65535

    local errors=0

    # 检查 open files
    open_files=$(ulimit -n 2>/dev/null || echo "0")
    if [ "$open_files" -ge 1048576 ]; then
        log_info "open files=$open_files: OK"
    else
        log_warn "open files=$open_files (建议 >= 1048576)"
        errors=$((errors + 1))
    fi

    # 检查 max user processes
    max_procs=$(ulimit -u 2>/dev/null || echo "0")
    if [ "$max_procs" -ge 65535 ]; then
        log_info "max user processes=$max_procs: OK"
    else
        log_warn "max user processes=$max_procs (建议 >= 65535)"
        errors=$((errors + 1))
    fi

    # 检查 max memory size
    max_mem=$(ulimit -m 2>/dev/null || echo "0")
    if [ "$max_mem" == "unlimited" ] || [ "$max_mem" -gt 0 ]; then
        log_info "max memory size=$max_mem: OK"
    else
        log_warn "max memory size=$max_mem"
    fi

    # 检查 stack size
    stack_size=$(ulimit -s 2>/dev/null || echo "0")
    if [ "$stack_size" == "unlimited" ] || [ "$stack_size" -ge 8192 ]; then
        log_info "stack size=$stack_size: OK"
    else
        log_warn "stack size=$stack_size (建议 >= 8192)"
    fi

    if [ $errors -eq 0 ]; then
        echo "OK"
    else
        echo "WARN"
    fi
}

check_libraries() {
    log_step "检查依赖库..."
    # 依据: YDB-KU-guide-deployment_environment_verification
    # 期望: libcrypto, libssl, liblz4, libz, libzstd 均需安装

    local missing_libs=()

    # 检查各依赖库
    for lib in libcrypto libssl liblz4 libz; do
        if ldconfig -p 2>/dev/null | grep -q "$lib"; then
            log_info "$lib: 已安装"
        else
            # 尝试在 /usr/lib64 下查找
            if ls /usr/lib64/lib${lib#lib}* >/dev/null 2>&1; then
                log_info "$lib: 已安装 (在 /usr/lib64)"
            else
                log_warn "$lib: 未找到"
                missing_libs+=("$lib")
            fi
        fi
    done

    # 检查 libzstd (可选)
    if ldconfig -p 2>/dev/null | grep -q "libzstd"; then
        log_info "libzstd: 已安装"
    else
        if ls /usr/lib64/libzstd* >/dev/null 2>&1; then
            log_info "libzstd: 已安装 (在 /usr/lib64)"
        else
            log_warn "libzstd: 未找到 (可选)"
        fi
    fi

    if [ ${#missing_libs[@]} -eq 0 ]; then
        echo "OK"
    else
        log_warn "缺少依赖库: ${missing_libs[*]}"
        log_warn "请执行: yum install -y zlib lz4 libzstd"
        echo "WARN"
    fi
}

check_install_user() {
    log_step "检查安装用户..."
    INSTALL_USER="${INSTALL_USER:-yashan}"

    if id "$INSTALL_USER" &>/dev/null; then
        USER_UID=$(id -u "$INSTALL_USER")
        USER_GID=$(id -g "$INSTALL_USER")
        log_info "安装用户 $INSTALL_USER: 已存在 (UID=$USER_UID, GID=$USER_GID)"

        # 检查用户是否在 YASDBA 组
        if groups "$INSTALL_USER" | grep -q "YASDBA"; then
            log_info "用户已在 YASDBA 组中"
        else
            log_warn "用户不在 YASDBA 组中"
        fi
        echo "OK"
    else
        log_warn "安装用户 $INSTALL_USER 不存在 (将在安装时创建)"
        echo "NOT_EXISTS"
    fi
}

check_directories() {
    log_step "检查安装目录..."
    INSTALL_PATH="${INSTALL_PATH:-/data/yashan}"
    DATA_PATH="${DATA_PATH:-/data/yashan/yasdb_data}"
    LOG_PATH="${LOG_PATH:-/data/yashan/log}"
    EXTRACT_PATH="${EXTRACT_PATH:-/home/yashan/install}"

    local dirs=("$INSTALL_PATH" "$DATA_PATH" "$LOG_PATH" "$EXTRACT_PATH")
    local results=""

    for dir in "${dirs[@]}"; do
        dir_name=$(basename "$dir")
        if [ -d "$dir" ]; then
            # 检查是否为空
            if [ -z "$(ls -A "$dir" 2>/dev/null)" ]; then
                log_info "$dir_name: 存在且为空"
                results="$results \"$dir_name\": {\"path\": \"$dir\", \"exists\": true, \"empty\": true, \"status\": \"OK\"},"
            else
                log_warn "$dir_name: 存在但非空 (可能包含旧数据)"
                results="$results \"$dir_name\": {\"path\": \"$dir\", \"exists\": true, \"empty\": false, \"status\": \"WARN\"},"
            fi
        else
            log_info "$dir_name: 不存在 (将自动创建)"
            results="$results \"$dir_name\": {\"path\": \"$dir\", \"exists\": false, \"status\": \"NOT_EXISTS\"},"
        fi
    done

    echo "{${results%,}}"
}

check_yasboot() {
    log_step "检查 yasboot 命令..."

    # 优先检查环境变量中的 YASHAN_HOME
    if [ -n "$YASHAN_HOME" ] && [ -x "$YASHAN_HOME/bin/yasboot" ]; then
        log_info "yasboot: 已安装 (YASHAN_HOME=$YASHAN_HOME)"
        VERSION=$("$YASHAN_HOME/bin/yasboot" --version 2>/dev/null || echo "unknown")
        log_info "版本: $VERSION"
        echo "OK"
        return 0
    fi

    # 检查 PATH 中是否有 yasboot
    if command -v yasboot &>/dev/null; then
        log_info "yasboot: 在 PATH 中"
        VERSION=$(yasboot --version 2>/dev/null || echo "unknown")
        log_info "版本: $VERSION"
        echo "OK"
        return 0
    fi

    # 检查常见安装路径
    for path in /data/yashan/yasdb_home/bin/yasboot /opt/yashandb/bin/yasboot; do
        if [ -x "$path" ]; then
            log_info "yasboot: 已安装 ($path)"
            VERSION=$("$path" --version 2>/dev/null || echo "unknown")
            log_info "版本: $VERSION"
            echo "OK"
            return 0
        fi
    done

    log_warn "yasboot: 未找到 (将在安装后可用)"
    echo "NOT_INSTALLED"
}

check_packages() {
    log_step "检查安装包..."
    REMOTE_PKG_DIR="${REMOTE_PKG_DIR:-/tmp/yashan_packages}"

    if [ ! -d "$REMOTE_PKG_DIR" ]; then
        log_warn "安装包目录不存在: $REMOTE_PKG_DIR"
        echo "NOT_EXISTS"
        return 0
    fi

    FILE_COUNT=$(ls "$REMOTE_PKG_DIR" 2>/dev/null | wc -l)
    if [ "$FILE_COUNT" -gt 0 ]; then
        log_info "安装包目录: $REMOTE_PKG_DIR (包含 $FILE_COUNT 个文件)"
        log_info "文件列表:"
        ls -lh "$REMOTE_PKG_DIR" 2>/dev/null | head -10
        echo "OK"
    else
        log_error "安装包目录为空"
        echo "EMPTY"
        return 1
    fi
}

check_yashandb_processes() {
    log_step "检查运行中的数据库进程..."

    local process_list
    process_list=$(ps -eo pid,user,comm,args 2>/dev/null | awk '
        NR == 1 { next }
        $4 ~ /(^|\/)yasom$/ || $4 ~ /(^|\/)yashandb$/ || $4 ~ /(^|\/)yainst$/ {
            print
        }
    ')

    if [ -n "$process_list" ]; then
        local procs
        procs=$(printf "%s\n" "$process_list" | wc -l)
        log_warn "发现 $procs 个运行中的数据库进程"
        printf "%s\n" "$process_list" | head -5
        echo "RUNNING"
    else
        log_info "无运行中的数据库进程"
        echo "NOT_RUNNING"
    fi
}

check_product_installed() {
    log_step "检查 YashanDB 是否已安装..."
    local installed=0
    local reasons=()

    # 检查 yasboot 是否已安装
    yasboot_result=$(check_yasboot 2>/dev/null | tail -1 || echo "NOT_INSTALLED")
    if [[ "$yasboot_result" == "OK" ]]; then
        log_warn "yasboot 已安装"
        reasons+=("yasboot 已安装")
        installed=1
    fi

    # 检查进程是否运行中
    proc_result=$(check_yashandb_processes 2>/dev/null | tail -1 || echo "NOT_RUNNING")
    if [[ "$proc_result" == "RUNNING" ]]; then
        log_warn "YashanDB 进程正在运行"
        reasons+=("进程运行中")
        installed=1
    fi

    # 检查安装目录是否非空
    if [ -d "/data/yashan/yasdb_home" ] && [ -n "$(ls -A /data/yashan/yasdb_home 2>/dev/null)" ]; then
        log_warn "安装目录 /data/yashan/yasdb_home 存在且非空"
        reasons+=("安装目录非空")
        installed=1
    fi

    # 检查数据目录是否非空
    if [ -d "/data/yashan/yasdb_data" ] && [ -n "$(ls -A /data/yashan/yasdb_data 2>/dev/null)" ]; then
        log_warn "数据目录 /data/yashan/yasdb_data 存在且非空"
        reasons+=("数据目录非空")
        installed=1
    fi

    if [ $installed -eq 1 ]; then
        mkdir -p /tmp/yashan_packages
        echo "INSTALL_MODE=reinstall" > /tmp/yashan_packages/env_check_result.txt
        echo "YASHANDB_REASONS=${reasons[*]}" >> /tmp/yashan_packages/env_check_result.txt
        log_error "YashanDB 已安装（$(IFS='; '; echo "${reasons[*]}")），请先执行卸载再重新安装"
        return 1
    else
        mkdir -p /tmp/yashan_packages
        echo "INSTALL_MODE=new" > /tmp/yashan_packages/env_check_result.txt
        log_info "YashanDB 未安装 ✓"
        echo "OK"
    fi
}

#------------------------------------------------------------------------------
# 主流程
#------------------------------------------------------------------------------

main() {
    log_info "=========================================="
    log_info "YashanDB 环境检查脚本"
    log_info "检查类型: $CHECK_TYPE"
    log_info "=========================================="

    local exit_code=0

    if [[ "$CHECK_TYPE" == "install" ]]; then
        # 安装场景检查
        check_architecture
        check_memory
        check_disk_space
        check_firewalld
        check_hugepage
        check_sysctl_params
        check_ulimit
        check_libraries
        check_install_user
        check_directories
        check_packages
        check_product_installed || exit_code=1

        log_info "=========================================="
        log_info "环境检查完成"
        log_info "=========================================="
        log_info "提示: 如果有 WARN 项，建议在安装前处理"
        log_info "      如果有 FAIL 项，请先修复后再安装"

    elif [[ "$CHECK_TYPE" == "uninstall" ]]; then
        # 卸载场景检查
        check_yasboot
        check_install_user
        check_yashandb_processes

        log_info "=========================================="
        log_info "卸载环境检查完成"
        log_info "=========================================="

    else
        log_error "未知检查类型: $CHECK_TYPE"
        echo "Usage: $0 [install|uninstall]"
        exit 1
    fi
}

main
