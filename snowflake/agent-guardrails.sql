-- =============================================================================
-- Agent guardrails (recommended): a Restricted Session Scope (RSS)
--
-- In Gemini, as in CoCo and CoWork, an agent acts as the user with the user's
-- roles. An RSS is Snowflake's ceiling for agent sessions: it can only narrow
-- what the user's roles allow, never add to it. It applies to every agent
-- client, including third-party agents over the Snowflake MCP server, so one
-- policy governs all of them.
--
-- Pick one option, adjust names, run as ACCOUNTADMIN (or a role that can create
-- RSS objects and session policies), then attach the policy to the account or
-- to users. Docs: Restricted Session Scope for agents.
-- =============================================================================

USE ROLE ACCOUNTADMIN;
CREATE SCHEMA IF NOT EXISTS <YOUR_DATABASE>.GOVERNANCE;

-- Option A: read only, with AI (Snowflake predefined scope).
-- Agents read and discover data and use agents, MCP servers and Cortex Search.
-- No writes, no DDL, no stored procedures: the cortex_ai_function tool and
-- write tools stop working, and in testing AI functions in SQL (for example
-- AI_FILTER through execute_sql) were blocked too. Prefer Option B unless you
-- want agents strictly read only.
CREATE SESSION POLICY IF NOT EXISTS <YOUR_DATABASE>.GOVERNANCE.AGENT_POLICY_READ_ONLY
  AGENT_RESTRICTED_SESSION_SCOPE = 'SNOWFLAKE$DATA_READ_WITH_AI';

-- Option B: read everywhere, act through procedures, write only in a sandbox.
CREATE OR ALTER RESTRICTED SESSION SCOPE <YOUR_DATABASE>.GOVERNANCE.AGENT_SCOPE AS $$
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
      schemas: [<YOUR_SANDBOX_DB>.<YOUR_SANDBOX_SCHEMA>]
$$;
-- Don't add role_scopes (blocked_roles, blocked_secondary_roles, allowed_roles)
-- for Gemini users: in testing (Dec 2026), any role restriction made the
-- Snowflake MCP server unreachable for the user. The privilege scopes above
-- already stop grant and account management by agents, and the OAuth
-- integration blocks admin roles at sign-in.

CREATE SESSION POLICY IF NOT EXISTS <YOUR_DATABASE>.GOVERNANCE.AGENT_POLICY
  AGENT_RESTRICTED_SESSION_SCOPE = '<YOUR_DATABASE>.GOVERNANCE.AGENT_SCOPE';

-- Attach (choose one). A user-level policy replaces the account-level one for
-- that user.
-- ALTER ACCOUNT SET SESSION POLICY <YOUR_DATABASE>.GOVERNANCE.AGENT_POLICY;
-- ALTER USER <USER_NAME> SET SESSION POLICY <YOUR_DATABASE>.GOVERNANCE.AGENT_POLICY;

-- Check in an agent session (for example through execute_sql in Gemini):
-- SELECT SYS_CONTEXT('SNOWFLAKE$SESSION', 'ACTIVE_RESTRICTED_SESSION_SCOPES');
