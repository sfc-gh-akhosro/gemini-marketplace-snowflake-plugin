---
name: snowflake-cortex
description: Hands a question to a Snowflake Cortex Agent, which plans across its semantic views and document search services and returns one grounded answer, through the cortex_agent tool, or to Cortex Analyst through the optional cortex_analyst tool. Use when the user asks for Cortex, a Cortex Agent or Cortex Analyst; when the question needs reasoning across data and documents, such as "why did sales drop and what does our policy say"; or when snowflake-query can't answer it because no table or semantic view covers it or the SQL keeps failing. Don't use as the first step for plain data questions such as "revenue by region" or "top 10 customers" (use snowflake-catalog, then snowflake-query), for finding what exists (use snowflake-catalog), for documents only (use snowflake-search), for AI Functions on text (use snowflake-function), or for creating and updating records (use snowflake-action).
---

# Snowflake Cortex

Hand the question to Snowflake's Cortex Agent, which picks its own semantic views and search
services and returns one answer. Every number must come from a tool result. Never estimate or
invent numbers.

## When to Use

- The user asks for Cortex, a Cortex Agent or Cortex Analyst by name.
- The question combines data with documents (numbers plus policy).
- `snowflake-query` couldn't answer: no table or semantic view covers it, or the SQL failed twice.

For other data questions, start with `snowflake-catalog` and `snowflake-query`.

## Available MCP Tools

| Tool Name | Mode | Purpose & Required Inputs |
| :--- | :--- | :--- |
| `cortex_agent` | Read (`readOnlyHint: true`) | A Snowflake Cortex Agent configured by the customer. It chooses among the semantic views and search services attached to it, runs governed SQL or search, and returns an answer with its data. Input: `text` (the question). For a follow-up, also pass `thread_id` and `parent_message_id` from the previous result. |
| `cortex_agent_<name>` | Read (`readOnlyHint: true`), optional | More Cortex Agents for other domains, for example `cortex_agent_finance`. Same inputs as `cortex_agent`. Pick the one whose description matches the question. |
| `cortex_analyst` | Read (`readOnlyHint: true`), optional | A Cortex Agent limited to one main semantic view. Turns one quantitative question into SQL, runs it and returns the result. Same inputs as `cortex_agent`. Present only if the customer enabled it. |

The tool descriptions from the MCP server say what data each tool covers. Read them before
choosing, because they differ between Snowflake accounts.

## Choosing a Tool

| Situation | Tool |
| :--- | :--- |
| The user asks for Cortex or an agent, or the question mixes data and documents | `cortex_agent` (or the `cortex_agent_<name>` whose description matches) |
| The user asks for Cortex Analyst, `cortex_analyst` is listed and its description covers the topic | `cortex_analyst` |
| `snowflake-query` couldn't answer a data question | `cortex_agent` |
| A plain data question that hasn't been tried with SQL | Neither. Use `snowflake-catalog`, then `snowflake-query` |
| The agent says it has no data for the topic | Use `snowflake-catalog` to look for other data |

## Standard Execution Workflow

1. **Scope Check**
   - Read the tool descriptions and pick the tool with the table above.
   - If the user wants to change data, switch to `snowflake-action`.

2. **Ask Once**
   - Pass the user's question as `text`. Rewrite it only to make it explicit:
     - Resolve relative dates ("last quarter") to exact dates when the user's context makes
       them clear; otherwise keep the user's words and let the agent resolve them.
     - Keep rankings bounded: ask for the top 5 or top 10 instead of every row.
   - Call the tool once. Do not split one question into many calls unless the first answer is
     missing a piece the user asked for.
   - For follow-ups in the same thread ("now only for Europe"), pass `thread_id` and
     `parent_message_id` from the previous result.

3. **Validate the Result**
   - Check that the answer covers what was asked (time range, filters, grouping).
   - The result can include the SQL that was run. Use it to confirm filters if the answer
     looks off.
   - If the agent asks for clarification, ask the user one short question. Do not retry
     blindly.
   - If the result is empty, say so and suggest a nearby valid filter.

4. **Present the Answer**
   - Lead with the number, ranking or finding in one sentence.
   - Format currency with a symbol and thousands separators. Use M or B for large totals, and
     give the exact value when the user asks for one number.
   - Use a short list or small table for rankings and breakdowns.
   - Cite document names when the answer used documents.
   - Offer the SQL that was run if the user wants to see how the number was computed.

## Examples

| User asks | Call | Answer shape |
| :--- | :--- | :--- |
| "Use Cortex: which market segment generates the most revenue?" | `cortex_agent` | Segment plus revenue, with the runner-up |
| "Ask Cortex Analyst for revenue by region for 1997" | `cortex_analyst` if listed, else `cortex_agent` | Regions in descending order |
| "Revenue in EUROPE fell last year. Are we allowed to offer a discount?" | `cortex_agent` | The revenue change, then the policy, citing the document |
| "Now only for the top 3" (follow-up) | Same tool with `thread_id` and `parent_message_id` | The narrowed answer |

## Error Handling

- **Permission or authorization error:** none of the user's Snowflake roles has access to the
  agent or to data it uses. Report the error as returned, name the agent or object, and tell
  the user to ask their Snowflake admin for access through one of their roles. Don't retry and
  don't try another agent to get around it.
- **No data for the topic:** the agent's semantic views don't cover it. Offer to look for
  other data with `snowflake-catalog`.
- **Timeout:** narrow the question (one period, one region, or the top 10) and call once more.
- **Tool not found:** the MCP connection is not active. Ask the user to reconnect the
  Snowflake plugin and sign in again.
