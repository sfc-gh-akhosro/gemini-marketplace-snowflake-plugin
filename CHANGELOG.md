# Changelog

All notable changes follow [Semantic Versioning](https://semver.org/).

## [0.5.2] - 2026-12-14

Syncs the skills with Google's evaluated copy (Nan Jiang's cl/1042690478, the V0.5.3 eval). With both plugins on, accuracy was 33/33, latency matched the baseline, and DESCRIBE calls dropped about 84%.

### Changed
- **`snowflake-catalog`:** the description applies when the question names Snowflake data, when Knowledge Catalog lacks the schema, or when SQL fails. A mounted Knowledge Catalog discovery skill finds tables and semantic views first, but not documents, Cortex Agents or AI Functions. When `lookup_context` returns the schema, it hands off to `snowflake-query` without `DESCRIBE` or `SHOW`. It skips Knowledge Catalog when the user asks to list or describe Snowflake objects.
- **`snowflake-query`:** writes SQL directly on names verified by Knowledge Catalog `lookup_context` or `snowflake-catalog` `DESCRIBE`, and runs `DESCRIBE` only if they're missing or SQL fails.
- **Architecture doc:** the request flow reflects skipping `DESCRIBE` after Knowledge Catalog.

## [0.5.1] - 2026-12-14

Routing fix from Google's side-by-side eval (Arm C, both plugins on one agent): `snowflake-catalog` won 26 of 29 generic business questions, so Knowledge Catalog discovery never ran.

### Changed
- **`snowflake-catalog` description:** no longer says "Use first for any data or business question". It now applies when the question names Snowflake data, or to verify a Knowledge Catalog object before writing SQL, and lets a mounted Knowledge Catalog discovery skill find the asset first.
- **`snowflake-query` description:** runs after `snowflake-catalog` or Knowledge Catalog has found the table or semantic view.

## [0.5.0] - 2026-12-11

SQL is now the default path for data questions, and Cortex is the fallback. Gemini finds the data (in Knowledge Catalog when the Data plugin is on, then verifies it in Snowflake), and runs SQL with `execute_sql`. It hands the question to a Cortex Agent when the user asks for Cortex, when the question combines data and documents, or when SQL can't answer.

### Changed
- **Skills renamed and split.** Skill names stay stable from this release on.
  - `snowflake-discover` → `snowflake-catalog`: read only; finds and verifies objects, and prefers Knowledge Catalog when it's available.
  - New `snowflake-query`: runs SQL with `execute_sql`, including `SEMANTIC_VIEW()`. This is the default for data questions.
  - `snowflake-ask` → `snowflake-cortex`: used only when the user asks for Cortex, for data plus documents, or when SQL can't answer.
  - `snowflake-ai-functions` → `snowflake-function`
  - `snowflake-take-action` → `snowflake-action`
  - `snowflake-search` is unchanged.
- **Semantic views:** when a semantic view covers the question, Gemini queries it with `SEMANTIC_VIEW()` through `execute_sql`, so the governed definitions apply on the SQL path. It no longer hands every covered question to the agent.
- **MCP tool descriptions** (`snowflake/install.sql`): `execute_sql` is described as the default tool for data questions. `cortex_agent` and `cortex_analyst` describe when to use them. Re-run `register.sql` to apply them.
- **Demo agent description** (`demo/register.demo.sql`): no longer says "use first".
- **README:** new skills table, the two routes, and a recommendation to turn on Google's Data plugin.

### Unchanged
- Tool names: `execute_sql`, `cortex_agent`, `cortex_agent_<name>`, `cortex_analyst`, `cortex_search`, `cortex_ai_function` and the write tools. `execute_sql` stays on by default.

## [0.4.0] - 2026-12-07

Gemini now runs as the signed-in user, with the same identity, roles and guardrails as CoCo and CoWork. The plugin no longer has its own permission model.

