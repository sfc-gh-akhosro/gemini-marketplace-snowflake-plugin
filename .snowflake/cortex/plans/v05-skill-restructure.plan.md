---
name: "v05-skill-restructure"
created: "2026-12-11T18:56:21.181Z"
status: pending
---

# Plan: v0.5 skill restructure

## Goal

Make the Knowledge Catalog + `execute_sql` path the default for data questions and Cortex the fallback, as Google asked, using six clearly named skills. The MCP tool descriptions have to say the same thing as the skills; otherwise Gemini still routes business questions to the agent.

## Final design

- **Skills:**

  - `snowflake-catalog`
  - `snowflake-cortex`
  - `snowflake-query`
  - `snowflake-search`
  - `snowflake-function`
  - `snowflake-action`

- **Default route (Gemini orchestrates):**

  1. Catalog: Knowledge Catalog first when available, then verify the object in Snowflake with `DESCRIBE`
  2. Query with `execute_sql`
  3. If a semantic view covers the question, query it with `SEMANTIC_VIEW()` through `execute_sql`

- **Cortex route (Snowflake orchestrates):** used only when one of these holds:

  - the user asks for Cortex or an agent
  - SQL fails or can't answer
  - the question needs reasoning across several sources (data plus documents)

- **Tool names unchanged:** `execute_sql`, `cortex_agent`, `cortex_agent_<name>`, `cortex_analyst`, `cortex_search`, `cortex_ai_function`, plus write tools.

## Changes

### 1. Skills (`skills/`)

- **`snowflake-catalog/SKILL.md`** (new; replaces `snowflake-discover`):

  - Read-only metadata.
  - Prefer Knowledge Catalog or Data plugin tools when present, then verify with `DESCRIBE`.
  - Otherwise use the discovery statements: `SHOW SEMANTIC VIEWS`, `SHOW AGENTS`, `SHOW CORTEX SEARCH SERVICES`, `SHOW TABLES`, `DESCRIBE`, `INFORMATION_SCHEMA.COLUMNS ILIKE`, comments and tags.
  - Keep the "How Access Works" section.
  - Output: candidate objects and the next skill to use.
  - Description says it's Snowflake's live, per-user view, as opposed to Knowledge Catalog's synced copy.

- **`snowflake-query/SKILL.md`** (new):

  - Runs SQL through `execute_sql`; the default for data questions after catalog.
  - Prefer `SEMANTIC_VIEW()` when a semantic view covers the question.
  - Safety: fully qualified names, `LIMIT`, show the SQL, confirm writes, execute once.
  - Error handling moves here from discover.
  - On failure or no answer, fall back to `snowflake-cortex`.

- **`snowflake-cortex/SKILL.md`** (replaces `snowflake-ask`):

  - Same tools (`cortex_agent`, `cortex_agent_<name>`, `cortex_analyst`).
  - New "Use only when" triggers: the three Cortex-route conditions above.
  - Keep the follow-up and validation sections.

- **`snowflake-search`:** content unchanged; update the cross-references to the new names.

- **`snowflake-function/SKILL.md`** (renamed from `snowflake-ai-functions`): same content; the description keeps the AI functions menu; update cross-references.

- **`snowflake-action/SKILL.md`** (renamed from `snowflake-take-action`): same content; update cross-references.

- **Every description:** a "Use when / Don't use when" line using the new names. `snowflake-catalog` and `snowflake-query` claim plain business and data questions; `snowflake-cortex` doesn't.

- **Delete the old folders:** `snowflake-discover`, `snowflake-ask`, `snowflake-ai-functions`, `snowflake-take-action`.

### 2. MCP tool descriptions

- **`snowflake/install.sql:223`, default `cortex_agent` description:** "Runs a Snowflake Cortex Agent that plans across semantic views and document search and returns one grounded answer. Use when the user asks for Cortex or an agent, when SQL can't answer, or for questions that combine data and documents."
- **`snowflake/install.sql:251`, `execute_sql` description:** lead with "Default tool for data questions: after finding the tables or semantic view, run SQL (including `SEMANTIC_VIEW()`) as you…", and keep the rest.
- **`install.sql:259`, `cortex_analyst` default:** add "Use when the user asks for Cortex Analyst."
- **`demo/register.demo.sql:21`:** remove "Use first for questions about this data"; describe what the agent covers plus the Cortex-route triggers.
- **`snowflake/register.sql`:** add a comment on how customers should write agent descriptions (what it covers and when to use it, not "use first").

### 3. Manifest and docs

- **`.gemini-plugin/plugin.json`:**

  - Bump the version to `0.5.0`.
  - Update the skills list to the six new paths.
  - Update the description to mention SQL first, Cortex as fallback, and the Data plugin recommendation.

- **`README.md`:**

  - Skills table: the new names and routes.
  - A "Two routes" section.
  - "Works with Google's Data plugin (Knowledge Catalog). Turn it on too."
  - Fix the `snowflake-discover` mention at line 41.

- **`plugin-architecture.md:44`:** update the skills in the diagram.

- **`CHANGELOG.md`:** a `[0.5.0]` entry with the renames (old → new), the routing change, the tool-description changes and the semantic-view rule.

### 4. Deploy to the demo account (needs your go-ahead when I get there)

- Re-run `demo/register.demo.sql`, which calls `SETUP_GEMINI_PLUGIN`, so the MCP server `GEMINI_DEMO.TPCH.GEMINI_PLUGIN_MCP` picks up the new tool descriptions.
- Same server and URL, so Google's connector needs no change apart from Nan's scope issue (parked).
- Verify with `DESCRIBE MCP SERVER GEMINI_DEMO.TPCH.GEMINI_PLUGIN_MCP`.

### 5. Test

- Run `local/test-mcp.sh` (sandbox off), then `CALL GEMINI_DEMO.TPCH.RESET_DEMO_TICKETS()`.

- **Shared sheet (Search and Answers / Parity):**

  - Update the "Skills" and "Tools to be called" columns to the new names and the expected route. Most data questions become `snowflake-catalog` → `snowflake-query` with `execute_sql`.

  - Add route-check rows:

    - "revenue by region 1997", expected route: catalog + query
    - "use Cortex to …", expected route: cortex
    - a question mixing data and policy, expected route: cortex
    - an SQL-fails case, expected route: cortex

- Check SQL-path answers against the existing golden answers.

### 6. Release and tell Google

- Commit, tag `v0.5.0` and push, after you confirm.

- **Google Chat message** (bullets, `code`, `*bold*` only):

  - what changed: the six skills, old → new names, the tool descriptions
  - the routes
  - **the semantic-view rule, stated plainly:** covered questions use `SEMANTIC_VIEW()` through `execute_sql`, not the agent, so their eval measures the SQL path. Offer their literal rule if they prefer.
  - names are stable from here
  - where the test results are in the sheet
  - the two items still open on our side: Nan's connector scope and the Knowledge Catalog service user

## Out of scope (parked account items)

- Nan's connector scope `session:role:GEMINI_PLUGIN_ROLE` is invalid → either grant that role, or share the client ID and secret privately so she can switch to `session:role:all`.
- Knowledge Catalog `TYPE = SERVICE` user with Nan's RSA key and metadata-only access.

## Risks

- Gemini may still pick `cortex_agent` for some questions. The route-check rows will show it, and the descriptions can be tuned once.
- SQL-path answers may differ slightly from the agent's golden answers (rounding, wording). Compare the values, not the text.
- The deadline is Monday 12/14 for Nan to test.
