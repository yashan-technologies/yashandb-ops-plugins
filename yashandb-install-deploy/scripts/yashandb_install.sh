#!/bin/bash
#=============================================================================
# yashandb 单节点安装脚本
# 版本: 1.0
# 依据: yashandb 官方知识库 MCP
#   - YDB-KU-guide-pre_installation_preparation
#   - YDB-KU-guide-yashandb_local_deployment
#   - YDB-KU-guide-deployment_environment_verification
#   - YDB-KU-reference-package_se_gen
#   - YDB-KU-guide-execute_installation
#   - YDB-KU-reference-cluster_deploy
#   - YDB-KU-guide-configure_environment_variables
#   - YDB-KU-guide-start_daemon_and_election
#   - YDB-KU-guide-check_installation_results
#=============================================================================

set -e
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
log_step() { echo -e "${BLUE}[步骤 $STEP_NUM/20]${NC} $1"; }

# 全局变量
CURRENT_STEP="未开始"
STEP_NUM=0
CONFIG_FILE=""
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STOP_AFTER_GEN="no"
LOG_FILE="/tmp/yashandb_install.log"

# 清空日志文件
> "$LOG_FILE"

#------------------------------------------------------------------------------
# 配置参数 (可通过配置文件覆盖)
#------------------------------------------------------------------------------

# 数据库配置
CLUSTER_NAME="${CLUSTER_NAME:-yashandb}"
SYS_PASSWORD="${SYS_PASSWORD:-}"
DB_PORT="${DB_PORT:-1688}"
COMPAT_MODE="${COMPAT_MODE:-yashandb}"

# 安装路径配置
INSTALL_PATH="${INSTALL_PATH:-/data/yashan/yasdb_home}"
DATA_PATH="${DATA_PATH:-/data/yashan/yasdb_data}"
LOG_PATH="${LOG_PATH:-/data/yashan/log}"
REMOTE_PKG_DIR="${REMOTE_PKG_DIR:-/tmp/yashan_packages}"
EXTRACT_PATH="${EXTRACT_PATH:-/home/yashan/install}"

# 资源配额配置
TEST_MODE="${TEST_MODE:-function}"
MEMORY_LIMIT="${MEMORY_LIMIT:-40}"

# yashan 用户密码
YASHAN_USER_PASSWORD="${YASHAN_USER_PASSWORD:-}"

YASBOOT_HOME="$EXTRACT_PATH"

#------------------------------------------------------------------------------
# 错误处理
#------------------------------------------------------------------------------
error_exit() {
    log_error "=========================================="
    log_error "安装失败!"
    log_error "失败步骤: $CURRENT_STEP"
    log_error "错误信息: $1"
    log_error "=========================================="
    log_error "请根据错误信息修复问题后重新执行"
    exit 1
}

#------------------------------------------------------------------------------
# 命令日志函数
#------------------------------------------------------------------------------
log_command() {
    local cmd="$1"
    echo "========================================" >> "$LOG_FILE"
    echo "步骤: $STEP_NUM  $CURRENT_STEP" >> "$LOG_FILE"
    echo "时间: $(date '+%Y-%m-%d %H:%M:%S')" >> "$LOG_FILE"
    echo "命令: $cmd" >> "$LOG_FILE"
    echo "========================================" >> "$LOG_FILE"
}

#------------------------------------------------------------------------------
# 步骤执行函数
#------------------------------------------------------------------------------
run_step() {
    STEP_NUM=$((STEP_NUM + 1))
    CURRENT_STEP="$1"
    log_step "$1"

    # 将命令写入日志
    log_command "$2"

    # 执行命令（set -o pipefail 在脚本顶部已设置，管道失败会被捕获）
    if ! eval "$2" 2>&1; then
        error_exit "命令执行失败"
    fi
}

