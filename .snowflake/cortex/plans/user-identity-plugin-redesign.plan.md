# Plan: User-identity plugin redesign (demo solution first, then plugin)

## Context

What I checked in account `SFSENORTHAMERICA-AKHOSRO_GCP`:
- **Layer-3 content** already exists in `GEMINI_DEMO.TPCH`: the TPC-H tables, `TPCH_SALES_SV`, `SUPPORT_DOCS_SEARCH`, the agents `TPCH_BUSINESS_AGENT` and `TPCH_SALES_AGENT`, and the ticket procedures. All of it is currently granted to `GEMINI_PLUGIN_ROLE`.
- **OAuth integration** `GEMINI_PLUGIN_OAUTH`: `ALLOWED_ROLES_LIST = (GEMINI_PLUGIN_ROLE)`, `OAUTH_USE_SECONDARY_ROLES = NONE`, `IS_AGENTIC = false`. These are the cause of the "works in CoCo, not in Gemini" gap.
- **Test users:** HEYDARI, SUNNYWALIA and UNNAYANJAIN have default role `GEMINI_PLUGIN_ROLE` and `DEFAULT_SECONDARY_ROLES = ["ALL"]`.
- **Restricted Session Scope** is supported: `SHOW RESTRICTED SESSION SCOPES` runs. No session policies exist yet.
- **No Snowflake Intelligence object** shows in `SHOW SNOWFLAKE INTELLIGENCES`, so CoWork may need the agent added before it's visible.

### Principles
- **One identity:** a Gemini session is the user's own Snowflake session, the same as CoCo and CoWork.
- **One permission model:** the customer's RBAC. The plugin adds no roles or allowlists.
- **One guardrail:** an RSS on a session policy. It applies to every agent (CoCo, CoWork, Gemini over MCP) and can only narrow RBAC.
- **Known parity limits, documented rather than patched over:**
  - `CREATE <object>` uses the primary role only, so creation works where the default role can create.
  - `USE ROLE` is blocked in OAuth sessions.
  - Only agents and search services registered on the MCP server can be called directly; `execute_sql` can still discover the rest.

## Phase 1: Demo solution in Snowflake (no plugin)

### Role model (reproduces the Sunny case)
| Role | Purpose | Grants |
| --- | --- | --- |
| `DEMO_SALES_ENGINEER` | Demo users' **default role** (primary) | Warehouse `GEMINI_WH`; owns schema `GEMINI_DEMO.SANDBOX`, so `CREATE` works under the primary role |
| `DEMO_MARKETING_ENGINEER` | **Solution role**, active as a secondary role | `SELECT` on TPCH; the semantic view; the search service; both agents; the ticket procedures; `RUN_AI_FUNCTION`; `SNOWFLAKE.CORTEX_USER` |

Demo users (HEYDARI, SUNNYWALIA, UNNAYANJAIN) are granted both roles, with default role `DEMO_SALES_ENGINEER` and default secondary roles `ALL`.

### Steps
1. **`demo/roles.sql`:** creates both roles and `GEMINI_DEMO.SANDBOX`, moves the content grants from `GEMINI_PLUGIN_ROLE` to `DEMO_MARKETING_ENGINEER`, and assigns the roles to the demo users. `GEMINI_PLUGIN_ROLE` stays in place until Phase 2 switches over, so Google's current access isn't broken mid-way.
2. **`demo/guardrails.sql`:** creates RSS `GEMINI_DEMO.GOVERNANCE.DEMO_AGENT_SCOPE` with:
   - account-wide: `data read`, `object discovery`, `program usage`, and `usage` on agents, MCP servers and Cortex Search services;
   - `data write` only on `GEMINI_DEMO.SANDBOX` and `USER$`;
   - `blocked_roles`: ACCOUNTADMIN, SECURITYADMIN, SYSADMIN, ORGADMIN.

   It's attached through session policy `DEMO_AGENT_POLICY` **to the demo users only**, not the whole account. Note: the owner-rights ticket procedures still write `SUPPORT_TICKETS`. That's intended: validated writes go through procedures.
3. **CoWork:** make the solution agent available in Snowflake Intelligence, with `TPCH_BUSINESS_AGENT` as the "Raven-like" agent, if CoWork needs it.
4. **Golden dataset v2:** a new tab in the existing sheet, "Parity", with each prompt, the expected answer and the capability:
   - agent Q&A,
   - Analyst metrics,
   - search,
   - AI Functions, both the tool and raw `AI_*` SQL,
   - discovery,
   - `SEMANTIC_VIEW()`,
   - ticket writes,
   - sandbox `CREATE TABLE` and `INSERT`,
   - expected denials: a write to TPCH (blocked by the RSS) and `USE ROLE`.
