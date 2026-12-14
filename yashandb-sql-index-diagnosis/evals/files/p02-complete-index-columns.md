# P02 complete index-column evidence

Offline evidence only. Do not connect to a database or execute SQL.

## SQL and plan

```sql
SELECT order_id, amount
FROM orders
WHERE tenant_id = :tenant_id
  AND created_at >= :from_time;
```

```text
| Id | Operation type    | Name                  | Owner | Rows | Cost(%CPU) |
|  0 | SELECT STATEMENT  |                       |       |  120 |   24(1)    |
|* 1 |  INDEX RANGE SCAN | IX_ORDERS_TENANT_TIME | APP   |  120 |   24(1)    |

Operation Information (identified by operation id):

1 - Predicate : access(TENANT_ID = :tenant_id
                       AND CREATED_AT >= :from_time)
```

## Complete existing index definitions

```text
IX_ORDERS_TENANT_TIME: TENANT_ID(1), CREATED_AT(2), ORDER_ID(3), AMOUNT(4)
IX_ORDERS_TENANT: TENANT_ID(1)
```

`ORDER_ID` and `AMOUNT` are projection columns, not predicate columns. The plan
shows no `TABLE ACCESS BY INDEX ROWID` for ORDERS, so the index returns the selected
columns directly — this is the plan evidence for a covering index.
