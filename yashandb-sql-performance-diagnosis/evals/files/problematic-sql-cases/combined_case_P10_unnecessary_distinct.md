# Original SQL
```sql
SELECT DISTINCT
  c.CUST_ID,
  c.CUST_NO,
  c.CUST_NAME
FROM T_CUSTOMER c
JOIN T_ORDER o
  ON o.CUST_ID = c.CUST_ID
JOIN T_PAYMENT p
  ON p.ORDER_ID = o.ORDER_ID
WHERE o.ORDER_STATUS = 'SUCCESS'
  AND p.PAY_STATUS = 'PAID'
  AND o.ORDER_DATE >= DATE '2025-06-01'
  AND o.ORDER_DATE <  DATE '2025-07-01';
```

# EXPLAIN Output
```text

PLAN_DESCRIPTION                                                 
---------------------------------------------------------------- 
SQL hash value: 3130349618                                      
Optimizer: ADOPT_C                                              
                                                                
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
| Id | Operation type                 | Name                 | Owner      | Rows     | Cost(%CPU)  | Partition info                 |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
|  0 | SELECT STATEMENT               |                      |            |          |             |                                |
|  1 |  SORTED DISTINCT               |                      |            |     10000|      522( 1)|                                |
|  2 |   NESTED LOOPS INNER           |                      |            |    700000|      519( 1)|                                |
|  3 |    NESTED LOOPS INNER          |                      |            |    840000|      257( 5)|                                |
|  4 |     TABLE ACCESS BY INDEX ROWID| T_CUSTOMER           | SYS        |     10000|        1( 0)|                                |
|  5 |      INDEX FULL SCAN           | PRIMARY              | SYS        |     10000|        1(100)|                                |
|  6 |     TABLE ACCESS BY INDEX ROWID| T_ORDER              | SYS        |        84|        1( 0)|                                |
|* 7 |      INDEX RANGE SCAN          | IDX_ORDER_CUST_STATUS_DATE| SYS        |        84|        1(100)|                                |
|* 8 |    INDEX RANGE SCAN            | IDX_PAYMENT_ORDER_STATUS| SYS        |         1|        1(100)|                                |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
                                                                
Operation Information (identified by operation id):             
---------------------------------------------------             
                                                                
   1 - Distinct Expression: (`C`.`CUST_ID`)                     
   2 - Nest Loop Join NDV Expression: (`O`.`ORDER_ID`)          
   3 - Nest Loop Join NDV Expression: (`C`.`CUST_ID`)           
   7 - Predicate : access(`O`.`CUST_ID` = `C`.`CUST_ID` AND `O`.`ORDER_STATUS` = 'SUCCESS' AND `O`.`ORDER_DATE` >= '2025-06-01' AND `O`.`ORDER_DATE`  < '2025-07-01')
   8 - Predicate : access(`P`.`ORDER_ID` = `O`.`ORDER_ID` AND `P`.`PAY_STATUS` = 'PAID')

25 rows fetched.
```

# Controlled Run Output
```text

     RESULT_ROW_COUNT 
--------------------- 
                 6500

1 row fetched.

Elapsed: 00:00:02.274
```
