# Original SQL
```sql
SELECT
  o.ORDER_ID,
  o.CUST_ID,
  o.ORDER_STATUS,
  o.ORDER_DATE,
  o.TOTAL_AMOUNT
FROM T_ORDER o
WHERE o.ORDER_DATE >= DATE '2025-06-01'
  AND o.ORDER_DATE <  DATE '2025-07-01'
ORDER BY o.TOTAL_AMOUNT DESC;
```

# EXPLAIN Output
```text

PLAN_DESCRIPTION                                                 
---------------------------------------------------------------- 
SQL hash value: 1444056250                                      
Optimizer: ADOPT_C                                              
                                                                
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
| Id | Operation type                 | Name                 | Owner      | Rows     | Cost(%CPU)  | Partition info                 |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
|  0 | SELECT STATEMENT               |                      |            |          |             |                                |
|  1 |  SORT                          |                      |            |   1000000|     2297(92)|                                |
|* 2 |   TABLE ACCESS FULL            | T_ORDER              | SYS        |   1000000|      176(100)|                                |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
                                                                
Operation Information (identified by operation id):             
---------------------------------------------------             
                                                                
   2 - Predicate : filter(`O`.`ORDER_DATE` < '2025-07-01' AND `O`.`ORDER_DATE` >= '2025-06-01')

15 rows fetched.
```

# Controlled Run Output
```text

     RESULT_ROW_COUNT 
--------------------- 
              1000000

1 row fetched.

Elapsed: 00:00:00.181
```
