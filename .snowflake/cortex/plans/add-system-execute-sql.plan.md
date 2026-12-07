---
name: "add-system-execute-sql"
created: "2026-12-07T09:47:49.995Z"
status: pending
---

# Plan: Add SYSTEM\_EXECUTE\_SQL to the Gemini Snowflake plugin (Option A)

## Decision\`

- Add one `SYSTEM_EXECUTE_SQL` tool to the existing `GEMINI_DEMO.TPCH.GEMINI_PLUGIN_MCP` server.
- `read_only: false`: SQL is limited only by what the caller's role (`GEMINI_PLUGIN_ROLE`) is granted.
- `.mcp.json` doesn't change: same server and URL, no new OAuth.

## 1. Backend: `snowflake/setup.sql`

- In section 7, add this tool to the MCP server specification:
  ```yaml
  - name: "execute_sql"
    title: "Execute SQL"
    type: "SYSTEM_EXECUTE_SQL"
    description: "Runs a SQL statement in Snowflake with the caller's role and returns the result. Use for ad hoc queries, metadata (SHOW/DESCRIBE), or SQL the user provides. Prefer tpch_sales_analyst / tpch_business_agent for business questions."
    config:
      read_only: false
      warehouse: "GEMINI_WH"
      query_timeout: 300
  ```
- Replace the comment at line 322 ("No SYSTEM\_EXECUTE\_SQL tool...") with a note that the SQL tool is exposed, `read_only: false`, and governed by RBAC on the role.
- Grants: `GEMINI_PLUGIN_ROLE` already has `CORTEX_USER`, `GEMINI_WH` usage and `SELECT` on the schema. Nothing new is needed. Re-run `GRANT USAGE ON MCP SERVER` immediately after `CREATE OR REPLACE`, which drops grants.
- Make sure the account parameter `CORTEX_MCP_SERVER_FORCE_SQL_EXEC_READ_ONLY` is not TRUE, otherwise `read_only: false` is ignored. Check with `SHOW PARAMETERS LIKE 'CORTEX_MCP_SERVER_FORCE_SQL_EXEC_READ_ONLY' IN ACCOUNT`.

## 2. Plugin files

- `skills/snowflake-query-data/SKILL.md`: add routing guidance:

  - agents for natural-language business questions
  - `execute_sql` for explicit SQL, SHOW/DESCRIBE, listing objects, or questions the semantic view doesn't cover
  - for DML/DDL through `execute_sql`, confirm the intent with the user and run it once, with no automatic retry

- `skills/snowflake-manage-records/SKILL.md`: keep ticket writes on the two procedure tools, not raw `INSERT`/`UPDATE`, because they validate input.

- `.gemini-plugin/plugin.json`: bump the version to 0.2.0 and mention SQL execution in the description.

- `README.md`: add `execute_sql` to the tool list, with a note that its permissions come from the OAuth role.

- `CHANGELOG.md`: add a 0.2.0 entry.

## 3. Deploy (dev account SFSENORTHAMERICA-AKHOSRO\_GCP)

- Run the updated section 7 (MCP server + grant) as ACCOUNTADMIN.
- Check that `DESCRIBE MCP SERVER GEMINI_DEMO.TPCH.GEMINI_PLUGIN_MCP` shows `execute_sql` with `read_only: false`.

## 4. Test

**MCP level** (curl `tools/list` and `tools/call` with an OAuth token or PAT for `GEMINI_PLUGIN_ROLE`):

- `tools/list` includes `execute_sql`. Record the annotations Snowflake returns for it.
- `SELECT COUNT(*) FROM GEMINI_DEMO.TPCH.ORDERS` → 1,500,000.
- `SHOW TABLES IN SCHEMA GEMINI_DEMO.TPCH` → works.
- `CALL GEMINI_DEMO.TPCH.CREATE_SUPPORT_TICKET(1234,'billing','test')` → works (role has USAGE). Then `CALL RESET_DEMO_TICKETS()` as an admin.
- `INSERT INTO SUPPORT_TICKETS ...` → fails with a privilege error (role has no INSERT). This proves RBAC, not `read_only`, is what limits writes.
- `CREATE TABLE GEMINI_DEMO.TPCH.X ...` → fails with a privilege error.
- A long query respects `query_timeout`.

**Gemini level** (install the plugin from this branch):

- "Run: SELECT r\_name, COUNT(\*) FROM ... GROUP BY 1" → uses `execute_sql`.
- "What was total revenue in 1997?" → still uses `tpch_sales_analyst`.
- "What tables do I have?" → uses `execute_sql` with SHOW.
- "Create a ticket for customer 1234, damaged item" → still uses `create_support_ticket`.
- Record whether Gemini shows an approval prompt for `execute_sql`.
- Run the existing golden-dataset evaluation (after `RESET_DEMO_TICKETS`) and confirm no regressions.

## 5. Release

- Commit on a branch, open a PR and merge. Tag v0.2.0.
- Reply to Google before 10:00 AM PT on Dec 7: yes for Dec 9, `SYSTEM_EXECUTE_SQL` included, permissions controlled by the user's Snowflake role.
- Rollback: re-run the previous section 7 specification without the tool, then run its grant.

## Risks

- Gemini may choose SQL over the agents for business questions. Mitigated by the tool description and skill routing. Checked in the eval.
- Annotations can't be overridden for this tool type, so Gemini's read/write labelling is out of our control. Note it in the README.
- Customers who connect with a powerful role can run DDL/DML through it. This is intended ("whatever the role permits"); the README should advise using a least-privileged role.
