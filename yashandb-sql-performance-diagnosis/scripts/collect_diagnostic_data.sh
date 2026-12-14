#!/bin/sh
# =============================================================================
# YashanDB 一键诊断工具 v2.3
# 功能: 一站式完成数据采集 + SQL分析 + Trace解析，生成完整诊断报告
# 
# 使用流程:
#   1. 运行本脚本
#   2. 输入连接信息
#   3. 获得完整诊断报告 → 粘贴给 AI
#
# 依赖:
#   - yasql (YashanDB命令行工具)
#   - sql_diagnostic.sh (SQL静态分析)
#   - trace_analyzer.sh (Trace文件解析)
#
# 更新记录:
#   v2.3: 修复V$SQLAREA不支持PHYSICAL_READS列的问题
#   v2.2: 优化SQL采集逻辑，修复执行计划采集bug，精简SQL_FILTER
#   v2.1: 初始版本
# =============================================================================

# -----------------------------------------------------------------------------
# 初始化
# -----------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TIMESTAMP=$(date '+%Y%m%d_%H%M%S')
OUTPUT_DIR="diagnostic_output_${TIMESTAMP}"

# -----------------------------------------------------------------------------
# ============================== 常量定义 =====================================
# -----------------------------------------------------------------------------
# 系统用户列表 - 统一管理，所有过滤都使用此常量
readonly SYSTEM_USERS="('SYS', 'SYSTEM', 'YASHDBA', 'SYSDBA', 'YASDB')"

# -----------------------------------------------------------------------------
# ============================== 公共函数库 ===================================
# -----------------------------------------------------------------------------

# 获取诊断级别对应的SQL采集数量
get_sql_limit() {
    case "$1" in
        1) echo "10" ;;
        2) echo "30" ;;
        3) echo "50" ;;
        *) echo "10" ;;
    esac
}

# 获取诊断级别对应的执行计划采集数量
get_plan_limit() {
    case "$1" in
        1) echo "3" ;;
        2) echo "5" ;;
        3) echo "10" ;;
        *) echo "3" ;;
    esac
}

# 获取诊断级别对应的Top SQL详情采集数量
get_detail_limit() {
    case "$1" in
        1) echo "3" ;;
        2) echo "5" ;;
        3) echo "10" ;;
        *) echo "3" ;;
    esac
}

# 获取诊断级别描述
get_diag_level_desc() {
    case "$1" in
        1) echo "快速诊断" ;;
        2) echo "完整诊断" ;;
        3) echo "全选" ;;
        *) echo "未知" ;;
    esac
}

# -----------------------------------------------------------------------------
# SQL过滤条件 - 精简版
# -----------------------------------------------------------------------------
# 说明: 仅排除系统SQL，不排除业务关键字（避免误杀）
SQL_FILTER="AND PARSING_SCHEMA_NAME NOT IN ${SYSTEM_USERS}
  AND SQL_TEXT NOT LIKE '%/* YSD%'
  AND SQL_TEXT NOT LIKE '%V\$%'
  AND SQL_TEXT NOT LIKE '%DBA_%'
  AND SQL_TEXT NOT LIKE '%sys.dba_%'
  AND SQL_TEXT NOT LIKE '%sys.\$_%'
  AND SQL_TEXT NOT LIKE '%snap_id%'"

# 系统用户过滤 - 统一变量
OWNER_FILTER="AND OWNER NOT IN ${SYSTEM_USERS}"

# -----------------------------------------------------------------------------
# 颜色输出
# -----------------------------------------------------------------------------
init_colors() {
    if [ -z "$TERM" ] || [ "$TERM" = "dumb" ]; then
        RED="" GREEN="" YELLOW="" BLUE="" CYAN="" BOLD="" RESET="" MAGENTA=""
    else
        RED=$(printf '\033[0;31m')
        GREEN=$(printf '\033[0;32m')
        YELLOW=$(printf '\033[0;33m')
        BLUE=$(printf '\033[0;34m')
        CYAN=$(printf '\033[0;36m')
        MAGENTA=$(printf '\033[0;35m')
        BOLD=$(printf '\033[1m')
        RESET=$(printf '\033[0m')
    fi
}

print_msg() {
    local level="$1"
    local msg="$2"
    case "$level" in
        red)    echo "${RED}[ERROR]${RESET} $msg" ;;
        green)  echo "${GREEN}[OK]${RESET} $msg" ;;
        yellow) echo "${YELLOW}[WARN]${RESET} $msg" ;;
        blue)   echo "${BLUE}[INFO]${RESET} $msg" ;;
        cyan)   echo "${CYAN}[DONE]${RESET} $msg" ;;
        *)      echo "$msg" ;;
    esac
}

print_banner() {
    echo ""
    echo "${CYAN}╔══════════════════════════════════════════════════════════════════════════╗${RESET}"
    echo "${CYAN}║                  YashanDB 一键诊断工具 v2.3                              ║${RESET}"
    echo "${CYAN}║                                                                          ║${RESET}"
    echo "${CYAN}║  本工具将自动完成:                                                        ║${RESET}"
    echo "${CYAN}║    1. 连接数据库采集诊断数据                                             ║${RESET}"
    echo "${CYAN}║    2. SQL静态分析 (检测反模式)                                           ║${RESET}"
    echo "${CYAN}║    3. 生成完整诊断报告                                                   ║${RESET}"
    echo "${CYAN}║                                                                          ║${RESET}"
    echo "${CYAN}║  使用方式: 将生成的报告文件粘贴给 AI 进行深度诊断                          ║${RESET}"
    echo "${CYAN}╚══════════════════════════════════════════════════════════════════════════╝${RESET}"
    echo ""
}

