#!/bin/sh
# =============================================================================
# YashanDB SQL 诊断工具
# 功能: 对 SQL 语句进行静态分析，检测常见性能反模式
# 
# 用法:
#   ./sql_diagnostic.sh                    # 交互模式
#   ./sql_diagnostic.sh -s "SELECT ..."   # 单条SQL诊断
#   ./sql_diagnostic.sh -f queries.sql     # 文件批量诊断
#   ./sql_diagnostic.sh -f queries.sql -v  # 详细输出
# =============================================================================

# -----------------------------------------------------------------------------
# 全局变量
# -----------------------------------------------------------------------------
SEVERITY_GREEN="[OK]"
SEVERITY_YELLOW="[WARN]"
SEVERITY_ORANGE="[WARNING]"
SEVERITY_RED="[ERROR]"
VERBOSE=0
NO_COLOR=0

# -----------------------------------------------------------------------------
# 颜色输出 (检测终端支持)
# -----------------------------------------------------------------------------
init_colors() {
    if [ "$NO_COLOR" = "1" ] || [ -z "$TERM" ]; then
        RED=""
        GREEN=""
        YELLOW=""
        ORANGE=""
        RESET=""
        BOLD=""
    else
        RED=$(printf '\033[0;31m')
        GREEN=$(printf '\033[0;32m')
        YELLOW=$(printf '\033[0;33m')
        ORANGE=$(printf '\033[0;33m')
        RESET=$(printf '\033[0m')
        BOLD=$(printf '\033[1m')
    fi
}

# -----------------------------------------------------------------------------
# 打印带颜色的消息
# -----------------------------------------------------------------------------
print_msg() {
    local level="$1"
    local msg="$2"
    case "$level" in
        red)    echo "${RED}[ERROR]${RESET} $msg" ;;
        green)  echo "${GREEN}[OK]${RESET} $msg" ;;
        yellow) echo "${YELLOW}[WARN]${RESET} $msg" ;;
        orange) echo "${ORANGE}[WARNING]${RESET} $msg" ;;
        info)   echo "[INFO] $msg" ;;
        *)      echo "$msg" ;;
    esac
}

