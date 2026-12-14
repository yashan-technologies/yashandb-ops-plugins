# Original SQL
```sql
SELECT
  c.CUST_ID,
  c.CUST_NO,
  o.ORDER_ID,
  o.ORDER_STATUS
FROM T_CUSTOMER c
LEFT JOIN T_ORDER o
  ON o.CUST_ID = c.CUST_ID
WHERE c.CUST_LEVEL = 'VIP'
  AND o.ORDER_STATUS = 'SUCCESS';
```

# EXPLAIN Output
```text

PLAN_DESCRIPTION                                                 
---------------------------------------------------------------- 
SQL hash value: 1806931611                                      
Optimizer: ADOPT_C                                              
                                                                
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
| Id | Operation type                 | Name                 | Owner      | Rows     | Cost(%CPU)  | Partition info                 |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
|  0 | SELECT STATEMENT               |                      |            |          |             |                                |
|  1 |  NESTED LOOPS INNER            |                      |            |      8400|        2(19)|                                |
|  2 |   TABLE ACCESS BY INDEX ROWID  | T_CUSTOMER           | SYS        |       100|        1( 0)|                                |
|* 3 |    INDEX RANGE SCAN            | IDX_CUSTOMER_LEVEL_STATUS| SYS        |       100|        1(100)|                                |
|  4 |   TABLE ACCESS BY INDEX ROWID  | T_ORDER              | SYS        |        84|        1( 0)|                                |
|* 5 |    INDEX RANGE SCAN            | IDX_ORDER_CUST_STATUS_DATE| SYS        |        84|        1(100)|                                |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
                                                                
Operation Information (identified by operation id):             
---------------------------------------------------             
                                                                
   1 - Nest Loop Join NDV Expression: (`C`.`CUST_ID`)           
   3 - Predicate : access(`C`.`CUST_LEVEL` = 'VIP')             
   5 - Predicate : access(`O`.`CUST_ID` = `C`.`CUST_ID` AND `O`.`ORDER_STATUS` = 'SUCCESS')

20 rows fetched.
```

# Controlled Run Output
```text

     RESULT_ROW_COUNT 
--------------------- 
                10000

1 row fetched.

Elapsed: 00:00:00.003
```