# -----------------------------------------------------------------------------
# 检查依赖
# -----------------------------------------------------------------------------
check_dependencies() {
    local missing=""
    
    print_msg blue "检查依赖..."
    
    # 检查 yasql
    if ! command -v yasql >/dev/null 2>&1; then
        missing="${missing}yasql "
    fi
    
    # 检查脚本目录
    if [ ! -f "${SCRIPT_DIR}/sql_diagnostic.sh" ]; then
        missing="${missing}sql_diagnostic.sh "
    fi
    
    if [ ! -f "${SCRIPT_DIR}/trace_analyzer.sh" ]; then
        missing="${missing}trace_analyzer.sh "
    fi
    
    if [ -n "$missing" ]; then
        echo "${YELLOW}[WARNING]${RESET} 以下依赖未找到: $missing"
        echo ""
        echo "请确保:"
        echo "  1. yasql 已安装并可在 PATH 中访问"
        echo "  2. sql_diagnostic.sh 和 trace_analyzer.sh 与本脚本在同一目录"
        echo ""
        printf "${YELLOW}是否继续? (只生成模板，不执行数据库查询) [Y/n]: ${RESET}"
        read -r continue_anyway
        continue_anyway=${continue_anyway:-Y}
        if [ "$continue_anyway" != "Y" ] && [ "$continue_anyway" != "y" ]; then
            exit 1
        fi
        HAS_YASQL=0
    else
        HAS_YASQL=1
    fi
}

# -----------------------------------------------------------------------------
# 获取用户输入
# -----------------------------------------------------------------------------
get_connection_info() {
    echo "${BOLD}[1/5] 数据库连接信息${RESET}"
    echo "------------------------------------------------------------"
    
    printf "主机地址 (默认: localhost): "
    read -r HOST
    HOST=${HOST:-localhost}
    
    printf "端口号 (默认: 1688): "
    read -r PORT
    PORT=${PORT:-1688}
    
    printf "用户名: "
    read -r USER
    
    printf "密码: "
    read -r -s PASS
    echo ""
    
    test_connection
}

# -----------------------------------------------------------------------------
# 测试数据库连接
# -----------------------------------------------------------------------------
test_connection() {
    print_msg blue "测试数据库连接..."
    
    if [ "$HAS_YASQL" -eq 0 ]; then
        print_msg yellow "yasql 不可用，跳过连接测试"
        return 0
    fi
    
    local test_result
    local exit_code
    
    test_result=$(echo "SELECT VERSION FROM V\$INSTANCE;" | yasql "${USER}/${PASS}@${HOST}:${PORT}" 2>&1)
    exit_code=$?
    
    if [ $exit_code -eq 0 ] && echo "$test_result" | grep -q "VERSION"; then
        local version=$(echo "$test_result" | grep "VERSION" | head -1 | awk '{print $2}')
        print_msg green "连接成功! 版本: $version"
        return 0
    else
        print_msg red "连接失败!"
        echo ""
        echo "${RED}错误信息:${RESET}"
        echo "$test_result" | head -10
        echo ""
        echo "${YELLOW}请检查:${RESET}"
        echo "  1. 主机地址是否正确 ($HOST)"
        echo "  2. 端口号是否正确 ($PORT)"
        echo "  3. 用户名和密码是否正确"
        echo "  4. 数据库服务是否运行"
        echo ""
        printf "${RED}是否重试? [Y/n]: ${RESET}"
        read -r retry
        retry=${retry:-Y}
        if [ "$retry" = "Y" ] || [ "$retry" = "y" ]; then
            get_connection_info
        else
            exit 1
        fi
    fi
}

get_diagnostic_target() {
    echo "${BOLD}[2/5] 诊断目标${RESET}"
    echo "------------------------------------------------------------"
    echo "提供要诊断的 SQL_ID 或表名，可以更精准地分析问题"
    echo ""
    
    printf "SQL ID (可选，直接回车将自动采集 Top SQL): "
    read -r TARGET_SQL_ID
    
    printf "表名 (可选，直接回车跳过): "
    read -r TARGET_TABLE
    echo ""
}

get_trace_file() {
    echo "${BOLD}[3/5] Trace 文件 (可选)${RESET}"
    echo "------------------------------------------------------------"
    echo "如果有 10046/10053/AWR 报告文件，可以一并分析"
    echo ""
    
    printf "Trace/AWR 文件路径 (可选, 直接回车跳过): "
    read -r TRACE_FILE
    
    if [ -n "$TRACE_FILE" ] && [ ! -f "$TRACE_FILE" ]; then
        print_msg yellow "文件不存在: $TRACE_FILE，将跳过 Trace 分析"
        TRACE_FILE=""
    fi
    echo ""
}

select_diagnostic_level() {
    echo "${BOLD}[4/5] 诊断级别${RESET}"
    echo "------------------------------------------------------------"
    echo "${GREEN}1${RESET}) 快速诊断 (推荐) - Top SQL + 执行计划 + 统计信息"
    echo "${GREEN}2${RESET}) 完整诊断 - 包含等待事件 + 会话信息"
    echo "${GREEN}3${RESET}) 全选 - 包含 AWR 相关"
    echo ""
    
    printf "请选择 [1-3] (默认: 1): "
    read -r DIAG_LEVEL
    DIAG_LEVEL=${DIAG_LEVEL:-1}
    echo ""
}