# -----------------------------------------------------------------------------
# SQL 诊断函数
# -----------------------------------------------------------------------------
diagnose_sql() {
    local sql="$1"
    local severity="green"
    local findings=""
    local suggestions=""
    local issue_count=0
    
    # 转换为大写进行模式匹配
    local sql_upper=$(echo "$sql" | tr '[:lower:]' '[:upper:]')
    
    # =========================================================================
    # 检测反模式 (严重问题)
    # =========================================================================
    
    # 1. SELECT * 检测
    if echo "$sql_upper" | grep -qE "^SELECT\s+\*\s+FROM"; then
        issue_count=$((issue_count + 1))
        findings="${findings}${RED}[ERROR]${RESET} 使用了 SELECT *，可能返回不必要的列\n"
        suggestions="${suggestions}${YELLOW}[WARN]${RESET} 明确指定需要的列名，减少网络传输和内存消耗\n"
        severity="yellow"
    fi
    
    # 2. NOT IN 子查询检测 (最严重)
    if echo "$sql_upper" | grep -qE "WHERE\s+\w+\s+NOT\s+IN\s*\("; then
        issue_count=$((issue_count + 1))
        findings="${findings}${RED}[ERROR]${RESET} 使用了 NOT IN 子查询，当子查询包含NULL时可能返回错误结果\n"
        suggestions="${suggestions}${RED}[ERROR]${RESET} 改写为 NOT EXISTS 或 LEFT JOIN ... IS NULL\n"
        severity="red"
    fi
    
    # 3. 函数在WHERE列上 (索引失效)
    if echo "$sql_upper" | grep -qE "WHERE\s+\w+\([^)]+\)\s*[<>=!]"; then
        issue_count=$((issue_count + 1))
        findings="${findings}${RED}[ERROR]${RESET} WHERE子句中对列使用函数，会导致索引失效\n"
        suggestions="${suggestions}${RED}[ERROR]${RESET} 移除列上的函数，或创建函数索引\n"
        severity="red"
    fi
    
    # 4. 笛卡尔积风险 (缺少JOIN条件)
    if echo "$sql_upper" | grep -qE "FROM\s+[^,]+\s*,\s*[^,]+" && ! echo "$sql_upper" | grep -qE "JOIN\s+\w+\s+ON"; then
        issue_count=$((issue_count + 1))
        findings="${findings}${RED}[ERROR]${RESET} 多表查询未发现JOIN条件，可能产生笛卡尔积\n"
        suggestions="${suggestions}${RED}[ERROR]${RESET} 确保所有表都有JOIN条件\n"
        severity="red"
    fi
    
    # =========================================================================
    # 检测警告问题
    # =========================================================================
    
    # 5. 隐式类型转换
    if echo "$sql_upper" | grep -qE "WHERE\s+\w+\s*=\s*'[^']*[0-9][^']*'"; then
        issue_count=$((issue_count + 1))
        findings="${findings}${ORANGE}[WARNING]${RESET} 检测到可能的隐式类型转换，可能导致索引失效\n"
        suggestions="${suggestions}${ORANGE}[WARNING]${RESET} 确保数据类型匹配，避免字符串与数字比较\n"
        [ "$severity" = "green" ] && severity="orange"
    fi
    
    # 6. 日期函数处理
    if echo "$sql_upper" | grep -qE "(TRUNC|TO_CHAR|TO_DATE)\s*\("; then
        issue_count=$((issue_count + 1))
        findings="${findings}${ORANGE}[WARNING]${RESET} 在日期列上使用函数，可能导致索引失效\n"
        suggestions="${suggestions}${ORANGE}[WARNING]${RESET} 考虑使用日期范围条件替代函数\n"
        [ "$severity" = "green" ] && severity="orange"
    fi
    
    # 7. OR条件过多
    or_count=$(echo "$sql" | grep -ooiE "OR" | wc -l)
    if [ "$or_count" -ge 3 ]; then
        issue_count=$((issue_count + 1))
        findings="${findings}${ORANGE}[WARNING]${RESET} WHERE条件包含多个OR (${or_count}个)，可能导致全表扫描\n"
        suggestions="${suggestions}${ORANGE}[WARNING]${RESET} 考虑改写为 UNION ALL 或使用 IN 列表\n"
        [ "$severity" = "green" ] && severity="orange"
    fi
    
    # 8. 无分页限制
    if echo "$sql_upper" | grep -qE "^SELECT.*FROM.*WHERE" && ! echo "$sql_upper" | grep -qE "(FETCH|LIMIT|ROWNUM|TOP)"; then
        issue_count=$((issue_count + 1))
        findings="${findings}${YELLOW}[WARN]${RESET} 查询无分页限制，可能返回大量数据\n"
        suggestions="${suggestions}${YELLOW}[WARN]${RESET} 添加 FETCH/LIMIT/ROWNUM 限制返回行数\n"
        [ "$severity" = "green" ] && severity="yellow"
    fi
    
    # 9. 全表更新
    if echo "$sql_upper" | grep -qE "^UPDATE\s+\w+\s+SET\s+\w+\s*=" && ! echo "$sql_upper" | grep -qE "WHERE"; then
        issue_count=$((issue_count + 1))
        findings="${findings}${ORANGE}[WARNING]${RESET} UPDATE语句无WHERE条件，将更新整表\n"
        suggestions="${suggestions}${ORANGE}[WARNING]${RESET} 确认是否遗漏WHERE条件\n"
        [ "$severity" = "green" ] && severity="orange"
    fi
    
    # 10. LIKE前导通配符
    if echo "$sql" | grep -qE "LIKE\s+['\"]%[^'\"]+['\"]"; then
        issue_count=$((issue_count + 1))
        findings="${findings}${ORANGE}[WARNING]${RESET} LIKE 以通配符开头，无法使用索引\n"
        suggestions="${suggestions}${ORANGE}[WARNING]${RESET} 避免前导通配符，或使用全文索引\n"
        [ "$severity" = "green" ] && severity="orange"
    fi
    
    # 11. 频繁提交检测
    commit_count=$(echo "$sql_upper" | grep -o "COMMIT" | wc -l)
    if [ "$commit_count" -gt 1 ]; then
        issue_count=$((issue_count + 1))
        findings="${findings}${ORANGE}[WARNING]${RESET} 检测到频繁提交(${commit_count}次)，可能导致性能问题\n"
        suggestions="${suggestions}${ORANGE}[WARNING]${RESET} 批量处理事务，减少提交次数\n"
        [ "$severity" = "green" ] && severity="orange"
    fi
    
    # =========================================================================
    # 检测好的模式
    # =========================================================================
    local good_patterns=""
    
    if echo "$sql_upper" | grep -qE "WHERE\s+\w+\s*=\s*:"; then
        good_patterns="${good_patterns}${GREEN}[OK]${RESET} 使用绑定变量\n"
    fi
    
    if echo "$sql_upper" | grep -qE "WHERE\s+\w+\s+IN\s*\("; then
        good_patterns="${good_patterns}${GREEN}[OK]${RESET} 使用 IN 列表\n"
    fi
    
    if echo "$sql_upper" | grep -qE "EXISTS\s*\("; then
        good_patterns="${good_patterns}${GREEN}[OK]${RESET} 使用 EXISTS\n"
    fi
    
    if echo "$sql_upper" | grep -qE "JOIN\s+\w+\s+ON"; then
        good_patterns="${good_patterns}${GREEN}[OK]${RESET} 使用显式 JOIN\n"
    fi
    
    if echo "$sql_upper" | grep -qE "FETCH\s+(FIRST|NEXT)"; then
        good_patterns="${good_patterns}${GREEN}[OK]${RESET} 使用 FETCH 分页\n"
    fi
    
    if echo "$sql_upper" | grep -qE "ROWNUM\s*[<>]"; then
        good_patterns="${good_patterns}${GREEN}[OK]${RESET} 使用 ROWNUM 分页\n"
    fi
    
    # =========================================================================
    # 输出结果
    # =========================================================================
    echo "================================================================================"
    
    case "$severity" in
        red)    echo "${RED}诊断级别: 严重${RESET}" ;;
        orange) echo "${ORANGE}诊断级别: 警告${RESET}" ;;
        yellow) echo "${YELLOW}诊断级别: 注意${RESET}" ;;
        green)  echo "${GREEN}诊断级别: 正常${RESET}" ;;
    esac
    
    echo ""
    echo "SQL 语句:"
    echo "\`\`\`sql"
    echo "$sql" | sed 's/^/    /'
    echo "\`\`\`"
    echo ""
    
    if [ -n "$findings" ]; then
        echo "--------------------------------------------------------------------------------"
        echo "发现问题:"
        echo ""
        echo "$findings"
    fi
    
    if [ -n "$suggestions" ]; then
        echo "--------------------------------------------------------------------------------"
        echo "优化建议:"
        echo ""
        echo "$suggestions"
    fi
    
    if [ -n "$good_patterns" ]; then
        echo "--------------------------------------------------------------------------------"
        echo "良好实践:"
        echo ""
        echo "$good_patterns"
    fi
    
    # 详细模式输出
    if [ "$VERBOSE" = "1" ]; then
        echo "--------------------------------------------------------------------------------"
        echo "SQL 特征分析:"
        echo ""
        
        # SQL类型
        local sql_type="UNKNOWN"
        case "$sql_upper" in
            SELECT*)   sql_type="SELECT" ;;
            INSERT*)   sql_type="INSERT" ;;
            UPDATE*)   sql_type="UPDATE" ;;
            DELETE*)   sql_type="DELETE" ;;
            MERGE*)    sql_type="MERGE" ;;
        esac
        echo "- SQL 类型: $sql_type"
        
        # 表引用数
        local from_count=$(echo "$sql_upper" | grep -oE "FROM\s+\w+" | wc -l)
        local join_count=$(echo "$sql_upper" | grep -oE "JOIN\s+\w+" | wc -l)
        echo "- 表引用数: $((from_count + join_count))"
        
        # 条件复杂度
        local where_count=$(echo "$sql_upper" | grep -o "WHERE" | wc -l)
        local and_count=$(echo "$sql_upper" | grep -o "AND" | wc -l)
        local or_count=$(echo "$sql_upper" | grep -o "OR" | wc -l)
        echo "- 条件复杂度: ${where_count} WHERE, ${and_count} AND, ${or_count} OR"
    fi
    
    echo "================================================================================"
    
    # 返回码: 0=正常, 1=有警告, 2=有严重问题
    case "$severity" in
        red)    return 2 ;;
        orange) return 1 ;;
        *)      return 0 ;;
    esac
}

