# Snowflake Plugin for Gemini Agent

Snowflake's launch-partner plugin for the Gemini Agent plugin marketplace. It lets Gemini Agent users find governed Snowflake data and query it with SQL, hand questions to Cortex Agents and Analyst, run Cortex AI Functions, search documents, and update records, through a Snowflake-managed remote MCP server secured with OAuth.

It works alongside Google's Data plugin (Knowledge Catalog and lakehouse query skills), and both share the same Snowflake connector. Turn on the Data plugin too.

## Access model: Gemini runs as the user

A Gemini session is the user's own Snowflake session, the same as in CoCo or CoWork:

| Concern | How it works | Owner |
| --- | --- | --- |
| Identity | Snowflake OAuth signs each person in as themselves. Every call is audited under their name. | Snowflake |
| Roles | The user's default role is the primary role, and their default secondary roles are active (`OAUTH_USE_SECONDARY_ROLES = IMPLICIT`). A solution role the user holds, such as `MARKETING_ENGINEER`, works without being their default. | Customer RBAC |
| Guardrails | A Restricted Session Scope on a session policy caps what any agent may do for the user (for example read everywhere, write only in a sandbox). It applies to CoCo, CoWork and Gemini alike. | Customer security admin |
| Data protection | Masking and row access policies apply as usual. | Customer governance |
| Plugin | Skills and tool names only. No roles, allowlists or access rules of its own. | Snowflake (this repo) |

Compared with CoCo, there are two limits:
- **`USE ROLE` isn't available** in the OAuth session. Every role the user holds is already active, so it's rarely needed.
- **`CREATE` uses the default role.** Snowflake authorizes object creation from the primary role only.

Also, only agents and search services registered on the MCP server can be called as tools. `execute_sql` can still discover everything the user's roles can see.

## How it fits together

The plugin is the same for every customer. Only the Snowflake side differs, and it has two parts the customer owns. For the full picture (diagram, request flow, access model), see [plugin-architecture.md](plugin-architecture.md).

1. Plugin Layer
    - Owner: Snowflake (this repo)
    - Covers: Skills, manifest, MCP config, and fixed tool names
    - Where: `.gemini-plugin/`, `skills/`, `.mcp.json`

2. Connection Layer
    - Owner: Customer, set up once
    - Covers: MCP server, access grants and OAuth integration
    - Where: `snowflake/install.sql` + `snowflake/register.sql`

3. Data and Object Content
    - Owner: Customer, changes any time
    - Covers: Semantic views, Cortex Search services, Cortex Agents, procedures
    - Where: The customer's Snowflake account. Ours is in `demo/`

Layer 3 never touches the plugin. Attach a new semantic view or search service to your Cortex Agent and Gemini can use it on its next call. Users can also find what their roles can see with the `snowflake-catalog` skill.

## MCP tools

Tool names are fixed so the skills work in every account. What each tool points to is the customer's choice.

| Tool | MCP type | Core or optional | Mode | Demo backing (`GEMINI_DEMO.TPCH`) |
| --- | --- | --- | --- | --- |
| `cortex_agent` | `CORTEX_AGENT_RUN` | Core | Read | Cortex Agent `TPCH_BUSINESS_AGENT` (Analyst + Search) |
| `cortex_agent_<name>` | `CORTEX_AGENT_RUN` | Optional | Read | None (add more agents in `register.sql`) |
| `cortex_ai_function` | `GENERIC` (procedure) | Core | Read | `RUN_AI_FUNCTION`, from `install.sql` |
| `execute_sql` | `SYSTEM_EXECUTE_SQL` | Core (can be turned off) | Runs as the user | Warehouse `GEMINI_WH` |
| `cortex_analyst` | `CORTEX_AGENT_RUN` | Optional | Read | Analyst-only agent `TPCH_SALES_AGENT` on semantic view `TPCH_SALES_SV` |
| `cortex_search` | `CORTEX_SEARCH_SERVICE_QUERY` | Optional | Read | Cortex Search service `SUPPORT_DOCS_SEARCH` |
| Write tools | `GENERIC` (procedure) | Customer-defined | Write | `create_ticket`, `update_ticket` |

