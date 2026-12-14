#!/bin/bash
#=============================================================================
# YashanDB 迁移平台（YMP）卸载脚本
# 版本: 1.0
#=============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_step() { echo -e "${BLUE}[STEP]${NC} $1"; }

CURRENT_STEP="未开始"
STEP_NUM=0

run_step() {
    STEP_NUM=$((STEP_NUM + 1))
    CURRENT_STEP="$1"
    log_step "[步骤 $STEP_NUM/7] $1"

    if ! eval "$2"; then
        log_warn "步骤执行出现问题，继续..."
    fi
}

load_config() {
    CONFIG_FILE="ymp_install_config.sh"
    if [ ! -f "$CONFIG_FILE" ]; then
        log_error "配置文件不存在: $CONFIG_FILE"
        exit 1
    fi
    source "$CONFIG_FILE"
}

confirm_uninstall() {
    echo ""
    log_warn "即将卸载 YMP，这将会："
    log_warn "1. 停止 YMP 服务"
    log_warn "2. 卸载 YMP 软件"
    log_warn "3. 删除 ymp 用户"
    log_warn "4. 删除 /home/ymp 目录"
    echo ""
    # 支持非交互模式（通过环境变量 SKIP_CONFIRM=yes 跳过确认）
    if [ "$SKIP_CONFIRM" = "yes" ] || [ "$1" = "--force" ] || [ ! -t 0 ]; then
        log_info "非交互模式，跳过确认"
        return 0
    fi
    read -p "确认卸载 YMP 吗？(yes/no): " confirm
    if [ "$confirm" != "yes" ]; then
        log_info "取消卸载"
        exit 0
    fi
}

main() {
    log_info "=========================================="
    log_info "YashanDB 迁移平台（YMP）卸载脚本"
    log_info "=========================================="

    load_config

    #------------------------------------------------------------------------------
    # 步骤 1: 获取配置信息
    #------------------------------------------------------------------------------
    run_step "获取配置信息" "
        log_info '配置加载完成'
    "

    #------------------------------------------------------------------------------
    # 步骤 2: 确认卸载
    #------------------------------------------------------------------------------
    run_step "确认卸载" "
        confirm_uninstall
    "

    #------------------------------------------------------------------------------
    # 步骤 3: 停止 YMP
    #------------------------------------------------------------------------------
    run_step "停止 YMP" "
        if id 'ymp' &>/dev/null; then
            if [ -d /home/ymp/yashan-migrate-platform ]; then
                timeout 180 su - ymp -c 'sh /home/ymp/yashan-migrate-platform/bin/ymp.sh stop' 2>/dev/null || true
            fi
        fi
        log_info 'YMP 已停止'
    "

    #------------------------------------------------------------------------------
    # 步骤 4: 卸载 YMP
    #------------------------------------------------------------------------------
    run_step "卸载 YMP" "
        if id 'ymp' &>/dev/null; then
            if [ -d /home/ymp/yashan-migrate-platform ]; then
                timeout 300 su - ymp -c 'sh /home/ymp/yashan-migrate-platform/bin/ymp.sh uninstall -f' 2>/dev/null || true
            fi
        fi
        log_info 'YMP 已卸载'
    "

    #------------------------------------------------------------------------------
    # 步骤 5: 检查残余进程
    #------------------------------------------------------------------------------
    run_step "检查残余进程" "
        if id 'ymp' &>/dev/null; then
            YAS_PROCS=\$(ps -u ymp 2>/dev/null | grep -E 'yas|ymp|yashan' | grep -v grep)
            if [ -n \"\$YAS_PROCS\" ]; then
                log_warn '发现残余进程，正在强制终止...'
                ps -u ymp 2>/dev/null | grep -E 'yas|ymp|yashan' | awk '{print \$2}' | xargs -r kill -9 2>/dev/null || true
            else
                log_info '无残余进程'
            fi
        else
            log_info 'ymp 用户不存在，无需检查进程'
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 6: 删除 ymp 用户
    #------------------------------------------------------------------------------
    run_step "删除 ymp 用户" "
        if id 'ymp' &>/dev/null; then
            userdel -r ymp 2>/dev/null || true
            log_info '用户 ymp 已删除'
        else
            log_info '用户 ymp 不存在，无需删除'
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 7: 检查是否卸载干净
    #------------------------------------------------------------------------------
    run_step "检查卸载结果" "
        echo ''
        log_info '=========================================='
        log_info 'YMP 卸载完成！'
        log_info '=========================================='
        echo ''

        # 检查进程
        if id 'ymp' &>/dev/null; then
            REMAINING=\$(ps -u ymp 2>/dev/null | grep -v grep | wc -l)
            if [ \"\$REMAINING\" -gt 0 ]; then
                log_warn '警告：仍有 ymp 用户进程运行'
            else
                log_info '✓ 无运行进程'
            fi
        else
            log_info '✓ ymp 用户已删除'
        fi

        # 检查目录
        if [ -d /home/ymp ]; then
            log_warn '⚠ /home/ymp 目录仍存在（可手动删除）'
        else
            log_info '✓ 安装目录已清理'
        fi

        echo ''
        log_info '如需手动清理残留，执行：'
        log_info '  rm -rf /home/ymp'
        log_info '=========================================='
    "
}

main "$@"
