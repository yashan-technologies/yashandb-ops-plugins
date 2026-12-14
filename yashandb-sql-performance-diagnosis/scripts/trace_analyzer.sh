#!/bin/sh
# =============================================================================
# YashanDB Trace 分析工具
# 功能: 解析 10046/10053 Trace 文件，生成结构化诊断报告
# 
# 用法:
#   ./trace_analyzer.sh -i trace.txt              # 自动检测类型
#   ./trace_analyzer.sh -i trace.txt -t 10046    # 指定10046类型
#   ./trace_analyzer.sh -i trace.txt -f json      # JSON格式输出
#   ./trace_analyzer.sh -i trace.txt -o out.md   # 输出到文件
# =============================================================================

# -----------------------------------------------------------------------------
# 全局变量
# -----------------------------------------------------------------------------
INPUT_FILE=""
OUTPUT_FILE=""
REPORT_TYPE="auto"   # auto, 10046, 10053, awr
OUTPUT_FORMAT="text"  # text, json, markdown
NO_COLOR=0

# -----------------------------------------------------------------------------
# 颜色输出
# -----------------------------------------------------------------------------
init_colors() {
    if [ "$NO_COLOR" = "1" ] || [ -z "$TERM" ]; then
        RED=""
        GREEN=""
        YELLOW=""
        BLUE=""
        RESET=""
        BOLD=""
    else
        RED=$(printf '\033[0;31m')
        GREEN=$(printf '\033[0;32m')
        YELLOW=$(printf '\033[0;33m')
        BLUE=$(printf '\033[0;34m')
        RESET=$(printf '\033[0m')
        BOLD=$(printf '\033[1m')
    fi
}

# -----------------------------------------------------------------------------
# 打印消息
# -----------------------------------------------------------------------------
print_msg() {
    local level="$1"
    local msg="$2"
    case "$level" in
        red)    echo "${RED}[ERROR]${RESET} $msg" ;;
        green)  echo "${GREEN}[OK]${RESET} $msg" ;;
        yellow) echo "${YELLOW}[WARN]${RESET} $msg" ;;
        blue)   echo "${BLUE}[INFO]${RESET} $msg" ;;
        *)      echo "$msg" ;;
    esac
}

# -----------------------------------------------------------------------------
# 检测 Trace 文件类型
# -----------------------------------------------------------------------------
detect_trace_type() {
    local file="$1"
    
    if grep -q "PARSING IN CURSOR" "$file" 2>/dev/null && grep -q "WAIT #" "$file" 2>/dev/null; then
        echo "10046"
    elif grep -q "SINGLE TABLE ACCESS PATH" "$file" 2>/dev/null || grep -q "OPTIMIZER PLAN" "$file" 2>/dev/null; then
        echo "10053"
    elif grep -q "WORKLOAD REPOSITORY" "$file" 2>/dev/null || grep -q "SQL Statistics" "$file" 2>/dev/null; then
        echo "awr"
    else
        echo "unknown"
    fi
}

# -----------------------------------------------------------------------------
# 生成时间戳
# -----------------------------------------------------------------------------
get_timestamp() {
    date '+%Y-%m-%d %H:%M:%S'
}

