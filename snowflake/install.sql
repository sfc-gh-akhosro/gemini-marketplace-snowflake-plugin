-- =============================================================================
-- Snowflake plugin for Gemini Agent: install (generic, run unchanged)
--
-- Creates two procedures in the schema that will hold your MCP server:
--   RUN_AI_FUNCTION      backs the cortex_ai_function MCP tool
--   SETUP_GEMINI_PLUGIN  creates the MCP server, its access grants and the OAuth
--                        integration from the values you fill in
--                        snowflake/register.sql (no roles of its own)
--
-- Steps: 1) set the two values below, 2) run this file as ACCOUNTADMIN,
--        3) fill in and run snowflake/register.sql. Safe to re-run.
-- =============================================================================

-- ===== FILL IN: where the MCP server and plugin procedures live =============
-- (demo: GEMINI_DEMO / TPCH)
SET PLUGIN_DB     = '<YOUR_DATABASE>';
SET PLUGIN_SCHEMA = '<YOUR_SCHEMA>';
-- ============================================================================

USE ROLE ACCOUNTADMIN;
CREATE DATABASE IF NOT EXISTS IDENTIFIER($PLUGIN_DB);
USE DATABASE IDENTIFIER($PLUGIN_DB);
CREATE SCHEMA IF NOT EXISTS IDENTIFIER($PLUGIN_SCHEMA);
USE SCHEMA IDENTIFIER($PLUGIN_SCHEMA);

-- -----------------------------------------------------------------------------
-- RUN_AI_FUNCTION: runs one allow-listed Cortex AI Function on a single text or
-- on a column of a table, with the caller's role (RBAC decides what it can read).
-- Table and column names are bound through IDENTIFIER(), never concatenated.
-- Options are flat strings because generic MCP tools can't pass objects:
-- INSTRUCTION, CATEGORIES (comma-separated), FIELDS (JSON object as text),
-- SOURCE_LANGUAGE, TARGET_LANGUAGE, MODEL.
-- -----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS RUN_AI_FUNCTION(STRING, STRING, STRING, STRING, VARIANT, NUMBER);

CREATE OR REPLACE PROCEDURE RUN_AI_FUNCTION(
  FUNCTION_NAME   STRING,
  TEXT            STRING DEFAULT NULL,
  TABLE_NAME      STRING DEFAULT NULL,
  COLUMN_NAME     STRING DEFAULT NULL,
  INSTRUCTION     STRING DEFAULT NULL,
  CATEGORIES      STRING DEFAULT NULL,
  FIELDS          STRING DEFAULT NULL,
  SOURCE_LANGUAGE STRING DEFAULT NULL,
  TARGET_LANGUAGE STRING DEFAULT NULL,
  MODEL           STRING DEFAULT NULL,
  ROW_LIMIT       NUMBER DEFAULT 100
)
RETURNS VARIANT
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
  fn          STRING  DEFAULT UPPER(TRIM(FUNCTION_NAME));
  n           NUMBER  DEFAULT LEAST(GREATEST(COALESCE(ROW_LIMIT, 100), 1), 1000);
  instr       STRING  DEFAULT COALESCE(INSTRUCTION, '');
  cats        ARRAY   DEFAULT IFF(CATEGORIES IS NULL, ARRAY_CONSTRUCT(),
                        SPLIT(REGEXP_REPLACE(TRIM(CATEGORIES), '\\s*,\\s*', ','), ','));
  flds        VARIANT DEFAULT TRY_PARSE_JSON(FIELDS);
  src_lang    STRING  DEFAULT COALESCE(SOURCE_LANGUAGE, '');
  tgt_lang    STRING  DEFAULT COALESCE(TARGET_LANGUAGE, 'en');
  mdl         STRING  DEFAULT COALESCE(MODEL, 'claude-sonnet-4-5');
  res         VARIANT;
