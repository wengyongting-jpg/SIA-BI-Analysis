-- =====================================================================
-- 02_kpi_views.sql | SQL replacement for the DAX measure set (bbi_v3_measures_optimized.dax)
-- Each view states which DAX measures it replaces. Run after 01_schema.sql + data load.
-- =====================================================================
DROP VIEW IF EXISTS v_region_summary;
DROP VIEW IF EXISTS v_region_lf;
DROP VIEW IF EXISTS v_monthly_ytd;
DROP VIEW IF EXISTS v_monthly_kpi;
DROP VIEW IF EXISTS v_monthly;
DROP VIEW IF EXISTS v_period_kpi;
DROP VIEW IF EXISTS v_period_pivot;

-- ---------------------------------------------------------------------
-- v_period_pivot: one row per period, one column per published metric.
-- Replaces: [Metric Value] + the per-metric measures PAX, RPK, ASK, YIELD, UC, UCXF,
--           PLF Pub, BELF, RASK Pub (CALCULATE(... MetricKey = "X")).
-- ---------------------------------------------------------------------
CREATE VIEW v_period_pivot AS
SELECT
    f.period_key,
    p.comparable_key,
    p.sort_order,
    MAX(CASE WHEN f.metric_key = 'PAX'   THEN f.value END) AS pax,
    MAX(CASE WHEN f.metric_key = 'RPK'   THEN f.value END) AS rpk,
    MAX(CASE WHEN f.metric_key = 'ASK'   THEN f.value END) AS ask,
    MAX(CASE WHEN f.metric_key = 'PLF'   THEN f.value END) AS plf_pub,
    MAX(CASE WHEN f.metric_key = 'YIELD' THEN f.value END) AS yield_c,      -- cents per pkm
    MAX(CASE WHEN f.metric_key = 'RASK'  THEN f.value END) AS rask_pub,     -- NULL where not published (Q1)
    MAX(CASE WHEN f.metric_key = 'UC'    THEN f.value END) AS uc,           -- cents per ask
    MAX(CASE WHEN f.metric_key = 'UCXF'  THEN f.value END) AS ucxf,
    MAX(CASE WHEN f.metric_key = 'BELF'  THEN f.value END) AS belf
FROM fact_annual_metrics f
JOIN dim_period p USING (period_key)
GROUP BY f.period_key, p.comparable_key, p.sort_order;

