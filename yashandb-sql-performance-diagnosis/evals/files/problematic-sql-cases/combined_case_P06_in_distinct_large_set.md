# Original SQL
```sql
SELECT
  c.CUST_ID,
  c.CUST_NO,
  c.CUST_NAME
FROM T_CUSTOMER c
WHERE c.CUST_ID IN (
  SELECT DISTINCT v.CUST_ID
  FROM V_ORDER_PAY_SUM v
  WHERE v.ORDER_STATUS = 'SUCCESS'
    AND v.ORDER_DATE >= DATE '2025-06-01'
    AND v.ORDER_DATE <  DATE '2025-07-01'
);
```

# EXPLAIN Output
```text

PLAN_DESCRIPTION                                                 
---------------------------------------------------------------- 
SQL hash value: 563157155                                       
Optimizer: ADOPT_C                                              
                                                                
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
| Id | Operation type                 | Name                 | Owner      | Rows     | Cost(%CPU)  | Partition info                 |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
|  0 | SELECT STATEMENT               |                      |            |          |             |                                |
|* 1 |  HASH JOIN SEMI                |                      |            |      5000|      753( 1)|                                |
|  2 |   JOIN FILTER USE              |                      |            |     10000|        1(100)|                                |
|* 3 |    TABLE ACCESS FULL           | T_CUSTOMER           | SYS        |     10000|        1(100)|                                |
|* 4 |   JOIN FILTER CREATE           |                      |            |      5000|      750( 1)|                                |
|  5 |    VIEW                        |                      |            |      5000|      750( 1)|                                |
|  6 |     HASH DISTINCT              |                      |            |      5000|      750(11)|                                |
|  7 |      VIEW                      |                      |            |    665000|      667( 1)|                                |
|* 8 |       HASH JOIN INNER          |                      |            |    665000|      667(56)|                                |
|* 9 |        TABLE ACCESS FULL       | T_PAYMENT            | SYS        |    950000|      124(100)|                                |
| 10 |        TABLE ACCESS BY INDEX ROWID| T_ORDER              | SYS        |    700000|      168( 0)|                                |
|*11 |         INDEX SKIP SCAN        | IDX_ORDER_DATE_STATUS| SYS        |    700000|       86(100)|                                |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
                                                                
Operation Information (identified by operation id):             
---------------------------------------------------             
                                                                
   1 - Predicate : access(`C`.`CUST_ID` = `V`.`CUST_ID`)        
   3 - Predicate : RUNTIME FILTER(RUNTIME USE(0): `C`.`CUST_ID`)
   4 - Predicate : RUNTIME FILTER(RUNTIME CREATE(0): `V`.`CUST_ID`)
   6 - Distinct Expression: (`O`.`CUST_ID`)                     
   8 - Predicate : access(`P`.`ORDER_ID` = `O`.`ORDER_ID`)      
   9 - Predicate : filter(`P`.`PAY_STATUS` = 'PAID')            
  11 - Predicate : access(`O`.`ORDER_DATE` >= '2025-06-01' AND `O`.`ORDER_DATE`  < '2025-07-01' AND `O`.`ORDER_STATUS` = 'SUCCESS' skip count: 1)

30 rows fetched.
```

# Controlled Run Output
```text

     RESULT_ROW_COUNT 
--------------------- 
                 6500

1 row fetched.

Elapsed: 00:00:00.673
```
