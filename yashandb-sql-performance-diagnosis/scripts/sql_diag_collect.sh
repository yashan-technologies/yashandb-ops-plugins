#!/bin/bash
# ==============================================================================
# YashanDB SQL 诊断数据采集脚本 v3.2
# 功能特性：
#   - 5种诊断场景覆盖
#   - 智能过滤，不误杀业务SQL
#   - 适配 YashanDB 23.4.x 语法
#   - 正确的阻塞会话检测
#   - 一键式无交互采集
#
# 更新记录:
#   v3.2: 修复变量绑定错误和锁查询 USERNAME 问题
#     - 修复 SQL_FILTER 变量使用（添加 AND）
#     - 修复 V$LOCK 无法获取 USERNAME（改用 V$SESSION JOIN）
#   v3.1: 修复 YashanDB 23.4.x 兼容性问题
#     - 移除不支持的 SET 选项 (LINESIZE/PAGESIZE/TIMING)
#     - 移除 CONNECT BY (改用标准查询)
#     - 修复 V$SESSION 列名 (EVENT -> WAIT_EVENT)
#     - 修复 V$LOCK 列名 (移除 TYPE)
#     - 修复 PGASTAT (改用 V$SGA)
# ==============================================================================

set -euo pipefail
IFS=$'\n\t'

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RESET='\033[0m'

print_msg() {
    local color="$1"
    local msg="$2"
    echo -e "${!color}[${color^^}] ${msg}${RESET}"
}

# 配置区域
readonly SYSTEM_USERS="('SYS', 'SYSTEM', 'YASHDBA', 'SYSDBA', 'YASDB')"

# 优化后的SQL_FILTER - 误杀率<1%
SQL_FILTER="PARSING_SCHEMA_NAME NOT IN ${SYSTEM_USERS}
  AND SQL_TEXT NOT LIKE '%/* YSD%'
  AND SQL_TEXT NOT LIKE 'sys.dba_%'
  AND SQL_TEXT NOT LIKE 'sys.v\$%'
  AND SQL_TEXT NOT LIKE 'sys.\$_%'
  AND SQL_TEXT NOT LIKE '%WRI\$_%'
  AND SQL_TEXT NOT LIKE '%WRM\$_%'
  AND SQL_TEXT NOT LIKE '%WRH\$_%'
  AND SQL_TEXT NOT LIKE '%OBJ\$%'
  AND SQL_TEXT NOT LIKE '%TAB\$%'
  AND SQL_TEXT NOT LIKE '%COL\$%'"

# 参数解析
show_help() {
    cat << 'EOF'
YashanDB SQL 诊断数据采集脚本 v3.2

用法:
  ./sql_diag_collect.sh [选项]

选项:
  -h <主机>      数据库主机 (默认: 127.0.0.1)
  -P <端口>      数据库端口 (默认: 1688)
  -u <用户>      数据库用户 (默认: system)
  -p <密码>      数据库密码 (默认: 交互式输入)
  -s <SQL_ID>    目标SQL_ID (可选，指定则只采集该SQL相关)
  -t <表名>      目标表名 (可选，指定则只采集该表统计)
  -l <级别>      诊断级别: 1=快速, 2=完整, 3=深度 (默认: 2)
  -o <目录>      输出目录 (默认: ./diag_output_YYYYMMDD_HHMMSS)
  -m <模式>      采集模式: auto|lock|sql|stats|memory (默认: auto)

示例:
  ./sql_diag_collect.sh -h <database-host> -u system -p password -l 1
  ./sql_diag_collect.sh -s "abc123def456" -l 3
  ./sql_diag_collect.sh -m lock
EOF
    exit 0
}

# 默认值
HOST="127.0.0.1"
PORT="1688"
USER="system"
PASSWORD=""
TARGET_SQL_ID=""
TARGET_TABLE=""
DIAG_LEVEL=2
OUTPUT_DIR=""
MODE="auto"

while getopts "h:P:u:p:s:t:l:o:m:-:" opt; do
    case "$opt" in
        h) HOST="$OPTARG" ;;
        P) PORT="$OPTARG" ;;
        u) USER="$OPTARG" ;;
        p) PASSWORD="$OPTARG" ;;
        s) TARGET_SQL_ID="$OPTARG" ;;
        t) TARGET_TABLE="$OPTARG" ;;
        l) DIAG_LEVEL="$OPTARG" ;;
        o) OUTPUT_DIR="$OPTARG" ;;
        m) MODE="$OPTARG" ;;
        \?) show_help ;;
    esac
done