5. **Approval as a demo user, not as an admin:**
   - **CoWork:** you sign in to Snowsight as HEYDARI and run the agent prompts.
   - **CoCo:** you connect as HEYDARI and run the full parity list, including `execute_sql`-style SQL and AI Functions.
   - **SQL check (me):** `CURRENT_ROLE()`, `CURRENT_SECONDARY_ROLES()` and `SYS_CONTEXT('SNOWFLAKE$SESSION','ACTIVE_RESTRICTED_SESSION_SCOPES')` in a HEYDARI agent session.
   - **Exit criterion:** every Parity row passes in CoCo and CoWork. Phase 2 doesn't start until you approve.

## Phase 2: Plugin over MCP (same results in Gemini)

### Steps
6. **OAuth integration,** with `ALTER` and not recreate, so the client ID and secret stay the same:
   - `UNSET ALLOWED_ROLES_LIST`,
   - `OAUTH_USE_SECONDARY_ROLES = IMPLICIT`,
   - `IS_AGENTIC = TRUE`,
   - keep the network policy and Snowflake's built-in admin-role block.
7. **MCP server access:** `USAGE` on `GEMINI_PLUGIN_MCP` and `RUN_AI_FUNCTION` to `DEMO_MARKETING_ENGINEER` (the solution role). Tool list unchanged.
8. **`snowflake/register.sql` and `SETUP_GEMINI_PLUGIN`, rebuilt:**
   - Config: `access_roles` (which roles may use the server); `agents` (one or more, as `cortex_agent` plus optional `cortex_agent_<name>`); `analyst_agent`; `search_service`; an `execute_sql` on/off flag; `write_tools`; the integration name.
   - **No content grants and no plugin role.** The procedure grants only server, procedure and warehouse `USAGE` to `access_roles`.
   - Integration created with `IMPLICIT`, `IS_AGENTIC = TRUE` and no allowlist.
   - **`snowflake/agent-guardrails.sql`:** recommended RSS templates (`SNOWFLAKE$DATA_READ_WITH_AI`, and read-with-sandbox-write) with attach instructions. They're guidance; the customer chooses.
9. **Skills:**
   - Never attempt `USE ROLE`.
   - Explain `CREATE` limits (primary role) and suggest the sandbox or personal database.
   - On permission or RSS denials, name the missing access and stop.
   - `execute_sql` tool description: "runs with your Snowflake roles (default plus secondary)".
10. **Retire `GEMINI_PLUGIN_ROLE`** once Phase 2 verification passes: revoke it from users and drop it. `demo/testers.sql` is updated to the new role model.
11. **Docs:**
    - README: the identity, roles and guardrails model; the parity table with CoCo and its known limits; customer setup.
    - `find-your-values.md`: `access_roles` and RSS.
    - CHANGELOG 0.4.0.

### Verification (Phase 2)
- `local/test-mcp.sh` as HEYDARI, extended to run the Parity rows:
  - `execute_sql` returns `CURRENT_ROLE() = DEMO_SALES_ENGINEER` and secondary roles including `DEMO_MARKETING_ENGINEER`;
  - the RSS is active;
  - agent, analyst, search and AI Function answers match the Phase 1 results;
  - sandbox `CREATE TABLE` and `INSERT` succeed;
  - a `UPDATE` on TPCH is denied by the RSS;
  - `USE ROLE ACCOUNTADMIN` is denied.
- Compare row by row against the CoCo results from Phase 1; differences must be only the documented limits.
- Reset tickets and drop sandbox test tables afterwards.

### Rollout with Google
- Tell Google before step 6: testers need to reconnect, and their access is now "a business user with a solution role".
- Send the updated Parity tab and the tag `v0.4.0`. Rollback: tag `v0.3.0` plus re-running its `register.demo.sql` and the old integration settings.

## Critical files
- `demo/roles.sql`, `demo/guardrails.sql` (new): the Phase 1 role model and RSS
- `snowflake/install.sql`: `SETUP_GEMINI_PLUGIN` rebuilt around `access_roles` and the new integration settings
- `snowflake/register.sql`, `demo/register.demo.sql`: the new config shape
- `skills/*/SKILL.md`: role-aware error handling and `CREATE` guidance
- `local/test-mcp.sh`: the parity test runner

## Open points (verified during the build, not blocking)
1. Whether `IMPLICIT` secondary roles plus `IS_AGENTIC = TRUE` behave as documented through Gemini's real sign-in. Phase 2 tests this first.
2. Whether `OAUTH_ANY_ROLE_MODE` with the `session:role-any` scope can be used by Gemini, which would allow `USE ROLE`. That needs Google to confirm the connector supports scopes; until then it's documented as a limit.
3. CoWork may need the agent added to a Snowflake Intelligence object; I'll check when Phase 1 starts.