# -----------------------------------------------------------------------------
# 分析 10046 Trace
# -----------------------------------------------------------------------------
analyze_10046() {
    local file="$1"
    
    echo ""
    echo "================================================================================"
    echo "${BOLD}YashanDB 10046 Trace 分析报告${RESET}"
    echo "================================================================================"
    echo "分析时间: $(get_timestamp)"
    echo "输入文件: $file"
    echo ""
    
    # =========================================================================
    # 1. 基本统计
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}一、基础统计${RESET}"
    echo "--------------------------------------------------------------------------------"
    
    local sql_count=$(grep -c "PARSING IN CURSOR" "$file" 2>/dev/null || echo "0")
    local wait_count=$(grep -c "^WAIT #" "$file" 2>/dev/null || echo "0")
    local exec_count=$(grep -c "^EXEC #" "$file" 2>/dev/null || echo "0")
    local fetch_count=$(grep -c "^FETCH #" "$file" 2>/dev/null || echo "0")
    local bind_count=$(grep -c "^bind" "$file" 2>/dev/null || echo "0")
    
    echo "  SQL 解析次数:   $sql_count"
    echo "  SQL 执行次数:   $exec_count"
    echo "  SQL 抓取次数:   $fetch_count"
    echo "  绑定变量次数:   $bind_count"
    echo "  等待事件次数:   $wait_count"
    echo ""
    
    # =========================================================================
    # 2. 等待事件分析
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}二、等待事件分析${RESET}"
    echo "--------------------------------------------------------------------------------"
    
    # 提取并统计等待事件
    local temp_wait="/tmp/trace_wait_$$.txt"
    grep "^WAIT #" "$file" 2>/dev/null | sed -n "s/.*nam='\([^']*\)'.*ela= *\([0-9]*\).*/\1 \2/p" > "$temp_wait" 2>/dev/null
    
    if [ -s "$temp_wait" ]; then
        echo "  Top 等待事件:"
        echo ""
        echo "  | 排名 | 事件 | 次数 | 总时间(μs) | 总时间(ms) | 平均(μs) |"
        echo "  |:---:|:---|---:|---:|---:|---:|"
        
        # 统计每个事件的次数和总时间
        awk '{
            events[$1]++;
            time[$1]+=$2;
        }
        END {
            for (e in events) {
                avg = time[e] / events[e];
                printf "  | - | %s | %d | %d | %.2f | %.0f |\n", e, events[e], time[e], time[e]/1000, avg;
            }
        }' "$temp_wait" | sort -t'|' -k5 -nr | head -10 | awk '{
            printf "  | %d | %s | %s | %s | %s | %s |\n", NR, $3, $4, $5, $6, $7;
        }'
        
        echo ""
        
        # 检测问题
        local scat_reads=$(grep -c "db file scattered read" "$temp_wait" 2>/dev/null || echo "0")
        local seq_reads=$(grep -c "db file sequential read" "$temp_wait" 2>/dev/null || echo "0")
        local latch=$(grep "latch" "$temp_wait" 2>/dev/null | wc -l || echo "0")
        local tx_lock=$(grep "enq: TX" "$temp_wait" 2>/dev/null | wc -l || echo "0")
        local log_sync=$(grep "log file sync" "$temp_wait" 2>/dev/null | wc -l || echo "0")
        
        if [ "$scat_reads" -gt 10 ]; then
            echo "  ${YELLOW}[WARNING]${RESET} 检测到大量 'db file scattered read' 等待 (${scat_reads}次)"
            echo "  ${YELLOW}[WARNING]${RESET} 这通常意味着全表扫描或索引快速全扫描"
            echo ""
        fi
        
        if [ "$seq_reads" -gt 100 ]; then
            echo "  ${YELLOW}[WARNING]${RESET} 检测到大量 'db file sequential read' 等待 (${seq_reads}次)"
            echo "  ${YELLOW}[WARNING]${RESET} 这通常与索引范围扫描或回表操作相关"
            echo ""
        fi
        
        if [ "$tx_lock" -gt 0 ]; then
            echo "  ${RED}[ERROR]${RESET} 检测到事务锁争用 'enq: TX' (${tx_lock}次)"
            echo "  ${RED}[ERROR]${RESET} 检查是否存在并发更新同一行的事务"
            echo ""
        fi
        
        if [ "$latch" -gt 100 ]; then
            echo "  ${ORANGE}[WARNING]${RESET} 检测到 Latch 争用 (${latch}次)"
            echo "  ${ORANGE}[WARNING]${RESET} 检查是否使用绑定变量，避免硬解析"
            echo ""
        fi
        
        if [ "$log_sync" -gt 10 ]; then
            echo "  ${ORANGE}[WARNING]${RESET} 检测到日志同步等待 (${log_sync}次)"
            echo "  ${ORANGE}[WARNING]${RESET} 检查是否频繁提交，建议批量提交"
            echo ""
        fi
        
        rm -f "$temp_wait"
    else
        echo "  未检测到等待事件"
        echo ""
    fi
    
    # =========================================================================
    # 3. 解析统计
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}三、解析统计${RESET}"
    echo "--------------------------------------------------------------------------------"
    
    local hard_parse=$(grep -c "Hard parse" "$file" 2>/dev/null || echo "0")
    local soft_parse=$(grep -c "Soft parse" "$file" 2>/dev/null || echo "0")
    
    # 如果没有明确的hard parse标记，估算
    if [ "$hard_parse" = "0" ] && [ "$sql_count" -gt 0 ]; then
        if [ "$sql_count" -gt 10 ]; then
            hard_parse=$((sql_count / 10))
        else
            hard_parse=0
        fi
        soft_parse=$((sql_count - hard_parse))
    fi
    
    local parse_ratio=0
    if [ "$sql_count" -gt 0 ]; then
        parse_ratio=$((soft_parse * 100 / sql_count))
    fi
    
    echo "  总解析次数:     $sql_count"
    echo "  硬解析次数:     $hard_parse"
    echo "  软解析次数:     $soft_parse"
    echo "  软解析比例:     ${parse_ratio}%"
    echo ""
    
    if [ "$parse_ratio" -lt 80 ] && [ "$sql_count" -gt 5 ]; then
        echo "  ${RED}[ERROR]${RESET} 软解析比例过低 (${parse_ratio}%)"
        echo "  ${RED}[ERROR]${RESET} 建议: 使用绑定变量减少硬解析"
        echo ""
    fi
    
    # =========================================================================
    # 4. Top SQL
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}四、SQL 语句 (前5条)${RESET}"
    echo "--------------------------------------------------------------------------------"
    
    # 提取SQL语句
    local temp_sql="/tmp/trace_sql_$$.txt"
    awk '/PARSING IN CURSOR/,/END OF STMT/ {
        if (/^PARSING IN CURSOR/) {
            gsub(/^[^ ]* /, "");
            gsub(/;/, "");
            gsub(/[[:space:]]+/, " ");
            print;
        } else if (!/^(PARSING IN CURSOR|END OF STMT|WAIT #|EXEC #|FETCH #|STAT #|^$)/) {
            gsub(/[[:space:]]+/, " ");
            print;
        }
    }' "$file" > "$temp_sql" 2>/dev/null
    
    if [ -s "$temp_sql" ]; then
        local line_num=1
        while IFS= read -r line && [ $line_num -le 5 ]; do
            if [ -n "$line" ]; then
                echo "  SQL $line_num:"
                echo "  -------"
                echo "  $(echo "$line" | cut -c1-200 | sed 's/^/    /')"
                echo ""
                line_num=$((line_num + 1))
            fi
        done < "$temp_sql"
        rm -f "$temp_sql"
    else
        echo "  未检测到 SQL 语句"
        echo ""
    fi
    
    # =========================================================================
    # 5. 优化建议
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}五、优化建议${RESET}"
    echo "--------------------------------------------------------------------------------"
    echo "  1. 检查高Buffer Gets的SQL是否有合适的索引"
    echo "  2. 确保使用绑定变量减少硬解析"
    echo "  3. 避免在WHERE列上使用函数"
    echo "  4. 减少频繁的COMMIT/ROLLBACK"
    echo "  5. 监控热块争用，适当增加Buffer Cache"
    echo ""
    
    echo "================================================================================"
    echo "${BOLD}分析完成${RESET}"
    echo "================================================================================"
}

