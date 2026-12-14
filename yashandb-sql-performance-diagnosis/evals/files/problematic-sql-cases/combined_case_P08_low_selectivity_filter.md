# Original SQL
```sql
SELECT
  COUNT(*) AS CNT,
  SUM(o.TOTAL_AMOUNT) AS TOTAL_AMOUNT
FROM T_ORDER o
WHERE o.ORDER_DATE >= DATE '2025-06-01'
  AND o.ORDER_DATE <  DATE '2025-07-01'
  AND o.ORDER_STATUS = 'SUCCESS';
```

# EXPLAIN Output
```text

PLAN_DESCRIPTION                                                 
---------------------------------------------------------------- 
SQL hash value: 923440581                                       
Optimizer: ADOPT_C                                              
                                                                
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
| Id | Operation type                 | Name                 | Owner      | Rows     | Cost(%CPU)  | Partition info                 |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
|  0 | SELECT STATEMENT               |                      |            |          |             |                                |
|  1 |  AGGREGATE                     |                      |            |         1|      330( 1)|                                |
|  2 |   TABLE ACCESS BY INDEX ROWID  | T_ORDER              | SYS        |    700000|      164( 0)|                                |
|* 3 |    INDEX SKIP SCAN             | IDX_ORDER_DATE_STATUS| SYS        |    700000|       86(100)|                                |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
                                                                
Operation Information (identified by operation id):             
---------------------------------------------------             
                                                                
   3 - Predicate : access(`O`.`ORDER_DATE` >= '2025-06-01' AND `O`.`ORDER_DATE`  < '2025-07-01' AND `O`.`ORDER_STATUS` = 'SUCCESS' skip count: 1)

16 rows fetched.
```

# Controlled Run Output
```text

     RESULT_ROW_COUNT 
--------------------- 
                    1

1 row fetched.

Elapsed: 00:00:00.160
```
