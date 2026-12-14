# Original SQL
```sql
SELECT
  c.CUST_ID,
  c.CUST_NO,
  c.CUST_NAME
FROM T_CUSTOMER c
WHERE SUBSTR(c.CUST_NO, 5, 8) = '00000042';
```

# EXPLAIN Output
```text

PLAN_DESCRIPTION                                                 
---------------------------------------------------------------- 
SQL hash value: 1677895465                                      
Optimizer: ADOPT_C                                              
                                                                
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
| Id | Operation type                 | Name                 | Owner      | Rows     | Cost(%CPU)  | Partition info                 |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
|  0 | SELECT STATEMENT               |                      |            |          |             |                                |
|* 1 |  TABLE ACCESS FULL             | T_CUSTOMER           | SYS        |         1|        3(100)|                                |
+----+--------------------------------+----------------------+------------+----------+-------------+--------------------------------+
                                                                
Operation Information (identified by operation id):             
---------------------------------------------------             
                                                                
   1 - Predicate : filter(SUBSTR(`C`.`CUST_NO`, 5, 8) = '00000042')

14 rows fetched.
```

# Controlled Run Output
```text

     RESULT_ROW_COUNT 
--------------------- 
                    1

1 row fetched.

Elapsed: 00:00:00.005
```