-- ---------------------------------------------------------------------
-- v_period_kpi: current period vs its comparable (prior-year) period.
-- Replaces: *PY measures ([Metric Value PY] via ComparableKey), *Δ% growth measures,
--   PLF Calc, PLF Δ pp, BELF Δ pp, RASK Calc, Margin Spread(+Δ), UC Fuel(+Δ%),
--   Safety Gap pp (+PY, Δ), Demand-Capacity Gap pp, Revenue/Cost/Profit S$m,
--   Volume / Price / Cost Effect, Profit Change, Volume & Price Contribution %,
--   Bridge Value / RevBridge Value (the bridge steps are the *_effect columns).
-- Derived S$ values are NOT published: revenue = yield x RPK, cost = unit cost x ASK.
-- ---------------------------------------------------------------------
CREATE VIEW v_period_kpi AS
WITH x AS (
    SELECT
        c.period_key, c.sort_order, c.comparable_key,
        c.pax, c.rpk, c.ask, c.plf_pub, c.yield_c, c.rask_pub, c.uc, c.ucxf, c.belf,
        p.pax AS pax_py, p.rpk AS rpk_py, p.ask AS ask_py, p.plf_pub AS plf_pub_py,
        p.yield_c AS yield_py, p.uc AS uc_py, p.ucxf AS ucxf_py, p.belf AS belf_py,
        c.rpk / c.ask AS plf_calc,
        p.rpk / p.ask AS plf_calc_py
    FROM v_period_pivot c
    LEFT JOIN v_period_pivot p ON p.period_key = c.comparable_key
),
y AS (
    SELECT x.*,
        yield_c * plf_calc               AS rask_calc,
        yield_py * plf_calc_py           AS rask_calc_py,
        yield_c * rpk / 100.0            AS revenue_sgd_m,       -- derived
        yield_py * rpk_py / 100.0        AS revenue_py_sgd_m,
        uc * ask / 100.0                 AS cost_sgd_m,          -- derived
        uc_py * ask_py / 100.0           AS cost_py_sgd_m
    FROM x
)
SELECT
    period_key, comparable_key, sort_order,
    pax, rpk, ask, plf_pub, plf_calc, yield_c, rask_pub, rask_calc, uc, ucxf, belf,
    -- growth (decimal; NULL for base periods)
    pax / pax_py - 1                         AS pax_growth,
    rpk / rpk_py - 1                         AS rpk_growth,
    ask / ask_py - 1                         AS ask_growth,
    yield_c / yield_py - 1                   AS yield_growth,
    uc / uc_py - 1                           AS uc_growth,
    ucxf / ucxf_py - 1                       AS ucxf_growth,
    rask_calc / rask_calc_py - 1             AS rask_calc_growth,
    -- percentage-point changes
    (plf_pub - plf_pub_py) * 100             AS plf_delta_pp,
    (belf - belf_py) * 100                   AS belf_delta_pp,
    ((rpk / rpk_py - 1) - (ask / ask_py - 1)) * 100 AS demand_capacity_gap_pp,
    -- unit economics
    rask_calc - uc                           AS margin_spread_c,
    rask_calc_py - uc_py                     AS margin_spread_py_c,
    (rask_calc - uc) - (rask_calc_py - uc_py) AS margin_spread_delta_c,
    uc - ucxf                                AS uc_fuel_c,
    uc_py - ucxf_py                          AS uc_fuel_py_c,
    (uc - ucxf) / NULLIF(uc_py - ucxf_py, 0) - 1 AS uc_fuel_growth,
    (plf_pub - belf) * 100                   AS safety_gap_pp,
    (plf_pub_py - belf_py) * 100             AS safety_gap_py_pp,
    ((plf_pub - belf) - (plf_pub_py - belf_py)) * 100 AS safety_gap_delta_pp,
    -- derived S$ economics (illustrative; +/- S$50m rounding error)
    revenue_sgd_m, revenue_py_sgd_m,
    revenue_sgd_m / revenue_py_sgd_m - 1     AS revenue_growth,
    cost_sgd_m, cost_py_sgd_m,
    revenue_sgd_m - cost_sgd_m               AS margin_sgd_m,
    revenue_py_sgd_m - cost_py_sgd_m         AS margin_py_sgd_m,
    -- P&L bridge: prior margin -> volume -> price -> cost -> current margin
    (rpk - rpk_py) * yield_py / 100.0        AS volume_effect_sgd_m,
    (yield_c - yield_py) * rpk / 100.0       AS price_effect_sgd_m,
    -(cost_sgd_m - cost_py_sgd_m)            AS cost_effect_sgd_m,
    (rpk - rpk_py) * yield_py / 100.0
      + (yield_c - yield_py) * rpk / 100.0
      - (cost_sgd_m - cost_py_sgd_m)         AS margin_change_sgd_m,
    -- log decomposition of revenue growth into volume vs price (needs growth > -100%)
    CASE WHEN rpk / rpk_py > 0 AND revenue_sgd_m / revenue_py_sgd_m > 0
              AND revenue_sgd_m <> revenue_py_sgd_m
         THEN LN(rpk / rpk_py) / LN(revenue_sgd_m / revenue_py_sgd_m) END AS volume_contribution,
    CASE WHEN rpk / rpk_py > 0 AND revenue_sgd_m / revenue_py_sgd_m > 0
              AND revenue_sgd_m <> revenue_py_sgd_m
         THEN 1 - LN(rpk / rpk_py) / LN(revenue_sgd_m / revenue_py_sgd_m) END AS price_contribution
FROM y;

-- ---------------------------------------------------------------------
-- v_monthly: one row per month with ASK / RPK / PAX / PLF.
-- Value comes from the month's own release ('current'); if the month is only known as
-- the prior-year column of a later release (Apr 2024 - Mar 2025), that value is used.
-- ---------------------------------------------------------------------
CREATE VIEW v_monthly AS
SELECT
    m.month_start, d.month_label, d.fiscal_year, d.fy_month_no,
    MAX(CASE WHEN m.metric_key = 'ASK' THEN COALESCE(m.cur, m.pyc) END) AS ask,
    MAX(CASE WHEN m.metric_key = 'RPK' THEN COALESCE(m.cur, m.pyc) END) AS rpk,
    MAX(CASE WHEN m.metric_key = 'PAX' THEN COALESCE(m.cur, m.pyc) END) AS pax,
    MAX(CASE WHEN m.metric_key = 'PLF' THEN COALESCE(m.cur, m.pyc) END) AS plf_pub
FROM (
    SELECT month_start, metric_key,
           MAX(CASE WHEN basis = 'current'        THEN value END) AS cur,
           MAX(CASE WHEN basis = 'prior_year_col' THEN value END) AS pyc
    FROM fact_monthly
    GROUP BY month_start, metric_key
) m
JOIN dim_month d USING (month_start)
GROUP BY m.month_start, d.month_label, d.fiscal_year, d.fy_month_no;

-- ---------------------------------------------------------------------
-- v_monthly_kpi: month vs same month of the previous year.
-- Replaces: M ASK, M ASK PY, M RPK, M RPK PY, M PLF Pub (recalculated RPK/ASK, as the DAX
--           does), M RPK Growth, M ASK Growth, Demand-Capacity Gap M pp.
-- Unlike the old DAX (hard-coded YearKey 2026 vs 2025) this works for any month pair.
-- ---------------------------------------------------------------------
CREATE VIEW v_monthly_kpi AS
SELECT
    c.month_start, c.month_label, c.fiscal_year, c.fy_month_no,
    c.ask, c.rpk, c.pax, c.plf_pub,
    c.rpk / c.ask                      AS plf_calc,
    p.ask AS ask_py, p.rpk AS rpk_py, p.pax AS pax_py, p.plf_pub AS plf_pub_py,
    c.rpk / p.rpk - 1                  AS rpk_growth,
    c.ask / p.ask - 1                  AS ask_growth,
    c.pax / p.pax - 1                  AS pax_growth,
    (c.plf_pub - p.plf_pub) * 100      AS plf_delta_pp,
    ((c.rpk / p.rpk - 1) - (c.ask / p.ask - 1)) * 100 AS demand_capacity_gap_pp