confirm_and_run() {
    echo "${BOLD}[5/5] 确认信息${RESET}"
    echo "------------------------------------------------------------"
    echo "主机: ${YELLOW}$HOST:${PORT}${RESET}"
    echo "用户: ${YELLOW}$USER${RESET}"
    echo "诊断级别: ${YELLOW}$(case $DIAG_LEVEL in 1) echo "快速诊断";; 2) echo "完整诊断";; 3) echo "全选";; esac)${RESET}"
    [ -n "$TARGET_SQL_ID" ] && echo "目标SQL ID: ${YELLOW}$TARGET_SQL_ID${RESET}" || echo "目标SQL ID: ${YELLOW}(自动采集 Top SQL)${RESET}"
    [ -n "$TARGET_TABLE" ] && echo "目标表名: ${YELLOW}$TARGET_TABLE${RESET}"
    [ -n "$TRACE_FILE" ] && echo "Trace文件: ${YELLOW}$TRACE_FILE${RESET}"
    echo ""
    
    printf "${YELLOW}是否开始诊断? [Y/n]: ${RESET}"
    read -r CONFIRM
    CONFIRM=${CONFIRM:-Y}
    echo ""
}

# -----------------------------------------------------------------------------
# 创建输出目录
# -----------------------------------------------------------------------------
create_output_dir() {
    mkdir -p "$OUTPUT_DIR"
    print_msg blue "输出目录: $OUTPUT_DIR"
}

# -----------------------------------------------------------------------------
# 执行 SQL 查询
# -----------------------------------------------------------------------------
execute_query() {
    local sql="$1"
    local output_file="$2"
    
    if [ "$HAS_YASQL" -eq 0 ]; then
        echo "-- [离线模式] 需要手动执行以下SQL:" > "$output_file"
        echo "" >> "$output_file"
        echo "$sql" | sed 's/^/-- /' >> "$output_file"
        return 0
    fi
    
    echo "$sql" | yasql "${USER}/${PASS}@${HOST}:${PORT}" 2>/dev/null >> "$output_file" || {
        print_msg yellow "SQL执行失败，将生成模板"
        echo "-- [执行失败] 需要手动执行以下SQL:" > "$output_file"
        echo "" >> "$output_file"
        echo "$sql" | sed 's/^/-- /' >> "$output_file"
        return 1
    }
}

# -----------------------------------------------------------------------------
# 采集实例信息
# -----------------------------------------------------------------------------
collect_instance_info() {
    print_msg blue "采集实例信息..."
    
    {
        echo "================================================================================"
        echo "一、实例基本信息"
        echo "================================================================================"
        echo ""
    } > "${OUTPUT_DIR}/01_instance.txt"
    
    execute_query "SELECT INSTANCE_NAME, HOST_NAME, VERSION, STATUS, STARTUP_TIME FROM V\$INSTANCE;" \
        "${OUTPUT_DIR}/01_instance.txt"
}

# -----------------------------------------------------------------------------
# 采集 Top SQL (v2.3优化: 移除V$SQLAREA不支持的PHYSICAL_READS列)
# -----------------------------------------------------------------------------
collect_top_sql() {
    print_msg blue "采集 Top SQL..."
    
    SQL_LIMIT=$(get_sql_limit "$DIAG_LEVEL")
    
    {
        echo ""
        echo "================================================================================"
        echo "二、Top SQL 统计 (按多维度排序)"
        echo "================================================================================"
        echo ""
        echo "-- Top ${SQL_LIMIT} SQL，包含执行时间、逻辑读维度"
        echo ""
    } > "${OUTPUT_DIR}/02_top_sql.txt"
    
    # v2.3修复: V$SQLAREA 没有 PHYSICAL_READS 列，移除并简化查询
    execute_query "SELECT SQL_ID, SUBSTR(SQL_TEXT,1,80) SQL_TEXT,
       EXECUTIONS,
       BUFFER_GETS,
       ROWS_PROCESSED,
       ROUND(BUFFER_GETS/DECODE(EXECUTIONS,0,1,EXECUTIONS)) AS BG_PER_EXEC,
       ROUND(ELAPSED_TIME/1000000/DECODE(EXECUTIONS,0,1,EXECUTIONS),3) AS SEC_PER_EXEC,
       ROW_NUMBER() OVER (ORDER BY BUFFER_GETS DESC) AS RN_BY_BG,
       ROW_NUMBER() OVER (ORDER BY ELAPSED_TIME/DECODE(EXECUTIONS,0,1,EXECUTIONS) DESC) AS RN_BY_TIME
FROM V\$SQLAREA 
WHERE EXECUTIONS > 0
  ${SQL_FILTER}
ORDER BY BUFFER_GETS DESC 
FETCH FIRST ${SQL_LIMIT} ROWS ONLY;" \
        "${OUTPUT_DIR}/02_top_sql.txt"
    
    # 如果有指定 SQL ID，采集该 SQL 的详细信息
    if [ -n "$TARGET_SQL_ID" ]; then
        {
            echo ""
            echo "================================================================================"
            echo "目标 SQL 详情: $TARGET_SQL_ID"
            echo "================================================================================"
            echo ""
        } >> "${OUTPUT_DIR}/02_top_sql.txt"
        
        execute_query "SELECT SQL_ID, SQL_TEXT, EXECUTIONS, BUFFER_GETS, ROWS_PROCESSED,
       PARSE_CALLS, LOADS, INVALIDATIONS, DISK_READS, DIRECT_WRITES,
       ROUND(ELAPSED_TIME/1000000,2) AS ELAPSED_SEC
FROM V\$SQLAREA WHERE SQL_ID = '$TARGET_SQL_ID';" \
            "${OUTPUT_DIR}/02_top_sql.txt"
    fi
}

