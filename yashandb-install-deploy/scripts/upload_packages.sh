#!/bin/bash
#=============================================================================
# upload_packages.sh - YashanDB 安装包上传脚本
# 功能: 使用 pscp.exe 将本地安装包和脚本上传到远程服务器
# 依赖: tools/plink.exe, tools/pscp.exe
#
# 用法:
#   upload_packages.sh --host IP --user USER --password PASS --arch x86_64 --ycm
#   upload_packages.sh --host IP --user USER --password PASS --local-dir ./packages/x86
#   upload_packages.sh --config-file config.sh --yashandb --arch x86_64 --verify
#   upload_packages.sh --config-file config.sh --scripts-only --verify
#=============================================================================

set -e

# 获取脚本所在目录的上级目录（yashan-env-deploy）
SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS_DIR="$SCRIPT_DIR/tools"
SCRIPTS_DIR="$SCRIPT_DIR/scripts"
PACKAGES_DIR="$SCRIPT_DIR/packages"

# 默认值
SSH_HOST=""
SSH_USER=""
SSH_PASSWORD=""
SSH_PORT=22
ARCH=""
LOCAL_DIR=""
REMOTE_DIR="/tmp/yashan_packages"
PRODUCT="yashandb"
SCRIPTS_ONLY=false
VERIFY=false

#=============================================================================
# 函数: 移除emoji字符
#=============================================================================
remove_emoji() {
    local text="$1"
    echo "$text" | sed -u 's/[\x{1F600}-\x{1F64F}]//g' \
                       -e 's/[\x{1F300}-\x{1F5FF}]//g' \
                       -e 's/[\x{1F680}-\x{1F6FF}]//g' \
                       -e 's/[\x{1F1E0}-\x{1F1FF}]//g' \
                       -e 's/[\x{2700}-\x{27BF}]//g' \
                       -e 's/[\x{24C2}-\x{1F251}]//g'
}

#=============================================================================
# 函数: 执行SSH命令（复用 ssh_exec 的逻辑）
#=============================================================================
ssh_exec_cmd() {
    local host="$1"
    local port="$2"
    local user="$3"
    local password="$4"
    local cmd="$5"

    local PLINK="$TOOLS_DIR/plink.exe"

    "$PLINK" -batch -ssh -pw "$password" \
        -o "StrictHostKeyChecking=no" \
        -o "ConnectTimeout=30" \
        -P "$port" "$user@$host" "$cmd"
}

#=============================================================================
# 函数: 从配置文件加载SSH参数
#=============================================================================
load_shell_config() {
    local config_file="$1"

    if [[ ! -f "$config_file" ]]; then
        echo "[ERROR] 配置文件不存在: $config_file" >&2
        exit 1
    fi

    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        [[ -z "$line" ]] && continue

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
# 函数: 标准化架构名称
#=============================================================================
normalize_arch() {
    local arch="$1"
    case "$arch" in
        x86|x86_64|amd64)
            echo "x86"
            ;;
        arm|aarch64|arm64)
            echo "arm"
            ;;
        *)
            echo "$arch"
            ;;
    esac
}

#=============================================================================
# 函数: 获取安装包目录
#=============================================================================
get_package_dir() {
    local product="$1"
    local arch="$2"

    local normalized_arch
    normalized_arch=$(normalize_arch "$arch")

    local pkg_dir=""

    if [[ -n "$LOCAL_DIR" ]]; then
        # 手动指定目录
        pkg_dir="$LOCAL_DIR"
    else
        # 根据产品和架构自动选择
        if [[ "$product" == "ymp" || "$product" == "ycm" ]]; then
            if [[ -d "$PACKAGES_DIR/$product/$normalized_arch" ]]; then
                pkg_dir="$PACKAGES_DIR/$product/$normalized_arch"
            elif [[ -d "$PACKAGES_DIR/$normalized_arch" ]]; then
                pkg_dir="$PACKAGES_DIR/$normalized_arch"
            fi
        else
            pkg_dir="$PACKAGES_DIR/$normalized_arch"
        fi
    fi

    echo "$pkg_dir"
}