Notes:
- `cortex_analyst` runs through an Analyst-only Cortex Agent because a direct Analyst MCP tool returns only generated SQL, not results.
- `cortex_ai_function` runs one allow-listed function (`AI_COMPLETE`, `AI_CLASSIFY`, `AI_EXTRACT`, `AI_SENTIMENT`, `AI_TRANSLATE`, `AI_FILTER`, `AI_AGG`, `AI_SUMMARIZE_AGG`) on one text or on up to 1,000 rows of a column. It runs with the caller's rights, so it can only read what the user's roles can read.
- `execute_sql` has `read_only: false`, so what it can do is set by the user's roles and the agent guardrail, not by the plugin. Snowflake doesn't allow annotation overrides on this tool type or on Cortex Search tools.

## Skills

| Skill | Tools | For |
| --- | --- | --- |
| `snowflake-catalog` | `execute_sql` (read only) | Finding semantic views, agents, search services, tables and columns the user can access; verifying objects found in Knowledge Catalog |
| `snowflake-query` | `execute_sql` | Answering data questions with SQL, including `SEMANTIC_VIEW()`; running SQL the user provides |
| `snowflake-cortex` | `cortex_agent`, `cortex_agent_<name>`, `cortex_analyst` | Questions the user asks Cortex for, that combine data and documents, or that SQL can't answer |
| `snowflake-search` | `cortex_search` | Quoting answers from documents |
| `snowflake-function` | `cortex_ai_function` | Classify, extract, sentiment, translate, filter, summarize, generate |
| `snowflake-action` | The write tools on the server | Creating and updating records |

The skills describe patterns and the core tool names, and they read the server's tool descriptions, so new tools on the server don't break them.

### Two routes for data questions

- **Gemini orchestrates (default):** `snowflake-catalog` finds the table or semantic view, using Knowledge Catalog first when the Data plugin is on and verifying in Snowflake with `DESCRIBE`. Then `snowflake-query` runs SQL with `execute_sql`. When a semantic view covers the question, the query uses `SEMANTIC_VIEW()`, so the governed metric definitions still apply.
- **Snowflake orchestrates (fallback):** `snowflake-cortex` hands the question to a Cortex Agent, which plans across its semantic views and search services and returns one answer. Gemini uses it when the user asks for Cortex, when the question combines data and documents, or when SQL can't answer it.

## Set up for your Snowflake account

1. **Have your content ready (layer 3).** You need at least one Cortex Agent with your semantic views and, optionally, your search services attached, and the roles your users already use for it. If it works for them in CoCo or CoWork, it's ready.
2. **Run `snowflake/install.sql`** as `ACCOUNTADMIN`, after setting `PLUGIN_DB` and `PLUGIN_SCHEMA` at the top. This creates the `RUN_AI_FUNCTION` and `SETUP_GEMINI_PLUGIN` procedures.
3. **Fill in and run `snowflake/register.sql`.** It's one `CALL` with a JSON config: MCP server name, warehouse, `access_roles` (the roles whose users may use Gemini), your agents, the optional analyst agent and search service, `execute_sql` on or off, and your write procedures. It creates no roles and grants no content. [`snowflake/find-your-values.md`](snowflake/find-your-values.md) shows how to look up each value. The result returns `mcp_url`.
4. **Add guardrails (recommended).** Choose a Restricted Session Scope from `snowflake/agent-guardrails.sql` and attach it to the account or to users.
5. **Get the OAuth client.** Run `SELECT SYSTEM$SHOW_OAUTH_CLIENT_SECRETS('GEMINI_PLUGIN_OAUTH');` yourself. Keep the secret out of files and chat.
6. **Connect in Gemini Agent.** Install the Snowflake plugin, then enter `mcp_url` and the OAuth client ID and secret. Users sign in with their own Snowflake account.

Re-running `register.sql` updates the tool list and keeps the MCP URL and the OAuth integration, so existing connections keep working.

## Demo (what Google tests)