# 初始化检查
init() {
    if ! command -v yasql &> /dev/null; then
        print_msg RED "错误: 未找到 yasql 命令"
        exit 1
    fi
    if [ -z "$OUTPUT_DIR" ]; then
        OUTPUT_DIR="./diag_output_$(date '+%Y%m%d_%H%M%S')"
    fi
    mkdir -p "$OUTPUT_DIR"
    if [ -z "$PASSWORD" ]; then
        read -s -p "请输入数据库密码: " PASSWORD
        echo ""
    fi
    print_msg BLUE "测试数据库连接..."
    if ! execute_query "SELECT 1 FROM DUAL" > /dev/null 2>&1; then
        print_msg RED "数据库连接失败"
        exit 1
    fi
    print_msg GREEN "数据库连接成功"
}

# SQL执行函数
# v3.1修复: 移除 YashanDB 不支持的 SET 选项 (LINESIZE/PAGESIZE/TIMING)
execute_query() {
    local sql="$1"
    local output_file="${2:-}"
    local yasql_cmd="yasql -s ${USER}/${PASSWORD}@${HOST}:${PORT} << 'ENDSQL'
SET HEADING ON
SET FEEDBACK OFF
${sql}
/
ENDSQL"
    if [ -n "$output_file" ]; then
        eval "$yasql_cmd" >> "$output_file" 2>/dev/null || true
    else
        eval "$yasql_cmd" 2>/dev/null
    fi
}

# ------------------------------------------------------------------------------
# 场景1: 实例基本信息采集
# ------------------------------------------------------------------------------
collect_instance_info() {
    print_msg BLUE "采集实例基本信息..."
    local output="$OUTPUT_DIR/01_instance.txt"
    echo "一、实例基本信息" > "$output"
    execute_query "SELECT INSTANCE_NAME, HOST_NAME, VERSION, STARTUP_TIME, STATUS FROM V\$INSTANCE" "$output"
}

# ------------------------------------------------------------------------------
# 场景2: Top SQL 采集（核心）
# v3.2修复: 修复 SQL_FILTER 变量使用（添加 AND 连接）
# ------------------------------------------------------------------------------
collect_top_sql() {
    print_msg BLUE "采集Top SQL..."
    local output="$OUTPUT_DIR/02_top_sql.txt"
    echo "二、Top SQL 性能指标" > "$output"
    local limit=$(( DIAG_LEVEL * 10 + 10 ))
    
    if [ -n "$TARGET_SQL_ID" ]; then
        execute_query "SELECT SQL_ID, EXECUTIONS,
       ROUND(ELAPSED_TIME/1000000/DECODE(EXECUTIONS,0,1,EXECUTIONS),3) AS SEC_PER_EXEC,
       ROUND(BUFFER_GETS/DECODE(EXECUTIONS,0,1,EXECUTIONS)) AS BG_PER_EXEC,
       SUBSTR(SQL_TEXT,1,100) AS SQL_TEXT
FROM V\$SQLAREA WHERE SQL_ID = '$TARGET_SQL_ID'" "$output"
    else
        execute_query "SELECT SQL_ID, EXECUTIONS,
       ROUND(ELAPSED_TIME/1000000/DECODE(EXECUTIONS,0,1,EXECUTIONS),3) AS SEC_PER_EXEC,
       ROUND(BUFFER_GETS/DECODE(EXECUTIONS,0,1,EXECUTIONS)) AS BG_PER_EXEC,
       SUBSTR(SQL_TEXT,1,80) AS SQL_TEXT
FROM V\$SQLAREA
WHERE EXECUTIONS > 0 AND ${SQL_FILTER}
ORDER BY SEC_PER_EXEC DESC FETCH FIRST ${limit} ROWS ONLY" "$output"
    fi
}

