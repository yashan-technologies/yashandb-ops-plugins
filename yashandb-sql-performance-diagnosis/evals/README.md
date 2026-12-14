# yashandb-sql-performance-diagnosis Eval Usage

This directory defines eval cases for the `yashandb-sql-performance-diagnosis` skill.

## Environment Rules

There are two kinds of eval/validation scenarios:

| Environment | Purpose | Connects to DB | Default for public development |
|---|---|---:|---:|
| Public offline eval | Verify the skill can diagnose SQL performance cases from static SQL, EXPLAIN, and execution evidence | No | Yes |
| Local online validation | Rebuild data, run EXPLAIN, and compare runtime on a specific YashanDB instance | Yes | No |

Public evals must be reproducible across different developer machines. They must not depend on a private database, IP address, credentials, local `yasql.exe`, or mutable runtime state.

Local online validation can use a real database, but it is environment-specific and must be run manually.

## Report Language Rule

All user-facing eval outputs, SQL diagnosis reports, benchmark summaries, and review notes must be written in Simplified Chinese.

SQL text, table names, column names, execution-plan operators, parameter names, file paths, and command names may remain in their original English form.

When writing files from scripts, always use UTF-8 explicitly. Do not rely on the default Windows console encoding, because it can turn Chinese text into mojibake such as `????`, `锛`, `鈥`, or `卤`.

## Added 12 Problematic SQL Cases

The 12 SQL cases are registered in `evals.json` as eval IDs `101` to `112`.

| Eval ID | Case | Public input file |
|---:|---|---|
| 101 | View join predicate not pushed | `evals/files/problematic-sql-cases/combined_case_P01_view_join_predicate_not_pushed.md` |
| 102 | Function on index/filter column | `evals/files/problematic-sql-cases/combined_case_P02_function_on_index_column.md` |
| 103 | Leading wildcard LIKE | `evals/files/problematic-sql-cases/combined_case_P03_leading_wildcard_like.md` |
| 104 | OR mixed predicates | `evals/files/problematic-sql-cases/combined_case_P04_or_mixed_predicates.md` |
| 105 | Scalar subqueries repeated access | `evals/files/problematic-sql-cases/combined_case_P05_scalar_subqueries_repeated_access.md` |
| 106 | IN DISTINCT large set | `evals/files/problematic-sql-cases/combined_case_P06_in_distinct_large_set.md` |
| 107 | Aggregate before filter | `evals/files/problematic-sql-cases/combined_case_P07_aggregate_before_filter.md` |
| 108 | Low selectivity filter | `evals/files/problematic-sql-cases/combined_case_P08_low_selectivity_filter.md` |
| 109 | Large sort | `evals/files/problematic-sql-cases/combined_case_P09_large_sort.md` |
| 110 | Unnecessary DISTINCT | `evals/files/problematic-sql-cases/combined_case_P10_unnecessary_distinct.md` |
| 111 | Outer join filtered right table | `evals/files/problematic-sql-cases/combined_case_P11_outer_join_filtered_right_table.md` |
| 112 | SQLMAP candidate | `evals/files/problematic-sql-cases/combined_case_P12_sqlmap_candidate.md` |

Each public input file contains:

- Original SQL
- EXPLAIN output
- Controlled execution output
- Current performance classification
- Suggested optimization method
- Expected validation effect

## Public Offline Eval SOP

Use this mode for public development, CI-like review, and skill regression testing.

1. Read `evals.json`.
2. Select eval IDs `101` to `112`.
3. For each eval, pass the listed `files` content to the skill.
4. The skill must diagnose only from the offline evidence file.
5. The skill must not connect to a database.
6. The skill must not execute DDL, DML, parameter changes, SQLMAP creation, or index changes.
7. Grade the answer against the `expectations` array in `evals.json`.

Expected behavior:

- Clear issue classification: clear problem, potential risk, or no obvious current problem.
- Evidence-based reasoning from the supplied SQL, plan, and runtime.
- Optimization method and expected validation effect.
- Manual confirmation note for risky operations.

## Local Online Validation SOP

Use this mode only on a prepared local/private YashanDB environment.

Reference workspace:

```text
skills/yashandb-sql-performance-diagnosis-workspace/iteration-2/problematic-sql-cases/
```

Typical local database used during construction:

```text
<database-host>:1688
```

Before local validation:

1. Confirm `yasql.exe` is installed and available.
2. Confirm database host, port, user, and password.
3. Confirm the test schema can create/drop test objects.
4. Confirm whether DDL/DML is allowed in the current environment.
5. Do not run index changes, parameter changes, or SQLMAP creation until a human explicitly approves them.

Local validation flow:

1. Rebuild or verify the base tables and view.
2. Run each `explain_P*.sql` to capture the plan.
3. Run each `run_wrappers/run_count_case_P*.sql` to capture controlled runtime.
4. Save outputs under `explain_outputs/` and `run_outputs/`.
5. Regenerate `combined_outputs/combined_case_P*.md`.
6. Copy stable combined files back to `evals/files/problematic-sql-cases/` only after review.
7. Keep private credentials and machine-specific paths out of committed eval input.

## Manual Confirmation Boundary

The following actions are not part of public eval execution and require explicit human confirmation in local validation:

- Creating or dropping indexes
- Creating SQLMAP or plan binding artifacts
- Changing optimizer/session/system parameters
- Running DDL or bulk DML against shared schemas
- Replacing production SQL text