FROM v_monthly c
JOIN v_monthly p ON p.month_start = date(c.month_start, '-1 year');

-- ---------------------------------------------------------------------
-- v_monthly_ytd: fiscal-year-to-date volumes and load factor (ratios are recomputed from
-- sums, never averaged) against the same months of the prior fiscal year.
-- ---------------------------------------------------------------------
CREATE VIEW v_monthly_ytd AS
SELECT
    month_start, month_label, fiscal_year, fy_month_no,
    SUM(ask) OVER w AS ytd_ask, SUM(rpk) OVER w AS ytd_rpk,
    SUM(ask_py) OVER w AS ytd_ask_py, SUM(rpk_py) OVER w AS ytd_rpk_py,
    SUM(rpk) OVER w / SUM(ask) OVER w          AS ytd_plf,
    SUM(rpk_py) OVER w / SUM(ask_py) OVER w    AS ytd_plf_py,
    SUM(rpk) OVER w / SUM(rpk_py) OVER w - 1   AS ytd_rpk_growth,
    SUM(ask) OVER w / SUM(ask_py) OVER w - 1   AS ytd_ask_growth
FROM v_monthly_kpi
WINDOW w AS (PARTITION BY fiscal_year ORDER BY month_start
             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW);

-- ---------------------------------------------------------------------
-- v_region_lf: region load factor by month vs same month last year.
-- Replaces: Region LF, Region LF PY, LF Δ pp.
-- ---------------------------------------------------------------------
CREATE VIEW v_region_lf AS
WITH r AS (
    SELECT month_start, region_key,
           COALESCE(MAX(CASE WHEN basis = 'current'        THEN lf END),
                    MAX(CASE WHEN basis = 'prior_year_col' THEN lf END)) AS lf
    FROM fact_region_lf
    GROUP BY month_start, region_key
)
SELECT
    c.month_start, d.month_label, d.fiscal_year, d.fy_month_no,
    c.region_key, g.sort_order AS region_sort,
    c.lf, p.lf AS lf_py,
    (c.lf - p.lf) * 100 AS lf_delta_pp
FROM r c
JOIN r p ON p.region_key = c.region_key AND p.month_start = date(c.month_start, '-1 year')
JOIN dim_month d ON d.month_start = c.month_start
JOIN dim_region g ON g.region_key = c.region_key;

-- ---------------------------------------------------------------------
-- v_region_summary: per fiscal year and region.
-- Replaces: Region Avg Δ pp, Worst Month Δ pp, Declining Months, Consecutive Decline Months.
-- "Consecutive" = length of the decline streak that ends at the latest month in the window.
-- Averages are simple means of monthly LF (no regional ASK/RPK weights are published).
-- ---------------------------------------------------------------------
CREATE VIEW v_region_summary AS
WITH t AS (
    SELECT *,
           SUM(CASE WHEN lf_delta_pp >= 0 THEN 1 ELSE 0 END)
               OVER (PARTITION BY fiscal_year, region_key ORDER BY month_start) AS nonneg_running
    FROM v_region_lf
),
fin AS (
    SELECT fiscal_year, region_key, MAX(nonneg_running) AS final_running
    FROM t GROUP BY fiscal_year, region_key
)
SELECT
    t.fiscal_year, t.region_key, MIN(t.region_sort) AS region_sort,
    COUNT(*)                                AS months_observed,
    AVG(t.lf)                               AS avg_lf,
    AVG(t.lf_py)                            AS avg_lf_py,
    (AVG(t.lf) - AVG(t.lf_py)) * 100        AS avg_delta_pp,
    MIN(t.lf_delta_pp)                      AS worst_month_delta_pp,
    SUM(CASE WHEN t.lf_delta_pp < 0 THEN 1 ELSE 0 END) AS declining_months,
    SUM(CASE WHEN t.lf_delta_pp < 0 AND t.nonneg_running = fin.final_running THEN 1 ELSE 0 END)
                                            AS consecutive_decline_months,
    MAX(CASE WHEN t.month_start = (SELECT MAX(month_start) FROM v_region_lf x
                                   WHERE x.fiscal_year = t.fiscal_year)
             THEN t.lf_delta_pp END)        AS latest_month_delta_pp
FROM t JOIN fin ON fin.fiscal_year = t.fiscal_year AND fin.region_key = t.region_key
GROUP BY t.fiscal_year, t.region_key;