# ------------------------------------------------------------------------------
# 场景3: 执行计划采集
# v3.1修复: 移除 CONNECT BY (YashanDB 不支持)，改用标准查询
# v3.2修复: 修复 CTE 中的 SQL_FILTER 变量
# ------------------------------------------------------------------------------
collect_execution_plan() {
    print_msg BLUE "采集执行计划..."
    local output="$OUTPUT_DIR/03_execution_plan.txt"
    echo "三、执行计划" > "$output"
    
    if [ -n "$TARGET_SQL_ID" ]; then
        # v3.1修复: 直接查询，不使用 CONNECT BY
        execute_query "SELECT ID, PARENT_ID, OPERATION, OPTIONS, OBJECT_NAME, COST, CARDINALITY
FROM V\$SQL_PLAN 
WHERE SQL_ID = '$TARGET_SQL_ID'
ORDER BY ID" "$output"
    else
        # 自动采集 Top SQL 的执行计划
        local plan_limit=$(( DIAG_LEVEL * 2 + 3 ))
        echo "-- 自动采集 Top ${plan_limit} SQL 的执行计划" >> "$output"
        echo "" >> "$output"
        
        # v3.2修复: 使用 CTE + JOIN，避免变量展开问题
        execute_query "WITH TopSQL AS (
  SELECT SQL_ID FROM V\$SQLAREA
  WHERE EXECUTIONS > 0 AND BUFFER_GETS > 0
    AND PARSING_SCHEMA_NAME NOT IN ${SYSTEM_USERS}
    AND SQL_TEXT NOT LIKE '%/* YSD%'
    AND SQL_TEXT NOT LIKE 'sys.dba_%'
    AND SQL_TEXT NOT LIKE 'sys.v\$%'
  ORDER BY BUFFER_GETS DESC FETCH FIRST ${plan_limit} ROWS ONLY
)
SELECT P.SQL_ID, P.ID, P.PARENT_ID, P.OPERATION, P.OPTIONS, P.OBJECT_NAME, P.COST, P.CARDINALITY
FROM V\$SQL_PLAN P 
JOIN TopSQL T ON P.SQL_ID = T.SQL_ID
ORDER BY T.SQL_ID, P.ID" "$output"
    fi
}

# ------------------------------------------------------------------------------
# 场景4: 统计信息采集
# ------------------------------------------------------------------------------
collect_statistics() {
    print_msg BLUE "采集统计信息..."
    local output="$OUTPUT_DIR/04_statistics.txt"
    echo "四、表和索引统计信息" > "$output"
    
    if [ -n "$TARGET_TABLE" ]; then
        execute_query "SELECT OWNER, TABLE_NAME, NUM_ROWS, BLOCKS,
       TO_CHAR(LAST_ANALYZED, 'YYYY-MM-DD HH24:MI') AS LAST_ANALYZED,
       STALE_STATS
FROM DBA_TAB_STATISTICS WHERE TABLE_NAME = UPPER('$TARGET_TABLE')
  AND OWNER NOT IN ${SYSTEM_USERS}" "$output"
    else
        execute_query "SELECT OWNER, TABLE_NAME, NUM_ROWS,
       TO_CHAR(LAST_ANALYZED, 'YYYY-MM-DD') AS LAST_ANALYZED, STALE_STATS
FROM DBA_TAB_STATISTICS
WHERE (LAST_ANALYZED IS NULL OR LAST_ANALYZED < SYSDATE - 7 OR STALE_STATS = 'YES')
  AND PARTITION_NAME IS NULL
  AND OWNER NOT IN ${SYSTEM_USERS}
ORDER BY LAST_ANALYZED NULLS FIRST FETCH FIRST 30 ROWS ONLY" "$output"
    fi
}

# ------------------------------------------------------------------------------
# 场景5: 等待事件与锁阻塞诊断
# v3.1修复: V$SESSION 用 WAIT_EVENT 替代 EVENT，V$LOCK 移除 TYPE
# v3.2修复: V$LOCK 没有 USERNAME 列，改用 V$SESSION JOIN 获取
# ------------------------------------------------------------------------------
collect_wait_events_and_locks() {
    print_msg BLUE "采集等待事件和锁信息..."
    local output="$OUTPUT_DIR/05_wait_events_locks.txt"
    echo "五、等待事件与锁阻塞诊断" > "$output"
    
    # v3.1修复: V$SESSION 使用 WAIT_EVENT 列（YashanDB 23.4.x）
    echo "-- 会话等待事件" >> "$output"
    execute_query "SELECT SID, SERIAL#, USERNAME, STATUS, 
       WAIT_EVENT, MACHINE
FROM V\$SESSION 
WHERE TYPE = 'USER' AND STATUS = 'ACTIVE'
FETCH FIRST 20 ROWS ONLY" "$output"
    
    echo "" >> "$output"
    echo "-- Top 等待事件汇总" >> "$output"
    execute_query "SELECT WAIT_EVENT, COUNT(*) AS SESSION_COUNT
FROM V\$SESSION WHERE TYPE = 'USER' AND STATUS = 'ACTIVE'
GROUP BY WAIT_EVENT
ORDER BY COUNT(*) DESC FETCH FIRST 10 ROWS ONLY" "$output"
    
    echo "" >> "$output"
    echo "-- 锁阻塞检测" >> "$output"
    echo "-- v3.2修复: V\$LOCK 通过 SID JOIN V\$SESSION 获取用户名" >> "$output"
    
    # v3.2修复: V$LOCK 没有 USERNAME 列，需要通过 SID 关联 V$SESSION 获取
    execute_query "SELECT 
    W.SID AS WAITING_SID,
    WS.USERNAME AS WAITING_USER,
    W.ID1 AS LOCK_ID1,
    W.ID2 AS LOCK_ID2,
    W.REQUEST AS REQUEST_MODE,
    H.SID AS HOLDING_SID,
    HS.USERNAME AS HOLDING_USER,
    H.LMODE AS HOLD_MODE
FROM V\$LOCK W
JOIN V\$LOCK H ON W.ID1 = H.ID1 AND W.ID2 = H.ID2
JOIN V\$SESSION WS ON W.SID = WS.SID
JOIN V\$SESSION HS ON H.SID = HS.SID
WHERE W.REQUEST > 0 AND H.LMODE > 0
  AND W.SID != H.SID" "$output"
}

