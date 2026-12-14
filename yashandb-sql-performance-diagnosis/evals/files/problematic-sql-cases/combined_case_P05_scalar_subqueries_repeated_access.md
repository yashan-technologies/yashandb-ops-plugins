# Original SQL
```sql
SELECT
  c.CUST_ID,
  c.CUST_NO,
  (
    SELECT COUNT(*)
    FROM T_ORDER o
    WHERE o.CUST_ID = c.CUST_ID
      AND o.ORDER_STATUS = 'SUCCESS'
      AND o.ORDER_DATE >= DATE '2025-06-01'
      AND o.ORDER_DATE <  DATE '2025-07-01'
  ) AS SUCCESS_ORDER_CNT,
  (
    SELECT SUM(p.PAY_AMOUNT)
    FROM T_ORDER o
    JOIN T_PAYMENT p
      ON p.ORDER_ID = o.ORDER_ID
    WHERE o.CUST_ID = c.CUST_ID
      AND o.ORDER_STATUS = 'SUCCESS'
      AND p.PAY_STATUS = 'PAID'
      AND o.ORDER_DATE >= DATE '2025-06-01'
      AND o.ORDER_DATE <  DATE '2025-07-01'
  ) AS SUCCESS_PAY_AMOUNT
FROM T_CUSTOMER c
WHERE c.STATUS = 'ACTIVE'
  AND c.CUST_LEVEL = 'VIP';
```

# EXPLAIN Output
```text

PLAN_DESCRIPTION                                                 
---------------------------------------------------------------- 
SQL hash value: 2384274422                                      
Optimizer: ADOPT_C                                              
                                                                
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
| Id | Operation type                 | Name                 | Owner      | Rows     | Cost(%CPU)  | Partition info                 |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
|  0 | SELECT STATEMENT               |                      |            |          |             |                                |
|  1 |  SUBQUERY                      | QUERY[2]             |            |          |             |                                |
|  2 |   AGGREGATE                    |                      |            |         1|        1( 1)|                                |
|  3 |    NESTED LOOPS INNER          |                      |            |         8|        1(100)|                                |
|  4 |     SORT GROUP                 |                      |            |         8|        1(36)|                                |
|  5 |      TABLE ACCESS BY INDEX ROWID| T_ORDER              | SYS        |         9|        1( 0)|                                |
|* 6 |       INDEX RANGE SCAN         | IDX_ORDER_CUST_STATUS_DATE| SYS        |         9|        1(100)|                                |
|  7 |     TABLE ACCESS BY INDEX ROWID| T_PAYMENT            | SYS        |         1|        1( 0)|                                |
|* 8 |      INDEX RANGE SCAN          | IDX_PAYMENT_ORDER_STATUS| SYS        |         1|        1(100)|                                |
|  9 |  SUBQUERY                      | QUERY[1]             |            |          |             |                                |
|*10 |   INDEX RANGE SCAN (AGGR PUSHED)| IDX_ORDER_CUST_STATUS_DATE| SYS        |         1|        1(100)|                                |
| 11 |  TABLE ACCESS BY INDEX ROWID   | T_CUSTOMER           | SYS        |        98|        1( 0)|                                |
|*12 |   INDEX RANGE SCAN             | IDX_CUSTOMER_LEVEL_STATUS| SYS        |        98|        1(100)|                                |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
                                                                
Operation Information (identified by operation id):             
---------------------------------------------------             
                                                                
   1 - Subquery NDV info - NDV percentage: 0.989796, NDV Expression: (`C`.`CUST_ID`)
   3 - Nest Loop Join NDV Expression: (`O`.`ORDER_ID`)          
   4 - Group Expression: (`O`.`ORDER_ID`)                       
   6 - Predicate : access(`O`.`CUST_ID` = `C`.`CUST_ID` AND `O`.`ORDER_STATUS` = 'SUCCESS' AND `O`.`ORDER_DATE` >= '2025-06-01' AND `O`.`ORDER_DATE`  < '2025-07-01')
   8 - Predicate : access(`P`.`ORDER_ID` = `O`.`ORDER_ID` AND `P`.`PAY_STATUS` = 'PAID')
  10 - Predicate : access(`O`.`CUST_ID` = `C`.`CUST_ID` AND `O`.`ORDER_STATUS` = 'SUCCESS' AND `O`.`ORDER_DATE` >= '2025-06-01' AND `O`.`ORDER_DATE`  < '2025-07-01')
  12 - Predicate : access(`C`.`CUST_LEVEL` = 'VIP' AND `C`.`STATUS` = 'ACTIVE')

31 rows fetched.
```

# Controlled Run Output
```text

     RESULT_ROW_COUNT 
--------------------- 
                  100

1 row fetched.

Elapsed: 00:00:00.006
```
