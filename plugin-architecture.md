# Plugin Architecture

The Gemini Snowflake plugin lets Gemini work with Snowflake as the signed-in user. A user in Gemini sees what they would see in CoCo: the same data, roles and guardrails. The plugin adds no permission model of its own.

## Assumptions: three layers

1. Plugin Layer
    - Owner: Snowflake (this repo)
    - Covers: Tools and Skills, the setup procedure, the `RUN_AI_FUNCTION` helper
    - Changelog: Per release

2. Connection Layer
    - Owner: Customer admin
    - Covers:
        - Account URL, OAuth integration, MCP server, warehouse, access roles
        - Filled in once in `snowflake/register.sql`
    - Changelog: Rarely

3. Data and Object Content
    - Owner: Customer data teams
    - Covers: Agents, semantic views, search services, tables and write procedures. 
    - Note: Gemini finds these at run time
    - Changelog: Any time

What follows from this:
- The plugin never hard-codes customer objects. It points at them through the connection values.
- Content can change without changing the plugin. New tables and semantic views are found through discovery. Rerun `register.sql` only to add or rename agents, search services or write tools.
- Snowflake handles access through roles, the OAuth integration and the guardrail policy. The plugin doesn't add any.

## Architecture

```dot
digraph plugin {
    rankdir=LR
    graph [fontname="Helvetica", bgcolor="transparent", pad=0.4, style=dashed]
    node  [fontname="Helvetica", fontsize=11, style="filled,rounded", shape=box,
           fillcolor="#BBDEFB", color="#1565C0", width=2]
    edge  [fontname="Helvetica", fontsize=9, color="#555555", arrowsize=0.7]

    subgraph cluster_gcp {
        label="Gemini Agent Platform"

        subgraph cluster_plugin {
            label="Layer 1: plugin"
            gemini [shape=record label="Snowflake plugin | {skills | {snowflake-catalog | snowflake-query | snowflake-cortex | snowflake-search | snowflake-function | snowflake-action}}}"]
            
        }
    }

    subgraph cluster_sf {
        label="Snowflake (user identity + RBAC)"

        subgraph cluster_conn {
            label="Layer 2: connection"
            oauth [label="OAuth\nuser + roles"]
            rss   [label="Guardrail\n(session scope)"]
            tools [shape=record label="Snowflake-managed\nMCP server | {tools | {cortex_agent | cortex_analyst | cortex_search | cortex_ai_function | execute_sql | create_ticket / update_ticket}}"]
        }

        subgraph cluster_content {
            label="Layer 3: data objects"
            components [shape=record label="Customer data team | {feature | {Cortex Agent | Cortex Analyst | Cortex Search | AI Functions | SQL Engine | Stored procedures}}"]
            data [label="Governed data\n- Structured\n- Unstructured", shape=cylinder]
        }
    }

    gemini -> oauth [label="sign in"]
    gemini -> tools [label="tool call\n(user token)"]
    oauth -> tools
    rss -> tools    [label="limits"]
    tools -> components -> data
}
```

Layer 1 also includes the setup procedures (`install.sql`) that build Layer 2.

## How it works

1. **Connect once.** The user adds the MCP server URL in Gemini and signs in to Snowflake with OAuth. The token belongs to that user. Their session gets their default role, and their default secondary roles are active alongside it.
2. **Ask.** The user asks a question. The plugin skills tell Gemini which tool fits:
   - **Business question:** `cortex_agent`. The agent decides which of its tools to use, such as Analyst for numbers and Search for documents.
   - **Metric from a semantic view:** `cortex_analyst`.
   - **Document lookup:** `cortex_search`.
   - **Classify, filter, extract or summarize text:** `cortex_ai_function`.
   - **Discovery** (what can I use?) **or ad hoc SQL:** `execute_sql`.
   - **Controlled write:** `create_ticket` or `update_ticket`. These run validated stored procedures.
3. **Run as the user.** The MCP server runs the tool with the user's token. Snowflake checks access the normal way:
   - **Read and use:** allowed through any active role, default or secondary.
   - **Create:** allowed only through the default role, so new objects are owned by it.
   - **Guardrail:** applies to every agent session and sets a ceiling. The demo, for example, allows writes only in the sandbox schema and blocks role switching.
4. **Answer.** Gemini gets the result back and writes the reply. When access is denied, it reports the denial and doesn't retry or work around it.

## Access model in one line

**Gemini can do what the user can do, within the guardrail. Nothing more.** No shared service role, no `USE ROLE`, and no admin roles. The OAuth integration blocks ACCOUNTADMIN and SECURITYADMIN.

## Setting up for a customer

1. Run `snowflake/install.sql` once. It installs `SETUP_GEMINI_PLUGIN` and `RUN_AI_FUNCTION`.
2. Fill in `snowflake/register.sql` with the warehouse, access roles, agents, search service and write tools, then run it. It creates the MCP server and the OAuth integration, then returns the MCP URL.
3. Optional: apply a guardrail from `snowflake/agent-guardrails.sql`.
4. Users connect from Gemini with the MCP URL.

`demo/` contains a complete worked example on TPC-H data: content, roles, guardrail and registration.
