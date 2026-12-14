#!/bin/bash
#=============================================================================
# YashanDB 单节点卸载脚本
# 版本: 1.2
# 依据: YashanDB 官方知识库 MCP
#   - YDB-KU-guide-uninstall_yashandb_server
#   - YDB-KU-reference-cluster_lifecycle
#=============================================================================

#set -e  # 已禁用，避免检查命令失败时脚本中断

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
log_step() { echo -e "${BLUE}[步骤 $STEP_NUM]${NC} $1"; }

# 全局变量
CURRENT_STEP="未开始"
STEP_NUM=0
CONFIG_FILE=""
FORCE_MODE="${FORCE_MODE:-false}"

#------------------------------------------------------------------------------
# 配置参数
#------------------------------------------------------------------------------

# 数据库配置
CLUSTER_NAME="${CLUSTER_NAME:-yashandb}"
YASHAN_HOME="${YASHAN_HOME:-/data/yashan/yasdb_home}"

# 安装路径配置
INSTALL_PATH="${INSTALL_PATH:-/data/yashan/yasdb_home}"
EXTRACT_PATH="${EXTRACT_PATH:-/home/yashan/install}"
YASBOOT_HOME="${YASBOOT_HOME:-$EXTRACT_PATH}"
DATA_PATH="${DATA_PATH:-/data/yashan/yasdb_data}"

#------------------------------------------------------------------------------
# 错误处理
#------------------------------------------------------------------------------
error_exit() {
    log_error "=========================================="
    log_error "卸载失败!"
    log_error "失败步骤: $CURRENT_STEP"
    log_error "错误信息: $1"
    log_error "=========================================="
    exit 1
}

#------------------------------------------------------------------------------
# 命令检查函数
#------------------------------------------------------------------------------
check_command() {
    local cmd="$1"
    if command -v "$cmd" >/dev/null 2>&1; then
        return 0
    else
        return 1
    fi
}

#------------------------------------------------------------------------------
# 目录检查函数
#------------------------------------------------------------------------------
check_directory() {
    local dir="$1"
    if [ -d "$dir" ]; then
        return 0
    else
        return 1
    fi
}

find_product_pids() {
    ps -eo pid,args | awk -v self="$$" -v ppid="$PPID" '
        $1 == self || $1 == ppid { next }
        $0 ~ /\/(yasdb|yasagent|yasom|yainst|ycsrootagent)( |$)/ ||
        $0 ~ /(^| )(yasdb|yasagent|yasom|yainst|ycsrootagent)( |$)/ {
            print $1
        }
    ' | xargs echo
}

#------------------------------------------------------------------------------
# 步骤执行函数
#------------------------------------------------------------------------------
run_step() {
    STEP_NUM=$((STEP_NUM + 1))
    CURRENT_STEP="$1"
    log_step "$1"

    if ! eval "$2" 2>&1; then
        if [ "$FORCE_MODE" == "true" ]; then
            log_warn "步骤执行出现问题，继续..."
        else
            error_exit "命令执行失败"
        fi
    fi
}

#------------------------------------------------------------------------------
# 配置加载
#------------------------------------------------------------------------------
load_config() {
    if [ -z "$CONFIG_FILE" ]; then
        CONFIG_FILE="$(dirname "$(readlink -f "$0")")/yashandb_install_config.sh"
    fi

    if [ -f "$CONFIG_FILE" ]; then
        log_info "加载配置文件: $CONFIG_FILE"
        source "$CONFIG_FILE"
    else
        log_warn "配置文件不存在: $CONFIG_FILE"
        log_warn "使用默认配置或环境变量"
    fi

    log_info "=========================================="
    log_info "配置信息"
    log_info "=========================================="
    log_info "集群名称: $CLUSTER_NAME"
    log_info "安装路径: $INSTALL_PATH"
    log_info "yasboot路径: $YASBOOT_HOME"
    log_info "数据路径: $DATA_PATH"
    log_info "日志路径: $LOG_PATH"
    log_info "解压路径: $EXTRACT_PATH"
    log_info "安装包目录: $REMOTE_PKG_DIR"
    log_info "=========================================="
}

