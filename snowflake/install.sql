-- =============================================================================
-- Snowflake plugin for Gemini Agent: install (generic, run unchanged)
--
-- Creates two procedures in the schema that will hold your MCP server:
--   RUN_AI_FUNCTION      backs the cortex_ai_function MCP tool
--   SETUP_GEMINI_PLUGIN  creates the role, MCP server and OAuth integration
--                        from the values you fill in snowflake/register.sql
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
-- SETUP_GEMINI_PLUGIN: creates or updates the role, grants, MCP server and
-- OAuth integration from a JSON config (see snowflake/register.sql).
-- Every name is checked against a strict identifier pattern before use.
-- The MCP spec is built as JSON (valid YAML), so no hand-written YAML.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE SETUP_GEMINI_PLUGIN(CFG VARIANT)
RETURNS VARIANT
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
  id_pattern  STRING  DEFAULT '^[A-Za-z_][A-Za-z0-9_$]*(\\.[A-Za-z_][A-Za-z0-9_$]*){0,2}$';
  role_name   STRING  DEFAULT COALESCE(CFG:role::STRING, 'GEMINI_PLUGIN_ROLE');
  wh          STRING  DEFAULT CFG:warehouse::STRING;
  server      STRING  DEFAULT UPPER(CFG:mcp_server::STRING);
  oauth       STRING  DEFAULT COALESCE(CFG:oauth_integration::STRING, 'GEMINI_PLUGIN_OAUTH');
  agent       STRING  DEFAULT CFG:agent::STRING;
  analyst     STRING  DEFAULT NULLIF(CFG:analyst_agent::STRING, '');
  search      STRING  DEFAULT NULLIF(CFG:search_service::STRING, '');
  writes      ARRAY   DEFAULT COALESCE(CFG:write_tools::ARRAY, ARRAY_CONSTRUCT());
  users       ARRAY   DEFAULT COALESCE(CFG:grant_to_users::ARRAY, ARRAY_CONSTRUCT());
  db          STRING;
  sch         STRING;
  read_only   OBJECT  DEFAULT OBJECT_CONSTRUCT('readOnlyHint', TRUE, 'destructiveHint', FALSE, 'openWorldHint', FALSE);
  tools       ARRAY   DEFAULT ARRAY_CONSTRUCT();
  spec        STRING;
  stmt        STRING;
  dollar2     STRING  DEFAULT CHR(36) || CHR(36);
  w           VARIANT;
  url         STRING;