# -----------------------------------------------------------------------------
# 采集执行计划 (v2.2优化: 修复FETCH FIRST bug)
# -----------------------------------------------------------------------------
collect_execution_plan() {
    print_msg blue "采集执行计划..."
    
    {
        echo ""
        echo "================================================================================"
        echo "三、执行计划"
        echo "================================================================================"
        echo ""
    } > "${OUTPUT_DIR}/03_execution_plan.txt"
    
    if [ -n "$TARGET_SQL_ID" ]; then
        # 采集指定 SQL 的执行计划
        echo "-- 目标 SQL: $TARGET_SQL_ID" >> "${OUTPUT_DIR}/03_execution_plan.txt"
        echo "" >> "${OUTPUT_DIR}/03_execution_plan.txt"
        execute_query "SELECT ID, PARENT_ID, OPERATION, OPTIONS, OBJECT_NAME, OBJECT_TYPE,
       COST, CARDINALITY, BYTES, CPU_COST, IO_COST
FROM V\$SQL_PLAN WHERE SQL_ID = '$TARGET_SQL_ID';" \
            "${OUTPUT_DIR}/03_execution_plan.txt"
    else
        # 自动采集 Top SQL 的执行计划 (v2.2修复: 使用CTE获取完整计划)
        PLAN_LIMIT=$(get_plan_limit "$DIAG_LEVEL")
        
        echo "-- 自动采集 Top ${PLAN_LIMIT} SQL 的执行计划" >> "${OUTPUT_DIR}/03_execution_plan.txt"
        echo "" >> "${OUTPUT_DIR}/03_execution_plan.txt"
        
        # v2.2优化: 先获取Top N SQL_ID，再获取完整执行计划
        execute_query "WITH TopSQL AS (
  SELECT SQL_ID FROM V\$SQLAREA 
  WHERE EXECUTIONS > 0
    AND BUFFER_GETS > 0
    ${SQL_FILTER}
  ORDER BY BUFFER_GETS DESC 
  FETCH FIRST $PLAN_LIMIT ROWS ONLY
)
SELECT P.SQL_ID, P.ID, P.PARENT_ID, P.OPERATION, P.OPTIONS, P.OBJECT_NAME, P.COST,
       P.CARDINALITY, P.BYTES
FROM V\$SQL_PLAN P 
JOIN TopSQL T ON P.SQL_ID = T.SQL_ID
ORDER BY T.SQL_ID, P.ID;" \
            "${OUTPUT_DIR}/03_execution_plan.txt"
    fi
}

# -----------------------------------------------------------------------------
# 采集统计信息 (v2.2优化: 统一使用OWNER_FILTER)
# -----------------------------------------------------------------------------
collect_statistics() {
    print_msg blue "采集统计信息..."
    
    {
        echo ""
        echo "================================================================================"
        echo "四、表和索引统计信息"
        echo "================================================================================"
        echo ""
    } > "${OUTPUT_DIR}/04_statistics.txt"
    
    if [ -n "$TARGET_TABLE" ]; then
        echo "-- 目标表: $TARGET_TABLE" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "" >> "${OUTPUT_DIR}/04_statistics.txt"
        
        # 表统计
        echo "-- =============================================" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "-- 表统计" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "-- =============================================" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "" >> "${OUTPUT_DIR}/04_statistics.txt"
        execute_query "SELECT OWNER, TABLE_NAME, NUM_ROWS, BLOCKS, SAMPLE_SIZE, LAST_ANALYZED, STALE_STATS
FROM DBA_TAB_STATISTICS 
WHERE TABLE_NAME = '$TARGET_TABLE'
  ${OWNER_FILTER};" \
            "${OUTPUT_DIR}/04_statistics.txt"
        
        echo "" >> "${OUTPUT_DIR}/04_statistics.txt"
        # 列统计
        echo "-- =============================================" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "-- 列统计" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "-- =============================================" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "" >> "${OUTPUT_DIR}/04_statistics.txt"
        execute_query "SELECT OWNER, TABLE_NAME, COLUMN_NAME, NUM_DISTINCT, DENSITY, NUM_NULLS, HISTOGRAM
FROM DBA_TAB_COL_STATISTICS 
WHERE TABLE_NAME = '$TARGET_TABLE'
  ${OWNER_FILTER};" \
            "${OUTPUT_DIR}/04_statistics.txt"
        
        echo "" >> "${OUTPUT_DIR}/04_statistics.txt"
        # 索引信息
        echo "-- =============================================" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "-- 索引信息" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "-- =============================================" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "" >> "${OUTPUT_DIR}/04_statistics.txt"
        execute_query "SELECT INDEX_OWNER, INDEX_NAME, TABLE_NAME, COLUMN_NAME, COLUMN_POSITION
FROM DBA_IND_COLUMNS 
WHERE TABLE_NAME = '$TARGET_TABLE'
  AND INDEX_OWNER NOT IN ${SYSTEM_USERS}
ORDER BY INDEX_NAME, COLUMN_POSITION;" \
            "${OUTPUT_DIR}/04_statistics.txt"
    else
        echo "-- =============================================" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "-- 所有表统计概览 (排除系统用户)" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "-- =============================================" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "" >> "${OUTPUT_DIR}/04_statistics.txt"
        execute_query "SELECT OWNER, TABLE_NAME, NUM_ROWS, BLOCKS, LAST_ANALYZED, STALE_STATS
FROM DBA_TAB_STATISTICS 
WHERE PARTITION_NAME IS NULL
  ${OWNER_FILTER}
ORDER BY NUM_ROWS DESC FETCH FIRST 30 ROWS ONLY;" \
            "${OUTPUT_DIR}/04_statistics.txt"
        
        echo "" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "-- =============================================" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "-- 陈旧统计信息 (建议重新采集)" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "-- =============================================" >> "${OUTPUT_DIR}/04_statistics.txt"
        echo "" >> "${OUTPUT_DIR}/04_statistics.txt"
        execute_query "SELECT OWNER, TABLE_NAME, NUM_ROWS, LAST_ANALYZED
FROM DBA_TAB_STATISTICS
WHERE (LAST_ANALYZED IS NULL OR LAST_ANALYZED < SYSDATE - 7 OR STALE_STATS = 'YES')
  AND PARTITION_NAME IS NULL
  ${OWNER_FILTER}
ORDER BY LAST_ANALYZED;" \
            "${OUTPUT_DIR}/04_statistics.txt"
    fi
}

