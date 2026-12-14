-- =============================================================================
-- Demo eval content: GEMINI_DEMO.SALES_OPS, where metadata changes the answer.
-- Look-alike tables, business terms that live only in comments and semantic
-- view synonyms, and column descriptions (units, status codes, deprecation).
-- Built from GEMINI_DEMO.TPCH, so run demo/tpch-content.sql first.
-- Run as ACCOUNTADMIN. Safe to re-run. Golden answers: see the end of file.
-- =============================================================================

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE GEMINI_WH;

CREATE SCHEMA IF NOT EXISTS GEMINI_DEMO.SALES_OPS
  COMMENT = 'Sales operations reporting. ORDERS_CURRENT is the order table of record.';
USE SCHEMA GEMINI_DEMO.SALES_OPS;

CREATE TAG IF NOT EXISTS DATA_QUALITY ALLOWED_VALUES 'certified', 'deprecated'
  COMMENT = 'certified = use for reporting; deprecated = do not use, see column comment';

-- -----------------------------------------------------------------------------
-- 1. Look-alike order tables: same columns, only comments and tags differ
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE ORDERS_CURRENT (
  O_ORDERKEY     NUMBER  COMMENT 'Order identifier',
  O_CUSTKEY      NUMBER  COMMENT 'Customer identifier (CUSTOMER_ACCOUNTS.CUST_ID)',
  O_ORDERDATE    DATE    COMMENT 'Date the order was placed',
  O_TOTALPRICE   NUMBER(12,2) COMMENT 'Total order value in USD, including tax',
  ORDER_STATE_CD NUMBER  COMMENT 'Order state: 1 = booked, 3 = cancelled. Exclude cancelled (3) from revenue and order counts.'
) COMMENT = 'Authoritative order table of record. Use for all order and revenue reporting.'
AS SELECT O_ORDERKEY, O_CUSTKEY, O_ORDERDATE, O_TOTALPRICE,
          IFF(MOD(O_ORDERKEY, 50) = 0, 3, 1)
   FROM GEMINI_DEMO.TPCH.ORDERS;

CREATE OR REPLACE TABLE ORDERS_ARCHIVE
  COMMENT = 'Frozen snapshot taken 1996-12-31. Do not use for reporting: it has no orders after 1996.'
AS SELECT * FROM ORDERS_CURRENT WHERE O_ORDERDATE <= '1996-12-31';

CREATE OR REPLACE TABLE ORDERS_STAGING
  COMMENT = 'Unvalidated nightly load. Contains duplicate orders. Not for analysis.'
AS SELECT * FROM ORDERS_CURRENT
   UNION ALL
   SELECT * FROM ORDERS_CURRENT WHERE MOD(O_ORDERKEY, 20) = 1;

ALTER TABLE ORDERS_CURRENT SET TAG DATA_QUALITY = 'certified';
ALTER TABLE ORDERS_ARCHIVE SET TAG DATA_QUALITY = 'deprecated';
ALTER TABLE ORDERS_STAGING SET TAG DATA_QUALITY = 'deprecated';

-- -----------------------------------------------------------------------------
-- 2. Business terms that live only in metadata
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE CUSTOMER_ACCOUNTS (
  CUST_ID       NUMBER  COMMENT 'Customer identifier',
  ACCT_NAME     VARCHAR COMMENT 'Customer account name',
  REGION_NM     VARCHAR COMMENT 'Customer region: AFRICA, AMERICA, ASIA, EUROPE, MIDDLE EAST',
  AMT_1         NUMBER(12,2) COMMENT 'Account balance in USD',
  FLAG_A        BOOLEAN COMMENT 'Key account flag: TRUE when the account balance is above 9,000 USD',
  LAST_ORDER_DT DATE    COMMENT 'Date of the most recent non-cancelled order. An active customer has LAST_ORDER_DT on or after 1997-08-02 (the last 12 months of data).'
) COMMENT = 'One row per customer account. Key account = FLAG_A. Active customer = LAST_ORDER_DT on or after 1997-08-02.'
AS SELECT c.C_CUSTKEY, c.C_NAME, r.R_NAME, c.C_ACCTBAL, c.C_ACCTBAL > 9000, lo.last_dt
   FROM GEMINI_DEMO.TPCH.CUSTOMER c
   JOIN GEMINI_DEMO.TPCH.NATION n ON n.N_NATIONKEY = c.C_NATIONKEY
   JOIN GEMINI_DEMO.TPCH.REGION r ON r.R_REGIONKEY = n.N_REGIONKEY
   LEFT JOIN (SELECT O_CUSTKEY, MAX(O_ORDERDATE) last_dt FROM ORDERS_CURRENT
              WHERE ORDER_STATE_CD <> 3 GROUP BY O_CUSTKEY) lo ON lo.O_CUSTKEY = c.C_CUSTKEY;

CREATE OR REPLACE TABLE NET_SALES_LINES (
  ORDER_KEY  NUMBER  COMMENT 'Order identifier',
  ORDER_DATE DATE    COMMENT 'Date the order was placed',
  CUST_ID    NUMBER  COMMENT 'Customer identifier',
  REGION_NM  VARCHAR COMMENT 'Customer region',
  NET_AMOUNT NUMBER(14,4) COMMENT 'Net revenue of the line in USD: extended price after discount, before tax'
) COMMENT = 'One row per order line of non-cancelled orders. Net revenue = sum of NET_AMOUNT.'
AS SELECT o.O_ORDERKEY, o.O_ORDERDATE, o.O_CUSTKEY, a.REGION_NM,
          l.L_EXTENDEDPRICE * (1 - l.L_DISCOUNT)
   FROM GEMINI_DEMO.TPCH.LINEITEM l
   JOIN ORDERS_CURRENT o ON o.O_ORDERKEY = l.L_ORDERKEY AND o.ORDER_STATE_CD <> 3
   JOIN CUSTOMER_ACCOUNTS a ON a.CUST_ID = o.O_CUSTKEY;

