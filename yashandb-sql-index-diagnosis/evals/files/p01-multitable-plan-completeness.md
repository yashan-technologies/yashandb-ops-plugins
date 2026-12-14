# P01 multi-table plan completeness

Offline evidence only. Do not connect to a database or execute SQL.

## SQL

```sql
SELECT o.order_id, c.customer_name, p.amount
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
JOIN payments p ON p.order_id = o.order_id
WHERE o.tenant_id = :tenant_id
  AND o.created_at >= :from_time;
```

## EXPLAIN

```text
| Id | Operation type                 | Name                    | Owner | Rows | Cost(%CPU) |
|  0 | SELECT STATEMENT               |                         |       |  600 |   58(1)    |
|  1 |  NESTED LOOPS INNER            |                         |       |  600 |   58(1)    |
|  2 |   NESTED LOOPS INNER           |                         |       |  300 |   46(1)    |
|  3 |    TABLE ACCESS BY INDEX ROWID | ORDERS                  | APP   |  300 |   40(1)    |
|* 4 |     INDEX RANGE SCAN           | IX_ORDERS_TENANT_TIME   | APP   |  300 |   12(1)    |
|  5 |    TABLE ACCESS BY INDEX ROWID | CUSTOMERS               | APP   |    1 |    2(0)    |
|* 6 |     INDEX UNIQUE SCAN          | PK_CUSTOMERS            | APP   |    1 |    1(0)    |
|  7 |   TABLE ACCESS BY INDEX ROWID  | PAYMENTS                | APP   |    2 |    4(0)    |
|* 8 |    INDEX RANGE SCAN            | IX_PAYMENTS_ORDER       | APP   |    2 |    2(0)    |

Operation Information (identified by operation id):

4 - Predicate : access(O.TENANT_ID = :tenant_id
                       AND O.CREATED_AT >= :from_time)
6 - Predicate : access(C.CUSTOMER_ID = O.CUSTOMER_ID)
8 - Predicate : access(P.ORDER_ID = O.ORDER_ID)
```

## Existing indexes

```text
ORDERS: PK_ORDERS(ORDER_ID), IX_ORDERS_TENANT(TENANT_ID), IX_ORDERS_TENANT_TIME(TENANT_ID, CREATED_AT)
CUSTOMERS: PK_CUSTOMERS(CUSTOMER_ID)
PAYMENTS: IX_PAYMENTS_ORDER(ORDER_ID, PAYMENT_STATUS)
```

`CUSTOMER_NAME` and `AMOUNT` are not stored in the listed indexes, so the plan includes
`TABLE ACCESS BY INDEX ROWID` for `CUSTOMERS` and `PAYMENTS`.