### Changed
- **OAuth integration:** `OAUTH_USE_SECONDARY_ROLES = IMPLICIT` and `IS_AGENTIC = TRUE`, with no `ALLOWED_ROLES_LIST`. Sessions use the user's default role plus their default secondary roles. Admin roles stay blocked by Snowflake.
- **`SETUP_GEMINI_PLUGIN`:** creates no roles and grants no content.
  - New `access_roles`: the roles that may use the MCP server, `RUN_AI_FUNCTION` and the warehouse.
  - `agents` takes one or more agents (`cortex_agent`, `cortex_agent_<name>`).
  - `execute_sql` can be turned off.
  - Write-tool procedures are governed by the customer's own grants.
- **Skills:** explain the access model (no `USE ROLE`; `CREATE` uses the default role) and stop on permission or guardrail denials instead of retrying.

### Added
- `snowflake/agent-guardrails.sql`: recommended Restricted Session Scope templates for agent sessions.
- Demo role model in `demo/roles.sql`: default role `DEMO_SALES_ENGINEER`, solution role `DEMO_MARKETING_ENGINEER` and sandbox schema `GEMINI_DEMO.SANDBOX`.
- Demo guardrail in `demo/guardrails.sql`: `DEMO_AGENT_SCOPE`.
- A Parity tab in the golden dataset with 22 checks, run in CoCo and through MCP.

### Known
- In testing, any `role_scopes` setting in a Restricted Session Scope (`blocked_roles`, `blocked_secondary_roles`) made the MCP server unreachable for the user, so the templates leave it out.

## [0.3.0] - 2026-12-07

The plugin is now a generic template: the same package works for any Snowflake account, and the demo is one filled-in example.

### Changed
- Generic MCP tool names: `cortex_agent`, `cortex_ai_function`, `execute_sql`, optional `cortex_analyst` and `cortex_search`, and customer-defined write tools (demo: `create_ticket`, `update_ticket`). These replace `tpch_sales_analyst`, `tpch_business_agent`, `support_docs_search`, `create_support_ticket` and `update_ticket_status`.
- Skills rewritten by category, with no TPCH-specific names: `snowflake-ask`, `snowflake-search`, `snowflake-take-action`. They replace `snowflake-query-data`, `snowflake-ask-agent`, `snowflake-search-documents` and `snowflake-manage-records`.
- `snowflake/setup.sql` is split into:
  - `snowflake/install.sql` and `snowflake/register.sql`: connection setup that any customer fills in.
  - `demo/tpch-content.sql`, `demo/register.demo.sql` and `demo/testers.sql`: the demo.
- The MCP server name, URL, OAuth integration and tester users are unchanged.

### Added
- `cortex_ai_function` tool, backed by `RUN_AI_FUNCTION`. It runs AI_COMPLETE, AI_CLASSIFY, AI_EXTRACT, AI_SENTIMENT, AI_TRANSLATE, AI_FILTER, AI_AGG or AI_SUMMARIZE_AGG on one text or a table column, with the caller's rights.
- `snowflake-ai-functions` and `snowflake-discover` skills. Discovery lists semantic views, search services and agents, and queries `SEMANTIC_VIEW()`, all within the user's role.
- `SETUP_GEMINI_PLUGIN` procedure. It builds the MCP server from a JSON config, validates every name, leaves out optional tools when their value is empty, and returns the MCP URL.
- `snowflake/find-your-values.md`.

## [0.2.0] - 2026-12-07

### Added
- `execute_sql` MCP tool (`SYSTEM_EXECUTE_SQL`, `read_only: false`). Statements run with the signed-in user's role.
- `snowflake-query-data` routes explicit SQL, metadata, and supplier, part and line item questions to `execute_sql`.

## [0.1.1] - 2026-11-23

### Fixed
- `tpch_sales_analyst` now runs on a Cortex Agent (`TPCH_SALES_AGENT`) and returns answers. It previously returned only generated SQL.
- Gemini's OAuth token exchange is no longer blocked by the account network policy.

## [0.1.0] - 2026-11-20

### Added
- Plugin manifest, MCP config, README, and license
- Skills: snowflake-query-data, snowflake-search-documents, snowflake-ask-agent, snowflake-manage-records
- Snowflake backend setup script (`snowflake/setup.sql`)
