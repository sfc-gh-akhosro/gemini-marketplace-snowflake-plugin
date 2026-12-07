# Changelog

All notable changes follow [Semantic Versioning](https://semver.org/).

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
