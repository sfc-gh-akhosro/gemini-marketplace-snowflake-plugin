---
name: snowflake-take-action
description: Creates and updates business records in Snowflake by calling the write tools the customer exposes on their Snowflake MCP server, which are validated stored procedures, for example create_ticket and update_ticket. Use when the user asks to "log a support ticket", "open a high-priority ticket for customer #5678", "mark ticket T-1001 as resolved", "escalate this case", "update the status", "create a record for this", or act on an insight. Don't use for questions about data (use snowflake-ask), finding what exists or running SQL (use snowflake-discover), AI Functions on text (use snowflake-ai-functions), or document lookups (use snowflake-search).
---

# Snowflake Take Action

Create and update records in Snowflake with the write tools on the MCP server. These are
write actions: confirm the inputs, call the tool once, then report exactly what changed.

## Available MCP Tools

Write tools are defined by each customer, so names and inputs differ between accounts. In the
tool list, they are the tools with `readOnlyHint: false` other than `execute_sql`. Each tool's
description and input schema say what it changes and which values it accepts. Read them
before calling.

The Snowflake demo exposes these two:

| Tool Name | Mode | Purpose & Required Inputs |
| :--- | :--- | :--- |
| `create_ticket` | Write (`readOnlyHint: false`) | Creates a support ticket with status `OPEN`. Required: `customer_key` (number), `category`, `description`. Optional: `priority` (default `medium`). Returns the new `ticket_id`. |
| `update_ticket` | Write (`readOnlyHint: false`, idempotent) | Changes the status of an existing ticket. Required: `ticket_id`, `status`. Optional: `reason`. Returns `previous_status` and `status`. |

Always prefer a write tool over `INSERT` or `UPDATE` through `execute_sql`, because the
procedures validate the input.

## Standard Execution Workflow

1. **Pick the Tool and Resolve IDs**
   - Match the request to a write tool by its description. If none fits, say so; don't fall
     back to SQL without the user's explicit request and confirmation.
   - Extract IDs (customer, ticket, order) from the user's request. Never guess an ID. If you
     need one, look it up first with `snowflake-ask` or `snowflake-discover`.

2. **Preflight Validation**
   - Map the user's words to the allowed values in the input schema descriptions, for
     example "urgent" to `high`, "fixed" to `RESOLVED`, "send it back" to `return`.
   - If a required field is missing or ambiguous, ask the user one question before calling.
   - If the request is clear and complete, proceed. Gemini shows its own approval prompt for
     write tools. For a tool marked `destructiveHint: true`, restate what will change and get
     an explicit yes.

3. **Execute Once**
   - Call the tool exactly once with the validated arguments.
   - Do not retry automatically after an error unless the tool is marked `idempotentHint:
     true`. A retry of a create could make a duplicate.

4. **Report What Changed**
   - On success, confirm in one sentence from the returned values, for example "Created
     ticket T-1006 for customer 1234 (damaged_item, medium priority, OPEN)." or "Ticket
     T-1001 changed from OPEN to RESOLVED."
   - On failure, the result has an `error` field. Show it and ask how to correct the input.

## Examples (demo tools)

| User asks | Tool | Arguments |
| :--- | :--- | :--- |
| "Log a ticket for customer #1234: order arrived damaged" | `create_ticket` | `{"customer_key": 1234, "category": "damaged_item", "description": "Order arrived damaged"}` |
| "Open a high-priority ticket for customer #5678 about a late delivery" | `create_ticket` | `{"customer_key": 5678, "category": "late_delivery", "priority": "high", "description": "Late delivery"}` |
| "Escalate ticket T-1002 to tier 2" | `update_ticket` | `{"ticket_id": "T-1002", "status": "ESCALATED"}` |
| "Close ticket T-1005 as a duplicate" | `update_ticket` | `{"ticket_id": "T-1005", "status": "CLOSED", "reason": "duplicate"}` |

## Error Handling

- **Permission error:** none of the user's roles has `USAGE` on the procedure, or the account's
  agent guardrail doesn't allow it. Report the error as returned and tell the user to ask their
  Snowflake admin. Don't fall back to SQL to get around it.
- **Invalid value error:** the error lists the allowed values. Map the user's intent to one of
  them, or ask the user which they meant.
- **Not found error:** confirm the ID with the user.
- **No write tools listed:** the customer hasn't exposed any. Say that this action isn't
  available through the plugin.
