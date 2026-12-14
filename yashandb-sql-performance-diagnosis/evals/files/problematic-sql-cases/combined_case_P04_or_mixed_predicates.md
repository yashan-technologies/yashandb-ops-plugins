# Original SQL
```sql
SELECT
  c.CUST_ID,
  c.CUST_NO,
  c.CUST_LEVEL,
  c.STATUS
FROM T_CUSTOMER c
WHERE c.CUST_NO = 'CUST00000042'
   OR c.CUST_LEVEL = 'VIP';
```

# EXPLAIN Output
```text

PLAN_DESCRIPTION                                                 
---------------------------------------------------------------- 
SQL hash value: 1250975850                                      
Optimizer: ADOPT_C                                              
                                                                
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
| Id | Operation type                 | Name                 | Owner      | Rows     | Cost(%CPU)  | Partition info                 |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
|  0 | SELECT STATEMENT               |                      |            |          |             |                                |
|  1 |  TABLE ACCESS BY INDEX ROWID   | T_CUSTOMER           | SYS        |       101|        1(100)|                                |
|  2 |   BITMAP OR                    |                      |            |          |             |                                |
|* 3 |    INDEX RANGE SCAN            | IDX_CUSTOMER_LEVEL_STATUS| SYS        |       100|        1( 1)|                                |
|* 4 |    INDEX UNIQUE SCAN           | UK_CUSTOMER_CUST_NO  | SYS        |         1|        1( 1)|                                |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
                                                                
Operation Information (identified by operation id):             
---------------------------------------------------             
                                                                
   3 - Predicate : access(`C`.`CUST_LEVEL` = 'VIP')             
   4 - Predicate : access(`C`.`CUST_NO` = 'CUST00000042')       

18 rows fetched.
```

# Controlled Run Output
```text

     RESULT_ROW_COUNT 
--------------------- 
                  100

1 row fetched.

Elapsed: 00:00:00.002
```
