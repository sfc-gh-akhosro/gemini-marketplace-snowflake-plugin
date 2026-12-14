---
name: snowflake-catalog
description: Finds what Snowflake data and objects the signed-in user can access, live and read only, through the execute_sql tool. Lists and describes semantic views, Cortex Agents, Cortex Search services, databases, schemas, tables, views and columns, with their comments and tags. This is Snowflake's live view for this user, not a synced copy. Use when the question names Snowflake data, when Knowledge Catalog lacks the schema, or when SQL fails. When a Knowledge Catalog discovery skill is mounted, let it find tables and semantic views first (not documents, Cortex Agents, or AI Functions). Also use when the user asks "what data do I have", "which semantic views are there", "describe the sales semantic view" or "what columns does this table have". Don't use to compute an answer (use snowflake-query), to ask a Cortex Agent (use snowflake-cortex), to search documents (use snowflake-search), for AI Functions on text (use snowflake-function), or to change records (use snowflake-action).
---

# Snowflake Catalog

Find the data and objects that can answer the user's question, and hand off to the skill that
uses them. Read only: never change anything here.

## How Access Works

- Each session runs as the user, with their **default role** as the primary role and their
  **default secondary roles** active, the same as in Snowsight or CoCo. Results only show what
  these roles can see.
- **`USE ROLE` and `USE SECONDARY ROLES` are not available** in this session. Never run them.
- The account may apply an **agent guardrail** (a Restricted Session Scope) that narrows what an
  agent may do. To see it, run
  `SELECT SYS_CONTEXT('SNOWFLAKE$SESSION', 'ACTIVE_RESTRICTED_SESSION_SCOPES')`.

## With Knowledge Catalog

If Knowledge Catalog or Data plugin tools are available, search there first for unnamed tables, semantic views, and business context (skip it for documents, Cortex Agents, AI Functions, or when the user asks to list or describe Snowflake tables, views, semantic views, or columns). When lookup_context returns the schema (or semantic view metrics and dimensions), hand off straight to snowflake-query without DESCRIBE or SHOW; run DESCRIBE or SHOW only if schema is missing, the user asks to list or describe objects, or SQL fails.

Without Knowledge Catalog, search with the statements below.

## Available MCP Tools

| Tool Name | Mode | Purpose & Required Inputs |
| :--- | :--- | :--- |
| `execute_sql` | Runs as the user (`SYSTEM_EXECUTE_SQL`) | Runs one SQL statement and returns the result set. Input: `sql`. In this skill, use it only for the read-only statements below. |

## Discovery Statements

| To find | SQL |
| :--- | :--- |
| Semantic views (governed metrics and dimensions) | `SHOW SEMANTIC VIEWS IN ACCOUNT` |
| What a semantic view contains | `DESCRIBE SEMANTIC VIEW <db>.<schema>.<name>` |
| Cortex Agents | `SHOW AGENTS IN ACCOUNT` |
| Document search services | `SHOW CORTEX SEARCH SERVICES IN ACCOUNT` |
| Databases and schemas | `SHOW DATABASES`, `SHOW SCHEMAS IN DATABASE <db>` |
| Tables and views | `SHOW TABLES IN SCHEMA <db>.<schema>`, `SHOW VIEWS IN SCHEMA <db>.<schema>` |
| Objects by name | `SHOW TABLES LIKE '%<word>%' IN ACCOUNT` |
| Columns of a table, with comments | `DESCRIBE TABLE <db>.<schema>.<table>` |
| Columns by name across a database | `SELECT table_schema, table_name, column_name, comment FROM <db>.INFORMATION_SCHEMA.COLUMNS WHERE column_name ILIKE '%<word>%' LIMIT 50` |
| The user's roles in this session | `SELECT CURRENT_USER(), CURRENT_ROLE(), CURRENT_SECONDARY_ROLES()` |

Narrow `IN ACCOUNT` to `IN DATABASE <db>` or `IN SCHEMA <db>.<schema>` when the list is long.

## Standard Execution Workflow

1. **Search**
   - Start with Knowledge Catalog if it is available, otherwise with the statements above.
   - Look for a semantic view that covers the question first, then tables and views.
2. **Verify**
   - If Knowledge Catalog lookup_context did not return the schema, run DESCRIBE on the object you plan to use. Use only verified column, metric, and dimension names.
3. **Hand Off**
   - A semantic view covers the question: `snowflake-query` with `SEMANTIC_VIEW()`.
   - Tables or views cover it: `snowflake-query` with SQL.
   - Only documents cover it: `snowflake-search`.
   - Nothing covers it, or the user asks for Cortex: `snowflake-cortex`.
4. **Present (when the user asked what exists)**
   - Show names with a short description, grouped by database and schema.
   - For a semantic view, summarize its tables, metrics and dimensions, and suggest two or three
     questions it can answer.

## Examples

| User asks | Statements |
| :--- | :--- |
| "What data can I ask about?" | `SHOW SEMANTIC VIEWS IN ACCOUNT`, `SHOW AGENTS IN ACCOUNT`, `SHOW CORTEX SEARCH SERVICES IN ACCOUNT` |
| "What was revenue by region in 1997?" | `SHOW SEMANTIC VIEWS IN ACCOUNT`, then `DESCRIBE SEMANTIC VIEW` on the match, then hand off to `snowflake-query` |
| "Where is customer email stored?" | `INFORMATION_SCHEMA.COLUMNS` with `column_name ILIKE '%email%'` |
| "What columns does the tickets table have?" | `DESCRIBE TABLE DB.SCHEMA.SUPPORT_TICKETS` |

## Error Handling

- **Object does not exist or not authorized:** Snowflake returns the same error for both. If a
  `SHOW` lists it, none of the user's roles has access. Tell the user to ask their Snowflake
  admin.
- **Empty `SHOW` result:** the user's roles can't see objects of that type there. Say so; don't
  assume none exist.
- **Object found in Knowledge Catalog but not in Snowflake:** it was dropped, renamed, or the
  user can't access it. Don't write SQL on it.
- **`USE ROLE` not allowed:** expected. Gemini uses the user's default and secondary roles.
