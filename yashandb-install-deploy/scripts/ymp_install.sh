#!/bin/bash
#=============================================================================
# YashanDB 迁移平台（YMP）安装脚本
# 版本: 1.0
# 依据: YashanDB 官方知识库 MCP - YDB-KU-guide-ymp_deployment_steps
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
    log_step "[步骤 $STEP_NUM/13] $1"

    if ! eval "$2"; then
        log_error "执行失败: $1"
        exit 1
    fi
}

load_config() {
    CONFIG_FILE="$SCRIPT_DIR/ymp_install_config.sh"
    if [ ! -f "$CONFIG_FILE" ]; then
        log_error "配置文件不存在: $CONFIG_FILE"
        exit 1
    fi
    source "$CONFIG_FILE"
}

main() {
    log_info "=========================================="
    log_info "YashanDB 迁移平台（YMP）安装脚本"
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
        sysctl -w vm.max_map_count=2000000 2>/dev/null || true
        sysctl -w vm.swappiness=0 2>/dev/null || true

        log_info '系统参数调整完成'
    "

    #------------------------------------------------------------------------------
    # 步骤 4: 安装服务器工具
    #------------------------------------------------------------------------------
    run_step "安装服务器工具" "
        yum install -y lsof 2>&1 | grep -E '(Complete!|already)' || true
        log_info '工具安装完成'
    "

    #------------------------------------------------------------------------------
    # 步骤 5: 安装 JDK17
    #------------------------------------------------------------------------------
    run_step "安装 JDK17" "
        # 根据系统类型安装 JDK
        if command -v dnf &>/dev/null; then
            dnf install -y java-17-openjdk-devel 2>&1 | grep -E '(Complete!|already)' || true
        else
            yum install -y java-17-openjdk-devel 2>&1 | grep -E '(Complete!|already)' || true
        fi

        JDK_PATH='/usr/lib/jvm/java-17-openjdk'

        # 配置环境变量
        if ! grep -q 'JAVA_HOME' /etc/profile; then
            cat >> /etc/profile << 'EOF'
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk
export PATH=$JAVA_HOME/bin:$PATH
export CLASSPATH=.:$JAVA_HOME/lib/dt.jar:$JAVA_HOME/lib/tools.jar
EOF
        fi
        source /etc/profile

        JAVA_VER=$(java -version 2>&1 | head -1 | awk '{print $3}' | tr -d '"')
        log_info \"JDK 版本: $JAVA_VER\"
    "

    #------------------------------------------------------------------------------
    # 步骤 6: 安装 libaio
    #------------------------------------------------------------------------------
    run_step "安装 libaio" "
        rpm -qa | grep libaio || yum install -y libaio 2>&1 | grep -E '(Complete!|already)' || true
        log_info 'libaio 安装完成'
    "

    #------------------------------------------------------------------------------
    # 步骤 7: 新建 YMP 用户
    #------------------------------------------------------------------------------
    run_step "新建 YMP 用户" "
        if ! id 'ymp' &>/dev/null; then
            useradd -d /home/ymp -m ymp
        fi
        echo 'ymp:${YMP_PASSWORD}' | chpasswd
        log_info '用户 ymp 已创建/更新'
    "

    #------------------------------------------------------------------------------
    # 步骤 8: OCI 环境准备
    #------------------------------------------------------------------------------
    run_step "OCI 环境准备" "
        if [ '${INSTALL_OCI}' = 'true' ]; then
            OCI_PKG=\$(ls $REMOTE_PKG_DIR/instantclient-*.zip 2>/dev/null | head -1)
            if [ -n \"\$OCI_PKG\" ]; then
                cp \"\$OCI_PKG\" /home/ymp/
                chown ymp:ymp /home/ymp/instantclient-*.zip
                su - ymp -c 'unzip -o /home/ymp/instantclient-*.zip -d /home/ymp/'
                OCI_DIR=\$(ls -d /home/ymp/instantclient_* 2>/dev/null | head -1)
                log_info \"OCI 安装完成: \$OCI_DIR\"
            else
                log_warn '未找到 OCI 安装包'
            fi
        else
            log_info '跳过 OCI 安装'
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 9: 复制 YashanDB 安装包
    #------------------------------------------------------------------------------
    run_step "复制 YashanDB 安装包" "
        DB_PKG=\$(ls $REMOTE_PKG_DIR/yashandb-*.tar.gz 2>/dev/null | head -1)
        if [ -n \"\$DB_PKG\" ]; then
            cp \"\$DB_PKG\" /home/ymp/
            chown ymp:ymp /home/ymp/yashandb-*.tar.gz
            log_info 'YashanDB 安装包已复制'
        else
            log_error '未找到 YashanDB 安装包'
            exit 1
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 10: 解压 YMP 安装包
    #------------------------------------------------------------------------------
    run_step "解压 YMP 安装包" "
        YMP_PKG=\$(ls $REMOTE_PKG_DIR/yashan-migrate-platform-*.zip 2>/dev/null | head -1)
        if [ -n \"\$YMP_PKG\" ]; then
            cp \"\$YMP_PKG\" /home/ymp/
            chown ymp:ymp /home/ymp/yashan-migrate-platform-*.zip
            su - ymp -c 'unzip -o /home/ymp/yashan-migrate-platform-*.zip -d /home/ymp/'
            sed -i 's/^ymp_memory=.*/ymp_memory=3G/' /home/ymp/yashan-migrate-platform/conf/application.properties
            sed -i 's/^ymp_direct_memory=.*/ymp_direct_memory=1/' /home/ymp/yashan-migrate-platform/conf/application.properties
            chown ymp:ymp /home/ymp/yashan-migrate-platform/conf/application.properties
            log_info 'YMP 安装包解压完成'
        else
            log_error '未找到 YMP 安装包'
            exit 1
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 11: 安装内置库和 OCI 并启动 YMP
    # 依据: YDB-KU_guide-ymp_deployment_steps
    # 命令: sh bin/ymp.sh install --db <yashandb-pkg-path>
    #------------------------------------------------------------------------------
    run_step "安装内置库和启动 YMP" "
        cd /home/ymp/yashan-migrate-platform/

        DB_PKG=\$(ls /home/ymp/yashandb-*.tar.gz 2>/dev/null | head -1)
        OCI_DIR=\$(ls -d /home/ymp/instantclient_* 2>/dev/null | head -1)
        OCI_ARG=''
        if [ '${INSTALL_OCI}' = 'true' ] && [ -n \"\$OCI_DIR\" ]; then
            OCI_ARG=\"--path \$OCI_DIR\"
        fi

        # 安装 YMP（内置数据库模式）
        su - ymp -c \"cd /home/ymp/yashan-migrate-platform/ && sh bin/ymp.sh install --db \$DB_PKG \$OCI_ARG\"

        log_info 'YMP 安装和启动完成'
    "

    #------------------------------------------------------------------------------
    # 步骤 12: 查看运行状态
    #------------------------------------------------------------------------------
    run_step "查看运行状态" "
        STATUS_OUTPUT=\$(su - ymp -c 'sh /home/ymp/yashan-migrate-platform/bin/ymp.sh status' 2>&1)
        echo \"\$STATUS_OUTPUT\"

        if echo \"\$STATUS_OUTPUT\" | grep -q 'YMP is running'; then
            log_info 'YMP 服务运行正常'
        else
            log_error 'YMP 服务启动失败'
            exit 1
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 13: 输出安装信息
    #------------------------------------------------------------------------------
    echo ""
    echo "=========================================="
    echo "YMP 安装完成！"
    echo "=========================================="
    echo ""
    echo -e "${BLUE}YMP 服务地址:${NC} http://${SERVER_IP}:${YMP_PORT}/"
    echo -e "${BLUE}YMP 状态命令:${NC} sh /home/ymp/yashan-migrate-platform/bin/ymp.sh status"
    echo -e "${BLUE}YMP 启动命令:${NC} sh /home/ymp/yashan-migrate-platform/bin/ymp.sh start"
    echo -e "${BLUE}YMP 停止命令:${NC} sh /home/ymp/yashan-migrate-platform/bin/ymp.sh stop"
    echo ""
    echo -e "${BLUE}操作系统用户:${NC} ymp"
    echo -e "${BLUE}操作系统密码:${NC} ${YMP_PASSWORD}"
    echo ""
    echo -e "${BLUE}Web 初始账户:${NC} admin"
    echo -e "${BLUE}Web 初始密码:${NC} admin (首次登录需重置)"
    echo ""
    echo -e "${BLUE}内置数据库 SYS 用户:${NC} sys"
    echo -e "${BLUE}内置数据库 SYS 密码:${NC} ${BUILTIN_DB_SYS_PASSWORD}"
    echo ""
    log_info "=========================================="
    log_info "安装流程全部完成"
    log_info "=========================================="
}

main "$@"
