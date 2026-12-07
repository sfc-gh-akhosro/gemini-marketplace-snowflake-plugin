-- =============================================================================
-- Demo only: Google Gemini Factory tester users and network access.
-- Testers are ordinary demo business users: default role DEMO_SALES_ENGINEER,
-- solution role DEMO_MARKETING_ENGINEER as a secondary role, and the demo
-- agent guardrail. Run as ACCOUNTADMIN after demo/roles.sql,
-- demo/guardrails.sql and demo/register.demo.sql. Safe to re-run.
-- =============================================================================

USE ROLE ACCOUNTADMIN;

-- -----------------------------------------------------------------------------
-- 9. Tester users (Google Gemini Factory)
--    Passwords are set separately with a random value and shared privately.
--    The user-level network policy lets testers and Gemini's OAuth calls through
--    without changing the account network policy.
-- -----------------------------------------------------------------------------
CREATE USER IF NOT EXISTS SUNNYWALIA LOGIN_NAME = 'sunnywalia@google.com' EMAIL = 'sunnywalia@google.com'
  DISPLAY_NAME = 'Sunny Walia (Google)' TYPE = PERSON
  DEFAULT_WAREHOUSE = GEMINI_WH MUST_CHANGE_PASSWORD = TRUE;
CREATE USER IF NOT EXISTS UNNAYANJAIN LOGIN_NAME = 'unnayanjain@google.com' EMAIL = 'unnayanjain@google.com'
  DISPLAY_NAME = 'Unnayan Jain (Google)' TYPE = PERSON
  DEFAULT_WAREHOUSE = GEMINI_WH MUST_CHANGE_PASSWORD = TRUE;
-- Snowflake-side test user that mirrors the Google testers
CREATE USER IF NOT EXISTS HEYDARI LOGIN_NAME = 'heydari@gmail.com' EMAIL = 'heydari@gmail.com'
  DISPLAY_NAME = 'Heydari (Snowflake test)' TYPE = PERSON
  DEFAULT_WAREHOUSE = GEMINI_WH MUST_CHANGE_PASSWORD = TRUE;

GRANT ROLE DEMO_SALES_ENGINEER     TO USER SUNNYWALIA;
GRANT ROLE DEMO_MARKETING_ENGINEER TO USER SUNNYWALIA;
GRANT ROLE DEMO_SALES_ENGINEER     TO USER UNNAYANJAIN;
GRANT ROLE DEMO_MARKETING_ENGINEER TO USER UNNAYANJAIN;
GRANT ROLE DEMO_SALES_ENGINEER     TO USER HEYDARI;
GRANT ROLE DEMO_MARKETING_ENGINEER TO USER HEYDARI;
ALTER USER SUNNYWALIA  SET DEFAULT_ROLE = DEMO_SALES_ENGINEER DEFAULT_SECONDARY_ROLES = ('ALL');
ALTER USER UNNAYANJAIN SET DEFAULT_ROLE = DEMO_SALES_ENGINEER DEFAULT_SECONDARY_ROLES = ('ALL');
ALTER USER HEYDARI     SET DEFAULT_ROLE = DEMO_SALES_ENGINEER DEFAULT_SECONDARY_ROLES = ('ALL');

-- Agent guardrail (demo/guardrails.sql). UNSET first so re-runs don't fail.
ALTER USER SUNNYWALIA  UNSET SESSION POLICY;
ALTER USER UNNAYANJAIN UNSET SESSION POLICY;
ALTER USER HEYDARI     UNSET SESSION POLICY;
ALTER USER SUNNYWALIA  SET SESSION POLICY GEMINI_DEMO.GOVERNANCE.DEMO_AGENT_POLICY;
ALTER USER UNNAYANJAIN SET SESSION POLICY GEMINI_DEMO.GOVERNANCE.DEMO_AGENT_POLICY;
ALTER USER HEYDARI     SET SESSION POLICY GEMINI_DEMO.GOVERNANCE.DEMO_AGENT_POLICY;

-- The v0.3 plugin role is no longer used by anyone
REVOKE ROLE GEMINI_PLUGIN_ROLE FROM USER SUNNYWALIA;
REVOKE ROLE GEMINI_PLUGIN_ROLE FROM USER UNNAYANJAIN;

CREATE NETWORK RULE IF NOT EXISTS GEMINI_DEMO.TPCH.GEMINI_TESTERS_ALLOW_ALL
  MODE = INGRESS TYPE = IPV4 VALUE_LIST = ('0.0.0.0/0') COMMENT = 'Google Gemini tester users only';
CREATE NETWORK POLICY IF NOT EXISTS GEMINI_TESTERS_POLICY
  ALLOWED_NETWORK_RULE_LIST = ('GEMINI_DEMO.TPCH.GEMINI_TESTERS_ALLOW_ALL')
  COMMENT = 'Applied only to Google Gemini tester users';
ALTER USER SUNNYWALIA  SET NETWORK_POLICY = GEMINI_TESTERS_POLICY;
ALTER USER UNNAYANJAIN SET NETWORK_POLICY = GEMINI_TESTERS_POLICY;
ALTER USER HEYDARI     SET NETWORK_POLICY = GEMINI_TESTERS_POLICY;

-- Gemini's servers call /oauth/token-request from Google Cloud IPs, so the
-- integration needs the same policy or the account policy blocks the exchange.
ALTER SECURITY INTEGRATION GEMINI_PLUGIN_OAUTH SET NETWORK_POLICY = 'GEMINI_TESTERS_POLICY';

-- Guard: re-apply the tester policies hourly during the evaluation window,
-- in case an account-level automation resets network policies.
CREATE OR REPLACE PROCEDURE GEMINI_DEMO.TPCH.ENSURE_TESTER_ACCESS()
RETURNS STRING
LANGUAGE SQL
EXECUTE AS OWNER
AS
$$
BEGIN
  IF (CURRENT_DATE() > '2026-12-31'::DATE) THEN
    ALTER TASK GEMINI_DEMO.TPCH.ENSURE_TESTER_ACCESS_TASK SUSPEND;
    RETURN 'Past end date; task suspended';
  END IF;
  ALTER SECURITY INTEGRATION GEMINI_PLUGIN_OAUTH SET NETWORK_POLICY = 'GEMINI_TESTERS_POLICY';
  ALTER USER SUNNYWALIA  SET NETWORK_POLICY = GEMINI_TESTERS_POLICY;
  ALTER USER UNNAYANJAIN SET NETWORK_POLICY = GEMINI_TESTERS_POLICY;
  ALTER USER HEYDARI     SET NETWORK_POLICY = GEMINI_TESTERS_POLICY;
  RETURN 'Tester network policies re-applied';
END;
$$;

CREATE OR REPLACE TASK GEMINI_DEMO.TPCH.ENSURE_TESTER_ACCESS_TASK
  WAREHOUSE = GEMINI_WH
  SCHEDULE = 'USING CRON 5 * * * * UTC'
  COMMENT = 'Re-applies Google tester network policies hourly until 2026-12-31'
  AS CALL GEMINI_DEMO.TPCH.ENSURE_TESTER_ACCESS();
ALTER TASK GEMINI_DEMO.TPCH.ENSURE_TESTER_ACCESS_TASK RESUME;
