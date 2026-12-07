# Find your values

Use these to fill in `snowflake/install.sql` and `snowflake/register.sql`. Run them in Snowsight with a role that can see your objects.

| Value | How to find it |
| --- | --- |
| `PLUGIN_DB`, `PLUGIN_SCHEMA` (install.sql) | Any database and schema you control. The MCP server and the plugin procedures live there. `SHOW DATABASES;` |
| `mcp_server` | `<PLUGIN_DB>.<PLUGIN_SCHEMA>.<any name>`, for example `ANALYTICS.GEMINI.GEMINI_PLUGIN_MCP` |
| `warehouse` | `SHOW WAREHOUSES;` An XSMALL warehouse with auto-suspend is enough for most use. |
| `role` | Keep `GEMINI_PLUGIN_ROLE`, or use an existing least-privileged role. `SHOW ROLES;` |
| `oauth_integration` | Keep `GEMINI_PLUGIN_OAUTH`. To check whether it exists: `SHOW SECURITY INTEGRATIONS LIKE 'GEMINI%';` |
| `agent` | `SHOW AGENTS IN ACCOUNT;` Use `database_name.schema_name.name`. To see what it can use: `DESCRIBE AGENT <db>.<schema>.<name>;` |
| `analyst_agent` (optional) | An agent with only one Cortex Analyst tool on your main semantic view. `SHOW AGENTS IN ACCOUNT;` Leave `""` to skip. |
| `search_service` (optional) | `SHOW CORTEX SEARCH SERVICES IN ACCOUNT;` Leave `""` to skip. |
| `write_tools[].procedure` and `signature` | `SHOW PROCEDURES IN SCHEMA <db>.<schema>;` The `arguments` column shows the types, for example `CREATE_SUPPORT_TICKET(NUMBER, VARCHAR, VARCHAR, VARCHAR)`. Use them as `signature`, for example `"NUMBER, STRING, STRING, STRING"`. |
| `grant_to_users` (optional) | `SHOW USERS;` Use the user `name`. |
| Semantic views to attach to your agent | `SHOW SEMANTIC VIEWS IN ACCOUNT;` |

## After register.sql runs

| You need | How to get it |
| --- | --- |
| MCP URL | Returned as `mcp_url`. Format: `https://<org>-<account>.snowflakecomputing.com/api/v2/databases/<DB>/schemas/<SCHEMA>/mcp-servers/<NAME>` |
| OAuth client ID and secret | `SELECT SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('GEMINI_PLUGIN_OAUTH');` Enter them in Gemini. Don't save them in files or the repo. |
| Check the tool list | `DESCRIBE MCP SERVER <mcp_server>;` |
| Check what the role can reach | `SHOW GRANTS TO ROLE GEMINI_PLUGIN_ROLE;` |

## Users

Each person who uses the plugin needs:

- The plugin role as their **default role**. The OAuth integration doesn't use secondary roles.
  `ALTER USER <name> SET DEFAULT_ROLE = GEMINI_PLUGIN_ROLE;`
- A **default warehouse** the role can use.
  `ALTER USER <name> SET DEFAULT_WAREHOUSE = <warehouse>;`
- The `SNOWFLAKE.CORTEX_USER` database role, through the plugin role. `register.sql` grants it.