#=============================================================================
# 函数: 构建产品对应的安装包匹配模式
#=============================================================================
build_include_patterns() {
    local product="$1"
    local arch="$2"

    local normalized_arch
    normalized_arch=$(normalize_arch "$arch")

    local patterns=()

    case "$product" in
        ymp)
            if [[ "$normalized_arch" == "arm" ]]; then
                patterns=(
                    "yashan-migrate-platform-*-linux-aarch64.zip"
                    "yashandb-[0-9]*-linux-aarch64.tar.gz"
                    "instantclient-basic-linux*arm64*.zip"
                )
            else
                patterns=(
                    "yashan-migrate-platform-*-linux-x86-64.zip"
                    "yashandb-[0-9]*-linux-x86_64.tar.gz"
                    "instantclient-basic-linux*x64*.zip"
                )
            fi
            ;;
        ycm)
            if [[ "$normalized_arch" == "arm" ]]; then
                patterns=("yashandb-cloud-manager-*-linux-aarch64.tar.gz")
            else
                patterns=("yashandb-cloud-manager-*-linux-x86_64.tar.gz")
            fi
            ;;
        yashandb)
            if [[ "$normalized_arch" == "arm" ]]; then
                patterns=("yashandb-[0-9]*-linux-aarch64.tar.gz")
            else
                patterns=("yashandb-[0-9]*-linux-x86_64.tar.gz")
            fi
            ;;
    esac

    echo "${patterns[@]}"
}

#=============================================================================
# 函数: 上传单个文件
#=============================================================================
upload_file() {
    local local_file="$1"
    local remote_path="$2"

    local PSCP="$TOOLS_DIR/pscp.exe"

    if [[ ! -f "$PSCP" ]]; then
        echo "[ERROR] 未找到 pscp.exe" >&2
        exit 1
    fi

    if [[ ! -f "$local_file" ]]; then
        echo "[ERROR] 本地文件不存在: $local_file" >&2
        return 1
    fi

    echo -n "[INFO] 上传: $(basename "$local_file") -> $remote_path ... "

    "$PSCP" -batch -pw "$SSH_PASSWORD" \
        -o "StrictHostKeyChecking=no" \
        -P "$SSH_PORT" "$local_file" "$SSH_USER@$SSH_HOST:$remote_path" 2>/dev/null

    if [[ $? -eq 0 ]]; then
        echo "完成"
        return 0
    else
        echo "失败"
        return 1
    fi
}

