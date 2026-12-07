---
name: snowflake-search
description: Finds and quotes answers from unstructured content indexed in Snowflake, such as policies, FAQs, contracts, transcripts and knowledge bases, by calling the cortex_search tool, a Snowflake Cortex Search service. Use when the user asks "what is our return policy", "find documentation about discounts", "what does the contract say about renewals", "how do I escalate a complaint", or wants a statement cited with its source document. Don't use for numbers, counts or rankings from business data (use snowflake-ask), questions that combine documents with data (use snowflake-ask, whose agent can search too), running AI Functions over text columns (use snowflake-ai-functions), or creating and updating records (use snowflake-take-action).
---

# Snowflake Search

Answer questions from documents indexed in a Snowflake Cortex Search service. Ground every
statement in a returned result and name its source.

## Available MCP Tools

| Tool Name | Mode | Purpose & Required Inputs |
| :--- | :--- | :--- |
| `cortex_search` | Read (`readOnlyHint: true`), optional | Semantic search over the customer's Cortex Search service. Inputs: `query` (required, text), `columns` (optional array of columns to return), `limit` (optional, 1-10). The tool description says which documents are indexed. |

If `cortex_search` is not listed, the account has no direct search tool. Ask the question
through `snowflake-ask` instead; the Cortex Agent may have search services attached.

## Standard Execution Workflow

1. **Intent Check**
   - Confirm the user wants content from documents, not a number from data.
   - If the question mixes both (for example "which region dropped and what discount
     applies"), use `snowflake-ask`.

2. **Learn the Columns (first call in a conversation)**
   - The returned columns differ by service. Make the first call without `columns`, or with
     `limit: 1`, and note which columns hold the title, source name and text.
   - Reuse those column names for the rest of the conversation.

3. **Execute Scoped Search**
   - Build a short, keyword-rich `query` from the user's words.
     - Example: "How long does standard shipping take?" becomes
       `query: "standard shipping delivery time"`.
   - Use `limit: 3` by default.
   - Use one call per distinct topic. If the user asks about two topics, make two calls.

4. **Validate Relevance**
   - Keep only passages that actually answer the question.
   - If no result answers it, say the documents don't cover it. Do not fill the gap from
     general knowledge.
   - If two documents conflict, show both and name each source.

5. **Present the Answer**
   - Answer in one to three sentences using the document's own figures (days, percentages,
     tiers).
   - End with the source, for example: "Source: Shipping FAQ (shipping_faq.pdf)."
   - If the document says to take an action (open a ticket, escalate), offer to do it with
     `snowflake-take-action`. Do not do it unless the user asks.

## Examples

| User asks | Search query |
| :--- | :--- |
| "What is our return policy for damaged items?" | `damaged item return refund` |
| "Find documentation about bulk order discounts" | `bulk order discount tiers` |
| "What warranty applies to parts from supplier contracts?" | `supplier contract parts warranty` |
| "How do I escalate a late delivery complaint?" | `escalate late delivery complaint` |

## Error Handling

- **Permission error:** none of the user's roles has `USAGE` on the search service. Tell the
  user to ask their Snowflake admin for access through one of their roles.
- **Empty results:** retry once with broader keywords (drop qualifiers such as region or
  tier), then report that nothing matched.
- **Tool not found:** use `snowflake-ask` as described above, or ask the user to reconnect the
  Snowflake plugin.