# -----------------------------------------------------------------------------
# 采集等待事件
# -----------------------------------------------------------------------------
collect_wait_events() {
    print_msg blue "采集等待事件..."
    
    {
        echo ""
        echo "================================================================================"
        echo "五、等待事件分析"
        echo "================================================================================"
        echo ""
        echo "-- Top 等待事件"
        echo ""
    } > "${OUTPUT_DIR}/05_wait_events.txt"
    
    # 基础等待事件 - 所有级别都采集
    execute_query "SELECT EVENT, WAIT_CLASS, TOTAL_WAITS, TIME_WAITED,
       ROUND(TIME_WAITED/1000000,2) AS TIME_SEC,
       ROUND(TIME_WAITED/TOTAL_WAITS/1000,2) AS AVG_WAIT_MS
FROM V\$SYSTEM_EVENT WHERE TOTAL_WAITS > 0
ORDER BY TIME_WAITED DESC FETCH FIRST 15 ROWS ONLY;" \
        "${OUTPUT_DIR}/05_wait_events.txt"
    
    # VM Buffer等待事件 - YashanDB特有 (所有级别都采集)
    {
        echo ""
        echo "-- VM Buffer 等待 (排序/Hash溢出检测 - YashanDB特有)"
        echo ""
    } >> "${OUTPUT_DIR}/05_wait_events.txt"
    
    execute_query "SELECT EVENT, TOTAL_WAITS, TIME_WAITED,
       ROUND(TIME_WAITED/1000000,2) AS TIME_SEC
FROM V\$SYSTEM_EVENT
WHERE EVENT IN ('vm buffer busy', 'sorting vm buffer', 'hash vm buffer', 
                'vm buffer flush', 'vm buffer get')
ORDER BY TIME_WAITED DESC;" \
        "${OUTPUT_DIR}/05_wait_events.txt"
    
    # 以下仅在完整诊断/全选时采集
    if [ "$DIAG_LEVEL" -lt 2 ]; then
        return
    fi
    
    {
        echo ""
        echo "-- 当前活动会话"
        echo ""
    } >> "${OUTPUT_DIR}/05_wait_events.txt"
    
    execute_query "SELECT SID, SERIAL#, USERNAME, STATUS, SQL_ID,
       WAIT_EVENT, MACHINE
FROM V\$SESSION
WHERE STATUS = 'ACTIVE' AND TYPE != 'BACKGROUND';" \
        "${OUTPUT_DIR}/05_wait_events.txt"
    
    # v2.2优化: 正确的阻塞检测逻辑
    {
        echo ""
        echo "-- 阻塞会话 (REQUEST > 0 是等待者, LMODE > 0 是持有者)"
        echo ""
    } >> "${OUTPUT_DIR}/05_wait_events.txt"
    
    execute_query "SELECT 
    WAITER.SID AS WAITING_SID,
    WAITER.USERNAME AS WAITING_USER,
    HOLDER.SID AS HOLDING_SID,
    HOLDER.USERNAME AS HOLDING_USER,
    WAITER.TYPE, WAITER.ID1, WAITER.ID2
FROM V\$LOCK WAITER
JOIN V\$LOCK HOLDER ON WAITER.ID1 = HOLDER.ID1 AND WAITER.ID2 = HOLDER.ID2
WHERE WAITER.REQUEST > 0 AND HOLDER.LMODE > 0
  AND WAITER.SID != HOLDER.SID;" \
        "${OUTPUT_DIR}/05_wait_events.txt"
}

