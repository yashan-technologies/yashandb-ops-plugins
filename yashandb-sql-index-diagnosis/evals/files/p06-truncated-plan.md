# P06 truncated plan

Offline evidence only. Do not connect to a database or execute SQL.

## SQL fragment

```sql
WITH recent_orders AS (
  SELECT order_id, customer_id
  FROM orders
  WHERE created_at >= :from_time
)
SELECT ...
```

The rest of the SQL was not supplied.

## Plan fragment

```text
| Id | Operation         | Name   | Rows | Cost |
|  4 | TABLE ACCESS FULL | ORDERS | 9000 | 800 |
```

Predicate Information, parent operations, JOIN inputs, existing indexes, statistics, database version, and workload metrics are missing.