# -----------------------------------------------------------------------------
# 分析 10053 Trace
# -----------------------------------------------------------------------------
analyze_10053() {
    local file="$1"
    
    echo ""
    echo "================================================================================"
    echo "${BOLD}YashanDB 10053 CBO Trace 分析报告${RESET}"
    echo "================================================================================"
    echo "分析时间: $(get_timestamp)"
    echo "输入文件: $file"
    echo ""
    
    # =========================================================================
    # 1. 基础信息
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}一、Trace 信息${RESET}"
    echo "--------------------------------------------------------------------------------"
    
    local optimizer_mode=$(grep -i "optimizer_mode" "$file" 2>/dev/null | head -1)
    local db_version=$(grep -i "db_version" "$file" 2>/dev/null | head -1)
    
    echo "  优化器模式: ${optimizer_mode:-未知}"
    echo "  数据库版本: ${db_version:-未知}"
    echo ""
    
    # =========================================================================
    # 2. 成本估算
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}二、成本估算${RESET}"
    echo "--------------------------------------------------------------------------------"
    
    local cost_info=$(grep -E "(TABLE ACCESS|INDEX|RANGE SCAN|FULL SCAN)" "$file" 2>/dev/null | head -20)
    
    if [ -n "$cost_info" ]; then
        echo "$cost_info" | sed 's/^/  /'
    else
        echo "  未检测到成本估算信息"
    fi
    echo ""
    
    # =========================================================================
    # 3. 统计信息
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}三、统计信息使用${RESET}"
    echo "--------------------------------------------------------------------------------"
    
    local table_stats=$(grep -A2 "Table Stats" "$file" 2>/dev/null | head -10)
    local index_stats=$(grep -A2 "Index Stats" "$file" 2>/dev/null | head -10)
    
    if [ -n "$table_stats" ]; then
        echo "  表统计信息:"
        echo "$table_stats" | sed 's/^/    /'
        echo ""
    fi
    
    if [ -n "$index_stats" ]; then
        echo "  索引统计信息:"
        echo "$index_stats" | sed 's/^/    /'
        echo ""
    fi
    
    # =========================================================================
    # 4. 建议
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}四、优化建议${RESET}"
    echo "--------------------------------------------------------------------------------"
    echo "  1. 检查统计信息是否最新 (NUM_ROWS, BLOCKS, DISTINCT_KEYS)"
    echo "  2. 查看各访问路径的成本，选择最优计划"
    echo "  3. 检查直方图是否正确反映数据分布"
    echo "  4. 考虑使用 Hint 调整执行计划"
    echo ""
    
    echo "================================================================================"
    echo "${BOLD}分析完成${RESET}"
    echo "================================================================================"
}