# -----------------------------------------------------------------------------
# 获取SQL类型
# -----------------------------------------------------------------------------
get_sql_type() {
    local sql="$1"
    local sql_upper=$(echo "$sql" | tr '[:lower:]' '[:upper:]' | tr -d ' ')
    
    case "$sql_upper" in
        SELECT*)  echo "SELECT" ;;
        INSERT*)  echo "INSERT" ;;
        UPDATE*)  echo "UPDATE" ;;
        DELETE*)  echo "DELETE" ;;
        MERGE*)   echo "MERGE" ;;
        CREATE*)  echo "CREATE" ;;
        DROP*)    echo "DROP" ;;
        ALTER*)   echo "ALTER" ;;
        TRUNCATE*) echo "TRUNCATE" ;;
        *)        echo "UNKNOWN" ;;
    esac
}

# -----------------------------------------------------------------------------
# 诊断文件中的所有SQL
# -----------------------------------------------------------------------------
diagnose_file() {
    local file="$1"
    
    if [ ! -f "$file" ]; then
        print_msg red "文件不存在: $file"
        return 1
    fi
    
    local total_sql=$(grep -cE "^\s*(SELECT|INSERT|UPDATE|DELETE|MERGE)" "$file" 2>/dev/null || echo "0")
    
    echo ""
    print_msg info "从文件 $file 中发现 $total_sql 条SQL"
    echo "================================================================================"
    
    # 提取并诊断每条SQL (简单分割，以分号结尾)
    local line_num=0
    local sql_buffer=""
    local sql_count=0
    
    while IFS= read -r line || [ -n "$line" ]; do
        line_num=$((line_num + 1))
        
        # 跳过注释行
        case "$line" in
            --*|"# "*) continue ;;
        esac
        
        # 去除行首空白并追加到buffer
        local trimmed=$(echo "$line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        [ -z "$trimmed" ] && continue
        
        sql_buffer="${sql_buffer} ${trimmed}"
        
        # 检测SQL是否结束 (以分号结尾)
        if echo "$sql_buffer" | grep -qE ";\s*$"; then
            sql_count=$((sql_count + 1))
            # 移除末尾分号
            sql=$(echo "$sql_buffer" | sed 's/;\s*$//')
            
            echo ""
            echo "[SQL $sql_count/$total_sql]"
            diagnose_sql "$sql"
            
            sql_buffer=""
        fi
    done < "$file"
    
    # 处理最后一条没有分号的SQL
    sql_buffer=$(echo "$sql_buffer" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    if [ -n "$sql_buffer" ]; then
        sql_count=$((sql_count + 1))
        echo ""
        echo "[SQL $sql_count/$total_sql] (无终止分号)"
        diagnose_sql "$sql_buffer"
    fi
    
    echo ""
    print_msg info "诊断完成，共处理 $sql_count 条SQL"
}

# -----------------------------------------------------------------------------
# 交互模式
# -----------------------------------------------------------------------------
interactive_mode() {
    init_colors
    
    echo "================================================================================"
    echo "YashanDB SQL 诊断工具 (交互模式)"
    echo "================================================================================"
    echo "输入 SQL 语句进行诊断，输入 'quit' 或 'exit' 退出"
    echo "输入 'file <path>' 诊断文件中的所有SQL"
    echo "输入 'verbose' 开启详细模式"
    echo ""
    
    while true; do
        printf "SQL> "
        read -r user_input
        
        # 处理空输入
        case "$user_input" in
            "") continue ;;
            "quit"|"exit"|"q") 
                echo "再见!"
                break
                ;;
            "verbose"|"v")
                VERBOSE=$((VERBOSE ^ 1))
                if [ "$VERBOSE" = "1" ]; then
                    print_msg green "详细模式: 开启"
                else
                    print_msg green "详细模式: 关闭"
                fi
                continue
                ;;
        esac
        
        # 处理 file 命令
        case "$user_input" in
            file\ *)
                file_path=$(echo "$user_input" | sed 's/^file\s*//')
                diagnose_file "$file_path"
                ;;
            *)
                diagnose_sql "$user_input"
                ;;
        esac
        
        echo ""
    done
}

