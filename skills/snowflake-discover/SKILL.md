---
name: snowflake-discover
description: Discovers and queries what the user's Snowflake role can access, and runs SQL, through the execute_sql tool. Lists and describes semantic views, Cortex Search services, Cortex Agents, databases, schemas and tables; queries any semantic view with SEMANTIC_VIEW(); and runs SQL the user provides. Use when the user asks "what data do I have access to", "which semantic views are there", "describe the sales semantic view", "what columns does this table have", "run this SQL", "query the orders table directly", or when another skill needs a table or column name. Don't use for plain-language business questions an agent can answer (use snowflake-ask), AI Functions on text (use snowflake-ai-functions), document search (use snowflake-search), or validated business writes such as tickets (use snowflake-take-action).
---

# Snowflake Discover

Find out what the user can access in Snowflake, query it, and run SQL. Everything runs as
the signed-in user, so results only show what their Snowflake roles allow.

## How Access Works

- Each session runs as the user, with their **default role** as the primary role and their
  **default secondary roles** active, the same as in Snowsight or CoCo. Reads, writes and calls
  to agents, search, AI functions and procedures can use any of these roles.
- **`USE ROLE` and `USE SECONDARY ROLES` are not available** in this session. Never run them.
- **`CREATE` statements use the default role only.** Create objects where that role can create
  them, such as a sandbox schema or the user's personal database. If `CREATE` fails, say which
  role it used and suggest a place the user can create in; don't retry elsewhere on your own.
- The account may apply an **agent guardrail** (a Restricted Session Scope) that narrows what an
  agent may do, for example read only outside a sandbox. To see it, run
  `SELECT SYS_CONTEXT('SNOWFLAKE$SESSION', 'ACTIVE_RESTRICTED_SESSION_SCOPES')`.

## Available MCP Tools

| Tool Name | Mode | Purpose & Required Inputs |
| :--- | :--- | :--- |
| `execute_sql` | Runs as the user (`SYSTEM_EXECUTE_SQL`, not read-only) | Runs one SQL statement and returns the result set. Input: `sql`. What it can do is set by the user's Snowflake roles and the account's agent guardrail, not by the plugin. |

## Discovery Statements

| To find | SQL |
| :--- | :--- |
| Semantic views (business models for Cortex Analyst) | `SHOW SEMANTIC VIEWS IN ACCOUNT` |
| What a semantic view contains (tables, dimensions, metrics) | `DESCRIBE SEMANTIC VIEW <db>.<schema>.<name>` |
| Document search services | `SHOW CORTEX SEARCH SERVICES IN ACCOUNT` |
| Cortex Agents | `SHOW AGENTS IN ACCOUNT` |
| Databases and schemas | `SHOW DATABASES`, `SHOW SCHEMAS IN DATABASE <db>` |
| Tables and views in a schema | `SHOW TABLES IN SCHEMA <db>.<schema>`, `SHOW VIEWS IN SCHEMA <db>.<schema>` |
| Columns of a table | `DESCRIBE TABLE <db>.<schema>.<table>` |
| The user's roles in this session | `SELECT CURRENT_USER(), CURRENT_ROLE(), CURRENT_SECONDARY_ROLES()` |

Narrow `IN ACCOUNT` to `IN DATABASE <db>` or `IN SCHEMA <db>.<schema>` when the list is long.

## Querying a Semantic View Directly

After `DESCRIBE SEMANTIC VIEW`, query it with its own metric and dimension names:

```sql
SELECT * FROM SEMANTIC_VIEW(
  <db>.<schema>.<semantic_view>
  METRICS <table>.<metric>
  DIMENSIONS <table>.<dimension>
)
ORDER BY <metric> DESC
LIMIT 10;
```

The result lists metrics before dimensions, so order by the metric's name, not by position.

Use this when the user asks about a semantic view the Cortex Agent doesn't cover. For plain
questions on views the agent already covers, `snowflake-ask` is simpler.

## Standard Execution Workflow

1. **Pick the Statement**
   - Use the discovery table for "what exists" questions. Start narrow (one schema) when the
     user names one.
   - For SQL the user wrote, run it as given.
   - When writing SQL yourself, use fully qualified names and add `LIMIT` to row-level queries.

2. **Confirm Before Changing Anything**
   - If the SQL would change data or objects (`INSERT`, `UPDATE`, `DELETE`, `MERGE`,
     `CREATE`, `DROP`, `ALTER`, `GRANT`, `TRUNCATE`), restate what it will do and get the
     user's confirmation first.
   - For business records that have a write tool (see `snowflake-take-action`), use that tool
     instead of SQL, because it validates the input.

3. **Execute Once**
   - Call `execute_sql` once. Do not retry a statement that changes data after an error,
     because it may have partly applied.

4. **Present the Result**
   - For lists, show names with a short description or comment, grouped by database and schema.
   - For a semantic view, summarize its tables, key metrics and dimensions in plain words, and
     suggest two or three questions it can answer.
   - For query results, show a small table and say how many rows were returned.

## Examples

| User asks | SQL |
| :--- | :--- |
| "What data can I ask about?" | `SHOW SEMANTIC VIEWS IN ACCOUNT`, then `SHOW CORTEX SEARCH SERVICES IN ACCOUNT` |
| "What's in the sales semantic view?" | `DESCRIBE SEMANTIC VIEW DB.SCHEMA.SALES_SV` |
| "Revenue by region from that view" | `SELECT * FROM SEMANTIC_VIEW(DB.SCHEMA.SALES_SV METRICS orders.total_revenue DIMENSIONS region.region_name) ORDER BY total_revenue DESC` |
| "What columns does the tickets table have?" | `DESCRIBE TABLE DB.SCHEMA.SUPPORT_TICKETS` |
| "Run: SELECT COUNT(*) FROM DB.SCHEMA.ORDERS" | That SQL as given |

## Error Handling

- **Object does not exist or not authorized:** Snowflake returns the same error for both.
  Check the name with a `SHOW` statement; if it's listed, none of the user's roles has access.
  Tell the user to ask their Snowflake admin.
- **Insufficient privileges on `CREATE`:** the default role can't create there. Say so and
  suggest a schema the user can create in (see "How Access Works").
- **Denied by the agent guardrail:** the statement is outside what the account lets agents do
  (for example a write outside the sandbox). Report it as a policy limit; don't look for a way
  around it.
- **`USE ROLE` not allowed:** expected in this session. Explain that Gemini uses the user's
  default and secondary roles automatically.
- **Empty `SHOW` result:** the user's roles can't see any objects of that type there. Say so;
  don't assume none exist.
- **SQL compilation error:** show the error, fix the SQL once if the cause is clear (for
  example a misspelled column), otherwise ask the user.
- **Timeout:** add filters or a `LIMIT` and call once more.