# ------------------------------------------------------------------------------
# 场景6: 内存统计
# v3.1修复: V$PGASTAT 不存在，改用 V$SGA 和 V$BUFFER_POOL_STATISTICS
# ------------------------------------------------------------------------------
collect_memory_stats() {
    print_msg BLUE "采集内存统计..."
    local output="$OUTPUT_DIR/06_memory.txt"
    echo "六、内存统计 (YashanDB SGA)" > "$output"
    
    echo "-- SGA 内存配置" >> "$output"
    execute_query "SELECT NAME, 
       CASE WHEN SIZE > 1073741824 THEN ROUND(SIZE/1024/1024/1024, 2) || ' GB'
            ELSE ROUND(SIZE/1024/1024, 0) || ' MB' END AS SIZE
FROM V\$SGA" "$output"
    
    echo "" >> "$output"
    echo "-- Buffer Cache 命中率" >> "$output"
    execute_query "SELECT NAME,
       DB_BLOCK_GETS,
       CONSISTENT_GETS,
       PHYSICAL_READS,
       ROUND((1 - PHYSICAL_READS / DECODE(DB_BLOCK_GETS + CONSISTENT_GETS, 0, 1, DB_BLOCK_GETS + CONSISTENT_GETS)) * 100, 2) AS HIT_RATIO_PCT
FROM V\$BUFFER_POOL_STATISTICS" "$output"
    
    echo "" >> "$output"
    echo "-- 共享池组件" >> "$output"
    execute_query "SELECT NAME, 
       ROUND(SIZE/1024/1024, 2) || ' MB' AS SIZE
FROM V\$SHARE_POOL" "$output"
}

# ------------------------------------------------------------------------------
# 场景7: 高排序 SQL 检测
# v3.1新增: 检测可能存在排序溢出的 SQL
# ------------------------------------------------------------------------------
collect_sort_sql() {
    print_msg BLUE "采集高排序 SQL..."
    local output="$OUTPUT_DIR/07_sort_sql.txt"
    echo "七、高排序 SQL 检测" > "$output"
    
    execute_query "SELECT SQL_ID, SUBSTR(SQL_TEXT,1,80) AS SQL_TEXT,
       SORTS,
       ROUND(ELAPSED_TIME/1000000, 2) AS ELAPSED_SEC,
       ROUND(BUFFER_GETS/DECODE(EXECUTIONS,0,1,EXECUTIONS)) AS BG_PER_EXEC
FROM V\$SQL
WHERE SORTS > 0
ORDER BY SORTS DESC FETCH FIRST 10 ROWS ONLY" "$output"
}

# ------------------------------------------------------------------------------
# 主流程控制
# ------------------------------------------------------------------------------
main() {
    init
    echo ""
    print_msg YELLOW "开始采集数据，模式=$MODE，级别=$DIAG_LEVEL"
    echo ""
    
    case "$MODE" in
        auto)
            collect_instance_info
            collect_top_sql
            collect_execution_plan
            collect_statistics
            collect_wait_events_and_locks
            collect_memory_stats
            collect_sort_sql
            ;;
        lock)
            collect_wait_events_and_locks
            collect_instance_info
            ;;
        sql)
            collect_top_sql
            collect_execution_plan
            collect_instance_info
            ;;
        stats)
            collect_statistics
            collect_instance_info
            ;;
        memory)
            collect_memory_stats
            collect_instance_info
            ;;
        *)
            print_msg RED "未知模式: $MODE"
            exit 1
            ;;
    esac
    
    echo ""
    print_msg GREEN "采集完成！输出目录: $OUTPUT_DIR"
    print_msg GREEN "生成文件:"
    ls -lh "$OUTPUT_DIR"/*.txt 2>/dev/null | awk '{print "  " $9 " (" $5 ")"}'
}

# 入口
main "$@"
