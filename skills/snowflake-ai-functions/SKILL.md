---
name: snowflake-ai-functions
description: Runs Snowflake Cortex AI Functions on text or on a column of a Snowflake table through the cortex_ai_function tool, so AI work happens where the data lives and under the user's Snowflake role. Supports AI_CLASSIFY, AI_EXTRACT, AI_SENTIMENT, AI_TRANSLATE, AI_FILTER, AI_AGG, AI_SUMMARIZE_AGG and AI_COMPLETE. Use when the user asks to "classify these support notes", "extract the order number from each email", "what is the sentiment of customer reviews", "translate this to English", "which documents mention a warranty", "summarize the comments column", or "draft a reply from this text". Don't use for business metrics such as revenue or counts (use snowflake-ask), listing tables or running SQL (use snowflake-discover), finding passages in documents (use snowflake-search), or changing data (use snowflake-take-action).
---

# Snowflake AI Functions

Run a Snowflake Cortex AI Function on one text or on a table column. The work runs in
Snowflake with the user's role, so it can only read data that role can read. AI Functions use
Snowflake credits per row, so start small.

## Available MCP Tools

| Tool Name | Mode | Purpose & Required Inputs |
| :--- | :--- | :--- |
| `cortex_ai_function` | Read (`readOnlyHint: true`) | Runs one AI Function. Required: `function_name`. Then either `text` (one value) or `table_name` (fully qualified) and `column_name`. Optional, all plain text: `instruction`, `categories` (comma-separated), `fields` (a JSON object written as text), `source_language`, `target_language`, `model`, plus `row_limit` (column mode, default 100, max 1000). Returns `result`; in column mode, a list of `{input, output}` items, or one value for aggregates. |

## Choosing a Function

| User wants | `function_name` | Required options |
| :--- | :--- | :--- |
| Put each item into one of a few labels | `AI_CLASSIFY` | `categories`: at least 2 comma-separated labels, for example `"billing, shipping, returns"` |
| Pull fields out of text (IDs, dates, names) | `AI_EXTRACT` | `fields`: a JSON object as text, `'{"field_name": "question to answer"}'` |
| Positive, negative, neutral or mixed tone | `AI_SENTIMENT` | none |
| Translate text | `AI_TRANSLATE` | `target_language` (for example `en`); optional `source_language`, empty means detect |
| Keep only items that match a condition | `AI_FILTER` | `instruction`: a yes/no question, for example "Does this mention a refund?" |
| One answer across many rows (themes, a list, a count of topics) | `AI_AGG` | `instruction`: what to produce across all rows |
| One summary across many rows | `AI_SUMMARIZE_AGG` | none |
| Free-form generation (draft, rewrite, explain) | `AI_COMPLETE` | `instruction`; optional `model` |

Prefer the specific function over `AI_COMPLETE`. It is cheaper, more consistent and easier to
check.

## Standard Execution Workflow

1. **Find the Input**
   - If the user pasted text, use `text`.
   - If the user named data ("the comments in our tickets table"), you need a fully qualified
     table and a text column. If either is unclear, find them with `snowflake-discover`
     (`SHOW TABLES`, `DESCRIBE TABLE`) before calling. Never guess a table name.

2. **Preview First**
   - For a column, call once with `row_limit` of 5 to 10 and show the user a few results.
   - Only then run a larger batch, and tell the user how many rows will be processed. Ask
     before going above 100 rows.

3. **Call Once per Step**
   - Set the options from the table above. Keep category labels short and distinct, and
     without commas inside a label.
   - Do not retry the same call after an error; fix the input first.

4. **Present the Result**
   - Text mode: give the result directly ("Sentiment: negative").
   - Column mode: show a small table of input and output, or counts per label for
     `AI_CLASSIFY`. Truncate long inputs.
   - Say that results come from the first `row_limit` rows, not the whole table, unless the
     table is smaller.
   - For a full-table run or to save results, offer the equivalent SQL through
     `snowflake-discover` (`execute_sql`), for example
     `SELECT id, AI_CLASSIFY(notes, ['billing','shipping']):labels FROM ...`.

## Examples

| User asks | Arguments |
| :--- | :--- |
| "Classify: 'My package showed up crushed'" | `{"function_name": "AI_CLASSIFY", "text": "My package showed up crushed", "categories": "damaged_item, late_delivery, billing"}` |
| "Which of our support docs mention a warranty?" | `{"function_name": "AI_FILTER", "table_name": "DB.SCHEMA.SUPPORT_DOCS", "column_name": "CONTENT", "instruction": "Does this text mention a warranty?"}` |
| "Extract the delivery days from each doc" | `{"function_name": "AI_EXTRACT", "table_name": "DB.SCHEMA.SUPPORT_DOCS", "column_name": "CONTENT", "fields": "{\"days\": \"How many days are mentioned first?\"}", "row_limit": 5}` |
| "Translate 'ma commande est en retard'" | `{"function_name": "AI_TRANSLATE", "text": "ma commande est en retard", "source_language": "fr", "target_language": "en"}` |
| "Summarize what customers complain about" | `{"function_name": "AI_SUMMARIZE_AGG", "table_name": "DB.SCHEMA.REVIEWS", "column_name": "REVIEW_TEXT"}` |

## Error Handling

- **`error` in the result:** it names the missing or invalid input (unsupported function,
  missing `categories`, `fields` or `instruction`). Fix it and call once more.
- **Object does not exist or not authorized:** the table or column is wrong, or the role can't
  read it. Confirm the name with `snowflake-discover`; if it exists, tell the user to ask their
  Snowflake admin for `SELECT` on it.
- **Cortex not available:** the role lacks `SNOWFLAKE.CORTEX_USER` or the function isn't
  available in the account's region. Report the error and suggest the admin check both.
- **Timeout:** lower `row_limit` and call again.