#------------------------------------------------------------------------------
# 配置加载
#------------------------------------------------------------------------------
load_config() {
    if [ -z "$CONFIG_FILE" ]; then
        CONFIG_FILE="/tmp/yashan_packages/yashandb_install_config.sh"
    fi

    if [ -f "$CONFIG_FILE" ]; then
        log_info "加载配置文件: $CONFIG_FILE"
        source "$CONFIG_FILE"

        # 验证必填参数
        if [ -z "$SERVER_IP" ]; then
            error_exit "SERVER_IP 未设置，请检查配置文件"
        fi
    else
        log_warn "配置文件不存在: $CONFIG_FILE"
        log_warn "使用默认配置或环境变量"

        # 交互式输入必填参数
        if [ -z "$SERVER_IP" ]; then
            read -p "请输入服务器 IP 地址: " SERVER_IP
        fi
    fi

    log_info "=========================================="
    log_info "配置信息"
    log_info "=========================================="
    log_info "服务器: $SERVER_IP:$SSH_PORT"
    log_info "SSH 用户: $SSH_USER"
    log_info "集群名称: $CLUSTER_NAME"
    log_info "解压路径: $EXTRACT_PATH"    
    log_info "安装路径: $INSTALL_PATH"
    log_info "数据路径: $DATA_PATH"
    log_info "日志路径: $LOG_PATH"
    log_info "数据库端口: $DB_PORT"
    log_info "兼容模式: $COMPAT_MODE"
    log_info "测试模式: $TEST_MODE (内存=${MEMORY_LIMIT}%)"
    log_info "=========================================="
}

#------------------------------------------------------------------------------
# 安装流程
#------------------------------------------------------------------------------