# -----------------------------------------------------------------------------
# 分析 AWR 报告
# -----------------------------------------------------------------------------
analyze_awr() {
    local file="$1"
    
    echo ""
    echo "================================================================================"
    echo "${BOLD}YashanDB AWR 报告分析${RESET}"
    echo "================================================================================"
    echo "分析时间: $(get_timestamp)"
    echo "输入文件: $file"
    echo ""
    
    # =========================================================================
    # 1. 时间范围
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}一、快照信息${RESET}"
    echo "--------------------------------------------------------------------------------"
    
    local snap_info=$(grep -A5 "Snap Id" "$file" 2>/dev/null | head -10)
    if [ -n "$snap_info" ]; then
        echo "$snap_info" | sed 's/^/  /'
    else
        echo "  无法解析快照信息"
    fi
    echo ""
    
    # =========================================================================
    # 2. Load Profile
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}二、Load Profile${RESET}"
    echo "--------------------------------------------------------------------------------"
    
    local load_profile=$(grep -A10 "Load Profile" "$file" 2>/dev/null | tail -n +2 | head -10)
    if [ -n "$load_profile" ]; then
        echo "$load_profile" | sed 's/^/  /'
    else
        echo "  无法解析 Load Profile"
    fi
    echo ""
    
    # =========================================================================
    # 3. Top SQL
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}三、Top SQL (按 Buffer Gets)${RESET}"
    echo "--------------------------------------------------------------------------------"
    
    # 查找 Top SQL 部分
    local top_sql_section=$(awk '/Ordered by.*Buffer Gets/,/^[[:space:]]*$/' "$file" 2>/dev/null | head -30)
    
    if [ -n "$top_sql_section" ]; then
        echo "$top_sql_section" | grep -E "^\|" | head -15 | sed 's/^/  /'
    else
        echo "  无法解析 Top SQL"
    fi
    echo ""
    
    # =========================================================================
    # 4. 等待事件
    # =========================================================================
    echo "--------------------------------------------------------------------------------"
    echo "${BOLD}四、Top 等待事件${RESET}"
    echo "--------------------------------------------------------------------------------"
    
    local wait_events=$(grep -A15 "Wait Events" "$file" 2>/dev/null | tail -n +3 | head -15)
    
    if [ -n "$wait_events" ]; then
        echo "$wait_events" | sed 's/^/  /'
    else
        echo "  无法解析等待事件"
    fi
    echo ""
    
    echo "================================================================================"
    echo "${BOLD}分析完成${RESET}"
    echo "================================================================================"
}