# -----------------------------------------------------------------------------
# 采集内存统计
# -----------------------------------------------------------------------------
collect_memory_stats() {
    print_msg blue "采集内存统计..."
    
    {
        echo ""
        echo "================================================================================"
        echo "六、内存统计 (YashanDB SGA)"
        echo "================================================================================"
        echo ""
        echo "-- SGA 内存配置"
        echo ""
    } > "${OUTPUT_DIR}/06_memory.txt"
    
    # SGA内存信息
    {
        echo "-- SGA 组件配置"
        echo ""
    } >> "${OUTPUT_DIR}/06_memory.txt"
    
    execute_query "SELECT NAME, 
       CASE WHEN NAME = 'data buffer' THEN ROUND(SIZE/1024/1024, 0) || ' MB' 
            WHEN NAME = 'share pool' THEN ROUND(SIZE/1024/1024, 0) || ' MB'
            WHEN SIZE > 1073741824 THEN ROUND(SIZE/1024/1024/1024, 2) || ' GB'
            ELSE ROUND(SIZE/1024/1024, 0) || ' MB' END AS SIZE
FROM V\$SGA;" \
        "${OUTPUT_DIR}/06_memory.txt"
    
    {
        echo ""
        echo "-- Buffer Cache 命中率"
        echo ""
    } >> "${OUTPUT_DIR}/06_memory.txt"
    
    execute_query "SELECT NAME,
       DB_BLOCK_GETS,
       CONSISTENT_GETS,
       PHYSICAL_READS,
       PHYSICAL_WRITES,
       ROUND((1 - PHYSICAL_READS / DECODE(DB_BLOCK_GETS + CONSISTENT_GETS, 0, 1, DB_BLOCK_GETS + CONSISTENT_GETS)) * 100, 2) AS HIT_RATIO_PCT
FROM V\$BUFFER_POOL_STATISTICS;" \
        "${OUTPUT_DIR}/06_memory.txt"
    
    # 以下仅在完整诊断/全选时采集
    if [ "$DIAG_LEVEL" -lt 2 ]; then
        return
    fi
    
    {
        echo ""
        echo "-- 共享池统计"
        echo ""
    } >> "${OUTPUT_DIR}/06_memory.txt"
    
    execute_query "SELECT NAME, SIZE, MEMORY_INIT_TYPE, MEMORY_MANAGE_TYPE
FROM V\$SHARE_POOL 
WHERE NAME IN ('SQL POOL', 'DICTIONARY CACHE POOL', 'FREE POOL', 'RECOVERY BUDDY POOL');" \
        "${OUTPUT_DIR}/06_memory.txt"
    
    {
        echo ""
        echo "-- 全局内存池汇总"
        echo ""
    } >> "${OUTPUT_DIR}/06_memory.txt"
    
    execute_query "SELECT NAME, 
       ROUND(TOTAL_SIZE/1024/1024, 2) AS TOTAL_MB,
       ROUND(USED_SIZE/1024/1024, 2) AS USED_MB,
       ROUND(FREE_SIZE/1024/1024, 2) AS FREE_MB
FROM V\$GLOBAL_MPOOL 
WHERE NAME LIKE '%pool%' OR NAME LIKE '%POOL%';" \
        "${OUTPUT_DIR}/06_memory.txt"
    
    {
        echo ""
        echo "-- 高排序 SQL (可能存在排序溢出)"
        echo ""
    } >> "${OUTPUT_DIR}/06_memory.txt"
    
    execute_query "SELECT SQL_ID, SUBSTR(SQL_TEXT,1,80) AS SQL_TEXT,
       SORTS,
       ROUND(ELAPSED_TIME/1000000, 2) AS ELAPSED_SEC,
       ROUND(BUFFER_GETS/DECODE(EXECUTIONS,0,1,EXECUTIONS)) AS BG_PER_EXEC
FROM V\$SQL
WHERE SORTS > 0
  ${SQL_FILTER}
ORDER BY SORTS DESC FETCH FIRST 10 ROWS ONLY;" \
        "${OUTPUT_DIR}/06_memory.txt"
}

# -----------------------------------------------------------------------------
# 采集解析统计
# -----------------------------------------------------------------------------
collect_parse_stats() {
    print_msg blue "采集解析统计..."
    
    {
        echo ""
        echo "================================================================================"
        echo "七、解析统计 (硬解析检测)"
        echo "================================================================================"
        echo ""
        echo "-- 高硬解析比例 SQL (PARSE_RATIO接近1.0表示硬解析)"
        echo ""
    } > "${OUTPUT_DIR}/07_parse.txt"
    
    execute_query "SELECT SQL_ID, SUBSTR(SQL_TEXT,1,80) AS SQL_TEXT,
       EXECUTIONS, 
       PARSE_CALLS, 
       LOADS,
       ROUND(PARSE_CALLS/DECODE(EXECUTIONS,0,1,EXECUTIONS), 2) AS PARSE_RATIO,
       ROUND(BUFFER_GETS/DECODE(EXECUTIONS,0,1,EXECUTIONS)) AS BG_PER_EXEC
FROM V\$SQLAREA
WHERE EXECUTIONS > 100
  ${SQL_FILTER}
ORDER BY PARSE_RATIO DESC FETCH FIRST 20 ROWS ONLY;" \
        "${OUTPUT_DIR}/07_parse.txt"
    
    # 仅在完整诊断且指定SQL_ID时采集
    if [ "$DIAG_LEVEL" -lt 2 ] || [ -z "$TARGET_SQL_ID" ]; then
        return
    fi
    
    {
        echo ""
        echo "-- 绑定变量使用情况 (目标SQL: $TARGET_SQL_ID)"
        echo ""
    } >> "${OUTPUT_DIR}/07_parse.txt"
    
    execute_query "SELECT SQL_ID, NAME, POSITION, DATATYPE_STRING, VALUE_STRING, LAST_CAPTURED
FROM V\$SQL_BIND_CAPTURE
WHERE SQL_ID = '$TARGET_SQL_ID';" \
        "${OUTPUT_DIR}/07_parse.txt"
}