BEGIN
  IF (fn NOT IN ('AI_COMPLETE', 'AI_CLASSIFY', 'AI_EXTRACT', 'AI_SENTIMENT',
                 'AI_TRANSLATE', 'AI_FILTER', 'AI_AGG', 'AI_SUMMARIZE_AGG')) THEN
    RETURN OBJECT_CONSTRUCT('error', 'Unsupported function. Use one of: AI_COMPLETE, AI_CLASSIFY, AI_EXTRACT, AI_SENTIMENT, AI_TRANSLATE, AI_FILTER, AI_AGG, AI_SUMMARIZE_AGG');
  END IF;
  IF (fn = 'AI_CLASSIFY' AND ARRAY_SIZE(cats) < 2) THEN
    RETURN OBJECT_CONSTRUCT('error', 'AI_CLASSIFY needs categories: at least 2 comma-separated labels');
  END IF;
  IF (fn = 'AI_EXTRACT' AND (flds IS NULL OR NOT IS_OBJECT(flds))) THEN
    RETURN OBJECT_CONSTRUCT('error', 'AI_EXTRACT needs fields as a JSON object, e.g. {"order_id": "What is the order number?"}');
  END IF;
  IF (fn IN ('AI_FILTER', 'AI_AGG', 'AI_COMPLETE') AND instr = '') THEN
    RETURN OBJECT_CONSTRUCT('error', fn || ' needs instruction');
  END IF;

  -- Single-text mode
  IF (TEXT IS NOT NULL) THEN
    CASE (fn)
      WHEN 'AI_COMPLETE'      THEN SELECT TO_VARIANT(AI_COMPLETE(:mdl, :instr || '\n\n' || :TEXT)) INTO :res;
      WHEN 'AI_CLASSIFY'      THEN SELECT AI_CLASSIFY(:TEXT, :cats):labels INTO :res;
      WHEN 'AI_EXTRACT'       THEN SELECT AI_EXTRACT(:TEXT, :flds) INTO :res;
      WHEN 'AI_SENTIMENT'     THEN SELECT TO_VARIANT(AI_SENTIMENT(:TEXT)) INTO :res;
      WHEN 'AI_TRANSLATE'     THEN SELECT TO_VARIANT(AI_TRANSLATE(:TEXT, :src_lang, :tgt_lang)) INTO :res;
      WHEN 'AI_FILTER'        THEN SELECT TO_VARIANT(AI_FILTER(:instr || ' Text: ' || :TEXT)) INTO :res;
      WHEN 'AI_AGG'           THEN SELECT TO_VARIANT(AI_AGG(:TEXT, :instr)) INTO :res;
      WHEN 'AI_SUMMARIZE_AGG' THEN SELECT TO_VARIANT(AI_SUMMARIZE_AGG(:TEXT)) INTO :res;
    END CASE;
    RETURN OBJECT_CONSTRUCT('function', fn, 'mode', 'text', 'result', res);
  END IF;

  IF (TABLE_NAME IS NULL OR COLUMN_NAME IS NULL) THEN
    RETURN OBJECT_CONSTRUCT('error', 'Provide either text, or table_name and column_name');
  END IF;

  -- Column mode: first n non-null values of the column
  CASE (fn)
    WHEN 'AI_COMPLETE' THEN
      SELECT ARRAY_AGG(OBJECT_CONSTRUCT('input', v, 'output', AI_COMPLETE(:mdl, :instr || '\n\n' || v)))
        INTO :res FROM (SELECT IDENTIFIER(:COLUMN_NAME)::STRING AS v FROM IDENTIFIER(:TABLE_NAME) WHERE v IS NOT NULL LIMIT :n);
    WHEN 'AI_CLASSIFY' THEN
      SELECT ARRAY_AGG(OBJECT_CONSTRUCT('input', v, 'output', AI_CLASSIFY(v, :cats):labels))
        INTO :res FROM (SELECT IDENTIFIER(:COLUMN_NAME)::STRING AS v FROM IDENTIFIER(:TABLE_NAME) WHERE v IS NOT NULL LIMIT :n);
    WHEN 'AI_EXTRACT' THEN
      SELECT ARRAY_AGG(OBJECT_CONSTRUCT('input', v, 'output', AI_EXTRACT(v, :flds)))
        INTO :res FROM (SELECT IDENTIFIER(:COLUMN_NAME)::STRING AS v FROM IDENTIFIER(:TABLE_NAME) WHERE v IS NOT NULL LIMIT :n);
    WHEN 'AI_SENTIMENT' THEN
      SELECT ARRAY_AGG(OBJECT_CONSTRUCT('input', v, 'output', AI_SENTIMENT(v)))
        INTO :res FROM (SELECT IDENTIFIER(:COLUMN_NAME)::STRING AS v FROM IDENTIFIER(:TABLE_NAME) WHERE v IS NOT NULL LIMIT :n);
    WHEN 'AI_TRANSLATE' THEN
      SELECT ARRAY_AGG(OBJECT_CONSTRUCT('input', v, 'output', AI_TRANSLATE(v, :src_lang, :tgt_lang)))
        INTO :res FROM (SELECT IDENTIFIER(:COLUMN_NAME)::STRING AS v FROM IDENTIFIER(:TABLE_NAME) WHERE v IS NOT NULL LIMIT :n);
    WHEN 'AI_FILTER' THEN
      SELECT ARRAY_AGG(v)
        INTO :res FROM (SELECT IDENTIFIER(:COLUMN_NAME)::STRING AS v FROM IDENTIFIER(:TABLE_NAME) WHERE v IS NOT NULL LIMIT :n)
        WHERE AI_FILTER(:instr || ' Text: ' || v);
    WHEN 'AI_AGG' THEN
      SELECT TO_VARIANT(AI_AGG(v, :instr))
        INTO :res FROM (SELECT IDENTIFIER(:COLUMN_NAME)::STRING AS v FROM IDENTIFIER(:TABLE_NAME) WHERE v IS NOT NULL LIMIT :n);
    WHEN 'AI_SUMMARIZE_AGG' THEN
      SELECT TO_VARIANT(AI_SUMMARIZE_AGG(v))
        INTO :res FROM (SELECT IDENTIFIER(:COLUMN_NAME)::STRING AS v FROM IDENTIFIER(:TABLE_NAME) WHERE v IS NOT NULL LIMIT :n);
  END CASE;
  RETURN OBJECT_CONSTRUCT('function', fn, 'mode', 'column', 'table', TABLE_NAME,
                          'column', COLUMN_NAME, 'row_limit', n, 'result', res);
