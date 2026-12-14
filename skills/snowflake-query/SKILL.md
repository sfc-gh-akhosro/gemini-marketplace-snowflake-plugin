---
name: snowflake-query
description: Answers data and business questions by running SQL in Snowflake as the signed-in user through the execute_sql tool, including SEMANTIC_VIEW() queries on governed semantic views. This is the default path for questions like "what was revenue last quarter", "top 10 customers by spend", "revenue by region for 1997" or "how many orders are open", after Knowledge Catalog or snowflake-catalog has found the table or semantic view. Also runs SQL the user provides. Don't use to find what exists (use snowflake-catalog), when the user asks for a Cortex Agent or Cortex Analyst, or when SQL can't answer (use snowflake-cortex), to search documents (use snowflake-search), for AI Functions on text (use snowflake-function), or to create or update business records that have a write tool (use snowflake-action).
---

# Snowflake Query

Answer the question with SQL that runs in Snowflake as the user. Every number must come from a
query result. Never estimate or invent numbers.

## How Access Works

- SQL runs with the user's **default role** and **default secondary roles**. `USE ROLE` and
  `USE SECONDARY ROLES` are not available.
- **`CREATE` statements use the default role only.** If one fails, say which role it used and
  suggest a place the user can create in, such as a sandbox schema.
- An **agent guardrail** may limit what agents can do, for example read only outside a sandbox.

## Available MCP Tools

| Tool Name | Mode | Purpose & Required Inputs |
| :--- | :--- | :--- |
| `execute_sql` | Runs as the user (`SYSTEM_EXECUTE_SQL`, not read-only) | Runs one SQL statement and returns the result set. Input: `sql`. |

## Before Writing SQL

Use only objects, metrics, dimensions (with logical table names), and columns verified by Knowledge Catalog lookup_context or snowflake-catalog DESCRIBE. If lookup_context returned them, write SQL directly; run DESCRIBE only if missing or SQL fails. Never guess an unverified name.

## Choosing the Query

| Situation | Query |
| :--- | :--- |
| A semantic view covers the question | `SEMANTIC_VIEW()` with its metric and dimension names |
| Tables or views cover it | Plain SQL with fully qualified names |
| The user wrote the SQL | Run it as given |

Prefer the semantic view when one covers the question: its metrics are the governed definitions.

## Querying a Semantic View

```sql
SELECT * FROM SEMANTIC_VIEW(
  <db>.<schema>.<semantic_view>
  METRICS <table>.<metric>
  DIMENSIONS <table>.<dimension>
  WHERE <table>.<dimension> = '<value>'
)
ORDER BY <metric> DESC
LIMIT 10;
```

Use the verified metric and dimension names; results list metrics first, so order by the metric name.

## Standard Execution Workflow

1. **Write the SQL**
   - Fully qualified names. Add `LIMIT` to row-level queries and keep rankings to the top 5 or 10.
   - Resolve relative dates ("last quarter") to exact dates when the context makes them clear.
2. **Confirm Before Changing Anything**
   - If the SQL changes data or objects (`INSERT`, `UPDATE`, `DELETE`, `MERGE`, `CREATE`, `DROP`,
     `ALTER`, `GRANT`, `TRUNCATE`), restate what it will do and get the user's confirmation.
   - For business records that have a write tool, use `snowflake-action` instead.
3. **Execute Once**
   - Call `execute_sql` once. Don't retry a statement that changes data after an error.
4. **Present the Answer**
   - Lead with the number, ranking or finding in one sentence.
   - Format currency with a symbol and thousands separators; use M or B for large totals.
   - Use a short list or small table for rankings and breakdowns, and say how many rows returned.
   - Name the semantic view or tables used, and offer the SQL.

## Falling Back to Cortex

Use `snowflake-cortex` when:
- The SQL fails twice, or no table or semantic view covers the question.
- The question needs reasoning across several sources, such as data plus policy documents.
- The user asks for a Cortex Agent or Cortex Analyst.

## Examples

| User asks | SQL |
| :--- | :--- |
| "Show revenue by region for 1997, highest first" | `SELECT * FROM SEMANTIC_VIEW(DB.SCHEMA.SALES_SV METRICS orders.total_revenue DIMENSIONS region.region_name WHERE orders.order_year = 1997) ORDER BY total_revenue DESC` |
| "How many customers do we have?" | `SELECT * FROM SEMANTIC_VIEW(DB.SCHEMA.SALES_SV METRICS customer.customer_count)` |
| "How many open tickets are there?" | `SELECT COUNT(*) FROM DB.SCHEMA.SUPPORT_TICKETS WHERE status = 'OPEN'` |
| "Run: SELECT COUNT(*) FROM DB.SCHEMA.ORDERS" | That SQL as given |

## Error Handling

- **Object does not exist or not authorized:** check the name with `snowflake-catalog`. If it's
  listed, none of the user's roles has access; tell the user to ask their Snowflake admin.
- **SQL compilation error:** fix it once if the cause is clear (for example a misspelled column),
  otherwise check the names with `DESCRIBE` or fall back to `snowflake-cortex`.
- **Denied by the agent guardrail:** report it as a policy limit; don't look for a way around it.
- **Insufficient privileges on `CREATE`:** the default role can't create there. Say so.
- **Timeout:** add filters or a `LIMIT` and call once more.