# -----------------------------------------------------------------------------
# 采集 AWR 相关 (仅全选级别)
# -----------------------------------------------------------------------------
collect_awr() {
    if [ "$DIAG_LEVEL" -lt 3 ]; then
        return
    fi
    
    print_msg blue "采集 AWR 信息..."
    
    {
        echo ""
        echo "================================================================================"
        echo "八、AWR 报告采集指南"
        echo "================================================================================"
        echo ""
        echo "-- 要生成 AWR 报告，请在 yasql 中执行:"
        echo "-- @?/rdbms/admin/awrrpt.sql"
        echo ""
        echo "-- 或使用以下SQL获取历史SQL统计:"
        echo ""
    } > "${OUTPUT_DIR}/08_awr.txt"
    
    if [ -n "$TARGET_SQL_ID" ]; then
        execute_query "SELECT SNAP_ID, BEGIN_INTERVAL_TIME, END_INTERVAL_TIME,
       EXECUTIONS, BUFFER_GETS, ROWS_PROCESSED, ELAPSED_TIME/1000000 AS ELAPSED_SEC
FROM DBA_HIST_SQLSTAT WHERE SQL_ID = '$TARGET_SQL_ID'
ORDER BY SNAP_ID DESC FETCH FIRST 20 ROWS ONLY;" \
            "${OUTPUT_DIR}/08_awr.txt"
    fi
}

# -----------------------------------------------------------------------------
# SQL 静态分析提示
# -----------------------------------------------------------------------------
generate_sql_analysis_guide() {
    {
        echo ""
        echo "================================================================================"
        echo "九、SQL 静态分析"
        echo "================================================================================"
        echo ""
        echo "-- 本脚本自动完成数据库数据采集。"
        echo "-- SQL 静态分析（反模式检测）请使用 sql_diagnostic.sh 工具："
        echo ""
        echo "用法："
        echo "  # 分析单条SQL"
        echo "  ./sql_diagnostic.sh -s \"SELECT * FROM orders WHERE id NOT IN (SELECT id FROM items)\""
        echo ""
        echo "  # 分析文件中的所有SQL"
        echo "  ./sql_diagnostic.sh -f queries.sql"
        echo ""
        echo "  # 交互模式"
        echo "  ./sql_diagnostic.sh"
        echo ""
    } > "${OUTPUT_DIR}/09_sql_analysis.txt"
}

# -----------------------------------------------------------------------------
# Trace 文件分析
# -----------------------------------------------------------------------------
analyze_trace_file() {
    if [ -z "$TRACE_FILE" ]; then
        return
    fi
    
    print_msg blue "执行 Trace 文件分析..."
    
    {
        echo ""
        echo "================================================================================"
        echo "十、Trace 文件分析报告"
        echo "================================================================================"
        echo ""
        echo "-- 分析文件: $TRACE_FILE"
        echo ""
    } > "${OUTPUT_DIR}/10_trace_analysis.txt"
    
    if [ -f "${SCRIPT_DIR}/trace_analyzer.sh" ]; then
        "${SCRIPT_DIR}/trace_analyzer.sh" -i "$TRACE_FILE" >> "${OUTPUT_DIR}/10_trace_analysis.txt" 2>&1 || true
    else
        echo "[WARNING] trace_analyzer.sh 未找到，跳过Trace分析" >> "${OUTPUT_DIR}/10_trace_analysis.txt"
    fi
}

# -----------------------------------------------------------------------------
# 生成综合报告
# -----------------------------------------------------------------------------
generate_summary_report() {
    print_msg blue "生成综合报告..."
    
    SQL_LIMIT=$(get_sql_limit "$DIAG_LEVEL")
    
    {
        echo "================================================================================"
        echo "                      YashanDB 诊断报告"
        echo "================================================================================"
        echo ""
        echo "生成时间: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "诊断级别: $(get_diag_level_desc "$DIAG_LEVEL")"
        echo "主机信息: ${HOST}:${PORT}"
        echo "用户账号: ${USER}"
        [ -n "$TARGET_SQL_ID" ] && echo "目标SQL ID: $TARGET_SQL_ID" || echo "目标SQL ID: (自动采集 Top ${SQL_LIMIT} SQL)"
        [ -n "$TARGET_TABLE" ] && echo "目标表名: $TARGET_TABLE"
        [ -n "$TRACE_FILE" ] && echo "Trace文件: $TRACE_FILE"
        echo ""
        echo "================================================================================"
        echo "报告内容"
        echo "================================================================================"
        echo ""
        echo "一、实例基本信息            --> 01_instance.txt"
        echo "二、Top SQL 列表            --> 02_top_sql.txt"
        echo "三、执行计划                --> 03_execution_plan.txt"
        echo "四、表和索引统计            --> 04_statistics.txt"
        echo "五、等待事件分析            --> 05_wait_events.txt"
        echo "六、内存统计                --> 06_memory.txt"
        echo "七、解析统计                --> 07_parse.txt"
        if [ "$DIAG_LEVEL" -ge 3 ]; then
            echo "八、AWR 相关                --> 08_awr.txt"
        fi
        echo "九、SQL 静态分析指南         --> 09_sql_analysis.txt"
        echo "十、Trace 分析报告          --> 10_trace_analysis.txt"
        echo ""
        echo "================================================================================"
        echo "开始详细报告"
        echo "================================================================================"
    } > "${OUTPUT_DIR}/diagnostic_report.txt"
    
    # 按固定顺序合并所有报告
    for file in \
        "${OUTPUT_DIR}/01_instance.txt" \
        "${OUTPUT_DIR}/02_top_sql.txt" \
        "${OUTPUT_DIR}/03_execution_plan.txt" \
        "${OUTPUT_DIR}/04_statistics.txt" \
        "${OUTPUT_DIR}/05_wait_events.txt" \
        "${OUTPUT_DIR}/06_memory.txt" \
        "${OUTPUT_DIR}/07_parse.txt" \
        "${OUTPUT_DIR}/08_awr.txt" \
        "${OUTPUT_DIR}/09_sql_analysis.txt" \
        "${OUTPUT_DIR}/10_trace_analysis.txt"; do
        if [ -f "$file" ]; then
            cat "$file" >> "${OUTPUT_DIR}/diagnostic_report.txt"
        fi
    done
    
    # 添加结尾
    {
        echo ""
        echo "================================================================================"
        echo "                           使用说明"
        echo "================================================================================"
        echo ""
        echo "1. 本报告包含从 YashanDB 采集的诊断数据"
        echo "2. 请将上述内容完整复制粘贴给 AI"
        echo "3. AI 将基于 YashanDB SQL 诊断技能进行深度分析"
        echo ""
        echo "连接命令参考:"
        echo "  yasql ${USER}@${HOST}:${PORT}"
        echo ""
        echo "================================================================================"
        echo "                     报告生成完成"
        echo "================================================================================"
    } >> "${OUTPUT_DIR}/diagnostic_report.txt"
}

