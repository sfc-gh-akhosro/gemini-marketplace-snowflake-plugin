# Changelog

All notable changes follow [Semantic Versioning](https://semver.org/).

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
