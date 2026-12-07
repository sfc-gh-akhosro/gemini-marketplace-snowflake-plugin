---
name: snowflake-query-data
description: Answers questions about Snowflake TPC-H data. Calls the tpch_sales_analyst tool (a Cortex Agent over the TPCH_SALES_SV semantic view) for natural-language sales questions on orders, revenue, customers, segments, nations, regions, status and priority, and the execute_sql tool to run SQL the user provides, run SHOW or DESCRIBE, or query tables the semantic view lacks (suppliers, parts, line items). Use when the user asks to "count orders", "show revenue by region", "top customers by spend", "run this SQL", "what tables are there", or "describe the orders table". Don't use for policy or documentation questions (use snowflake-search-documents), questions that combine data with policy (use snowflake-ask-agent), or creating and updating support tickets (use snowflake-manage-records).
---

# Snowflake Query Data

Answer data questions about the TPC-H dataset in Snowflake. Every answer must come from
the `tpch_sales_analyst` or `execute_sql` tool. Never estimate or invent numbers.

## Available MCP Tools

| Tool Name | Mode | Purpose & Required Inputs |
| :--- | :--- | :--- |
| `tpch_sales_analyst` | Read (`readOnlyHint: true`) | Cortex Agent `GEMINI_DEMO.TPCH.TPCH_SALES_AGENT`. Turns a natural-language question into SQL over the `GEMINI_DEMO.TPCH.TPCH_SALES_SV` semantic view, runs it, and returns the answer with its data. Input: `text` (the question). For a follow-up, also pass `thread_id` and `parent_message_id` from the previous result. |
| `execute_sql` | Runs with the user's role (`SYSTEM_EXECUTE_SQL`, not read-only) | Runs one SQL statement on warehouse `GEMINI_WH` and returns the result set. Input: `sql`. What it can do is set by the user's Snowflake role. |

## Choosing a Tool

| Situation | Tool |
| :--- | :--- |
| Natural-language question about the concepts in the table below | `tpch_sales_analyst` |
| The user gives SQL, or asks to see or run a specific query | `execute_sql` |
| Metadata: list tables, describe columns, show objects | `execute_sql` with `SHOW` or `DESCRIBE` |
| Suppliers, parts, part suppliers, or line items (not in the semantic view) | `execute_sql` against `GEMINI_DEMO.TPCH.SUPPLIER`, `PART`, `PARTSUPP`, `LINEITEM` |
| Creating or updating support tickets | Neither. Use `snowflake-manage-records`, whose procedures validate input |

When writing SQL yourself, use fully qualified names (`GEMINI_DEMO.TPCH.<table>`) and add
`LIMIT` to row-level queries.

## What the Data Covers

The semantic view joins four tables: orders, customer, nation, region.

| Concept | Meaning |
| :--- | :--- |
| Total revenue | Sum of order total price, in USD |
| Order count | Number of orders |
| Average order value | Average order total price |
| Customer count | Number of customers |
| Order date / year | When the order was placed (data spans 1992-01-01 to 1998-08-02) |
| Order status | `O` = open, `F` = fulfilled, `P` = partially shipped |
| Order priority | `1-URGENT`, `2-HIGH`, `3-MEDIUM`, `4-NOT SPECIFIED`, `5-LOW` |
| Market segment | `AUTOMOBILE`, `BUILDING`, `FURNITURE`, `HOUSEHOLD`, `MACHINERY` |
| Region | `AFRICA`, `AMERICA`, `ASIA`, `EUROPE`, `MIDDLE EAST` |
| Nation | 25 nations, each in one region |
| Customer | Customer number (for example `1234`) and name (for example `Customer#000001234`) |

The view does not cover suppliers, parts, line items, or support tickets. Those tables can be
queried with `execute_sql`.

## Standard Execution Workflow

1. **Prerequisite & Scope Check**
   - Pick the tool with the table in "Choosing a Tool".
   - If it also asks about policy (returns, shipping, discounts, warranty, escalation), switch
     to `snowflake-ask-agent`.
   - If the SQL would change data or objects (`INSERT`, `UPDATE`, `DELETE`, `CREATE`, `DROP`,
     `ALTER`, `GRANT`), restate what it will do and get the user's confirmation first.

2. **Execute the Query**
   - Call the chosen tool once.
   - For `execute_sql`, run the user's SQL as given. Do not retry a statement that changes data
     after an error, because it may have partly applied.
   - For `tpch_sales_analyst`, pass the user's question as `text`.
   - Rewrite the question only to make it explicit:
     - Resolve relative years against the data range. "Last year in the data" means 1998,
       which is partial and ends in August.
     - Spell out codes. "Open orders" means order status `O`; "urgent" means priority `1-URGENT`.
     - Keep rankings bounded. Ask for the top 5 or top 10 instead of every row.
   - Do not split one question into many calls unless the first answer is missing a piece the
     user asked for.

3. **Validate the Result**
   - Check that the answer covers what the user asked (year, segment, region, status). The
     result also includes the SQL that was run; use it to confirm filters if the answer looks off.
   - If the tool returns a clarification request, or clearly answers a different question, ask
     the user one short clarifying question. Do not retry blindly.
   - If the result is empty, say so and suggest the nearest valid filter (for example, a year
     inside 1992-1998).

4. **Present the Answer**
   - Lead with the number or ranking in one sentence.
   - Format currency with a `$` sign and thousands separators. Use billions (B) or millions (M)
     for large totals, and give the exact value when the user asks for one number.
   - For rankings, use a short list or a small table.
   - Mention the 1998 partial-year caveat whenever 1998 appears in a trend.
   - Offer the SQL that was run if the user wants to see how the number was computed.

## Examples

| User asks | Call | Answer shape |
| :--- | :--- | :--- |
| "How many orders are in the dataset?" | `tpch_sales_analyst` with that question | "There are 1,500,000 orders." |
| "Which market segment generates the most revenue?" | `tpch_sales_analyst` | Segment name plus revenue, with the runner-up |
| "Show revenue by region for 1997, highest first" | `tpch_sales_analyst` | 5 regions in descending order |
| "Top 5 customers by total spend" | `tpch_sales_analyst` | 5 customer names with spend |
| "Run: SELECT r_name, COUNT(*) FROM GEMINI_DEMO.TPCH.REGION GROUP BY 1" | `execute_sql` with that SQL | The result as a small table |
| "What tables are in the TPCH schema?" | `execute_sql` with `SHOW TABLES IN SCHEMA GEMINI_DEMO.TPCH` | List of table names |
| "Which 5 suppliers have the highest account balance?" | `execute_sql` on `GEMINI_DEMO.TPCH.SUPPLIER` | 5 suppliers with balances |

## Error Handling

- **Permission or authorization error:** the user's Snowflake role lacks access to the agent,
  semantic view, or the objects in the SQL. Report the error as returned and tell the user to
  ask their Snowflake admin for the needed privilege.
- **SQL compilation error:** show the error, fix the SQL once if the cause is clear (for
  example a misspelled column), otherwise ask the user.
- **Timeout:** narrow the question (one year, one region, or the top 10) and call once more.
- **Tool not found:** the MCP connection is not active. Ask the user to reconnect the
  Snowflake plugin and sign in again.