END;
$$;

-- -----------------------------------------------------------------------------
-- SETUP_GEMINI_PLUGIN: creates or updates the MCP server, its access grants and
-- the OAuth integration from a JSON config (see snowflake/register.sql).
--
-- Access model: Gemini runs as the signed-in user with their own default role
-- and default secondary roles, exactly like CoCo and CoWork. This procedure
-- creates no roles and grants no content. It only lets ACCESS_ROLES reach the
-- plumbing (MCP server, RUN_AI_FUNCTION, warehouse). Content access (agents,
-- semantic views, search, tables, procedures) stays with your existing roles.
-- Agent guardrails belong in a Restricted Session Scope; see
-- snowflake/agent-guardrails.sql.
--
-- Every name is checked against a strict identifier pattern before use. The MCP
-- spec is built as JSON (valid YAML), so no hand-written YAML.
-- -----------------------------------------------------------------------------

CREATE OR REPLACE PROCEDURE SETUP_GEMINI_PLUGIN(CFG VARIANT)
RETURNS VARIANT
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
  id_pattern  STRING  DEFAULT '^[A-Za-z_][A-Za-z0-9_$]*(\\.[A-Za-z_][A-Za-z0-9_$]*){0,2}$';
  role_pattern STRING DEFAULT '^[A-Za-z_][A-Za-z0-9_$]*$';
  wh          STRING  DEFAULT CFG:warehouse::STRING;
  server      STRING  DEFAULT UPPER(CFG:mcp_server::STRING);
  oauth       STRING  DEFAULT COALESCE(CFG:oauth_integration::STRING, 'GEMINI_PLUGIN_OAUTH');
  roles       ARRAY   DEFAULT COALESCE(CFG:access_roles::ARRAY, ARRAY_CONSTRUCT());
  agents      ARRAY   DEFAULT COALESCE(CFG:agents::ARRAY, ARRAY_CONSTRUCT());
  analyst     STRING  DEFAULT NULLIF(CFG:analyst_agent::STRING, '');
  search      STRING  DEFAULT NULLIF(CFG:search_service::STRING, '');
  with_sql    BOOLEAN DEFAULT COALESCE(CFG:execute_sql::BOOLEAN, TRUE);
  writes      ARRAY   DEFAULT COALESCE(CFG:write_tools::ARRAY, ARRAY_CONSTRUCT());
  db          STRING;
  sch         STRING;
  read_only   OBJECT  DEFAULT OBJECT_CONSTRUCT('readOnlyHint', TRUE, 'destructiveHint', FALSE, 'openWorldHint', FALSE);
  tools       ARRAY   DEFAULT ARRAY_CONSTRUCT();
  spec        STRING;
  dollar2     STRING  DEFAULT CHR(36) || CHR(36);
  a           VARIANT;
  w           VARIANT;
  tool_name   STRING;
  r           STRING;
  oauth_found INTEGER;
  url         STRING;
