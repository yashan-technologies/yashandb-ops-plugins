#!/bin/bash
#=============================================================================
# YCM 卸载脚本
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

FORCE_MODE="${FORCE_MODE:-false}"
CURRENT_STEP="未开始"
STEP_NUM=0

run_step() {
    STEP_NUM=$((STEP_NUM + 1))
    CURRENT_STEP="$1"
    log_step "[步骤 $STEP_NUM/7] $1"

    if ! eval "$2"; then
        log_error "执行失败: $1"
        exit 1
    fi
}

load_config() {
    CONFIG_FILE="/tmp/yashan_packages/ycm_install_config.sh"
    if [ -f "$CONFIG_FILE" ]; then
        source "$CONFIG_FILE"
    fi
}

confirm_uninstall() {
    log_warn "=========================================="
    log_warn "即将卸载 YCM 监控运维平台!"
    log_warn "=========================================="
    log_warn "此操作将:"
    log_warn "  1. 停止 YCM 服务"
    log_warn "  2. 卸载 YCM"
    log_warn "  3. 删除安装目录: $YCM_HOME"
    log_warn "  4. 删除解压目录: /home/yashan/ycm"
    log_warn "=========================================="

    if [ "$FORCE_MODE" == "true" ] || [ "$SKIP_CONFIRM" = "yes" ] || [ ! -t 0 ]; then
        log_info "强制模式，跳过确认"
        return 0
    fi

    read -p "确认卸载? (yes/no): " confirm
    if [[ "$confirm" != "yes" ]]; then
        log_info "取消卸载"
        exit 0
    fi
}

main() {
    log_info "=========================================="
    log_info "YashanDB Cloud Manager（YCM）卸载脚本"
    log_info "=========================================="

    load_config

    #------------------------------------------------------------------------------
    # 步骤 1: 确认卸载
    #------------------------------------------------------------------------------
    run_step "确认卸载" "
        confirm_uninstall
    "

    #------------------------------------------------------------------------------
    # 步骤 2: 停止并卸载 YCM
    #------------------------------------------------------------------------------
    run_step "停止并卸载 YCM" "
        if id yashan &>/dev/null; then
            # yashan用户存在，检查是否已安装YCM
            if [ -d '$YCM_HOME/ycm' ]; then
                su - yashan -c 'cd $YCM_HOME/ycm && printf "yes\n" | timeout 180 sudo ./scripts/clean.sh 2>/dev/null' || true
                log_info 'YCM 服务已停止'
            elif [ -d '/home/yashan/ycm' ]; then
                su - yashan -c 'cd /home/yashan/ycm && printf "yes\n" | timeout 180 sudo ./scripts/clean.sh 2>/dev/null' || true
                log_info 'YCM 服务已停止'
            else
                log_info 'YCM 解压目录不存在，跳过'
            fi
        else
            log_info 'yashan用户不存在，跳过卸载步骤'
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 3: 清理安装目录
    #------------------------------------------------------------------------------
    run_step "清理安装目录" "
        if [ -d '$YCM_HOME' ]; then
            rm -rf '$YCM_HOME'
            log_info '安装目录已删除: $YCM_HOME'
        else
            log_info '安装目录不存在，跳过'
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 4: 清理解压目录
    #------------------------------------------------------------------------------
    run_step "清理解压目录" "
        if [ -d '/home/yashan/ycm' ]; then
            rm -rf /home/yashan/ycm
            log_info '解压目录已删除: /home/yashan/ycm'
        else
            log_info '解压目录不存在，跳过'
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 5: 检查残余进程
    #------------------------------------------------------------------------------
    run_step "检查残余进程" "
        YCM_PIDS=\$(ps -eo user,pid,comm,args \
            | grep -E '^yashan[[:space:]]+' \
            | grep -E '/opt/ycm/|/home/yashan/ycm/|[[:space:]](ycm|ycm-init|yashandb_exporter|prometheus|loki|promtail|monit)[[:space:]]' \
            | awk '{print \$2}' \
            | xargs echo)
        if [ -n \"\$YCM_PIDS\" ]; then
            log_warn '发现残余进程:'
            ps -fp \$YCM_PIDS || true
            kill -9 \$YCM_PIDS 2>/dev/null || true
            log_info '已尝试终止残余进程'
        else
            log_info '无残余进程'
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 6: 清理配置文件
    #------------------------------------------------------------------------------
    run_step "清理配置文件" "
        rm -f $REMOTE_PKG_DIR/ycm_install_config.sh 2>/dev/null || true
        rm -f $REMOTE_PKG_DIR/env_check_result.txt 2>/dev/null || true
        log_info '配置文件已清理'
    "

    #------------------------------------------------------------------------------
    # 输出卸载信息
    #------------------------------------------------------------------------------
    echo ""
    echo "=========================================="
    echo "✅ YCM 卸载完成！"
    echo "=========================================="
    echo ""
    echo -e "${BLUE}已清理:${NC}"
    echo "  - YCM 安装目录: $YCM_HOME"
    echo "  - YCM 解压目录: /home/yashan/ycm"
    echo "  - YCM 进程"
    echo ""
    echo -e "${BLUE}手动检查（如有必要:${NC}"
    echo "  - yashan 用户是否需要删除"
    echo "  - /home/yashan 目录是否需要清理"
    echo ""
    log_info "=========================================="
    log_info "卸载流程全部完成"
    log_info "=========================================="
}

main "$@"
