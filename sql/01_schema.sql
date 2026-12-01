-- =====================================================================
-- SIA Mainline BI project | 01_schema.sql
-- Star schema. Dialect: SQLite 3.35+ (window functions, CTEs, math functions).
-- Notes for porting: PostgreSQL / MySQL 8 accept the same SQL except LN() (use LN in
-- both) and the printf() formatting helper used only in 04_business_questions.sql.
-- Conventions: percentages (PLF, BELF, regional LF) are stored as decimals (0.861 = 86.1%).
-- Units: ASK/RPK million seat-km / passenger-km, PAX thousand, yield/unit cost cents.
-- Missing published values are stored as NULL, never as 0.
-- =====================================================================
PRAGMA foreign_keys = ON;

DROP VIEW  IF EXISTS v_dq_summary;
DROP TABLE IF EXISTS dq_checks;
DROP TABLE IF EXISTS scenario_params;
DROP TABLE IF EXISTS source_recon;
DROP TABLE IF EXISTS sensitivity_inputs;
DROP TABLE IF EXISTS priority_weights;
DROP TABLE IF EXISTS priority_issues;
DROP TABLE IF EXISTS fact_region_lf;
DROP TABLE IF EXISTS fact_monthly;
DROP TABLE IF EXISTS fact_annual_metrics;
DROP TABLE IF EXISTS dim_region;
DROP TABLE IF EXISTS dim_month;
DROP TABLE IF EXISTS dim_metric;
DROP TABLE IF EXISTS dim_period;

-- ---------------- dimensions ----------------
CREATE TABLE dim_period (
    period_key     TEXT PRIMARY KEY,          -- 'FY2024/25', '1H FY26/27', 'Q1 FY25/26' ...
    period_label   TEXT NOT NULL,
    period_type    TEXT NOT NULL,             -- 'FY (12M)' | 'Half' | 'Quarter'
    fiscal_year    TEXT NOT NULL,
    half           TEXT,
    quarter        TEXT,
    sort_order     INTEGER NOT NULL,
    comparable_key TEXT REFERENCES dim_period(period_key),  -- prior-year comparable period
    is_latest      INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE dim_metric (
    metric_key       TEXT PRIMARY KEY,        -- PAX RPK ASK PLF YIELD RASK UC UCXF BELF
    metric_label     TEXT NOT NULL,
    category         TEXT NOT NULL,
    unit             TEXT NOT NULL,
    is_percent       INTEGER NOT NULL,
    better_direction TEXT NOT NULL,           -- 'Higher' | 'Lower'
    format_string    TEXT
);

CREATE TABLE dim_month (
    month_start  TEXT PRIMARY KEY,            -- ISO date of first day, e.g. '2026-04-01'
    cal_year     INTEGER NOT NULL,
    cal_month    INTEGER NOT NULL,
    month_label  TEXT NOT NULL,               -- 'Apr-2026'
    fiscal_year  TEXT NOT NULL,               -- 'FY2026/27' (SIA FY = 1 Apr - 31 Mar)
    fy_month_no  INTEGER NOT NULL             -- Apr = 1 ... Mar = 12
);

CREATE TABLE dim_region (
    region_key   TEXT PRIMARY KEY,
    region_name  TEXT NOT NULL,
    region_short TEXT NOT NULL,
    sort_order   INTEGER NOT NULL
);

-- ---------------- facts ----------------
CREATE TABLE fact_annual_metrics (            -- published period metrics (FY / half / quarter)
    metric_key TEXT NOT NULL REFERENCES dim_metric(metric_key),
    period_key TEXT NOT NULL REFERENCES dim_period(period_key),
    value      REAL,
    PRIMARY KEY (metric_key, period_key)
);

CREATE TABLE fact_monthly (                   -- monthly SIA mainline traffic (from monthly PDFs)
    month_start TEXT NOT NULL REFERENCES dim_month(month_start),
    basis       TEXT NOT NULL CHECK (basis IN ('current', 'prior_year_col')),
    metric_key  TEXT NOT NULL REFERENCES dim_metric(metric_key),  -- ASK RPK PAX PLF
    value       REAL,
    reported_change REAL,                     -- change printed in the release (% or pts)
    change_unit TEXT,
    source_file TEXT NOT NULL,
    PRIMARY KEY (month_start, basis, metric_key)
);

CREATE TABLE fact_region_lf (                 -- monthly passenger load factor by route region
    month_start TEXT NOT NULL REFERENCES dim_month(month_start),
    basis       TEXT NOT NULL CHECK (basis IN ('current', 'prior_year_col')),
    region_key  TEXT NOT NULL REFERENCES dim_region(region_key),
    lf          REAL,
    reported_change_pp REAL,
    source_file TEXT NOT NULL,
    PRIMARY KEY (month_start, basis, region_key)
);

-- ---------------- analyst tables ----------------
CREATE TABLE priority_issues (                -- scores are analyst judgements (1-5)
    issue_key        TEXT PRIMARY KEY,
    business_issue   TEXT NOT NULL,
    impact           INTEGER NOT NULL,
    controllability  INTEGER NOT NULL,
    data_confidence  INTEGER NOT NULL,
    feasibility      INTEGER NOT NULL,
    key_evidence     TEXT
);

CREATE TABLE priority_weights (
    weight_name  TEXT PRIMARY KEY,
    weight_value REAL NOT NULL
);

CREATE TABLE sensitivity_inputs (             -- published inputs and the workbook's what-if results
    item  TEXT PRIMARY KEY,
    value REAL,
    unit  TEXT,
    logic TEXT
);

CREATE TABLE source_recon (                   -- Scoot / Group figures: reconciliation ONLY
    item        TEXT PRIMARY KEY,
    unit        TEXT,
    h1_fy2526   REAL,
    h1_fy2627   REAL
);

CREATE TABLE scenario_params (                -- one row; edit and re-query v_scenario
    id            INTEGER PRIMARY KEY CHECK (id = 1),
    lf_shock_pp   REAL NOT NULL DEFAULT 0,    -- percentage points, e.g. 1.0
    yield_shock_pct REAL NOT NULL DEFAULT 0,  -- percent, e.g. 2.0
    uc_shock_pct  REAL NOT NULL DEFAULT 0     -- percent, e.g. -1.0
);
INSERT INTO scenario_params (id) VALUES (1);

CREATE TABLE dq_checks (
    check_id   INTEGER PRIMARY KEY,
    check_name TEXT NOT NULL,
    result     REAL,
    threshold  REAL,
    status     TEXT NOT NULL CHECK (status IN ('PASS', 'FAIL', 'INFO')),
    comment    TEXT
);