# -----------------------------------------------------------------------------
# 帮助信息
# -----------------------------------------------------------------------------
show_help() {
    cat << 'EOF'
YashanDB SQL 诊断工具

用法:
    sql_diagnostic.sh [选项]

选项:
    -s, --sql <SQL>      要诊断的 SQL 语句
    -f, --file <path>    包含多条SQL的文件路径
    -v, --verbose        显示详细信息
    --no-color           禁用颜色输出
    -h, --help           显示帮助信息

示例:
    # 交互模式
    ./sql_diagnostic.sh

    # 单条SQL诊断
    ./sql_diagnostic.sh -s "SELECT * FROM t WHERE id = :1"

    # 文件批量诊断
    ./sql_diagnostic.sh -f queries.sql

    # 详细输出
    ./sql_diagnostic.sh -f queries.sql -v

检测的反模式:
    [ERROR]   NOT IN 子查询           可能返回错误结果
    [ERROR]   函数在WHERE列上         导致索引失效
    [ERROR]   笛卡尔积风险             缺少JOIN条件
    [WARNING] 隐式类型转换            可能导致索引失效
    [WARNING] 日期函数                导致索引失效
    [WARNING] OR条件过多              可能全表扫描
    [WARNING] 无WHERE的UPDATE         将更新整表
    [WARNING] LIKE前导通配符          无法使用索引
    [WARN]    SELECT *                返回不必要列
    [WARN]    无分页限制              可能返回大量数据

良好实践:
    [OK] 使用绑定变量
    [OK] 使用 IN 列表
    [OK] 使用 EXISTS
    [OK] 使用显式 JOIN
    [OK] 使用 FETCH 分页
    [OK] 使用 ROWNUM 分页
EOF
}

# -----------------------------------------------------------------------------
# 主函数
# -----------------------------------------------------------------------------
main() {
    init_colors
    
    # 解析参数
    SQL=""
    FILE=""
    
    while [ $# -gt 0 ]; do
        case "$1" in
            -s|--sql)
                SQL="$2"
                shift 2
                ;;
            -f|--file)
                FILE="$2"
                shift 2
                ;;
            -v|--verbose)
                VERBOSE=1
                shift
                ;;
            --no-color)
                NO_COLOR=1
                init_colors
                shift
                ;;
            -h|--help)
                show_help
                exit 0
                ;;
            *)
                echo "未知选项: $1"
                echo "使用 -h 查看帮助"
                exit 1
                ;;
        esac
    done
    
    # 执行诊断
    if [ -n "$SQL" ]; then
        diagnose_sql "$SQL"
    elif [ -n "$FILE" ]; then
        diagnose_file "$FILE"
    else
        interactive_mode
    fi
}

# -----------------------------------------------------------------------------
# 执行
# -----------------------------------------------------------------------------
main "$@"
