# Snowflake Plugin for Gemini Agent

Snowflake's launch-partner plugin for the Gemini Agent plugin marketplace. It lets Gemini Agent users ask questions of governed Snowflake data, run Cortex AI Functions, search documents, discover data and run SQL, and update records, through a Snowflake-managed remote MCP server secured with OAuth. Snowflake role-based access control applies to every call.

## How it fits together

The plugin is the same for every customer. Only the Snowflake side differs, and it has two parts the customer owns.

| Layer | Owner | What it is | Where |
| --- | --- | --- | --- |
| 1. Plugin | Snowflake (this repo) | Skills, manifest, MCP config, and fixed tool names | `.gemini-plugin/`, `skills/`, `.mcp.json` |
| 2. Connection | Customer, set up once | Role, warehouse, MCP server and OAuth integration | `snowflake/install.sql` + `snowflake/register.sql` |
| 3. Content | Customer, changes anytime | Semantic views, Cortex Search services, Cortex Agents, procedures | The customer's Snowflake account. Ours is in `demo/` |

Layer 3 never touches the plugin. Attach a new semantic view or search service to your Cortex Agent and Gemini can use it on its next call. Users can also discover what their role can see with the `snowflake-discover` skill.

## MCP tools

Tool names are fixed so the skills work in every account. What each tool points to is the customer's choice.

| Tool | MCP type | Core or optional | Mode | Demo backing (`GEMINI_DEMO.TPCH`) |
| --- | --- | --- | --- | --- |
| `cortex_agent` | `CORTEX_AGENT_RUN` | Core | Read | Cortex Agent `TPCH_BUSINESS_AGENT` (Analyst + Search) |
| `cortex_ai_function` | `GENERIC` (procedure) | Core | Read | `RUN_AI_FUNCTION`, from `install.sql` |
| `execute_sql` | `SYSTEM_EXECUTE_SQL` | Core | Runs with the user's role | Warehouse `GEMINI_WH` |
| `cortex_analyst` | `CORTEX_AGENT_RUN` | Optional | Read | Analyst-only agent `TPCH_SALES_AGENT` on semantic view `TPCH_SALES_SV` |
| `cortex_search` | `CORTEX_SEARCH_SERVICE_QUERY` | Optional | Read | Cortex Search service `SUPPORT_DOCS_SEARCH` |
| Write tools | `GENERIC` (procedure) | Customer-defined | Write | `create_ticket`, `update_ticket` |

Notes:
- `cortex_analyst` runs through an Analyst-only Cortex Agent because a direct Analyst MCP tool returns only generated SQL, not results.
- `cortex_ai_function` runs one allow-listed function (`AI_COMPLETE`, `AI_CLASSIFY`, `AI_EXTRACT`, `AI_SENTIMENT`, `AI_TRANSLATE`, `AI_FILTER`, `AI_AGG`, `AI_SUMMARIZE_AGG`) on one text or on up to 1,000 rows of a column. It runs with the caller's rights, so it can only read what the user's role can read.
- `execute_sql` has `read_only: false`, so what it can do is set by RBAC, not by the plugin. Snowflake doesn't allow annotation overrides on this tool type or on Cortex Search tools. Connect with a least-privileged role.

## Skills

| Skill | Tools | For |
| --- | --- | --- |
| `snowflake-ask` | `cortex_agent`, `cortex_analyst` | Business questions in plain language |
| `snowflake-ai-functions` | `cortex_ai_function` | Classify, extract, sentiment, translate, filter, summarize, generate |
| `snowflake-search` | `cortex_search` | Quoting answers from documents |
| `snowflake-discover` | `execute_sql` | Listing semantic views, search services, agents and tables; querying `SEMANTIC_VIEW()`; running SQL |
| `snowflake-take-action` | The write tools on the server | Creating and updating records |

The skills describe patterns and the core tool names, and they read the server's tool descriptions, so new tools on the server don't break them.

## Set up for your Snowflake account

