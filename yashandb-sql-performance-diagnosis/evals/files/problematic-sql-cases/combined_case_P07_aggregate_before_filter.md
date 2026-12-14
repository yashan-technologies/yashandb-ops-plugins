# Original SQL
```sql
SELECT
  c.CUST_NO,
  c.CUST_NAME,
  s.ORDER_CNT,
  s.PAY_AMOUNT
FROM T_CUSTOMER c
JOIN (
  SELECT
    v.CUST_ID,
    COUNT(*) AS ORDER_CNT,
    SUM(v.PAY_AMOUNT) AS PAY_AMOUNT
  FROM V_ORDER_PAY_SUM v
  WHERE v.ORDER_STATUS = 'SUCCESS'
    AND v.ORDER_DATE >= DATE '2025-06-01'
    AND v.ORDER_DATE <  DATE '2025-07-01'
  GROUP BY v.CUST_ID
) s
  ON s.CUST_ID = c.CUST_ID
WHERE c.CUST_NO = 'CUST00000042';
```

# EXPLAIN Output
```text

PLAN_DESCRIPTION                                                 
---------------------------------------------------------------- 
SQL hash value: 933980951                                       
Optimizer: ADOPT_C                                              
                                                                
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
| Id | Operation type                 | Name                 | Owner      | Rows     | Cost(%CPU)  | Partition info                 |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
|  0 | SELECT STATEMENT               |                      |            |          |             |                                |
|* 1 |  HASH JOIN INNER               |                      |            |         1|      981( 1)|                                |
|  2 |   VIEW                         |                      |            |      5000|      981( 1)|                                |
|  3 |    HASH GROUP                  |                      |            |      5000|      981(31)|                                |
|  4 |     VIEW                       |                      |            |    665000|      672( 1)|                                |
|* 5 |      HASH JOIN INNER           |                      |            |    665000|      672(56)|                                |
|* 6 |       TABLE ACCESS FULL        | T_PAYMENT            | SYS        |    950000|      129(100)|                                |
|  7 |       TABLE ACCESS BY INDEX ROWID| T_ORDER              | SYS        |    700000|      168( 0)|                                |
|* 8 |        INDEX SKIP SCAN         | IDX_ORDER_DATE_STATUS| SYS        |    700000|       86(100)|                                |
|  9 |   TABLE ACCESS BY INDEX ROWID  | T_CUSTOMER           | SYS        |         1|        1( 0)|                                |
|*10 |    INDEX UNIQUE SCAN           | UK_CUSTOMER_CUST_NO  | SYS        |         1|        1(100)|                                |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
                                                                
Operation Information (identified by operation id):             
---------------------------------------------------             
                                                                
   1 - Predicate : access(`V`.`CUST_ID` = `C`.`CUST_ID`)        
   3 - Group Expression: (`O`.`CUST_ID`)                        
   5 - Predicate : access(`P`.`ORDER_ID` = `O`.`ORDER_ID`)      
   6 - Predicate : filter(`P`.`PAY_STATUS` = 'PAID')            
   8 - Predicate : access(`O`.`ORDER_DATE` >= '2025-06-01' AND `O`.`ORDER_DATE`  < '2025-07-01' AND `O`.`ORDER_STATUS` = 'SUCCESS' skip count: 1)
  10 - Predicate : access(`C`.`CUST_NO` = 'CUST00000042')       

28 rows fetched.
```

# Controlled Run Output
```text

     RESULT_ROW_COUNT 
--------------------- 
                    1

1 row fetched.

Elapsed: 00:00:00.664
```
