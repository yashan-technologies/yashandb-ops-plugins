# Original SQL
```sql
SELECT
  c.CUST_NO,
  c.CUST_NAME,
  SUM(v.PAY_AMOUNT) AS TOTAL_PAID_AMOUNT,
  COUNT(*) AS ORDER_CNT
FROM T_CUSTOMER c
JOIN V_ORDER_PAY_SUM v
  ON v.CUST_ID = c.CUST_ID
WHERE c.CUST_NO = 'CUST00000042'
  AND c.STATUS = 'ACTIVE'
  AND v.ORDER_STATUS = 'SUCCESS'
  AND v.ORDER_DATE >= DATE '2025-06-01'
  AND v.ORDER_DATE <  DATE '2025-07-01'
GROUP BY c.CUST_NO, c.CUST_NAME;
```

# EXPLAIN Output
```text

PLAN_DESCRIPTION                                                 
---------------------------------------------------------------- 
SQL hash value: 65503986                                        
Optimizer: ADOPT_C                                              
                                                                
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
| Id | Operation type                 | Name                 | Owner      | Rows     | Cost(%CPU)  | Partition info                 |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
|  0 | SELECT STATEMENT               |                      |            |          |             |                                |
|  1 |  GROUP                         |                      |            |         1|      688( 1)|                                |
|* 2 |   HASH JOIN INNER              |                      |            |        67|      688( 2)|                                |
|  3 |    VIEW                        |                      |            |    665000|      672( 1)|                                |
|* 4 |     HASH JOIN INNER            |                      |            |    665000|      672(56)|                                |
|* 5 |      TABLE ACCESS FULL         | T_PAYMENT            | SYS        |    950000|      129(100)|                                |
|  6 |      TABLE ACCESS BY INDEX ROWID| T_ORDER              | SYS        |    700000|      168( 0)|                                |
|* 7 |       INDEX SKIP SCAN          | IDX_ORDER_DATE_STATUS| SYS        |    700000|       86(100)|                                |
|* 8 |    TABLE ACCESS BY INDEX ROWID | T_CUSTOMER           | SYS        |         1|        1( 0)|                                |
|* 9 |     INDEX UNIQUE SCAN          | UK_CUSTOMER_CUST_NO  | SYS        |         1|        1(100)|                                |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
                                                                
Operation Information (identified by operation id):             
---------------------------------------------------             
                                                                
   1 - Group Expression: (`C`.`CUST_NO`)                        
   2 - Predicate : access(`O`.`CUST_ID` = `C`.`CUST_ID`)        
   4 - Predicate : access(`P`.`ORDER_ID` = `O`.`ORDER_ID`)      
   5 - Predicate : filter(`P`.`PAY_STATUS` = 'PAID')            
   7 - Predicate : access(`O`.`ORDER_DATE` >= '2025-06-01' AND `O`.`ORDER_DATE`  < '2025-07-01' AND `O`.`ORDER_STATUS` = 'SUCCESS' skip count: 1)
   8 - Predicate : filter(`C`.`STATUS` = 'ACTIVE')              
   9 - Predicate : access(`C`.`CUST_NO` = 'CUST00000042')       

28 rows fetched.
```

# Controlled Run Output
```text

     RESULT_ROW_COUNT 
--------------------- 
                    1

1 row fetched.

Elapsed: 00:00:01.684
```
