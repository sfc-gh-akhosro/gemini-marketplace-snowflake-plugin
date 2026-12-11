-- =============================================================================
-- Demo: snowflake/register.sql filled in for GEMINI_DEMO.TPCH
--
-- Order: demo/tpch-content.sql -> demo/roles.sql -> demo/guardrails.sql ->
-- snowflake/install.sql (PLUGIN_DB = 'GEMINI_DEMO', PLUGIN_SCHEMA = 'TPCH') ->
-- this file -> demo/testers.sql
-- =============================================================================

USE ROLE ACCOUNTADMIN;

CALL GEMINI_DEMO.TPCH.SETUP_GEMINI_PLUGIN(PARSE_JSON($$
{
  "mcp_server":        "GEMINI_DEMO.TPCH.GEMINI_PLUGIN_MCP",
  "warehouse":         "GEMINI_WH",
  "oauth_integration": "GEMINI_PLUGIN_OAUTH",

  "access_roles":      ["DEMO_MARKETING_ENGINEER"],

  "agents": [
    {
      "identifier":  "GEMINI_DEMO.TPCH.TPCH_BUSINESS_AGENT",
      "description": "A Snowflake Cortex Agent over TPC-H sales data (orders, revenue, customers, market segments, nations, regions) and support policy documents (returns, shipping SLAs, pricing and discounts, warranty, escalation). It plans across them and returns one answer. Use when the user asks for Cortex or an agent, when a question combines this data with policy, or when SQL through execute_sql cannot answer it."
    }
  ],

  "analyst_agent":       "GEMINI_DEMO.TPCH.TPCH_SALES_AGENT",
  "analyst_description": "Cortex Analyst over TPC-H orders, revenue, customers, market segments, nations and regions: turns a single quantitative question into governed SQL over a semantic view and returns the result. Use when the user asks for Cortex Analyst.",

  "search_service":      "GEMINI_DEMO.TPCH.SUPPORT_DOCS_SEARCH",
  "search_description":  "Searches support policy documents: returns, shipping times and SLAs, pricing and bulk discounts, warranty terms, escalation process.",

  "execute_sql": true,

  "write_tools": [
    {
      "name":        "create_ticket",
      "title":       "Create Support Ticket",
      "procedure":   "GEMINI_DEMO.TPCH.CREATE_SUPPORT_TICKET",
      "description": "Creates a support ticket for an existing customer. Returns the new ticket_id.",
      "destructive": false,
      "idempotent":  false,
      "input_schema": {
        "type": "object",
        "properties": {
          "customer_key": { "type": "number", "description": "Customer number, e.g. 1234" },
          "category":     { "type": "string", "description": "One of: damaged_item, late_delivery, billing, return, wrong_item, other" },
          "description":  { "type": "string", "description": "Short description of the issue" },
          "priority":     { "type": "string", "description": "One of: low, medium, high, critical. Default medium" }
        },
        "required": ["customer_key", "category", "description"]
      }
    },
    {
      "name":        "update_ticket",
      "title":       "Update Ticket Status",
      "procedure":   "GEMINI_DEMO.TPCH.UPDATE_TICKET_STATUS",
      "description": "Changes the status of an existing support ticket, with an optional reason.",
      "destructive": false,
      "idempotent":  true,
      "input_schema": {
        "type": "object",
        "properties": {
          "ticket_id": { "type": "string", "description": "Ticket ID, e.g. T-1001" },
          "status":    { "type": "string", "description": "One of: OPEN, ON_HOLD, ESCALATED, RESOLVED, CLOSED" },
          "reason":    { "type": "string", "description": "Optional reason, e.g. duplicate" }
        },
        "required": ["ticket_id", "status"]
      }
    }
  ]
}
$$));