#------------------------------------------------------------------------------
# 确认卸载
#------------------------------------------------------------------------------
confirm_uninstall() {
    log_warn "=========================================="
    log_warn "即将卸载 YashanDB 数据库!"
    log_warn "=========================================="
    log_warn "此操作将:"
    log_warn "  1. 停止数据库服务"
    log_warn "  2. 卸载数据库集群 (如已安装)"
    log_warn "  3. 删除安装目录: $INSTALL_PATH"
    log_warn "  4. 删除数据目录: $DATA_PATH"
    log_warn "  5. 删除日志目录: $LOG_PATH"
    log_warn "  6. 删除解压目录: $EXTRACT_PATH"
    log_warn "  7. 删除 yashan 用户"
    log_warn "  8. 删除 /home/yashan 目录"
    log_warn "  9. 删除 yashan 组"
    log_warn "=========================================="

    if [ "$FORCE_MODE" == "true" ]; then
        log_info "强制模式，跳过确认"
        return 0
    fi

    # 语法修复：检查是否有 TTY（远程执行时无 TTY，需要 --force）
    if [ ! -t 0 ]; then
        log_error "非交互模式，请使用 -f (--force) 参数"
        exit 1
    fi

    read -p "确认卸载? (yes/no): " confirm
    if [[ "$confirm" != "yes" ]]; then
        log_info "取消卸载"
        exit 0
    fi
}

#------------------------------------------------------------------------------
# 卸载流程
#------------------------------------------------------------------------------

