---
name: "generic-plugin-template"
created: "2026-12-07T12:34:31.896Z"
status: pending
---

# Plan: Generic Snowflake plugin template (replace in place)

## Context

- Today snowflake/setup.sql mixes three things: connection setup (role, MCP server, OAuth), TPCH demo content (data, semantic view, search, agents, ticket procs), and Google tester access (users, network policy, guard task).
- .mcp.json points to `GEMINI_DEMO.TPCH.GEMINI_PLUGIN_MCP`. The skills in `skills/*/SKILL.md` name TPCH-specific tools.
- `GENERIC` tools already accept `annotations` (the ticket tools set them), so the new AI Functions tool can be marked read-only.
- Google has finished testing. We replace the design in place, with no second server or duplicate names. Rollback: tag `pre-generic-template` (commit `978314c`) or `v0.2.0`, then re-run that `setup.sql`.

## Three layers

| Layer        | Owner            | Contents                                           | Where                                    |
| ------------ | ---------------- | -------------------------------------------------- | ---------------------------------------- |
| 1 Plugin     | Us               | Skills, plugin.json, .mcp.json, generic tool names | Repo                                     |
| 2 Connection | Customer, once   | Role, warehouse, MCP server, OAuth integration     | `snowflake/connect.sql` fill-in block    |
| 3 Content    | Customer, living | Semantic views, search, agents, procedures         | Their Snowflake account; ours is `demo/` |

## Tool list (fixed names)

| Tool                 | MCP type                                                                      | Core/optional    | Demo backing                     |
| -------------------- | ----------------------------------------------------------------------------- | ---------------- | -------------------------------- |
| `cortex_agent`       | CORTEX\_AGENT\_RUN                                                            | Core             | `TPCH_BUSINESS_AGENT`            |
| `cortex_ai_function` | GENERIC procedure                                                             | Core             | `RUN_AI_FUNCTION` (new)          |
| `execute_sql`        | SYSTEM\_EXECUTE\_SQL                                                          | Core             | `GEMINI_WH`                      |
| `cortex_analyst`     | CORTEX\_AGENT\_RUN (Analyst-only agent; direct Analyst tool returns only SQL) | Optional         | `TPCH_SALES_AGENT`               |
| `cortex_search`      | CORTEX\_SEARCH\_SERVICE\_QUERY                                                | Optional         | `SUPPORT_DOCS_SEARCH`            |
| write tools          | GENERIC procedure                                                             | Customer-defined | `create_ticket`, `update_ticket` |

Layer-3 object names (TPCH\_\*) stay as they are: they're demo content. The MCP server name, URL, OAuth integration and tester users stay the same, so existing connections keep working and only see the new tool list.

## Implementation steps

1. **Branch** `generic-template` from `main`.

2. **Split `setup.sql`, then delete it:**

   - Sections 2–6 go to `demo/tpch-content.sql`.
   - Section 9 goes to `demo/testers.sql`.
   - Sections 1, 7 and 8 become the generic `snowflake/connect.sql`.

3. **Write `snowflake/connect.sql`:**

   - Top `SET` block: `PLUGIN_DB`, `PLUGIN_SCHEMA`, `MCP_SERVER_NAME`, `PLUGIN_ROLE`, `WAREHOUSE`, `OAUTH_INTEGRATION`, `AGENT`, `ANALYST_AGENT` (optional), `SEARCH_SERVICE` (optional).
   - Role and grants, including `SNOWFLAKE.CORTEX_USER`.
   - MCP spec built as a string and run with `EXECUTE IMMEDIATE`; optional tools are left out when their variable is empty; a marked section for the customer's write procedures.
   - Grants re-applied after the replace.
   - `CREATE ... IF NOT EXISTS` for the OAuth integration.
   - Prints the MCP URL. The client secret is retrieved by hand and never printed into the repo.

4. **Write `snowflake/ai_function.sql`:**

   - `RUN_AI_FUNCTION(function, text, table_name, column_name, args, row_limit DEFAULT 100)`, `EXECUTE AS CALLER`.
   - Only these functions are allowed: `AI_COMPLETE, AI_CLASSIFY, AI_EXTRACT, AI_SENTIMENT, AI_SUMMARIZE_AGG, AI_AGG, AI_FILTER, AI_TRANSLATE`.
   - Table and column go through `IDENTIFIER()`, with no string concatenation of user input. Row limit capped at 1,000.
   - Check each function's signature in the docs first.

5. **Demo values:** `demo/connect.demo.sql` is `connect.sql` filled in with `GEMINI_DEMO.TPCH.GEMINI_PLUGIN_MCP`, `GEMINI_PLUGIN_OAUTH`, the TPCH agents and search service, plus `create_ticket` / `update_ticket` mapped to the existing procs.

6. **Skills:** replace the four with `snowflake-ask`, `snowflake-ai-functions`, `snowflake-search`, `snowflake-discover`, `snowflake-take-action`.

   - Each describes a pattern, names the core tools, and says to use whatever tools the server lists.
   - Keep Google's rules: description of 1,024 characters or less with "Don't use for…", body of 150–300 lines, no secrets.
   - Update .gemini-plugin/plugin.json and bump to 0.3.0.

7. **Deploy over the live demo:** run `tpch-content.sql` (unchanged content), `ai_function.sql`, then `connect.demo.sql`.

8. **Docs:**

   - README: three layers, customer setup, changing layer 3, demo setup, rollback.
   - `snowflake/find-your-values.md`.
   - CHANGELOG 0.3.0.
   - Golden dataset updated in place to the new tool names, plus AI Functions and discovery rows.

9. **Hand-off (each step needs your OK):** commit, PR, merge, tag `v0.3.0`, then send Google the new design and tool names.

## Verification

- `DESCRIBE MCP SERVER GEMINI_DEMO.TPCH.GEMINI_PLUGIN_MCP` shows exactly the new tools.

- `local/test-mcp.sh` (OAuth code flow) as `GEMINI_PLUGIN_ROLE`:

  - `tools/list`.
  - An agent question.
  - An analyst question.
  - A search.
  - An AI function on a single text and on `SUPPORT_DOCS.CONTENT`.
  - A discovery flow: `SHOW SEMANTIC VIEWS` and then a `SEMANTIC_VIEW()` query through `execute_sql`.
  - `create_ticket` and `update_ticket`, then `CALL RESET_DEMO_TICKETS()`.

- Negative checks:

  - An AI function outside the allowed list is rejected.
  - A table the role can't read fails.
  - An injection-style table name fails.

- Run `connect.sql` with the optional variables empty to confirm those tools are left out.

- Confirm existing tester OAuth still connects (integration untouched).

## Critical files

- snowflake/setup.sql: the source being split.
- `snowflake/connect.sql`: the new layer-2 template, including the MCP spec.
- `snowflake/ai_function.sql`: the new procedure; it carries the main security risk.
- `skills/*/SKILL.md`: rewritten to be generic.
- README.md: the customer-facing setup story.

## Open questions (they don't block the build)

1. How a customer's MCP URL reaches Gemini (connect screen or fork). This only affects the README wording.
2. Whether Google's review requires each skill to name specific tools. The core tools are named either way.