BEGIN
  -- ---------------------------------------------------------------- validate
  IF (wh IS NULL OR server IS NULL OR ARRAY_SIZE(agents) = 0 OR ARRAY_SIZE(roles) = 0) THEN
    RETURN OBJECT_CONSTRUCT('error', 'warehouse, mcp_server, agents (at least one) and access_roles (at least one) are required');
  END IF;
  IF (ARRAY_SIZE(SPLIT(server, '.')) != 3) THEN
    RETURN OBJECT_CONSTRUCT('error', 'mcp_server must be fully qualified: DB.SCHEMA.NAME');
  END IF;
  IF (NOT REGEXP_LIKE(wh, role_pattern) OR NOT REGEXP_LIKE(server, id_pattern)
      OR NOT REGEXP_LIKE(oauth, role_pattern)
      OR (analyst IS NOT NULL AND NOT REGEXP_LIKE(analyst, id_pattern))
      OR (search IS NOT NULL AND NOT REGEXP_LIKE(search, id_pattern))) THEN
    RETURN OBJECT_CONSTRUCT('error', 'Invalid object name in config; use plain identifiers (DB.SCHEMA.NAME for objects)');
  END IF;
  FOR i IN 0 TO ARRAY_SIZE(roles) - 1 DO
    IF (NOT REGEXP_LIKE(roles[i]::STRING, role_pattern)
        OR UPPER(roles[i]::STRING) IN ('ACCOUNTADMIN', 'SECURITYADMIN', 'ORGADMIN', 'GLOBALORGADMIN')) THEN
      RETURN OBJECT_CONSTRUCT('error', 'Invalid or admin role in access_roles at index ' || i);
    END IF;
  END FOR;
  IF (CONTAINS(TO_JSON(CFG), dollar2)) THEN
    RETURN OBJECT_CONSTRUCT('error', 'Config must not contain a double dollar sign');
  END IF;
  db  := SPLIT_PART(server, '.', 1);
  sch := SPLIT_PART(server, '.', 2);

  -- ------------------------------------------------------------ agent tools
  -- First agent is cortex_agent; others are cortex_agent_<name>.
  FOR i IN 0 TO ARRAY_SIZE(agents) - 1 DO
    a := agents[i];
    IF (NOT REGEXP_LIKE(a:identifier::STRING, id_pattern)) THEN
      RETURN OBJECT_CONSTRUCT('error', 'Invalid agent identifier at index ' || i);
    END IF;
    IF (i = 0) THEN
      tool_name := 'cortex_agent';
    ELSE
      IF (NOT REGEXP_LIKE(COALESCE(a:name::STRING, ''), '^[a-z][a-z0-9_]{1,40}$')) THEN
        RETURN OBJECT_CONSTRUCT('error', 'Agent at index ' || i || ' needs a lowercase name, e.g. "marketing"');
      END IF;
      tool_name := 'cortex_agent_' || a:name::STRING;
    END IF;
    tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
      'name', tool_name, 'title', COALESCE(a:title::STRING, 'Cortex Agent'), 'type', 'CORTEX_AGENT_RUN',
      'identifier', a:identifier::STRING,
      'description', COALESCE(a:description::STRING,
        'Runs a Snowflake Cortex Agent that plans across its semantic views and document search services and returns one grounded answer. Use when the user asks for Cortex or an agent, when a question combines data and documents, or when SQL through execute_sql cannot answer it.'),
      'annotations', read_only));
  END FOR;

  -- ------------------------------------------------------------- core tools
  tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
    'name', 'cortex_ai_function', 'title', 'Cortex AI Function', 'type', 'GENERIC',
    'identifier', db || '.' || sch || '.RUN_AI_FUNCTION',
    'description', 'Runs a Snowflake Cortex AI Function (AI_COMPLETE, AI_CLASSIFY, AI_EXTRACT, AI_SENTIMENT, AI_TRANSLATE, AI_FILTER, AI_AGG, AI_SUMMARIZE_AGG) on one text or on a table column (first row_limit rows, default 100, max 1000), with your Snowflake roles. Read only.',
    'annotations', read_only,
    'config', OBJECT_CONSTRUCT('type', 'procedure', 'warehouse', wh, 'query_timeout', 300,
      'input_schema', OBJECT_CONSTRUCT('type', 'object',
        'properties', OBJECT_CONSTRUCT(
          'function_name',   OBJECT_CONSTRUCT('type', 'string', 'description', 'One of: AI_COMPLETE, AI_CLASSIFY, AI_EXTRACT, AI_SENTIMENT, AI_TRANSLATE, AI_FILTER, AI_AGG, AI_SUMMARIZE_AGG'),
          'text',            OBJECT_CONSTRUCT('type', 'string', 'description', 'A single text to process. Use this or table_name + column_name.'),
          'table_name',      OBJECT_CONSTRUCT('type', 'string', 'description', 'Fully qualified table or view, e.g. DB.SCHEMA.TABLE'),
          'column_name',     OBJECT_CONSTRUCT('type', 'string', 'description', 'Text column to process'),
          'instruction',     OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_COMPLETE, AI_FILTER, AI_AGG: what to do, or for AI_FILTER a yes/no question'),
          'categories',      OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_CLASSIFY: comma-separated labels, at least 2, e.g. billing, shipping, returns'),
          'fields',          OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_EXTRACT: JSON object of field name to question, e.g. {"order_id": "What is the order number?"}'),
          'source_language', OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_TRANSLATE: source language code, e.g. fr. Empty means detect'),
          'target_language', OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_TRANSLATE: target language code. Default en'),
          'model',           OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_COMPLETE: model name. Default claude-sonnet-4-5'),
          'row_limit',       OBJECT_CONSTRUCT('type', 'number', 'description', 'Rows to process in column mode. Default 100, max 1000')),
        'required', ARRAY_CONSTRUCT('function_name')))));
  IF (with_sql) THEN
    tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
      'name', 'execute_sql', 'title', 'Execute SQL', 'type', 'SYSTEM_EXECUTE_SQL',
      'description', 'Default tool for data questions. Runs one SQL statement as you, with your default Snowflake role and your secondary roles, and returns the result. Find the tables or semantic view first (SHOW SEMANTIC VIEWS, SHOW TABLES, DESCRIBE), then query them, using SEMANTIC_VIEW() when a semantic view covers the question. Also runs AI functions in SQL and SQL the user provides. USE ROLE is not available; CREATE statements use your default role.',
      'config', OBJECT_CONSTRUCT('read_only', FALSE, 'warehouse', wh, 'query_timeout', 300)));
  END IF;

  -- --------------------------------------------------------- optional tools
  IF (analyst IS NOT NULL) THEN
    tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
      'name', 'cortex_analyst', 'title', 'Cortex Analyst', 'type', 'CORTEX_AGENT_RUN', 'identifier', analyst,
      'description', COALESCE(CFG:analyst_description::STRING,
        'Answers a single quantitative question with Cortex Analyst, which turns it into governed SQL over a semantic view and returns the result. Use when the user asks for Cortex Analyst.'),
      'annotations', read_only));
  END IF;
  -- Search tools don't accept annotations (only GENERIC and CORTEX_AGENT_RUN do)
  IF (search IS NOT NULL) THEN
    tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
      'name', 'cortex_search', 'title', 'Cortex Search', 'type', 'CORTEX_SEARCH_SERVICE_QUERY', 'identifier', search,
      'description', COALESCE(CFG:search_description::STRING,
        'Searches unstructured documents with Snowflake Cortex Search and returns the most relevant passages.')));
  END IF;

  -- ------------------------------------------ customer write tools (procedures)
  -- Who may call them is decided by grants on the procedures, not here.
  FOR i IN 0 TO ARRAY_SIZE(writes) - 1 DO
    w := writes[i];
    IF (NOT REGEXP_LIKE(w:name::STRING, '^[a-z][a-z0-9_]{1,63}$')
        OR NOT REGEXP_LIKE(w:procedure::STRING, id_pattern)) THEN
      RETURN OBJECT_CONSTRUCT('error', 'Invalid write tool at index ' || i || ': check name and procedure');
    END IF;
    tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
      'name', w:name::STRING, 'title', COALESCE(w:title::STRING, w:name::STRING), 'type', 'GENERIC',
      'identifier', w:procedure::STRING, 'description', w:description::STRING,
      'annotations', OBJECT_CONSTRUCT('readOnlyHint', FALSE,
        'destructiveHint', COALESCE(w:destructive::BOOLEAN, FALSE),
        'idempotentHint', COALESCE(w:idempotent::BOOLEAN, FALSE), 'openWorldHint', FALSE),
      'config', OBJECT_CONSTRUCT('type', 'procedure', 'warehouse', wh, 'query_timeout', 60,
        'input_schema', w:input_schema)));
  END FOR;

  -- ---------------------------------------------- MCP server and access grants
  -- CREATE OR REPLACE keeps the name and URL; grants are re-applied right after.
  spec := TO_JSON(OBJECT_CONSTRUCT('tools', tools));
  EXECUTE IMMEDIATE 'CREATE OR REPLACE MCP SERVER ' || server || ' FROM SPECIFICATION ' || dollar2 || spec || dollar2;
  FOR i IN 0 TO ARRAY_SIZE(roles) - 1 DO
    r := roles[i]::STRING;
    EXECUTE IMMEDIATE 'GRANT USAGE ON DATABASE ' || db || ' TO ROLE ' || r;
    EXECUTE IMMEDIATE 'GRANT USAGE ON SCHEMA ' || db || '.' || sch || ' TO ROLE ' || r;
    EXECUTE IMMEDIATE 'GRANT USAGE ON MCP SERVER ' || server || ' TO ROLE ' || r;
    EXECUTE IMMEDIATE 'GRANT USAGE ON PROCEDURE ' || db || '.' || sch
                      || '.RUN_AI_FUNCTION(STRING, STRING, STRING, STRING, STRING, STRING, STRING, STRING, STRING, STRING, NUMBER) TO ROLE ' || r;
    EXECUTE IMMEDIATE 'GRANT USAGE ON WAREHOUSE ' || wh || ' TO ROLE ' || r;
  END FOR;

  -- ---------------------------------------------------- OAuth integration
  -- Gemini signs users in with Snowflake OAuth. Sessions use the user's default
  -- role plus default secondary roles; admin roles stay blocked by Snowflake.
  -- An existing integration is left unchanged (its client secret keeps working);
  -- the result reports its settings so you can check them.
  SHOW SECURITY INTEGRATIONS;
  SELECT COUNT(*) INTO :oauth_found FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())) WHERE "name" = :oauth;
  IF (oauth_found = 0) THEN
    EXECUTE IMMEDIATE 'CREATE SECURITY INTEGRATION ' || oauth || '
      TYPE = OAUTH OAUTH_CLIENT = CUSTOM OAUTH_CLIENT_TYPE = ''CONFIDENTIAL''
      OAUTH_REDIRECT_URI = ''https://vertexaisearch.cloud.google.com/oauth-redirect''
      OAUTH_ISSUE_REFRESH_TOKENS = TRUE
      OAUTH_USE_SECONDARY_ROLES = IMPLICIT
      IS_AGENTIC = TRUE
      ENABLED = TRUE';
  END IF;

  url := 'https://' || LOWER(REPLACE(CURRENT_ORGANIZATION_NAME() || '-' || CURRENT_ACCOUNT_NAME(), '_', '-'))
         || '.snowflakecomputing.com/api/v2/databases/' || db || '/schemas/' || sch
         || '/mcp-servers/' || SPLIT_PART(server, '.', 3);

  RETURN OBJECT_CONSTRUCT(
    'mcp_url', url,
    'tools', ARRAY_SIZE(tools),
    'access_roles', roles,
    'oauth_integration', oauth,
    'oauth_integration_created', oauth_found = 0,
    'next_step', 'Run SELECT SYSTEM$SHOW_OAUTH_CLIENT_SECRETS(''' || oauth || ''') yourself and enter the client ID and secret, with mcp_url, when connecting the Snowflake plugin in Gemini. Never commit them. If the integration already existed, check it with DESCRIBE SECURITY INTEGRATION: OAUTH_USE_SECONDARY_ROLES should be IMPLICIT, IS_AGENTIC TRUE, ALLOWED_ROLES_LIST empty.');
END;
$$;