The demo is layer 2 and layer 3 filled in with our values in account `SFSENORTHAMERICA-AKHOSRO_GCP`. It reproduces a real customer:
- a user's default role is `DEMO_SALES_ENGINEER`, which owns `GEMINI_DEMO.SANDBOX`;
- the solution role `DEMO_MARKETING_ENGINEER` holds the agents, semantic view, search, procedures and data, and is active as a secondary role;
- the guardrail `DEMO_AGENT_SCOPE` lets agents read everywhere but write only in the sandbox and the personal database.

Run as `ACCOUNTADMIN`, in order:

1. `demo/tpch-content.sql`: TPC-H data, support tickets and documents, Cortex Search, semantic view, and the two Cortex Agents.
2. `demo/roles.sql`: the two demo roles, the sandbox, and role assignments for demo users.
3. `demo/guardrails.sql`: the Restricted Session Scope and session policy for demo users.
4. `snowflake/install.sql` with `PLUGIN_DB = 'GEMINI_DEMO'` and `PLUGIN_SCHEMA = 'TPCH'`.
5. `demo/register.demo.sql`: `register.sql` with our values. The URL is the one in `.mcp.json`.
6. `demo/testers.sql`: Google tester users, network policy, and an hourly guard task that runs until 2026-12-31.

The golden dataset's Parity tab lists 22 checks, covering agents, Analyst, search, AI Functions, discovery, SQL, writes and expected denials. Each must pass in CoCo and in Gemini as a demo user. Before each evaluation pass, run `CALL GEMINI_DEMO.TPCH.RESET_DEMO_TICKETS();` so tickets T-1001 to T-1005 match the golden dataset.

**Rollback:** tag `v0.3.0` has the fixed plugin role design: re-run its `demo/register.demo.sql` and set the OAuth integration back to `ALLOWED_ROLES_LIST = (GEMINI_PLUGIN_ROLE)`, `OAUTH_USE_SECONDARY_ROLES = NONE`. Tag `pre-generic-template` (or `v0.2.0`) has the original TPCH-named tools.

## Sources and guides

- **Google: Partner Plugin & Skill Best Practices Guide (v3)**: package layout, `SKILL.md` rules, MCP hygiene, the 26 security checks (CRIT-01 to CRIT-26). https://services.google.com/fh/files/misc/gemini-partner-plugin-best-practices-guide-v3.pdf
- **Google: Golden Evaluation Dataset Template (v3)**: two tabs, *Search and Answers* and *Mutative Actions*. https://services.google.com/fh/files/misc/gemini-partner-plugin-golden-evaluation-dataset-template-v3.pdf
- **Snowflake quickstart (ours): Snowflake Cortex + Gemini Enterprise on Iceberg**: MCP server, OAuth integration, and the Gemini connector pattern. https://www.snowflake.com/en/developers/guides/quickstart-iceberg-cortex-gemini/
- **Snowflake docs**: [MCP servers](https://docs.snowflake.com/en/user-guide/snowflake-cortex/mcp-server), [Cortex Agents](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-agents), [Semantic views](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-analyst/semantic-view), [Cortex AI Functions](https://docs.snowflake.com/en/user-guide/snowflake-cortex/aisql), [Snowflake OAuth for custom clients](https://docs.snowflake.com/en/user-guide/oauth-custom), [Restricted Session Scope for agents](https://docs.snowflake.com/en/user-guide/restricted-session-scope)

## Key packaging rules (from the guide)

- Manifest only inside `.gemini-plugin/`; `skills/` and `.mcp.json` sit at the repo root
- `name` slugs use kebab-case with a `snowflake-` prefix; never use bare Google product names
- `SKILL.md`: description at most 1,024 characters, with trigger phrases and "Don't use for…" boundaries; body of 150–300 lines (hard cap 500); no CLI installs
- No secrets anywhere in the package (CRIT-21)
- Read tools must return `readOnlyHint: true` where Snowflake allows annotations (`GENERIC` and `CORTEX_AGENT_RUN`)
- OAuth redirect URI: `https://vertexaisearch.cloud.google.com/oauth-redirect`
- Pin the git commit SHA or release tag when submitting
