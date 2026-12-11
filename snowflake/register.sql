-- =============================================================================
-- Snowflake plugin for Gemini Agent: register (fill in, then run)
--
-- How access works: Gemini runs as the signed-in Snowflake user, with their
-- default role and their default secondary roles, the same as CoCo and CoWork.
-- So a user gets exactly the access their roles already give them. This file
-- doesn't create roles or grant content. It only:
--   - creates the MCP server with the tools below,
--   - lets ACCESS_ROLES use the MCP server, RUN_AI_FUNCTION and the warehouse,
--   - creates the OAuth integration for Gemini (if it doesn't exist yet).
--
-- To cap what any agent may do for your users (read only, writes only in a
-- sandbox, no admin roles), use a Restricted Session Scope:
-- snowflake/agent-guardrails.sql.
--
-- Run after snowflake/install.sql, as ACCOUNTADMIN (or a role that can create
-- MCP servers and security integrations and grant on these objects). Safe to
-- re-run: it updates the tool list and keeps the URL and OAuth integration.
-- Not sure about a value? See snowflake/find-your-values.md.
-- =============================================================================

USE ROLE ACCOUNTADMIN;

CALL <YOUR_DATABASE>.<YOUR_SCHEMA>.SETUP_GEMINI_PLUGIN(PARSE_JSON($$
{
  "mcp_server":        "<YOUR_DATABASE>.<YOUR_SCHEMA>.GEMINI_PLUGIN_MCP",
  "warehouse":         "<YOUR_WAREHOUSE>",
  "oauth_integration": "GEMINI_PLUGIN_OAUTH",

  "access_roles":      ["<ROLE_THAT_USES_YOUR_SOLUTION>"],

  "agents": [
    {
      "identifier":  "<DB.SCHEMA.YOUR_CORTEX_AGENT>",
      "description": "What this agent knows about, e.g. marketing campaigns, leads and spend."
    }
  ],

  "analyst_agent":     "",
  "search_service":    "",
  "execute_sql":       true,

  "write_tools": []
}
$$));

-- Field notes
--   access_roles    Required. The roles whose users may use Gemini, usually the
--                   role your solution already requires (e.g.
--                   MARKETING_ENGINEER). Users don't need it as their default
--                   role: secondary roles are active in Gemini sessions.
--                   Admin roles are rejected.
--   agents          Required. The first becomes tool cortex_agent. Add more
--                   with a "name" to get cortex_agent_<name>, e.g.
--                   {"name": "finance", "identifier": "...", "description": "..."}.
--                   Users still need USAGE on each agent through their roles.
--                   Describe what the agent covers and when to use it (the user
--                   asks for Cortex, data plus documents, or SQL can't answer).
--                   Don't write "use first": execute_sql is the default path.
--   analyst_agent   Optional. An Analyst-only agent for one main semantic view.
--   search_service  Optional. A Cortex Search service for the cortex_search tool.
--   execute_sql     Optional, default true. Runs SQL as the user. Set false if
--                   Gemini should only use the agents and tools above.
--   write_tools     Optional. Your stored procedures, for example:
--                   {"name": "create_case", "title": "Create Case",
--                    "procedure": "DB.SCHEMA.CREATE_CASE",
--                    "description": "Creates a case. Returns the case_id.",
--                    "destructive": false, "idempotent": false,
--                    "input_schema": {"type": "object",
--                      "properties": {"customer_id": {"type": "string", "description": "..."}},
--                      "required": ["customer_id"]}}
--                   Who may call each procedure is set by your grants on it.
