---
name: snowflake-ask
description: Answers natural-language business questions from governed Snowflake data. Calls the cortex_agent tool, a Snowflake Cortex Agent that picks the right semantic views and document search services, runs governed queries and returns a grounded answer, and the optional cortex_analyst tool for a single quantitative question on one main semantic view. Use when the user asks "what was revenue last quarter", "top 10 customers by spend", "which region grew fastest", "why did sales drop and what does our policy say", or any question about their business data in plain language. Don't use for running SQL the user wrote or listing what data exists (use snowflake-discover), classifying, extracting or summarizing text (use snowflake-ai-functions), finding passages in documents (use snowflake-search), or creating and updating records (use snowflake-take-action).
---

# Snowflake Ask

Answer business questions from the user's governed Snowflake data. Every number must come
from a tool result. Never estimate or invent numbers.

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
| Any business question in plain language | `cortex_agent` |
| A question that mixes data and documents (numbers plus policy) | `cortex_agent` |
| A single metric, ranking or breakdown, and `cortex_analyst` is listed and its description covers the topic | `cortex_analyst` |
| The question names a table, gives SQL, or asks what data exists | Neither. Use `snowflake-discover` |
| The agent says it has no data for the topic | Use `snowflake-discover` to look for a semantic view that covers it |

## Standard Execution Workflow

1. **Scope Check**
   - Read the tool descriptions and pick the tool with the table above.
   - If the user wants to change data, switch to `snowflake-take-action`.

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
| "Which market segment generates the most revenue?" | `cortex_agent` | Segment plus revenue, with the runner-up |
| "Show revenue by region for 1997, highest first" | `cortex_analyst` if listed, else `cortex_agent` | Regions in descending order |
| "Revenue in EUROPE fell last year. Are we allowed to offer a discount?" | `cortex_agent` | The revenue change, then the policy, citing the document |
| "Now only for the top 3" (follow-up) | Same tool with `thread_id` and `parent_message_id` | The narrowed answer |

## Error Handling

- **Permission or authorization error:** none of the user's Snowflake roles has access to the
  agent or to data it uses. Report the error as returned, name the agent or object, and tell
  the user to ask their Snowflake admin for access through one of their roles. Don't retry and
  don't try another agent to get around it.
- **No data for the topic:** the agent's semantic views don't cover it. Offer to look for
  other data with `snowflake-discover`.
- **Timeout:** narrow the question (one period, one region, or the top 10) and call once more.
- **Tool not found:** the MCP connection is not active. Ask the user to reconnect the
  Snowflake plugin and sign in again.
