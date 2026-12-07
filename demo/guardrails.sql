-- =============================================================================
-- Demo: agent guardrails with a Restricted Session Scope (RSS)
--
-- An RSS is a ceiling on what an AGENT may do for a user. It never grants
-- anything; it narrows the user's RBAC while an agent is active
-- (SYS_CONTEXT('SNOWFLAKE$CURRENT','IS_AGENT_ACTIVATED') = TRUE). It applies to
-- every agent client: CoCo, CoWork, and third-party agents over the Snowflake
-- MCP server (such as Gemini).
--
-- This scope: read and discover everything the user's roles allow, use AI
-- objects and programs, write data only in the sandbox and the user's personal
-- database, create objects only in the sandbox. No grant or account management.
--
-- No role_scopes: in testing (Dec 2026), any role restriction in the scope
-- (blocked_roles or blocked_secondary_roles) made the MCP server unreachable for
-- the user ("does not exist or not authorized"), even for roles the user doesn't
-- hold. The privilege scopes above already stop admin-level actions by agents.
-- Admin roles are also blocked at sign-in by the OAuth integration.
--
-- Run as ACCOUNTADMIN after demo/roles.sql. Safe to re-run.
-- =============================================================================

USE ROLE ACCOUNTADMIN;

CREATE SCHEMA IF NOT EXISTS GEMINI_DEMO.GOVERNANCE
  COMMENT = 'Agent guardrails for the demo';

CREATE OR ALTER RESTRICTED SESSION SCOPE GEMINI_DEMO.GOVERNANCE.DEMO_AGENT_SCOPE AS $$
privilege_scopes:
  allowed_privileges:
    - privileges: [data read, object discovery, program usage]
      account: [all]
    - privileges: [usage]
      object_types: [agent, mcp server, cortex search service]
      account: [all]
    - privileges: [data write]
      databases: [USER$]
    - privileges: [data read, data write, object management]
      schemas: [GEMINI_DEMO.SANDBOX]
$$;

CREATE SESSION POLICY IF NOT EXISTS GEMINI_DEMO.GOVERNANCE.DEMO_AGENT_POLICY
  AGENT_RESTRICTED_SESSION_SCOPE = 'GEMINI_DEMO.GOVERNANCE.DEMO_AGENT_SCOPE'
  COMMENT = 'Agent ceiling for demo users';

-- Attach per user (not account-wide, so admins and other users are unaffected).
ALTER USER HEYDARI     UNSET SESSION POLICY;
ALTER USER HEYDARI     SET SESSION POLICY GEMINI_DEMO.GOVERNANCE.DEMO_AGENT_POLICY;
-- Google testers, when they move to the demo role model:
-- ALTER USER SUNNYWALIA  SET SESSION POLICY GEMINI_DEMO.GOVERNANCE.DEMO_AGENT_POLICY;
-- ALTER USER UNNAYANJAIN SET SESSION POLICY GEMINI_DEMO.GOVERNANCE.DEMO_AGENT_POLICY;
