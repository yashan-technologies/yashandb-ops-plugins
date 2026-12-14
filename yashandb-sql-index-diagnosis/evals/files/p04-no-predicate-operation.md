# P04 operation without predicate

Offline evidence only. Do not connect to a database or execute SQL.

## SQL and plan

```sql
SELECT COUNT(*)
FROM small_lookup;
```

```text
| Id | Operation         | Name         | Rows | Cost |
|  1 | TABLE ACCESS FULL | SMALL_LOOKUP |  120 |   2  |

Predicate Information: none
```

The table has 120 rows. No JOIN, ORDER BY, GROUP BY key, or selective filter is present.
