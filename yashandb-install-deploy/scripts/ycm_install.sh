#!/bin/bash
#=============================================================================
# YashanDB Cloud Manager（YCM）安装脚本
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
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

run_step() {
    STEP_NUM=$((STEP_NUM + 1))
    CURRENT_STEP="$1"
    log_step "[步骤 $STEP_NUM/10] $1"

    if ! eval "$2"; then
        log_error "执行失败: $1"
        exit 1
    fi
}

load_config() {
    CONFIG_FILE="$SCRIPT_DIR/ycm_install_config.sh"
    if [ ! -f "$CONFIG_FILE" ]; then
        log_error "配置文件不存在: $CONFIG_FILE"
        exit 1
    fi
    source "$CONFIG_FILE"
}

main() {
    log_info "=========================================="
    log_info "YashanDB Cloud Manager（YCM）安装脚本"
    log_info "=========================================="

    load_config

    #------------------------------------------------------------------------------
    # 步骤 1: 加载配置
    #------------------------------------------------------------------------------
    run_step "加载配置" "
        log_info '配置加载完成'
    "

    #------------------------------------------------------------------------------
    # 步骤 2: 关闭防火墙
    #------------------------------------------------------------------------------
    run_step "关闭防火墙" "
        systemctl stop firewalld 2>/dev/null || true
        systemctl disable firewalld 2>/dev/null || true
        log_info '防火墙已关闭'
    "

    #------------------------------------------------------------------------------
    # 步骤 3: 操作系统参数调整
    #------------------------------------------------------------------------------
    run_step "操作系统参数调整" "
        # 调整 ulimit
        echo '* soft nofile 1048576' >> /etc/security/limits.conf
        echo '* hard nofile 1048576' >> /etc/security/limits.conf
        echo '* soft nproc 1048576' >> /etc/security/limits.conf
        echo '* hard nproc 1048576' >> /etc/security/limits.conf

        # 调整内核参数
        sysctl -w net.core.somaxconn=32768 2>/dev/null || true
        sysctl -w net.core.netdev_max_backlog=32768 2>/dev/null || true

        log_info '系统参数调整完成'
    "

    #------------------------------------------------------------------------------
    # 步骤 4: 安装 libnsl 依赖
    #------------------------------------------------------------------------------
    run_step "安装 libnsl 依赖" "
        yum install -y libnsl 2>&1 | grep -E '(Complete!|already)' || true
        log_info 'libnsl 安装完成'
    "

    #------------------------------------------------------------------------------
    # 步骤 5: 设置时区
    #------------------------------------------------------------------------------
    run_step "设置时区" "
        timedatectl set-timezone Asia/Shanghai 2>/dev/null || true
        log_info '时区设置完成'
    "

    #------------------------------------------------------------------------------
    # 步骤 6: 检查并创建 yashan 用户
    #------------------------------------------------------------------------------
    run_step "检查并创建 yashan 用户" "
        if ! id 'yashan' &>/dev/null; then
            useradd -d /home/yashan -m yashan
            echo 'yashan:${RUN_USER_PASSWORD}' | chpasswd
            log_info 'yashan 用户创建完成'
        else
            log_info 'yashan 用户已存在，跳过创建'
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 7: 赋予 yashan 用户 sudo 权限
    #------------------------------------------------------------------------------
    run_step "赋予 yashan 用户 sudo 权限" "
        if ! grep -q '^yashan.*NOPASSWD' /etc/sudoers; then
            cp -a /etc/sudoers /etc/sudoers.bak
            echo 'yashan ALL=(ALL)NOPASSWD:ALL' >> /etc/sudoers
            visudo -c 2>/dev/null || true
            log_info 'sudo 权限配置完成'
        else
            log_info 'sudo 权限已配置'
        fi

        # 检查 umask
        if [ -f /home/yashan/.bashrc ]; then
            if ! grep -q 'umask 022' /home/yashan/.bashrc; then
                echo 'umask 022' >> /home/yashan/.bashrc
            fi
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 8: 解压安装包
    #------------------------------------------------------------------------------
    run_step "解压安装包" "
        YCM_PKG=\$(ls $REMOTE_PKG_DIR/yashandb-cloud-manager-*.tar.gz 2>/dev/null | head -1)
        if [ -n \"\$YCM_PKG\" ]; then
            cp \"\$YCM_PKG\" /home/yashan/
            chown yashan:yashan /home/yashan/yashandb-cloud-manager-*.tar.gz
            su - yashan -c 'tar -xzf /home/yashan/yashandb-cloud-manager-*.tar.gz -C /home/yashan/'
            log_info 'YCM 安装包解压完成'
        else
            log_error '未找到 YCM 安装包'
            exit 1
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 9: 执行 YCM 部署
    #------------------------------------------------------------------------------
    run_step "执行 YCM 部署" "
        if [ -d /home/yashan/ycm ]; then
            su - yashan -c 'cd /home/yashan/ycm && sudo ./ycm-init deploy --conf ./etc/deploy.yml'
            log_info 'YCM 部署完成'
        else
            log_error 'YCM 解压目录不存在'
            exit 1
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 10: 检查进程状态并输出信息
    #------------------------------------------------------------------------------
    run_step "检查进程状态" "
        sleep 3
        if ps -ef | grep -v grep | grep -q ycm; then
            log_info 'YCM 进程已启动'
        else
            log_warn 'YCM 进程未启动，请检查日志'
        fi
    "

    #------------------------------------------------------------------------------
    # 输出安装信息
    #------------------------------------------------------------------------------
    echo ""
    echo "=========================================="
    echo "YCM 安装完成！"
    echo "=========================================="
    echo ""
    echo -e "${BLUE}YCM 服务地址:${NC} http://${SERVER_IP}:9060"
    echo -e "${BLUE}YCM 安装目录:${NC} ${YCM_HOME}"
    echo -e "${BLUE}YCM 解压目录:${NC} /home/yashan/ycm"
    echo ""
    echo -e "${BLUE}Web 初始账户:${NC} admin"
    echo -e "${BLUE}Web 初始密码:${NC} admin (首次登录需修改密码)"
    echo ""
    echo -e "${BLUE}操作系统用户:${NC} yashan"
    echo -e "${BLUE}操作系统密码:${NC} ${RUN_USER_PASSWORD}"
    echo ""
    log_info "=========================================="
    log_info "安装流程全部完成"
    log_info "=========================================="
}

main "$@"