#=============================================================================
# 函数: 上传安装包
#=============================================================================
upload_packages() {
    local pkg_dir="$1"

    echo "[INFO] 本地目录: $pkg_dir"
    echo "[INFO] 远程目录: $REMOTE_DIR"
    echo "[INFO] 服务器: $SSH_USER@$SSH_HOST:$SSH_PORT"

    # 创建远程目录
    echo "[INFO] 创建远程目录: $REMOTE_DIR"
    ssh_exec_cmd "$SSH_HOST" "$SSH_PORT" "$SSH_USER" "$SSH_PASSWORD" "mkdir -p $REMOTE_DIR"

    # 检查本地目录
    if [[ ! -d "$pkg_dir" ]]; then
        echo "[ERROR] 安装包目录不存在: $pkg_dir"
        return 1
    fi

    if [[ -z "$(ls -A "$pkg_dir" 2>/dev/null)" ]]; then
        echo "[ERROR] 安装包目录为空: $pkg_dir"
        return 1
    fi

    # 获取匹配模式
    local patterns
    patterns=$(build_include_patterns "$PRODUCT" "$ARCH")

    # 查找匹配的文件
    local matched_files=()
    for pattern in $patterns; do
        while IFS= read -r -d '' file; do
            matched_files+=("$file")
        done < <(find "$pkg_dir" -maxdepth 1 -type f -name "$pattern" -print0 2>/dev/null)
    done

    # 如果没有匹配模式，上传所有文件
    if [[ ${#patterns[@]} -eq 0 || ${#matched_files[@]} -eq 0 ]]; then
        echo "[INFO] 上传目录所有文件"
        for file in "$pkg_dir"/*; do
            if [[ -f "$file" ]]; then
                local remote_path="$REMOTE_DIR/$(basename "$file")"
                upload_file "$file" "$remote_path" || return 1
            fi
        done
    else
        # 上传匹配的文件
        for file in "${matched_files[@]}"; do
            local remote_path="$REMOTE_DIR/$(basename "$file")"
            upload_file "$file" "$remote_path" || return 1
        done
    fi

    return 0
}

#=============================================================================
# 函数: 上传脚本
#=============================================================================
upload_scripts() {
    echo "[INFO] 上传脚本目录: $SCRIPTS_DIR"

    # 创建远程目录
    ssh_exec_cmd "$SSH_HOST" "$SSH_PORT" "$SSH_USER" "$SSH_PASSWORD" "mkdir -p $REMOTE_DIR"

    # 上传所有 .sh 脚本
    for script in "$SCRIPTS_DIR"/*.sh; do
        if [[ -f "$script" ]]; then
            local remote_path="$REMOTE_DIR/$(basename "$script")"
            upload_file "$script" "$remote_path" || return 1

            # 设置执行权限
            echo "[INFO] 设置执行权限: $(basename "$script")"
            ssh_exec_cmd "$SSH_HOST" "$SSH_PORT" "$SSH_USER" "$SSH_PASSWORD" "chmod 755 $remote_path"
        fi
    done

    return 0
}

#=============================================================================
# 函数: 验证上传结果
#=============================================================================
verify_upload() {
    echo "[INFO] 验证上传结果..."

    local result
    result=$(ssh_exec_cmd "$SSH_HOST" "$SSH_PORT" "$SSH_USER" "$SSH_PASSWORD" "ls -la $REMOTE_DIR 2>/dev/null | head -20")

    echo "$result"
    echo "[INFO] 远程目录包含 $(echo "$result" | grep -v '^total' | grep -v '^$' | wc -l) 个文件"

    return 0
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
            --arch)
                ARCH="$2"
                shift 2
                ;;
            --local-dir)
                LOCAL_DIR="$2"
                shift 2
                ;;
            --remote-dir)
                REMOTE_DIR="$2"
                shift 2
                ;;
            --ycm)
                PRODUCT="ycm"
                shift
                ;;
            --ymp)
                PRODUCT="ymp"
                shift
                ;;
            --yashandb)
                PRODUCT="yashandb"
                shift
                ;;
            --scripts-only)
                SCRIPTS_ONLY=true
                shift
                ;;
            --verify)
                VERIFY=true
                shift
                ;;
            -h|--help)
                echo "用法:"
                echo "  upload_packages.sh --host IP --user USER --password PASS --arch x86_64 --ycm"
                echo "  upload_packages.sh --host IP --user USER --password PASS --local-dir ./packages/x86"
                echo "  upload_packages.sh --config-file config.sh --yashandb --arch x86_64 --verify"
                echo "  upload_packages.sh --config-file config.sh --scripts-only --verify"
                exit 0
                ;;
            *)
                echo "[ERROR] 未知参数: $1"
                exit 1
                ;;
        esac
    done
}

#=============================================================================
# 主函数
#=============================================================================
main() {
    parse_args "$@"

    # 校验必要参数
    if [[ -z "$SSH_HOST" ]]; then
        echo "[ERROR] 缺少服务器地址 (--host 或 --config-file)" >&2
        exit 1
    fi

    if [[ -z "$SSH_USER" ]]; then
        echo "[ERROR] 缺少SSH用户 (--user 或 --config-file)" >&2
        exit 1
    fi

    if [[ -z "$SSH_PASSWORD" ]]; then
        echo "[ERROR] 缺少SSH密码 (--password 或 --config-file)" >&2
        exit 1
    fi

    echo "[INFO] =========================================="
    echo "[INFO] 产品: ${PRODUCT}"
    echo "[INFO] 架构: ${ARCH}"
    echo "[INFO] =========================================="

    # 执行上传
    if [[ "$SCRIPTS_ONLY" == "true" ]]; then
        echo "[INFO] 只上传脚本模式"
        upload_scripts
    else
        if [[ -z "$LOCAL_DIR" && -z "$ARCH" ]]; then
            echo "[ERROR] 请指定 --arch 或 --local-dir" >&2
            exit 1
        fi

        local pkg_dir
        pkg_dir=$(get_package_dir "$PRODUCT" "$ARCH")

        if [[ -z "$pkg_dir" || ! -d "$pkg_dir" ]]; then
            echo "[ERROR] 找不到安装包目录" >&2
            exit 1
        fi

        upload_packages "$pkg_dir"
    fi

    # 验证
    if [[ "$VERIFY" == "true" ]]; then
        verify_upload
    fi

    echo "[INFO] =========================================="
    echo "[INFO] ${PRODUCT^^} 安装包上传完成!"
    echo "[INFO] =========================================="
}

main "$@"