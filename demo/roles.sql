-- =============================================================================
-- Demo: role model that mirrors a real customer
--
--   DEMO_SALES_ENGINEER      the user's DEFAULT (primary) role. Owns a sandbox
--                            schema, so CREATE works under the primary role.
--   DEMO_MARKETING_ENGINEER  the SOLUTION role. Holds access to the agent,
--                            semantic view, search service, procedures and
--                            data. Active as a SECONDARY role, like Sunny's
--                            MARKETING_ENGINEER at a customer.
--
-- Users keep DEFAULT_SECONDARY_ROLES = ('ALL'), so every agent client (CoCo,
-- CoWork, Gemini over MCP) runs with both roles. Guardrails come from
-- demo/guardrails.sql, not from these roles.
--
-- Run as ACCOUNTADMIN after demo/tpch-content.sql. Safe to re-run.
-- =============================================================================

USE ROLE ACCOUNTADMIN;

-- -----------------------------------------------------------------------------
-- 1. Roles
-- -----------------------------------------------------------------------------
CREATE ROLE IF NOT EXISTS DEMO_SALES_ENGINEER
  COMMENT = 'Demo business user default role (primary)';
CREATE ROLE IF NOT EXISTS DEMO_MARKETING_ENGINEER
  COMMENT = 'Demo solution role: TPCH sales agent, semantic view, docs search, tickets';
GRANT ROLE DEMO_SALES_ENGINEER     TO ROLE SYSADMIN;
GRANT ROLE DEMO_MARKETING_ENGINEER TO ROLE SYSADMIN;

-- -----------------------------------------------------------------------------
-- 2. Default role: compute and a sandbox it owns
-- -----------------------------------------------------------------------------
GRANT USAGE ON WAREHOUSE GEMINI_WH TO ROLE DEMO_SALES_ENGINEER;
GRANT USAGE ON DATABASE GEMINI_DEMO TO ROLE DEMO_SALES_ENGINEER;

CREATE SCHEMA IF NOT EXISTS GEMINI_DEMO.SANDBOX
  COMMENT = 'Scratch space for demo users and their agents';
GRANT OWNERSHIP ON SCHEMA GEMINI_DEMO.SANDBOX TO ROLE DEMO_SALES_ENGINEER COPY CURRENT GRANTS;

-- -----------------------------------------------------------------------------
-- 3. Solution role: the content (layer 3)
-- -----------------------------------------------------------------------------
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE DEMO_MARKETING_ENGINEER;
GRANT USAGE ON WAREHOUSE GEMINI_WH TO ROLE DEMO_MARKETING_ENGINEER;
GRANT USAGE ON DATABASE GEMINI_DEMO TO ROLE DEMO_MARKETING_ENGINEER;
GRANT USAGE ON SCHEMA GEMINI_DEMO.TPCH TO ROLE DEMO_MARKETING_ENGINEER;
GRANT SELECT ON ALL TABLES IN SCHEMA GEMINI_DEMO.TPCH TO ROLE DEMO_MARKETING_ENGINEER;
GRANT SELECT ON SEMANTIC VIEW GEMINI_DEMO.TPCH.TPCH_SALES_SV TO ROLE DEMO_MARKETING_ENGINEER;
GRANT USAGE ON CORTEX SEARCH SERVICE GEMINI_DEMO.TPCH.SUPPORT_DOCS_SEARCH TO ROLE DEMO_MARKETING_ENGINEER;
GRANT USAGE ON AGENT GEMINI_DEMO.TPCH.TPCH_BUSINESS_AGENT TO ROLE DEMO_MARKETING_ENGINEER;
GRANT USAGE ON AGENT GEMINI_DEMO.TPCH.TPCH_SALES_AGENT TO ROLE DEMO_MARKETING_ENGINEER;
GRANT USAGE ON PROCEDURE GEMINI_DEMO.TPCH.CREATE_SUPPORT_TICKET(NUMBER, STRING, STRING, STRING) TO ROLE DEMO_MARKETING_ENGINEER;
GRANT USAGE ON PROCEDURE GEMINI_DEMO.TPCH.UPDATE_TICKET_STATUS(STRING, STRING, STRING) TO ROLE DEMO_MARKETING_ENGINEER;
GRANT USAGE ON PROCEDURE GEMINI_DEMO.TPCH.RUN_AI_FUNCTION(STRING, STRING, STRING, STRING, STRING, STRING, STRING, STRING, STRING, STRING, NUMBER) TO ROLE DEMO_MARKETING_ENGINEER;

-- -----------------------------------------------------------------------------
-- 4. Demo users
--    HEYDARI is the Snowflake-side test user: switched to the new model now.
--    The Google testers get both roles now; their default role moves to
--    DEMO_SALES_ENGINEER when the plugin switches to user identity (Phase 2).
-- -----------------------------------------------------------------------------
GRANT ROLE DEMO_SALES_ENGINEER     TO USER HEYDARI;
GRANT ROLE DEMO_MARKETING_ENGINEER TO USER HEYDARI;
ALTER USER HEYDARI SET DEFAULT_ROLE = DEMO_SALES_ENGINEER DEFAULT_SECONDARY_ROLES = ('ALL');

GRANT ROLE DEMO_SALES_ENGINEER     TO USER SUNNYWALIA;
GRANT ROLE DEMO_MARKETING_ENGINEER TO USER SUNNYWALIA;
GRANT ROLE DEMO_SALES_ENGINEER     TO USER UNNAYANJAIN;
GRANT ROLE DEMO_MARKETING_ENGINEER TO USER UNNAYANJAIN;
-- Phase 2:
-- ALTER USER SUNNYWALIA  SET DEFAULT_ROLE = DEMO_SALES_ENGINEER DEFAULT_SECONDARY_ROLES = ('ALL');
-- ALTER USER UNNAYANJAIN SET DEFAULT_ROLE = DEMO_SALES_ENGINEER DEFAULT_SECONDARY_ROLES = ('ALL');
