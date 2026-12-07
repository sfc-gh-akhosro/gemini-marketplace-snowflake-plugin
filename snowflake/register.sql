-- =============================================================================
-- Snowflake plugin for Gemini Agent: register (fill in, then run)
--
-- Run after snowflake/install.sql, as ACCOUNTADMIN (or a role that can create
-- roles, MCP servers and security integrations). Safe to re-run: it updates
-- the MCP server tool list and keeps an existing OAuth integration.
--
-- Not sure about a value? See snowflake/find-your-values.md.
-- The result shows mcp_url and the next step for the OAuth client secret.
-- =============================================================================

USE ROLE ACCOUNTADMIN;

CALL <YOUR_DATABASE>.<YOUR_SCHEMA>.SETUP_GEMINI_PLUGIN(PARSE_JSON($$
{
  "mcp_server":        "<YOUR_DATABASE>.<YOUR_SCHEMA>.GEMINI_PLUGIN_MCP",
  "warehouse":         "<YOUR_WAREHOUSE>",
  "role":              "GEMINI_PLUGIN_ROLE",
  "oauth_integration": "GEMINI_PLUGIN_OAUTH",

  "agent":             "<DB.SCHEMA.YOUR_CORTEX_AGENT>",
  "agent_description": "Optional: what your agent knows about, e.g. sales, finance and support policies.",

  "analyst_agent":     "",
  "search_service":    "",

  "grant_to_users":    [],

  "write_tools": [
    {
      "name":        "example_create_record",
      "title":       "Create Record",
      "procedure":   "<DB.SCHEMA.YOUR_PROCEDURE>",
      "signature":   "STRING, STRING",
      "description": "What the procedure does, what it changes and what it returns.",
      "destructive": false,
      "idempotent":  false,
      "input_schema": {
        "type": "object",
        "properties": {
          "arg_one": { "type": "string", "description": "..." },
          "arg_two": { "type": "string", "description": "..." }
        },
        "required": ["arg_one"]
      }
    }
  ]
}
$$));

-- Field notes
--   agent           Required. A Cortex Agent your users can use. Attach your
--                   semantic views and search services to it; Gemini gets new
--                   ones on the next call, with no change here.
--   analyst_agent   Optional. An Analyst-only agent for one main semantic view.
--                   Empty = no cortex_analyst tool.
--   search_service  Optional. Empty = no cortex_search tool.
--   write_tools     Optional. Remove the example or set [] for none. signature
--                   is the procedure's argument types, as in SHOW PROCEDURES.
--   grant_to_users  Optional. Snowflake user names to grant the role to.
--   Content grants (SELECT on tables and semantic views your agent uses) stay
--   with you: grant them to the role as usual.
