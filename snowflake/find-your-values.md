# Find your values

Use these to fill in `snowflake/install.sql` and `snowflake/register.sql`. Run them in Snowsight with a role that can see your objects.

| Value | How to find it |
| --- | --- |
| `PLUGIN_DB`, `PLUGIN_SCHEMA` (install.sql) | Any database and schema you control. The MCP server and the plugin procedures live there. `SHOW DATABASES;` |
| `mcp_server` | `<PLUGIN_DB>.<PLUGIN_SCHEMA>.<any name>`, for example `ANALYTICS.GEMINI.GEMINI_PLUGIN_MCP` |
| `warehouse` | `SHOW WAREHOUSES;` An XSMALL warehouse with auto-suspend is enough for most use. |
| `access_roles` | The roles whose users may use Gemini, usually the role your solution already requires. To see who holds a role: `SHOW GRANTS OF ROLE <role>;` Users don't need it as their default role. Admin roles are rejected. |
| `oauth_integration` | Keep `GEMINI_PLUGIN_OAUTH`. To check whether it exists: `SHOW SECURITY INTEGRATIONS LIKE 'GEMINI%';` |
| `agents[].identifier` | `SHOW AGENTS IN ACCOUNT;` Use `database_name.schema_name.name`. To see what an agent uses: `DESCRIBE AGENT <db>.<schema>.<name>;` |
| `analyst_agent` (optional) | An agent with only one Cortex Analyst tool on your main semantic view. Leave `""` to skip. |
| `search_service` (optional) | `SHOW CORTEX SEARCH SERVICES IN ACCOUNT;` Leave `""` to skip. |
| `write_tools[].procedure` | `SHOW PROCEDURES IN SCHEMA <db>.<schema>;` Grant `USAGE` on each procedure to the roles that should be able to call it. |
| Semantic views to attach to your agent | `SHOW SEMANTIC VIEWS IN ACCOUNT;` |

## After register.sql runs

| You need | How to get it |
| --- | --- |
| MCP URL | Returned as `mcp_url`. Format: `https://<org>-<account>.snowflakecomputing.com/api/v2/databases/<DB>/schemas/<SCHEMA>/mcp-servers/<NAME>` |
| OAuth client ID and secret | `SELECT SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('GEMINI_PLUGIN_OAUTH');` Enter them in Gemini. Don't save them in files or the repo. |
| Check the tool list | `DESCRIBE MCP SERVER <mcp_server>;` |
| Check the OAuth settings | `DESCRIBE SECURITY INTEGRATION GEMINI_PLUGIN_OAUTH;` Expect `OAUTH_USE_SECONDARY_ROLES = IMPLICIT`, `IS_AGENTIC = true`, empty `ALLOWED_ROLES_LIST`. |

## Users

Gemini signs each person in as themselves. A user needs:

- **Access through their roles,** the same as in Snowsight or CoCo: one of the `access_roles`, plus `USAGE` on the agents and the data your solution uses. It can be a secondary role; the default role stays as it is.
- **Default secondary roles set to all roles** (`ALL`, the Snowflake default). Check with `SHOW USERS LIKE '<name>';` (column `default_secondary_roles`); set with `ALTER USER <name> SET DEFAULT_SECONDARY_ROLES = ('ALL');`
- **A default warehouse** one of their roles can use: `ALTER USER <name> SET DEFAULT_WAREHOUSE = <warehouse>;`
- **`SNOWFLAKE.CORTEX_USER`** through one of their roles, for Cortex AI.

Two limits to know:
- `USE ROLE` isn't available in the session, so users can't switch roles from Gemini.
- `CREATE` statements use the user's default role. Users create objects where that role can, such as a sandbox schema or their personal database.

## Guardrails (recommended)

To cap what any agent may do for your users, attach a Restricted Session Scope with a session policy. See `snowflake/agent-guardrails.sql`. Check it in a Gemini session through `execute_sql`:

```sql
SELECT SYS_CONTEXT('SNOWFLAKE$SESSION', 'ACTIVE_RESTRICTED_SESSION_SCOPES');
```