main() {
    log_info "=========================================="
    log_info "YashanDB 单节点卸载脚本"
    log_info "版本: 1.2"
    log_info "依据: YashanDB 官方知识库 MCP"
    log_info "=========================================="

    # 加载配置
    load_config

    # 确认卸载
    confirm_uninstall

    #------------------------------------------------------------------------------
    # 步骤 1: 检查守护进程状态
    #------------------------------------------------------------------------------
    PRODUCT_PIDS=$(find_product_pids)
    if [ -n "$PRODUCT_PIDS" ]; then
        ps -fp $PRODUCT_PIDS || true
    else
        log_info "未发现 YashanDB 相关进程"
    fi

    #------------------------------------------------------------------------------
    # 步骤 2: 停止数据库服务 (使用 yasboot cluster stop)
    #------------------------------------------------------------------------------
    STEP_NUM=$((STEP_NUM + 1))
    log_step "停止数据库服务"

    # 构建强制停止参数
    FORCE_STOP_PARAM=""
    KILL_PARAM=""
    if [ "$FORCE_MODE" == "true" ]; then
        FORCE_STOP_PARAM="-f"
        KILL_PARAM="-9"
        log_info "强制模式：使用 -f 参数强制停止"
    fi

    # 确定 yasboot 路径 - 支持多种可能的位置
    YASBOOT_BIN=""

    # 首先尝试从环境变量和已知路径
    if [ -n "$YASBOOT_HOME" ] && [ -d "$YASBOOT_HOME" ]; then
        if [ -f "$YASBOOT_HOME/bin/yasboot" ]; then
            YASBOOT_BIN="$YASBOOT_HOME/bin/yasboot"
        fi
    fi

    # 尝试EXTRACT_PATH
    if [ -z "$YASBOOT_BIN" ] && [ -n "$EXTRACT_PATH" ] && [ -d "$EXTRACT_PATH" ]; then
        if [ -f "$EXTRACT_PATH/bin/yasboot" ]; then
            YASBOOT_BIN="$EXTRACT_PATH/bin/yasboot"
        fi
    fi

    # 尝试从PATH中查找
    if [ -z "$YASBOOT_BIN" ]; then
        YASBOOT_BIN=$(which yasboot 2>/dev/null || true)
    fi

    # 检查 yasboot 是否存在
    if [ -n "$YASBOOT_BIN" ] && [ -f "$YASBOOT_BIN" ]; then
        log_info "找到 yasboot: $YASBOOT_BIN"
        log_info "尝试停止服务..."
        su - yashan -c "$YASBOOT_BIN cluster stop -c $CLUSTER_NAME $FORCE_STOP_PARAM" 2>/dev/null || true
    else
        log_warn '未找到 yasboot 命令，使用 pkill 强制停止进程'
        PIDS=$(find_product_pids)
        if [ -n "$PIDS" ]; then
            for pid in $PIDS; do
                kill $KILL_PARAM "$pid" 2>/dev/null || true
            done
        else
            log_info "未发现需要停止的产品进程"
        fi
    fi

    sleep 2
    log_info "服务停止完成"

    #------------------------------------------------------------------------------
    # 步骤 3: 卸载数据库集群 (yasboot cluster clean --purge)
    #------------------------------------------------------------------------------
    STEP_NUM=$((STEP_NUM + 1))
    log_step "卸载数据库集群"

    # 构建强制清理参数 默认就使用-f 强制卸载，不要二次确认
    FORCE_CLEAN_PARAM="-f"
    # if [ "$FORCE_MODE" == "false" ]; then
    #     FORCE_CLEAN_PARAM=""
    #     log_info "强制模式：使用 -f 参数强制清理"
    # fi

    # 复用之前的 yasboot 路径
    if [ -n "$YASBOOT_BIN" ] && [ -f "$YASBOOT_BIN" ]; then
        su - yashan -c "$YASBOOT_BIN cluster clean -c $CLUSTER_NAME --purge $FORCE_CLEAN_PARAM" 2>/dev/null || true
    else
        log_info 'yasboot 命令不存在，跳过集群卸载步骤'
    fi

    #------------------------------------------------------------------------------
    # 步骤 4: 卸载yasom与yasagent (yasboot package uninstall)
    #------------------------------------------------------------------------------
    STEP_NUM=$((STEP_NUM + 1))
    log_step "卸载yasom与yasagent"

    if [ -n "$YASBOOT_BIN" ] && [ -f "$YASBOOT_BIN" ]; then
        su - yashan -c "$YASBOOT_BIN package uninstall -c $CLUSTER_NAME" 2>/dev/null || true
    else
        log_info 'yasboot 命令不存在，跳过 package uninstall'
    fi

    #------------------------------------------------------------------------------
    # 步骤 5: 检查并清理残余进程
    #------------------------------------------------------------------------------
    STEP_NUM=$((STEP_NUM + 1))
    log_step "检查残余进程"

    PROCS=$(find_product_pids)

    echo "PROCS=[$PROCS]"
    if [ -n "$PROCS" ]; then
        echo "发现残余进程:"
        ps -fp $PROCS || true
        for pid in $PROCS; do
            kill "$KILL_PARAM" "$pid" 2>/dev/null || true
        done
        echo "已尝试终止残余进程"
    else
        echo "无残余进程"
    fi

    #------------------------------------------------------------------------------
    # 步骤 6: 删除安装目录
    #------------------------------------------------------------------------------
    STEP_NUM=$((STEP_NUM + 1))
    log_step "删除安装目录 ($INSTALL_PATH)"

    if check_directory "$INSTALL_PATH"; then
        # 语法修复：变量加引号防止路径含空格
        rm -rf "$INSTALL_PATH" 2>/dev/null || true
        log_info "安装目录已删除"
    else
        log_info "安装目录不存在，跳过"
    fi

    #------------------------------------------------------------------------------
    # 步骤 7: 删除数据目录
    #------------------------------------------------------------------------------
    STEP_NUM=$((STEP_NUM + 1))
    log_step "删除数据目录 ($DATA_PATH)"

    if check_directory "$DATA_PATH"; then
        # 语法修复：变量加引号防止路径含空格
        rm -rf "$DATA_PATH" 2>/dev/null || true
        log_info "数据目录已删除"
    else
        log_info "数据目录不存在，跳过"
    fi

    #------------------------------------------------------------------------------
    # 步骤 8: 删除日志目录
    #------------------------------------------------------------------------------
    STEP_NUM=$((STEP_NUM + 1))
    log_step "删除日志目录 ($LOG_PATH)"

    if check_directory "$LOG_PATH"; then
        # 语法修复：变量加引号防止路径含空格
        rm -rf "$LOG_PATH" 2>/dev/null || true
        log_info "日志目录已删除"
    else
        log_info "日志目录不存在，跳过"
    fi

    #------------------------------------------------------------------------------
    # 步骤 9: 删除解压目录
    #------------------------------------------------------------------------------
    STEP_NUM=$((STEP_NUM + 1))
    log_step "删除解压目录 ($EXTRACT_PATH)"

    if check_directory "$EXTRACT_PATH"; then
        # 语法修复：变量加引号防止路径含空格
        rm -rf "$EXTRACT_PATH" 2>/dev/null || true
        log_info "解压目录已删除"
    else
        log_info "解压目录不存在，跳过"
    fi

    #------------------------------------------------------------------------------
    # 步骤 10: 检查并清理残余文件
    #------------------------------------------------------------------------------
    run_step "检查残余文件" "
        for path in $INSTALL_PATH $DATA_PATH $LOG_PATH $EXTRACT_PATH $REMOTE_PKG_DIR /home/yashan; do
            if [ -d \"\$path\" ]; then
                echo \"\$path: 存在\"
            else
                echo \"\$path: 不存在\"
            fi
        done
    "

    #------------------------------------------------------------------------------
    # 步骤 11: 删除 yashan 用户
    #------------------------------------------------------------------------------
    STEP_NUM=$((STEP_NUM + 1))
    log_step "删除 yashan 用户"

    # 检查用户是否存在
    if id yashan >/dev/null 2>&1; then
        # 检查 yashan 用户是否有进程在运行，有则强制终止
        YASHAN_PROCS=$(ps -u yashan 2>/dev/null | grep -v PID | wc -l)
        if [ "$YASHAN_PROCS" -gt 0 ]; then
            log_warn "yashan 用户有 $YASHAN_PROCS 个进程在运行，强制终止"
            pkill -9 -u yashan 2>/dev/null || true
            sleep 1
        fi
        if check_command userdel; then
            userdel -r yashan 2>/dev/null || true
        else
            log_warn "userdel 命令不存在，尝试手动删除用户"
            # 尝试直接修改 /etc/passwd 和 /etc/group
            sed -i '/^yashan:/d' /etc/passwd 2>/dev/null || true
            sed -i '/^yashan:/d' /etc/shadow 2>/dev/null || true
            sed -i '/^yashan:/d' /etc/group 2>/dev/null || true
        fi
        log_info "yashan 用户已删除"
    else
        log_info "yashan 用户不存在，跳过"
    fi

    #------------------------------------------------------------------------------
    # 步骤 12: 删除 yashan 用户目录
    # 注意: userdel -r 已尝试删除 home 目录，此处做兜底清理
    #------------------------------------------------------------------------------
    STEP_NUM=$((STEP_NUM + 1))
    log_step "删除 /home/yashan 目录"

    if check_directory "/home/yashan"; then
        rm -rf /home/yashan 2>/dev/null || true
        log_info "/home/yashan 目录已删除"
    else
        log_info "/home/yashan 目录不存在，跳过"
    fi

    #------------------------------------------------------------------------------
    # 步骤 13: 删除 yashan 组 (如果还存在)
    #------------------------------------------------------------------------------
    STEP_NUM=$((STEP_NUM + 1))
    log_step "删除 yashan 组"

    if getent group yashan >/dev/null 2>&1; then
        if check_command groupdel; then
            groupdel yashan 2>/dev/null || true
        else
            sed -i '/^yashan:/d' /etc/group 2>/dev/null || true
        fi
        log_info "yashan 组已删除"
    else
        log_info "yashan 组不存在，跳过"
    fi

    log_info "=========================================="
    log_info "YashanDB 卸载完成!"
    log_info "=========================================="
    log_info "请手动检查以下残余 (如有必要):"
    log_info "  1. /var/crash 目录 (如配置了 core 文件)"
    log_info "  2. /tmp 目录下的临时文件"
    log_info "  3. /data/yashan 目录 (如需保留数据)"
    log_info "=========================================="
}

#------------------------------------------------------------------------------
# 使用说明
#------------------------------------------------------------------------------
usage() {
    echo "YashanDB 单节点卸载脚本"
    echo ""
    echo "用法: $0 [选项]"
    echo ""
    echo "选项:"
    echo "  -c, --config FILE    配置文件路径"
    echo "  -f, --force         强制模式，跳过确认"
    echo "  -h, --help          显示帮助信息"
    echo ""
    echo "环境变量:"
    echo "  CLUSTER_NAME         集群名称 (默认: yashandb)"
    echo "  INSTALL_PATH         安装路径 (默认: /data/yashan/yasdb_home)"
    echo "  YASBOOT_HOME         yasboot路径 (默认: /home/yashan/install)"
    echo "  DATA_PATH            数据路径 (默认: /data/yashan/yasdb_data)"
    echo "  LOG_PATH             日志路径 (默认: /data/yashan/log)"
    echo "  EXTRACT_PATH         解压路径 (默认: /home/yashan/install)"
    echo ""
}

#------------------------------------------------------------------------------
# 解析参数
#------------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
    case $1 in
        -c|--config)
            CONFIG_FILE="$2"
            shift 2
            ;;
        -f|--force)
            FORCE_MODE="true"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "未知选项: $1"
            usage
            exit 1
            ;;
    esac
done

main "$@"