1. **Have your content ready (layer 3).** You need at least one Cortex Agent with your semantic views and, optionally, your search services attached. Grant `SELECT` and `USAGE` on that content to the role you'll use, `GEMINI_PLUGIN_ROLE` by default.
2. **Run `snowflake/install.sql`** as `ACCOUNTADMIN`, after setting `PLUGIN_DB` and `PLUGIN_SCHEMA` at the top. This creates the `RUN_AI_FUNCTION` and `SETUP_GEMINI_PLUGIN` procedures.
3. **Fill in and run `snowflake/register.sql`.** It's one `CALL` with a JSON config: MCP server name, warehouse, role, OAuth integration, your agent, the optional analyst agent and search service, and your write procedures. [`snowflake/find-your-values.md`](snowflake/find-your-values.md) shows how to look up each value. The result returns `mcp_url`.
4. **Get the OAuth client.** Run `SELECT SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('GEMINI_PLUGIN_OAUTH');` yourself. Keep the secret out of files and chat.
5. **Connect in Gemini Agent.** Install the Snowflake plugin, then enter `mcp_url` and the OAuth client ID and secret. Users sign in with their Snowflake account; the role must be their default role, with a default warehouse.

Re-running `register.sql` updates the tool list and keeps the MCP URL and the OAuth integration, so existing connections keep working.

## Demo (what Google tests)

The demo is layer 2 and layer 3 filled in with our values in account `SFSENORTHAMERICA-AKHOSRO_GCP`. Run as `ACCOUNTADMIN`, in order:

1. `demo/tpch-content.sql`: TPC-H data, support tickets and documents, Cortex Search, semantic view, and the two Cortex Agents.
2. `snowflake/install.sql` with `PLUGIN_DB = 'GEMINI_DEMO'` and `PLUGIN_SCHEMA = 'TPCH'`.
3. `demo/register.demo.sql`: `register.sql` with our values. The URL is the one in `.mcp.json`.
4. `demo/testers.sql`: Google tester users, network policy, and an hourly guard task that runs until 2026-12-31.

Before each evaluation pass, run `CALL GEMINI_DEMO.TPCH.RESET_DEMO_TICKETS();` so tickets T-1001 to T-1005 match the golden dataset.

**Rollback:** tag `pre-generic-template` (or `v0.2.0`) has the previous design. Check it out and run its `snowflake/setup.sql` to restore the old tool names.

## Sources and guides

- **Google: Partner Plugin & Skill Best Practices Guide (v3)**: package layout, `SKILL.md` rules, MCP hygiene, the 26 security checks (CRIT-01 to CRIT-26). https://services.google.com/fh/files/misc/gemini-partner-plugin-best-practices-guide-v3.pdf
- **Google: Golden Evaluation Dataset Template (v3)**: two tabs, *Search and Answers* and *Mutative Actions*. https://services.google.com/fh/files/misc/gemini-partner-plugin-golden-evaluation-dataset-template-v3.pdf
- **Snowflake quickstart (ours): Snowflake Cortex + Gemini Enterprise on Iceberg**: MCP server, OAuth integration, and the Gemini connector pattern. https://www.snowflake.com/en/developers/guides/quickstart-iceberg-cortex-gemini/
- **Snowflake docs**: [MCP servers](https://docs.snowflake.com/en/user-guide/snowflake-cortex/mcp-server), [Cortex Agents](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-agents), [Semantic views](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-analyst/semantic-view), [Cortex AI Functions](https://docs.snowflake.com/en/user-guide/snowflake-cortex/aisql)

## Key packaging rules (from the guide)

- Manifest only inside `.gemini-plugin/`; `skills/` and `.mcp.json` sit at the repo root
- `name` slugs use kebab-case with a `snowflake-` prefix; never use bare Google product names
- `SKILL.md`: description at most 1,024 characters, with trigger phrases and "Don't use for…" boundaries; body of 150–300 lines (hard cap 500); no CLI installs
- No secrets anywhere in the package (CRIT-21)
- Read tools must return `readOnlyHint: true` where Snowflake allows annotations (`GENERIC` and `CORTEX_AGENT_RUN`)
- OAuth redirect URI: `https://vertexaisearch.cloud.google.com/oauth-redirect`
- Pin the git commit SHA or release tag when submitting
