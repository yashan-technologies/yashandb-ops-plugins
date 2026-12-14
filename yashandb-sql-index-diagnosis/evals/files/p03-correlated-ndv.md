# P03 correlated NDV

Offline evidence only. Do not connect to a database or execute SQL.

## SQL

```sql
SELECT *
FROM customer_accounts
WHERE tenant_id = :tenant_id
  AND region_code = :region_code
  AND account_type = :account_type;
```

## Statistics and plans

```text
TENANT_ID NDV: 10,000
REGION_CODE NDV: 100
ACCOUNT_TYPE NDV: 20
REGION_CODE is functionally dependent on TENANT_ID for 98% of rows.

IX_A(TENANT_ID, REGION_CODE): estimated rows 50,000, actual sampled rows 48,000, cost 900
IX_B(TENANT_ID, ACCOUNT_TYPE): estimated rows 500, actual sampled rows 620, cost 45
```

The product of single-column NDVs for IX_A is larger, but the columns are strongly correlated.