main() {
    log_info "=========================================="
    log_info "yashandb 单节点安装脚本"
    log_info "版本: 1.0"
    log_info "依据: yashandb 官方知识库 MCP"
    log_info "=========================================="

    # 加载配置
    load_config

    #------------------------------------------------------------------------------
    # 步骤 1: 关闭防火墙
    # 依据: YDB-KU-guide-deployment_environment_verification
    #------------------------------------------------------------------------------
    run_step "关闭防火墙" "
        systemctl stop firewalld 2>/dev/null || true
        systemctl disable firewalld 2>/dev/null || true
        systemctl is-active firewalld 2>/dev/null || echo inactive
    "

    #------------------------------------------------------------------------------
    # 步骤 2: 依赖项检查
    # 依据: YDB-KU-guide-deployment_environment_verification
    #------------------------------------------------------------------------------
    run_step "检查并安装依赖包" "
        REQUIRED_PKGS='glibc glibc-langpack libaio libnsl rsync sshpass'
        MISSING_PKGS=''

        for pkg in \$REQUIRED_PKGS; do
            if rpm -q \$pkg >/dev/null 2>&1; then
                echo \"依赖已安装: \$pkg\"
            else
                MISSING_PKGS=\"\$MISSING_PKGS \$pkg\"
            fi
        done

        if [ -z \"\$(echo \$MISSING_PKGS | xargs)\" ]; then
            echo '依赖包均已安装，跳过 yum install'
        else
            echo \"缺失依赖包:\$MISSING_PKGS\"
            if ! timeout 300 yum install -y \$MISSING_PKGS 2>&1; then
                echo '部分依赖包安装失败或超时，尝试 --skip-broken ...'
                timeout 300 yum install -y --skip-broken \$MISSING_PKGS 2>&1
            fi
        fi

        for pkg in libaio rsync sshpass; do
            if ! rpm -q \$pkg >/dev/null 2>&1; then
                echo \"错误: 关键依赖 \$pkg 未安装\"
                exit 1
            fi
        done
    "

    # ------------------------------------------------------------------------------
    # 步骤 3: 开启 SSH 服务
    # 依据: YDB-KU-guide-enable_ssh_service
    # ------------------------------------------------------------------------------
    run_step "开启 SSH 服务" "
        if systemctl is-active sshd >/dev/null 2>&1; then
            echo 'sshd 已运行，跳过启动'
        else
            timeout 30 systemctl start sshd 2>/dev/null || echo 'sshd 启动超时或失败，继续执行'
        fi
    "
 
    #------------------------------------------------------------------------------
    # 步骤 4: 关闭交换分区
    # 依据: YDB-KU-guide-deployment_environment_verification
    #------------------------------------------------------------------------------
    # 处理逻辑：
    #   1. 检查 /etc/sysctl.conf 中是否存在 vm.swappiness 配置
    #   2. 存在则修改为 vm.swappiness = 0，不存在则追加
    #   3. 执行 sysctl -p 使配置立即生效
    #   4. 执行 swapoff -a 关闭所有 swap 分区
    #------------------------------------------------------------------------------
    run_step "关闭交换分区" "
        # 配置 vm.swappiness=0 到 sysctl.conf
        if grep -q '^vm.swappiness' /etc/sysctl.conf; then
            sed -i 's/^vm.swappiness.*/vm.swappiness = 0/' /etc/sysctl.conf
        else
            echo 'vm.swappiness = 0' >> /etc/sysctl.conf
        fi

        # 立即生效
        sysctl -p /etc/sysctl.conf >/dev/null 2>&1 || true

        # 关闭现有 swap
        swapoff -a 2>/dev/null || true
    "

    #------------------------------------------------------------------------------
    # 步骤 5: 调整自动分配本地端口范围
    # 依据: YDB-KU-guide-deployment_environment_verification
    #------------------------------------------------------------------------------
    # 处理逻辑：
    #   1. 查看当前配置：cat /proc/sys/net/ipv4/ip_local_port_range
    #   2. 下限值建议大于30000以减少端口冲突
    #   3. 检查 /etc/sysctl.conf 中是否存在 net.ipv4.ip_local_port_range 配置
    #   4. 存在则修改为 net.ipv4.ip_local_port_range=32768 60999，不存在则追加
    #   5. 执行 sysctl -p 使配置立即生效
    #------------------------------------------------------------------------------
    run_step "调整本地端口范围" "
        # 配置本地端口范围（下限32768 > 30000，减少端口冲突）
        if grep -q '^net.ipv4.ip_local_port_range' /etc/sysctl.conf; then
            sed -i 's/^net.ipv4.ip_local_port_range.*/net.ipv4.ip_local_port_range=32768 60999/' /etc/sysctl.conf
        else
            echo 'net.ipv4.ip_local_port_range=32768 60999' >> /etc/sysctl.conf
        fi

        # 立即生效
        sysctl -p /etc/sysctl.conf >/dev/null 2>&1 || true
    "

    #------------------------------------------------------------------------------
    # 步骤 6: 调整进程 VMA 上限
    # 依据: YDB-KU-guide-deployment_environment_verification
    #------------------------------------------------------------------------------
    # 处理逻辑：
    #   1. 查看当前配置：sysctl -a|grep vm.max_map_count
    #   2. 检查 /etc/sysctl.conf 中是否存在 vm.max_map_count 配置
    #   3. 存在则修改为 vm.max_map_count=2000000，不存在则追加
    #   4. 执行 sysctl -p 使配置立即生效
    #------------------------------------------------------------------------------
    run_step "调整进程 VMA 上限" "
        if grep -q '^vm.max_map_count' /etc/sysctl.conf; then
            sed -i 's/^vm.max_map_count.*/vm.max_map_count=2000000/' /etc/sysctl.conf
        else
            echo 'vm.max_map_count=2000000' >> /etc/sysctl.conf
        fi

        # 立即生效
        sysctl -p /etc/sysctl.conf >/dev/null 2>&1 || true
    "

    #------------------------------------------------------------------------------
    # 步骤 7: 调整资源限制值
    # 依据: YDB-KU-guide-deployment_environment_verification
    #------------------------------------------------------------------------------
    # 处理逻辑：
    #   1. 检查 /etc/security/limits.conf 中是否存在对应配置
    #   2. 存在且值相同则不添加，不存在或值不同则追加
    #   3. 执行 ulimit 命令使当前会话生效
    #   4. 配置用户：yashan
    #------------------------------------------------------------------------------
    run_step "调整资源限制" "
        # 进程打开的文件数 (nofile)
        if ! grep -qE '^yashan soft nofile.*1048576' /etc/security/limits.conf; then
            echo 'yashan soft nofile 1048576' >> /etc/security/limits.conf
        fi
        if ! grep -qE '^yashan hard nofile.*1048576' /etc/security/limits.conf; then
            echo 'yashan hard nofile 1048576' >> /etc/security/limits.conf
        fi

        # 最大用户进程数 (nproc)
        if ! grep -qE '^yashan soft nproc.*1048576' /etc/security/limits.conf; then
            echo 'yashan soft nproc 1048576' >> /etc/security/limits.conf
        fi
        if ! grep -qE '^yashan hard nproc.*1048576' /etc/security/limits.conf; then
            echo 'yashan hard nproc 1048576' >> /etc/security/limits.conf
        fi

        # 进程最大占用内存值 (rss)
        if ! grep -qE '^yashan soft rss.*unlimited' /etc/security/limits.conf; then
            echo 'yashan soft rss unlimited' >> /etc/security/limits.conf
        fi
        if ! grep -qE '^yashan hard rss.*unlimited' /etc/security/limits.conf; then
            echo 'yashan hard rss unlimited' >> /etc/security/limits.conf
        fi

        # 进程最大栈空间 (stack)
        if ! grep -qE '^yashan soft stack.*8192' /etc/security/limits.conf; then
            echo 'yashan soft stack 8192' >> /etc/security/limits.conf
        fi
        if ! grep -qE '^yashan hard stack.*8192' /etc/security/limits.conf; then
            echo 'yashan hard stack 8192' >> /etc/security/limits.conf
        fi

        # 当前会话立即生效
        ulimit -n 1048576 2>/dev/null || true
        ulimit -u 1048576 2>/dev/null || true
        ulimit -m unlimited 2>/dev/null || true
        ulimit -s 8192 2>/dev/null || true
    "

    #------------------------------------------------------------------------------
    # 步骤 8: 调整网络连接参数
    #------------------------------------------------------------------------------
    run_step "调整网络参数" "
        sysctl -w net.core.somaxconn=32768 2>/dev/null || true
    "

    #------------------------------------------------------------------------------
    # 步骤 9: 调整共享内存参数
    #------------------------------------------------------------------------------
    # 处理逻辑：检查 /etc/sysctl.conf 中是否存在对应配置，存在且值相同则不添加，不存在或值不同则追加
    #------------------------------------------------------------------------------
    run_step "调整共享内存参数" "
        # kernel.shmmax = 24696061952
        if ! grep -qE '^kernel.shmmax.*24696061952' /etc/sysctl.conf; then
            echo 'kernel.shmmax = 24696061952' >> /etc/sysctl.conf
        fi

        # kernel.shmall = 6029312
        if ! grep -qE '^kernel.shmall.*6029312' /etc/sysctl.conf; then
            echo 'kernel.shmall = 6029312' >> /etc/sysctl.conf
        fi

        # kernel.shmmni = 4096
        if ! grep -qE '^kernel.shmmni.*4096' /etc/sysctl.conf; then
            echo 'kernel.shmmni = 4096' >> /etc/sysctl.conf
        fi

        sysctl -p /etc/sysctl.conf >/dev/null 2>&1 || true
    "

    #------------------------------------------------------------------------------
    # 步骤 10: 配置大页内存
    # 依据: YDB-KU-guide-deployment_environment_verification
    #------------------------------------------------------------------------------
    # 处理逻辑：
    #   1. 查询当前大页每页大小 (Hugepagesize)
    #   2. 用 2GB / Hugepagesize 计算需要的大页数量
    #   3. 配置 vm.nr_hugepages
    #   4. 配置 vm.nr_overcommit_hugepages
    #   5. 执行 sysctl -p 使配置立即生效
    #------------------------------------------------------------------------------
    run_step '配置大页内存' '
        # 查询当前大页每页大小 (单位: kB)
        HUGEPAGE_SIZE=$(awk "/Hugepagesize/ {print \$2}" /proc/meminfo)

        if [ -n "$HUGEPAGE_SIZE" ] && [ "$HUGEPAGE_SIZE" -gt 0 ]; then
            # 计算 2GB 需要的大页数量 (2GB = 2*1024*1024 kB)
            HUGEPAGE_COUNT=$((2 * 1024 * 1024 / $HUGEPAGE_SIZE))
            # 限制最大值不超过 32
            if [ "$HUGEPAGE_COUNT" -gt 32 ]; then
                echo "计算值 $HUGEPAGE_COUNT 超过上限 32，使用默认值 32"
                HUGEPAGE_COUNT=32
            else
                echo "检测到大页大小: $HUGEPAGE_SIZE kB, 计算大页数量: $HUGEPAGE_COUNT"
            fi
        else
            HUGEPAGE_COUNT=16
            echo "无法检测大页大小，使用默认值: $HUGEPAGE_COUNT"
        fi

        # 检查并配置 vm.nr_hugepages
        if grep -q "^vm.nr_hugepages" /etc/sysctl.conf; then
            sed -i "s/^vm.nr_hugepages.*/vm.nr_hugepages=$HUGEPAGE_COUNT/" /etc/sysctl.conf
        else
            echo "vm.nr_hugepages=$HUGEPAGE_COUNT" >> /etc/sysctl.conf
        fi

        # 检查并配置 vm.nr_overcommit_hugepages
        if grep -q "^vm.nr_overcommit_hugepages" /etc/sysctl.conf; then
            sed -i "s/^vm.nr_overcommit_hugepages.*/vm.nr_overcommit_hugepages=0/" /etc/sysctl.conf
        else
            echo "vm.nr_overcommit_hugepages=0" >> /etc/sysctl.conf
        fi

        # 立即生效
        sysctl -p /etc/sysctl.conf >/dev/null 2>&1 || true
    '

    #------------------------------------------------------------------------------
    # 步骤 11: 关闭透明大页
    #------------------------------------------------------------------------------
    run_step "关闭透明大页" "
        echo never > /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null || true
        echo never > /sys/kernel/mm/transparent_hugepage/defrag 2>/dev/null || true
    "

    #------------------------------------------------------------------------------
    # 步骤 12: 开启 core 文件
    #------------------------------------------------------------------------------
    # 处理逻辑：检查 /etc/security/limits.conf 中是否存在对应配置，存在且值相同则不添加，不存在或值不同则追加
    #------------------------------------------------------------------------------
    run_step "开启 core 文件" "
        # 当前会话立即生效
        ulimit -c unlimited 2>/dev/null || true

        # yashan soft core unlimited
        if ! grep -qE '^yashan soft core.*unlimited' /etc/security/limits.conf; then
            echo 'yashan soft core unlimited' >> /etc/security/limits.conf
        fi

        # yashan hard core unlimited
        if ! grep -qE '^yashan hard core.*unlimited' /etc/security/limits.conf; then
            echo 'yashan hard core unlimited' >> /etc/security/limits.conf
        fi
    "

    #------------------------------------------------------------------------------
    # 步骤 13: 创建用户和目录
    # 依据: YDB-KU-guide-yashandb_local_deployment
    #------------------------------------------------------------------------------
    run_step "创建用户和目录" "
        # 检查 yashan 用户是否已存在
        if id yashan &>/dev/null; then
            echo '错误: yashan 用户已存在，可能存在旧安装残留'
            echo '请先执行卸载: bash yashandb_uninstall.sh -f'
            exit 1
        fi

        groupadd -f yashan 2>/dev/null || true
        groupadd -f YASDBA 2>/dev/null || true
        useradd -d /home/yashan -m -g yashan yashan 2>/dev/null || useradd -d /home/yashan -m yashan
        echo \"yashan:$YASHAN_USER_PASSWORD\" | chpasswd
        usermod -a -G yashan yashan 2>/dev/null || true
        usermod -a -G YASDBA yashan 2>/dev/null || true
        if command -v visudo >/dev/null 2>&1; then
            echo 'yashan ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/yashan
            chmod 0440 /etc/sudoers.d/yashan
            visudo -cf /etc/sudoers.d/yashan >/dev/null 2>&1 || {
                rm -f /etc/sudoers.d/yashan
                echo '错误: sudoers 配置校验失败'
                exit 1
            }
        else
            echo '警告: 未找到 visudo，跳过 sudoers 配置校验'
        fi
        mkdir -p $INSTALL_PATH
        mkdir -p $DATA_PATH
        mkdir -p $LOG_PATH
        mkdir -p $REMOTE_PKG_DIR
        mkdir -p $EXTRACT_PATH
        chown -R yashan:yashan $INSTALL_PATH
        chown -R yashan:yashan $DATA_PATH
        chown -R yashan:yashan $LOG_PATH
        chown -R yashan:yashan $EXTRACT_PATH
    "
    
    #------------------------------------------------------------------------------
    # 步骤 14: 解压安装包
    # 依据: YDB-KU_guide-yashandb_local_deployment
    # 解压到 EXTRACT_PATH 目录
    #------------------------------------------------------------------------------
    run_step '解压安装包' '
        PKG_FILE=$(ls $REMOTE_PKG_DIR/yashandb-*.tar.gz 2>/dev/null | head -1)
        if [ -z "$PKG_FILE" ]; then
            error_exit "未找到安装包: $REMOTE_PKG_DIR/yashandb-*.tar.gz"
        fi
        # 使用 yashan 用户解压
        chown -R yashan:yashan $EXTRACT_PATH
        su - yashan -c "tar -xzf \"$PKG_FILE\" -C $EXTRACT_PATH"
        # 验证解压结果
        if [ ! -d "$EXTRACT_PATH/bin" ]; then
            error_exit "解压失败，未找到解压后的 bin 目录"
        fi
        chown -R yashan:yashan $EXTRACT_PATH
        echo "解压完成: $PKG_FILE -> $EXTRACT_PATH"
        echo $YASBOOT_HOME
    '

    #------------------------------------------------------------------------------
    # 步骤 15: 生成配置文件 (yasboot package se gen)
    # 依据: YDB-KU_reference-package_se_gen
    #------------------------------------------------------------------------------
    run_step '生成配置文件' '
        su - yashan -c "cd \"$YASBOOT_HOME\" && ./bin/yasboot package se gen --cluster $CLUSTER_NAME --ip $SERVER_IP --port 22 --username yashan --password $YASHAN_USER_PASSWORD --install-path $INSTALL_PATH --data-path $DATA_PATH --log-path $LOG_PATH --listen-cidr 0.0.0.0/0 --replica-cidr $SERVER_IP/24 --node 1 --begin-port $DB_PORT --recommend-param --memory-limit $MEMORY_LIMIT --mode $COMPAT_MODE"
    '

    #------------------------------------------------------------------------------
    # 检查点: 如果指定 --stop-after-gen，则在此停止
    #------------------------------------------------------------------------------
    if [ "$STOP_AFTER_GEN" == "yes" ]; then
        log_info "=========================================="
        log_info "检查点停止: 已完成配置文件生成"
        log_info "=========================================="
        log_info "生成的配置文件:"
        log_info "  - hosts.toml: 主机配置"
        log_info "  - $CLUSTER_NAME.toml: 集群配置"
        log_info "配置文件目录: $YASBOOT_HOME"
        log_info ""
        log_info "后续步骤:"
        log_info "  - 步骤 16: 执行软件包安装 (yasboot package install)"
        log_info "  - 步骤 17: 部署数据库 (yasboot cluster deploy)"
        log_info "  - 步骤 18: 配置环境变量"
        log_info "  - 步骤 19: 检查安装结果"
        log_info ""
        log_info "继续执行完整安装，请使用:"
        log_info "  bash $0 -c $CONFIG_FILE"
        log_info "=========================================="
        exit 0
    fi

    #------------------------------------------------------------------------------
    # 步骤 16: 执行软件包安装 (yasboot package install)
    # 依据: YDB-KU_guide-execute_installation
    #------------------------------------------------------------------------------
    run_step '执行软件包安装' '
        # 清理并创建 yasboot 所需目录
        rm -rf /home/yashan/.yasboot 2>/dev/null || true
        mkdir -p /home/yashan/.yasboot
        chown -R yashan:yashan /home/yashan/.yasboot
        chmod -R 755 /home/yashan/.yasboot

        # 确保 .bashrc 存在且 yashan 可读
        touch /home/yashan/.bashrc
        chown yashan:yashan /home/yashan/.bashrc
        chmod 644 /home/yashan/.bashrc

        # 清理旧的 yasboot 配置文件，避免冲突
        rm -f /home/yashan/.yasboot/$CLUSTER_NAME.env 2>/dev/null || true

        # 执行软件包安装
        su - yashan -c "cd \"$YASBOOT_HOME\" && ./bin/yasboot package install -t hosts.toml"
    '
    
    #------------------------------------------------------------------------------
    # 步骤 17: 部署数据库 (yasboot cluster deploy)
    # 依据: YDB-KU_reference-cluster_deploy
    #------------------------------------------------------------------------------
    run_step '部署数据库集群' '
        su - yashan -c "cd \"$YASBOOT_HOME\" && ./bin/yasboot cluster deploy -t $CLUSTER_NAME.toml -p $SYS_PASSWORD"
    '
    
    #------------------------------------------------------------------------------
    # 步骤 18: 配置环境变量
    # 依据: YDB-KU_guide-configure_environment_variables
    #------------------------------------------------------------------------------
    run_step "配置环境变量" '
        # 直接在安装目录下查找 $CLUSTER_NAME.bashrc
        BASHRC_FILE=""
        for dir in "$EXTRACT_PATH" "$INSTALL_PATH"; do
            if [ -n "$dir" ] && [ -d "$dir" ]; then
                RESULT=$(find "$dir" -name "$CLUSTER_NAME.bashrc" -type f 2>/dev/null | head -1)
                if [ -n "$RESULT" ]; then
                    BASHRC_FILE="$RESULT"
                    break
                fi
            fi
        done

        # 写入环境变量到 yashan 用户 bashrc
        if [ -n "$BASHRC_FILE" ] && [ -f "$BASHRC_FILE" ]; then
            cat "$BASHRC_FILE" >> /home/yashan/.bashrc
            echo "已配置环境变量: $BASHRC_FILE"
        else
            echo "未找到 $CLUSTER_NAME.bashrc 文件"
        fi
    '
    
    #------------------------------------------------------------------------------
    # 步骤 19: 检查安装结果
    # 依据: YDB-KU_guide-check_installation_results
    #------------------------------------------------------------------------------
    run_step '检查安装结果' '
        su - yashan -c "cd \"$YASBOOT_HOME\" && ./bin/yasboot cluster status -c $CLUSTER_NAME -d"
    '

    log_info "=========================================="
    log_info "yashandb 安装完成!"
    log_info "=========================================="
    log_info ""
    log_info "🎉 部署成功！以下为关键信息："
    log_info ""
    log_info "📋 集群信息"
    log_info "   - 集群名称: $CLUSTER_NAME"
    log_info "   - 数据库端口: $DB_PORT"
    log_info ""
    log_info "🔐 关键凭据（请务必记录）"
    log_info "   ┌─────────────────────────────────────────┐"
    log_info "   |  Linux系统用户: yashan                  |"
    log_info "   |  Linux用户密码: $YASHAN_USER_PASSWORD    |"
    log_info "   |                                         |"
    log_info "   |  数据库SYS用户: sys                    |"
    log_info "   |  SYS用户密码: $SYS_PASSWORD             |"
    log_info "   └─────────────────────────────────────────┘"
    log_info ""
    log_info "🔗 连接地址"
    log_info "   - 本地: localhost:$DB_PORT"
    log_info "   - 远程: $SERVER_IP:$DB_PORT"
    log_info ""
    log_info "连接数据库:"
    log_info "  yasql sys/$SYS_PASSWORD@localhost:$DB_PORT"
    log_info ""
    log_info "检查集群状态:"
    log_info "  cd $YASBOOT_HOME && ./bin/yasboot cluster status -c $CLUSTER_NAME -d"
    log_info "=========================================="
}

#------------------------------------------------------------------------------
# 使用说明
#------------------------------------------------------------------------------
usage() {
    echo "yashandb 单节点安装脚本"
    echo ""
    echo "用法: $0 [选项]"
    echo ""
    echo "选项:"
    echo "  -c, --config FILE    配置文件路径 (默认: ./yashandb_install_config.sh)"
    echo "  -s, --stop-after-gen 检查点：生成配置文件后停止，不执行安装"
    echo "  -h, --help           显示帮助信息"
    echo ""
    echo "环境变量:"
    echo "  CLUSTER_NAME         集群名称 (默认: yashandb)"
    echo "  SYS_PASSWORD         数据库 SYS 用户密码"
    echo "  DB_PORT              数据库端口 (默认: 1688)"
    echo "  INSTALL_PATH         安装路径 (默认: /data/yashan/yasdb_home)"
    echo "  DATA_PATH            数据路径 (默认: /data/yashan/yasdb_data)"
    echo "  LOG_PATH             日志路径 (默认: /data/yashan/log)"
    echo "  REMOTE_PKG_DIR       安装包目录 (默认: /tmp/yashan_packages)"
    echo "  MEMORY_LIMIT         内存限制百分比 (默认: 40)"
    echo "  YASHAN_USER_PASSWORD yashan 用户密码 (默认: <请设置强密码>)"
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
        -s|--stop-after-gen)
            STOP_AFTER_GEN="yes"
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