# -----------------------------------------------------------------------------
# 显示结果
# -----------------------------------------------------------------------------
show_result() {
    echo ""
    echo "${GREEN}═══════════════════════════════════════════════════════════════════════════${RESET}"
    echo "${GREEN}                         诊断完成!${RESET}"
    echo "${GREEN}═══════════════════════════════════════════════════════════════════════════${RESET}"
    echo ""
    echo "输出目录: ${BOLD}${YELLOW}${OUTPUT_DIR}${RESET}"
    echo ""
    echo "${BOLD}生成的文件 (共10章):${RESET}"
    echo "  一、实例基本信息          --> 01_instance.txt"
    echo "  二、Top SQL 列表          --> 02_top_sql.txt"
    echo "  三、执行计划              --> 03_execution_plan.txt"
    echo "  四、表和索引统计          --> 04_statistics.txt"
    echo "  五、等待事件分析          --> 05_wait_events.txt"
    echo "  六、内存统计              --> 06_memory.txt"
    echo "  七、解析统计              --> 07_parse.txt"
    if [ "$DIAG_LEVEL" -ge 3 ]; then
        echo "  八、AWR 相关              --> 08_awr.txt"
    fi
    echo "  九、SQL 静态分析指南      --> 09_sql_analysis.txt"
    if [ -n "$TRACE_FILE" ]; then
        echo "  十、Trace 分析报告        --> 10_trace_analysis.txt"
    fi
    echo ""
    echo "${BOLD}综合报告:${RESET} diagnostic_report.txt (推荐直接给 AI 看这个)"
    echo ""
    
    printf "是否打开报告文件? [Y/n]: "
    read -r OPEN_FILE
    OPEN_FILE=${OPEN_FILE:-Y}
    
    if [ "$OPEN_FILE" = "Y" ] || [ "$OPEN_FILE" = "y" ]; then
        case "$(uname -s)" in
            CYGWIN*|MINGW*|MSYS*) start "${OUTPUT_DIR}/diagnostic_report.txt" ;;
            Darwin) open "${OUTPUT_DIR}/diagnostic_report.txt" ;;
            Linux) xdg-open "${OUTPUT_DIR}/diagnostic_report.txt" 2>/dev/null ;;
            *) echo "请手动打开: ${OUTPUT_DIR}/diagnostic_report.txt" ;;
        esac
    fi
    
    echo ""
    echo "${BOLD}${CYAN}下一步: 将 ${OUTPUT_DIR}/diagnostic_report.txt 的内容粘贴给 AI 进行诊断${RESET}"
    echo ""
}

# -----------------------------------------------------------------------------
# 主函数
# -----------------------------------------------------------------------------
main() {
    init_colors
    print_banner
    
    check_dependencies
    get_connection_info
    get_diagnostic_target
    get_trace_file
    select_diagnostic_level
    confirm_and_run
    
    if [ "$CONFIRM" != "Y" ] && [ "$CONFIRM" != "y" ]; then
        print_msg yellow "已取消诊断"
        exit 0
    fi
    
    create_output_dir
    
    # 按照诊断流程顺序采集
    collect_instance_info      # 1. 实例基本信息
    collect_top_sql            # 2. Top SQL列表
    collect_execution_plan     # 3. 执行计划
    collect_statistics         # 4. 统计信息
    collect_wait_events        # 5. 等待事件
    collect_memory_stats       # 6. 内存统计
    collect_parse_stats        # 7. 解析统计
    
    if [ "$DIAG_LEVEL" -ge 3 ]; then
        collect_awr            # 8. AWR (仅全选)
    fi
    
    generate_sql_analysis_guide  # 9. SQL静态分析指南
    analyze_trace_file          # 10. Trace分析
    
    generate_summary_report
    
    show_result
}

# -----------------------------------------------------------------------------
# 执行
# -----------------------------------------------------------------------------
main "$@"
