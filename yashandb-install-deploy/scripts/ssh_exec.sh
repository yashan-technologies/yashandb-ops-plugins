#!/bin/bash
#=============================================================================
# ssh_exec.sh - SSH远程执行脚本
# 功能: 在远程Linux服务器上执行命令
# 依赖: tools/plink.exe
#
# 用法:
#   ssh_exec.sh --host IP --user USER --password PASS --command "CMD"
#   ssh_exec.sh --host IP --user USER --password PASS --timeout 60 "CMD"
#   ssh_exec.sh --config-file ycm_install_config.sh --command "CMD"
#   ssh_exec.sh --config-file ycm_install_config.sh --password "NEW_PASS" --command "CMD"
#=============================================================================

set -e

# 获取脚本所在目录的上级目录（yashan-env-deploy）
SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS_DIR="$SCRIPT_DIR/tools"

# 默认值
SSH_HOST=""
SSH_USER=""
SSH_PASSWORD=""
SSH_PORT=22
COMMAND=""
TIMEOUT=30

#=============================================================================
# 函数: 移除emoji字符
#=============================================================================
remove_emoji() {
    local text="$1"
    # 移除常见emoji范围
    echo "$text" | sed -u 's/[\x{1F600}-\x{1F64F}]//g' \
                       -e 's/[\x{1F300}-\x{1F5FF}]//g' \
                       -e 's/[\x{1F680}-\x{1F6FF}]//g' \
                       -e 's/[\x{1F1E0}-\x{1F1FF}]//g' \
                       -e 's/[\x{2700}-\x{27BF}]//g' \
                       -e 's/[\x{24C2}-\x{1F251}]//g'
}

#=============================================================================
# 函数: 从配置文件加载SSH参数
# 支持解析: KEY="value" / KEY='value' / KEY=value 格式
#=============================================================================
load_shell_config() {
    local config_file="$1"

    if [[ ! -f "$config_file" ]]; then
        echo "[WARN] 配置文件不存在: $config_file" >&2
        return 1
    fi

    while IFS= read -r line || [[ -n "$line" ]]; do
        # 忽略空行和注释
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        [[ -z "$line" ]] && continue

        # 解析 KEY="value" 或 KEY='value' 或 KEY=value
        if [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)=[\'\"]?([^\'\"]*)[\'\"]?$ ]]; then
            key="${BASH_REMATCH[1]}"
            value="${BASH_REMATCH[2]}"

            case "$key" in
                TARGET_HOST|SERVER_IP)
                    [[ -z "$SSH_HOST" ]] && SSH_HOST="$value"
                    ;;
                SSH_USER)
                    [[ -z "$SSH_USER" ]] && SSH_USER="$value"
                    ;;
                SSH_PASSWORD)
                    [[ -z "$SSH_PASSWORD" ]] && SSH_PASSWORD="$value"
                    ;;
                SSH_PORT)
                    [[ -z "$SSH_PORT" ]] && SSH_PORT="$value"
                    ;;
            esac
        fi
    done < "$config_file"
}

#=============================================================================
# 函数: 执行SSH命令
#=============================================================================
ssh_exec() {
    local host="$1"
    local port="$2"
    local user="$3"
    local password="$4"
    local cmd="$5"
    local timeout="$6"

    local PLINK="$TOOLS_DIR/plink.exe"

    # 检查plink.exe是否存在
    if [[ ! -f "$PLINK" ]]; then
        echo "[ERROR] 未找到 plink.exe" >&2
        echo "[ERROR] 请将 plink.exe 放到: $PLINK" >&2
        return 1
    fi

    echo "[INFO] 连接服务器 ${host}:${port}..."
    echo "[INFO] 执行命令: $cmd"

    # 执行命令并捕获输出和退出码
    local output
    local exit_code

    # 使用plink执行命令
    output=$("$PLINK" -batch -ssh -pw "$password" \
        -o "StrictHostKeyChecking=no" \
        -o "ConnectTimeout=$timeout" \
        -P "$port" "$user@$host" "$cmd" 2>&1) || exit_code=$?

    # 如果没有设置exit_code，从上一个命令获取
    exit_code=${exit_code:-0}

    # 移除emoji并输出
    output=$(remove_emoji "$output")
    echo "$output"

    return $exit_code
}

#=============================================================================
# 解析命令行参数
#=============================================================================
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --host)
                SSH_HOST="$2"
                shift 2
                ;;
            --port)
                SSH_PORT="$2"
                shift 2
                ;;
            --user)
                SSH_USER="$2"
                shift 2
                ;;
            --password)
                SSH_PASSWORD="$2"
                shift 2
                ;;
            --config-file)
                load_shell_config "$2"
                shift 2
                ;;
            --command)
                COMMAND="$2"
                shift 2
                ;;
            --timeout)
                TIMEOUT="$2"
                shift 2
                ;;
            -h|--help)
                echo "用法:"
                echo "  ssh_exec.sh --host IP --user USER --password PASS --command \"CMD\""
                echo "  ssh_exec.sh --config-file config.sh --command \"CMD\""
                echo "  ssh_exec.sh --config-file config.sh --password \"NEW_PASS\" --command \"CMD\""
                exit 0
                ;;
            *)
                # 如果没有--command，剩余参数都作为命令
                if [[ -z "$COMMAND" ]]; then
                    COMMAND="$*"
                fi
                break
                ;;
        esac
    done
}

#=============================================================================
# 主函数
#=============================================================================
main() {
    # 解析参数
    parse_args "$@"

    # 校验必要参数
    if [[ -z "$SSH_HOST" ]]; then
        echo "[ERROR] 缺少服务器地址，请通过 --host 或 --config-file 指定" >&2
        exit 1
    fi

    if [[ -z "$SSH_USER" ]]; then
        echo "[ERROR] 缺少SSH用户，请通过 --user 或 --config-file 指定" >&2
        exit 1
    fi

    if [[ -z "$SSH_PASSWORD" ]]; then
        echo "[ERROR] 缺少SSH密码，请通过 --password 或 --config-file 指定" >&2
        exit 1
    fi

    if [[ -z "$COMMAND" ]]; then
        echo "[ERROR] 缺少命令，请通过 --command 或命令参数指定" >&2
        exit 1
    fi

    # 执行SSH命令
    ssh_exec "$SSH_HOST" "$SSH_PORT" "$SSH_USER" "$SSH_PASSWORD" "$COMMAND" "$TIMEOUT"
}

# 运行主函数
main "$@"
