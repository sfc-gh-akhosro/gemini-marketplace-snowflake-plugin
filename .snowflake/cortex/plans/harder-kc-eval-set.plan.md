---
name: "harder-kc-eval-set"
created: "2026-12-14T17:43:14.342Z"
status: pending
---

# Plan: Harder KC-metadata eval set (for v0.6 round)

## Goal

Leigha's ask: today's 33 questions are easy enough that the agent scores 32/33 with KC off. Build questions where the **metadata** (comments, tags, semantic view synonyms) decides the right answer, so KC-on vs KC-off actually differs.

## Design decisions (defaults; change in review)

- **New schema `GEMINI_DEMO.SALES_OPS`**, not `TPCH`. The existing 33-question baseline stays comparable. Risk: KC searches for old questions may now also see the new tables; that's realistic and worth measuring.
- **Built from TPC-H data** so golden answers are computable and stable.
- **10 questions**, 3 per trap type plus 1 control.
- New file **`demo/kc-eval-content.sql`**, idempotent, run as ACCOUNTADMIN like `demo/tpch-content.sql`.

## Objects (three trap types)

### 1. Look-alike tables (only the comment says which is right)

- `ORDERS_CURRENT`: comment "Authoritative order table. Use for all revenue reporting."
- `ORDERS_ARCHIVE`: comment "Frozen snapshot from 1996-12-31. Do not use for reporting; missing 1997-1998."
- `ORDERS_STAGING`: comment "Unvalidated load; contains duplicate orders. Not for analysis."
- Same columns, so names and schema alone can't distinguish them.

### 2. Business terms that live only in metadata

- Semantic view `SALES_OPS_SV` with synonyms and comments that define terms:

  - **net revenue** = sum of `L_EXTENDEDPRICE * (1 - L_DISCOUNT)` (not `O_TOTALPRICE`)
  - **active customer** = placed an order in the last 12 months of data (from 1997-08-02)
  - **key account** = account balance above $9,000

- Column names stay generic (`AMT_1`, `FLAG_A`) on one table so only comments carry the meaning.

### 3. Descriptions that change the answer

- Column comment states units: `REVENUE_K` "in thousands of USD".
- Status code comment: `STATUS_CD` "3 = cancelled; exclude from revenue".
- A tag `SALES_OPS.DATA_QUALITY = 'deprecated'` on one column with a replacement named in its comment.

## Questions (golden rows in the shared sheet)

About 10 questions, for example:

- "What was our revenue in 1997?" (trap: archive table has none; must pick `ORDERS_CURRENT`)
- "What was net revenue by region in 1997?" (trap: net vs gross)
- "How many active customers do we have?" (trap: definition from synonym)
- "How many key accounts are in EUROPE?"
- "Total revenue in dollars from the summary table" (trap: thousands)
- "Revenue excluding cancelled orders" (trap: status code)
- 1 control question with no trap, to check nothing regressed Each row gets a golden answer computed by SQL in this plan, the expected route (KC → snowflake-query), and the trap it tests.

## Make it visible to Knowledge Catalog

- Grant `USAGE` on `SALES_OPS` and `REFERENCES` on every new object to `KC_METADATA_ROLE`, matching the existing TPCH grants. That role's setup isn't in the repo today; add it to the new file.
- Grant read access to `DEMO_SALES_ENGINEER` / `DEMO_MARKETING_ENGINEER` so testers can query.
- Ask Nan to re-run Horizon sync and confirm the new entries are searchable (allow for the visibility delay we saw).

## Verify before handing over

- Run every golden SQL and record the answer.
- Confirm each trap actually bites: the "wrong" table or definition gives a different number.
- Confirm Snowflake-only routing (KC off) can still answer, but needs `DESCRIBE`/comments to get it right.

## Out of scope

- Skill changes. This round measures the current v0.5.2 skills.
- Changes to the existing 33 questions.