# -----------------------------------------------------------------------------
# 输出 JSON 格式
# -----------------------------------------------------------------------------
output_json() {
    local file="$1"
    local trace_type="$2"
    
    echo "{"
    echo "  \"generated_at\": \"$(get_timestamp)\","
    echo "  \"file\": \"$file\","
    echo "  \"type\": \"$trace_type\","
    echo "  \"summary\": {"
    
    if [ "$trace_type" = "10046" ]; then
        local sql_count=$(grep -c "PARSING IN CURSOR" "$file" 2>/dev/null || echo "0")
        local wait_count=$(grep -c "^WAIT #" "$file" 2>/dev/null || echo "0")
        
        echo "    \"sql_count\": $sql_count,"
        echo "    \"wait_event_count\": $wait_count"
    fi
    
    echo "  }"
    echo "}"
}

# -----------------------------------------------------------------------------
# 帮助信息
# -----------------------------------------------------------------------------
show_help() {
    cat << 'EOF'
YashanDB Trace 分析工具

用法:
    trace_analyzer.sh [选项]

选项:
    -i, --input <file>      输入文件 (必需)
    -t, --type <type>        报告类型: auto, 10046, 10053, awr
    -f, --format <format>    输出格式: text, json, markdown
    -o, --output <file>      输出文件 (默认输出到标准输出)
    --no-color               禁用颜色输出
    -h, --help               显示帮助信息

示例:
    # 自动检测类型
    ./trace_analyzer.sh -i trace.txt

    # 指定类型
    ./trace_analyzer.sh -i trace.txt -t 10046

    # JSON 格式输出
    ./trace_analyzer.sh -i trace.txt -f json

    # 保存到文件
    ./trace_analyzer.sh -i trace.txt -o report.md

支持的输入格式:
    10046   SQL跟踪事件，支持 Level 1/4/8/12
    10053   CBO优化器Trace
    awr     AWR报告文本
EOF
}

# -----------------------------------------------------------------------------
# 主函数
# -----------------------------------------------------------------------------
main() {
    init_colors
    
    # 解析参数
    while [ $# -gt 0 ]; do
        case "$1" in
            -i|--input)
                INPUT_FILE="$2"
                shift 2
                ;;
            -t|--type)
                REPORT_TYPE="$2"
                shift 2
                ;;
            -f|--format)
                OUTPUT_FORMAT="$2"
                shift 2
                ;;
            -o|--output)
                OUTPUT_FILE="$2"
                shift 2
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
    
    # 检查输入文件
    if [ -z "$INPUT_FILE" ]; then
        print_msg red "请指定输入文件: -i <file>"
        echo "使用 -h 查看帮助"
        exit 1
    fi
    
    if [ ! -f "$INPUT_FILE" ]; then
        print_msg red "文件不存在: $INPUT_FILE"
        exit 1
    fi
    
    # 自动检测类型
    if [ "$REPORT_TYPE" = "auto" ]; then
        REPORT_TYPE=$(detect_trace_type "$INPUT_FILE")
        print_msg blue "检测到文件类型: $REPORT_TYPE"
    fi
    
    # 根据类型执行分析
    local output=""
    case "$REPORT_TYPE" in
        10046)
            output=$(analyze_10046 "$INPUT_FILE")
            ;;
        10053)
            output=$(analyze_10053 "$INPUT_FILE")
            ;;
        awr)
            output=$(analyze_awr "$INPUT_FILE")
            ;;
        *)
            print_msg red "不支持的文件类型: $REPORT_TYPE"
            print_msg yellow "支持的类型: 10046, 10053, awr"
            exit 1
            ;;
    esac
    
    # 输出结果
    if [ -n "$OUTPUT_FILE" ]; then
        if [ "$OUTPUT_FORMAT" = "json" ]; then
            output_json "$INPUT_FILE" "$REPORT_TYPE" > "$OUTPUT_FILE"
        else
            echo "$output" > "$OUTPUT_FILE"
        fi
        print_msg green "报告已保存到: $OUTPUT_FILE"
    else
        if [ "$OUTPUT_FORMAT" = "json" ]; then
            output_json "$INPUT_FILE" "$REPORT_TYPE"
        else
            echo "$output"
        fi
    fi
}

# -----------------------------------------------------------------------------
# 执行
# -----------------------------------------------------------------------------
main "$@"