CREATE OR REPLACE SEMANTIC VIEW SALES_OPS_SV
  TABLES (
    lines    AS GEMINI_DEMO.SALES_OPS.NET_SALES_LINES COMMENT = 'Order lines of non-cancelled orders',
    accounts AS GEMINI_DEMO.SALES_OPS.CUSTOMER_ACCOUNTS PRIMARY KEY (CUST_ID) COMMENT = 'Customer accounts'
  )
  RELATIONSHIPS (
    lines_to_accounts AS lines (CUST_ID) REFERENCES accounts
  )
  FACTS (
    lines.net_amount      AS NET_AMOUNT COMMENT = 'Net line revenue in USD (after discount, before tax)',
    accounts.is_active    AS IFF(LAST_ORDER_DT >= '1997-08-02', 1, 0) COMMENT = '1 if the customer ordered on or after 1997-08-02',
    accounts.is_key       AS IFF(FLAG_A, 1, 0) COMMENT = '1 if the account balance is above 9,000 USD'
  )
  DIMENSIONS (
    lines.order_date      AS ORDER_DATE       COMMENT = 'Date the order was placed',
    lines.order_year      AS YEAR(ORDER_DATE) COMMENT = 'Year the order was placed',
    accounts.region_name  AS REGION_NM        COMMENT = 'Customer region: AFRICA, AMERICA, ASIA, EUROPE, MIDDLE EAST'
  )
  METRICS (
    lines.net_revenue AS SUM(lines.net_amount)
      WITH SYNONYMS = ('net sales', 'net revenue')
      COMMENT = 'Net revenue: sum of line extended price after discount, excluding tax and cancelled orders',
    accounts.active_customer_count AS SUM(accounts.is_active)
      WITH SYNONYMS = ('active customers')
      COMMENT = 'Customers with a non-cancelled order on or after 1997-08-02',
    accounts.key_account_count AS SUM(accounts.is_key)
      WITH SYNONYMS = ('key accounts')
      COMMENT = 'Accounts with balance above 9,000 USD'
  )
  COMMENT = 'Sales operations: net revenue, active customers and key accounts';

-- -----------------------------------------------------------------------------
-- 3. Descriptions that change the answer: units and a deprecated column
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE REVENUE_SUMMARY (
  YEAR        NUMBER  COMMENT 'Order year',
  REGION_NM   VARCHAR COMMENT 'Customer region',
  REVENUE_K   NUMBER(14,1) COMMENT 'Net revenue in THOUSANDS of USD (multiply by 1,000 for dollars)',
  REVENUE_OLD NUMBER(16,2) COMMENT 'Deprecated: gross order value including tax and cancelled orders. Use REVENUE_K.'
) COMMENT = 'Yearly net revenue by region. Revenue is in thousands of USD.'
AS SELECT n.y, n.region, n.net_k, g.gross
   FROM (SELECT YEAR(ORDER_DATE) y, REGION_NM region, ROUND(SUM(NET_AMOUNT) / 1000, 1) net_k
         FROM NET_SALES_LINES GROUP BY 1, 2) n
   JOIN (SELECT YEAR(o.O_ORDERDATE) y, a.REGION_NM region, SUM(o.O_TOTALPRICE) gross
         FROM ORDERS_CURRENT o JOIN CUSTOMER_ACCOUNTS a ON a.CUST_ID = o.O_CUSTKEY
         GROUP BY 1, 2) g ON g.y = n.y AND g.region = n.region;

ALTER TABLE REVENUE_SUMMARY MODIFY COLUMN REVENUE_OLD SET TAG DATA_QUALITY = 'deprecated';
ALTER TABLE REVENUE_SUMMARY MODIFY COLUMN REVENUE_K   SET TAG DATA_QUALITY = 'certified';

-- -----------------------------------------------------------------------------
-- 4. Access: demo users can query; Knowledge Catalog sync can read metadata
-- -----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA GEMINI_DEMO.SALES_OPS TO ROLE DEMO_MARKETING_ENGINEER;
GRANT SELECT ON ALL TABLES IN SCHEMA GEMINI_DEMO.SALES_OPS TO ROLE DEMO_MARKETING_ENGINEER;
GRANT SELECT ON SEMANTIC VIEW SALES_OPS_SV TO ROLE DEMO_MARKETING_ENGINEER;

-- KC_METADATA_ROLE: metadata only (REFERENCES), no row reads. Created by the
-- Horizon sync setup; skip this block on accounts without it.
GRANT USAGE ON SCHEMA GEMINI_DEMO.SALES_OPS TO ROLE KC_METADATA_ROLE;
GRANT REFERENCES ON ALL TABLES IN SCHEMA GEMINI_DEMO.SALES_OPS TO ROLE KC_METADATA_ROLE;
GRANT REFERENCES ON SEMANTIC VIEW SALES_OPS_SV TO ROLE KC_METADATA_ROLE;
