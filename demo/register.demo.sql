-- =============================================================================
-- Demo: snowflake/register.sql filled in for GEMINI_DEMO.TPCH
--
-- Order: demo/tpch-content.sql -> snowflake/install.sql (PLUGIN_DB =
-- 'GEMINI_DEMO', PLUGIN_SCHEMA = 'TPCH') -> this file -> demo/testers.sql
-- =============================================================================

USE ROLE ACCOUNTADMIN;

CALL GEMINI_DEMO.TPCH.SETUP_GEMINI_PLUGIN(PARSE_JSON($$
{
  "mcp_server":        "GEMINI_DEMO.TPCH.GEMINI_PLUGIN_MCP",
  "warehouse":         "GEMINI_WH",
  "role":              "GEMINI_PLUGIN_ROLE",
  "oauth_integration": "GEMINI_PLUGIN_OAUTH",

  "agent":             "GEMINI_DEMO.TPCH.TPCH_BUSINESS_AGENT",
  "agent_description": "Answers business questions with a Snowflake Cortex Agent over TPC-H sales data (orders, revenue, customers, market segments, nations, regions) and support policy documents (returns, shipping SLAs, pricing and discounts, warranty, escalation). Use first for questions about this data, including ones that mix data and policy.",

  "analyst_agent":       "GEMINI_DEMO.TPCH.TPCH_SALES_AGENT",
  "analyst_description": "Answers a single quantitative question about TPC-H orders, revenue, customers, market segments, nations and regions by running governed SQL over a semantic view and returning the result.",

  "search_service":      "GEMINI_DEMO.TPCH.SUPPORT_DOCS_SEARCH",
  "search_description":  "Searches support policy documents: returns, shipping times and SLAs, pricing and bulk discounts, warranty terms, escalation process.",

  "grant_to_users": [],

  "write_tools": [
    {
      "name":        "create_ticket",
      "title":       "Create Support Ticket",
      "procedure":   "GEMINI_DEMO.TPCH.CREATE_SUPPORT_TICKET",
      "signature":   "NUMBER, STRING, STRING, STRING",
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
      "signature":   "STRING, STRING, STRING",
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