BEGIN
  -- Validate required values and every identifier
  IF (wh IS NULL OR server IS NULL OR agent IS NULL) THEN
    RETURN OBJECT_CONSTRUCT('error', 'warehouse, mcp_server and agent are required');
  END IF;
  IF (ARRAY_SIZE(SPLIT(server, '.')) != 3) THEN
    RETURN OBJECT_CONSTRUCT('error', 'mcp_server must be fully qualified: DB.SCHEMA.NAME');
  END IF;
  IF (NOT REGEXP_LIKE(role_name, id_pattern) OR NOT REGEXP_LIKE(wh, id_pattern)
      OR NOT REGEXP_LIKE(server, id_pattern) OR NOT REGEXP_LIKE(oauth, id_pattern)
      OR NOT REGEXP_LIKE(agent, id_pattern)
      OR (analyst IS NOT NULL AND NOT REGEXP_LIKE(analyst, id_pattern))
      OR (search IS NOT NULL AND NOT REGEXP_LIKE(search, id_pattern))) THEN
    RETURN OBJECT_CONSTRUCT('error', 'Invalid object name in config; use plain DB.SCHEMA.NAME identifiers');
  END IF;
  IF (CONTAINS(TO_JSON(CFG), dollar2)) THEN
    RETURN OBJECT_CONSTRUCT('error', 'Config must not contain a double dollar sign');
  END IF;
  db  := SPLIT_PART(server, '.', 1);
  sch := SPLIT_PART(server, '.', 2);

  -- Role and connection grants (content grants on tables, semantic views and
  -- search services stay with the owner of that content)
  EXECUTE IMMEDIATE 'CREATE ROLE IF NOT EXISTS ' || role_name;
  EXECUTE IMMEDIATE 'GRANT ROLE ' || role_name || ' TO ROLE SYSADMIN';
  EXECUTE IMMEDIATE 'GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE ' || role_name;
  EXECUTE IMMEDIATE 'GRANT USAGE ON WAREHOUSE ' || wh || ' TO ROLE ' || role_name;
  EXECUTE IMMEDIATE 'GRANT USAGE ON DATABASE ' || db || ' TO ROLE ' || role_name;
  EXECUTE IMMEDIATE 'GRANT USAGE ON SCHEMA ' || db || '.' || sch || ' TO ROLE ' || role_name;
  EXECUTE IMMEDIATE 'GRANT USAGE ON AGENT ' || agent || ' TO ROLE ' || role_name;
  IF (analyst IS NOT NULL) THEN
    EXECUTE IMMEDIATE 'GRANT USAGE ON AGENT ' || analyst || ' TO ROLE ' || role_name;
  END IF;
  IF (search IS NOT NULL) THEN
    EXECUTE IMMEDIATE 'GRANT USAGE ON CORTEX SEARCH SERVICE ' || search || ' TO ROLE ' || role_name;
  END IF;
  EXECUTE IMMEDIATE 'GRANT USAGE ON PROCEDURE ' || db || '.' || sch
                    || '.RUN_AI_FUNCTION(STRING, STRING, STRING, STRING, STRING, STRING, STRING, STRING, STRING, STRING, NUMBER) TO ROLE ' || role_name;

  -- Core tools
  tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
    'name', 'cortex_agent', 'title', 'Cortex Agent', 'type', 'CORTEX_AGENT_RUN', 'identifier', agent,
    'description', COALESCE(CFG:agent_description::STRING,
      'Answers natural-language business questions with a Snowflake Cortex Agent that picks the right semantic views and document search services, runs governed queries and returns a grounded answer. Use first for questions about the business data.'),
    'annotations', read_only));
  tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
    'name', 'cortex_ai_function', 'title', 'Cortex AI Function', 'type', 'GENERIC',
    'identifier', db || '.' || sch || '.RUN_AI_FUNCTION',
    'description', 'Runs a Snowflake Cortex AI Function (AI_COMPLETE, AI_CLASSIFY, AI_EXTRACT, AI_SENTIMENT, AI_TRANSLATE, AI_FILTER, AI_AGG, AI_SUMMARIZE_AGG) on one text or on a table column (first row_limit rows, default 100, max 1000). Read only.',
    'annotations', read_only,
    'config', OBJECT_CONSTRUCT('type', 'procedure', 'warehouse', wh, 'query_timeout', 300,
      'input_schema', OBJECT_CONSTRUCT('type', 'object',
        'properties', OBJECT_CONSTRUCT(
          'function_name', OBJECT_CONSTRUCT('type', 'string', 'description', 'One of: AI_COMPLETE, AI_CLASSIFY, AI_EXTRACT, AI_SENTIMENT, AI_TRANSLATE, AI_FILTER, AI_AGG, AI_SUMMARIZE_AGG'),
          'text',          OBJECT_CONSTRUCT('type', 'string', 'description', 'A single text to process. Use this or table_name + column_name.'),
          'table_name',    OBJECT_CONSTRUCT('type', 'string', 'description', 'Fully qualified table or view, e.g. DB.SCHEMA.TABLE'),
          'column_name',   OBJECT_CONSTRUCT('type', 'string', 'description', 'Text column to process'),
          'instruction',     OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_COMPLETE, AI_FILTER, AI_AGG: what to do, or for AI_FILTER a yes/no question'),
          'categories',      OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_CLASSIFY: comma-separated labels, at least 2, e.g. billing, shipping, returns'),
          'fields',          OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_EXTRACT: JSON object of field name to question, e.g. {"order_id": "What is the order number?"}'),
          'source_language', OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_TRANSLATE: source language code, e.g. fr. Empty means detect'),
          'target_language', OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_TRANSLATE: target language code. Default en'),
          'model',           OBJECT_CONSTRUCT('type', 'string', 'description', 'AI_COMPLETE: model name. Default claude-sonnet-4-5'),
          'row_limit',     OBJECT_CONSTRUCT('type', 'number', 'description', 'Rows to process in column mode. Default 100, max 1000')),
        'required', ARRAY_CONSTRUCT('function_name')))));
  tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
    'name', 'execute_sql', 'title', 'Execute SQL', 'type', 'SYSTEM_EXECUTE_SQL',
    'description', 'Runs one SQL statement with the caller''s Snowflake role and returns the result. Use for discovery (SHOW SEMANTIC VIEWS, SHOW CORTEX SEARCH SERVICES, SHOW AGENTS, DESCRIBE), querying a semantic view with SEMANTIC_VIEW(), SQL the user provides, and ad hoc queries.',
    'config', OBJECT_CONSTRUCT('read_only', FALSE, 'warehouse', wh, 'query_timeout', 300)));

  -- Optional tools
  IF (analyst IS NOT NULL) THEN
    tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
      'name', 'cortex_analyst', 'title', 'Cortex Analyst', 'type', 'CORTEX_AGENT_RUN', 'identifier', analyst,
      'description', COALESCE(CFG:analyst_description::STRING,
        'Answers a single quantitative question by turning it into governed SQL over a semantic view and returning the result.'),
      'annotations', read_only));
  END IF;
  -- Search tools don't accept annotations (only GENERIC and CORTEX_AGENT_RUN do)
  IF (search IS NOT NULL) THEN
    tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
      'name', 'cortex_search', 'title', 'Cortex Search', 'type', 'CORTEX_SEARCH_SERVICE_QUERY', 'identifier', search,
      'description', COALESCE(CFG:search_description::STRING,
        'Searches unstructured documents with Snowflake Cortex Search and returns the most relevant passages.')));
  END IF;

  -- Customer write tools (stored procedures)
  FOR i IN 0 TO ARRAY_SIZE(writes) - 1 DO
    w := writes[i];
    IF (NOT REGEXP_LIKE(w:name::STRING, '^[a-z][a-z0-9_]{1,63}$')
        OR NOT REGEXP_LIKE(w:procedure::STRING, id_pattern)
        OR NOT REGEXP_LIKE(w:signature::STRING, '^[A-Za-z0-9_, ]*$')) THEN
      RETURN OBJECT_CONSTRUCT('error', 'Invalid write tool at index ' || i || ': check name, procedure and signature');
    END IF;
    EXECUTE IMMEDIATE 'GRANT USAGE ON PROCEDURE ' || w:procedure::STRING || '(' || w:signature::STRING || ') TO ROLE ' || role_name;
    tools := ARRAY_APPEND(tools, OBJECT_CONSTRUCT(
      'name', w:name::STRING, 'title', COALESCE(w:title::STRING, w:name::STRING), 'type', 'GENERIC',
      'identifier', w:procedure::STRING, 'description', w:description::STRING,
      'annotations', OBJECT_CONSTRUCT('readOnlyHint', FALSE,
        'destructiveHint', COALESCE(w:destructive::BOOLEAN, FALSE),
        'idempotentHint', COALESCE(w:idempotent::BOOLEAN, FALSE), 'openWorldHint', FALSE),
      'config', OBJECT_CONSTRUCT('type', 'procedure', 'warehouse', wh, 'query_timeout', 60,
        'input_schema', w:input_schema)));
  END FOR;

  -- MCP server (replace drops grants, so the grant follows immediately)
  spec := TO_JSON(OBJECT_CONSTRUCT('tools', tools));
  stmt := 'CREATE OR REPLACE MCP SERVER ' || server || ' FROM SPECIFICATION ' || dollar2 || spec || dollar2;
  EXECUTE IMMEDIATE stmt;
  EXECUTE IMMEDIATE 'GRANT USAGE ON MCP SERVER ' || server || ' TO ROLE ' || role_name;

  -- OAuth integration for Gemini (kept if it already exists, so existing
  -- connections and client secrets keep working)
  EXECUTE IMMEDIATE 'CREATE SECURITY INTEGRATION IF NOT EXISTS ' || oauth || '
    TYPE = OAUTH OAUTH_CLIENT = CUSTOM OAUTH_CLIENT_TYPE = ''CONFIDENTIAL''
    OAUTH_REDIRECT_URI = ''https://vertexaisearch.cloud.google.com/oauth-redirect''
    OAUTH_USE_SECONDARY_ROLES = NONE OAUTH_ISSUE_REFRESH_TOKENS = TRUE
    ALLOWED_ROLES_LIST = (''' || role_name || ''') ENABLED = TRUE';

  -- Optional: grant the role to named users
  FOR i IN 0 TO ARRAY_SIZE(users) - 1 DO
    IF (NOT REGEXP_LIKE(users[i]::STRING, '^[A-Za-z_][A-Za-z0-9_$]*$')) THEN
      RETURN OBJECT_CONSTRUCT('error', 'Invalid user name at index ' || i);
    END IF;
    EXECUTE IMMEDIATE 'GRANT ROLE ' || role_name || ' TO USER ' || users[i]::STRING;
  END FOR;

  url := 'https://' || LOWER(REPLACE(CURRENT_ORGANIZATION_NAME() || '-' || CURRENT_ACCOUNT_NAME(), '_', '-'))
         || '.snowflakecomputing.com/api/v2/databases/' || db || '/schemas/' || sch
         || '/mcp-servers/' || SPLIT_PART(server, '.', 3);

  RETURN OBJECT_CONSTRUCT(
    'mcp_url', url,
    'tools', ARRAY_SIZE(tools),
    'role', role_name,
    'oauth_integration', oauth,
    'next_step', 'Run SELECT SYSTEM$SHOW_OAUTH_CLIENT_SECRETS(''' || oauth || ''') yourself and enter the client ID and secret, with mcp_url, when connecting the Snowflake plugin in Gemini. Never commit them.');
END;
$$;
