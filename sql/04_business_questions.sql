-- =====================================================================
-- 04_business_questions.sql | one query (or two) per business question in docs/BRD.doc
-- Run:  sqlite3 data/sia.db < sql/04_business_questions.sql      (or paste into any SQL client)
-- Facts = published values; derived = computed from published values; see docs/SIA_project_deliverables.docx
-- =====================================================================
.headers on
.mode column

-- BQ1  How has overall operating performance changed over time?
--      Annual, half-year and quarter KPIs vs the prior-year comparable period.
SELECT period_key, comparable_key AS vs_period,
       ROUND(pax_growth * 100, 1)   AS pax_pct,
       ROUND(rpk_growth * 100, 1)   AS rpk_pct,
       ROUND(ask_growth * 100, 1)   AS ask_pct,
       ROUND(plf_pub * 100, 1)      AS plf_pct,
       ROUND(plf_delta_pp, 1)       AS plf_pp,
       ROUND(yield_growth * 100, 1) AS yield_pct,
       ROUND(uc_growth * 100, 1)    AS unit_cost_pct,
       ROUND(safety_gap_pp, 1)      AS safety_gap_pp,
       ROUND(margin_sgd_m, 0)       AS derived_margin_sgd_m
FROM v_period_kpi
ORDER BY sort_order;

-- BQ2  Is passenger demand growing in line with capacity?
--      Monthly demand-capacity gap (RPK growth - ASK growth), 19 months.
SELECT month_label, fiscal_year,
       ROUND(rpk_growth * 100, 1) AS rpk_pct,
       ROUND(ask_growth * 100, 1) AS ask_pct,
       ROUND(demand_capacity_gap_pp, 2) AS gap_pp,
       ROUND(plf_pub * 100, 1)    AS plf_pct,
       ROUND(plf_delta_pp, 1)     AS plf_pp
FROM v_monthly_kpi
ORDER BY month_start;

--      Fiscal-year-to-date view: load factor recomputed from sums (never averaged).
SELECT month_label,
       ROUND(ytd_rpk_growth * 100, 1) AS ytd_rpk_pct,
       ROUND(ytd_ask_growth * 100, 1) AS ytd_ask_pct,
       ROUND(ytd_plf * 100, 1)        AS ytd_plf_pct,
       ROUND(ytd_plf_py * 100, 1)     AS ytd_plf_py_pct,
       ROUND((ytd_plf - ytd_plf_py) * 100, 1) AS ytd_plf_pp
FROM v_monthly_ytd
WHERE fiscal_year = 'FY2026/27'
ORDER BY month_start;

-- BQ3  Which route regions show stronger or weaker performance?
SELECT fiscal_year, region_key, months_observed,
       ROUND(avg_delta_pp, 2)          AS avg_lf_change_pp,
       ROUND(worst_month_delta_pp, 1)  AS worst_month_pp,
       declining_months,
       consecutive_decline_months,
       ROUND(latest_month_delta_pp, 1) AS latest_month_pp
FROM v_region_summary
ORDER BY fiscal_year DESC, region_sort;

--      Month-by-month region detail for the current fiscal year.
SELECT region_key, month_label, ROUND(lf * 100, 1) AS lf_pct,
       ROUND(lf_py * 100, 1) AS lf_py_pct, ROUND(lf_delta_pp, 1) AS delta_pp
FROM v_region_lf
WHERE fiscal_year = 'FY2026/27'
ORDER BY region_sort, month_start;

-- BQ4  How are revenue and unit costs evolving?
--      Unit economics and the derived price / volume / cost bridge (half-year and quarters).
SELECT period_key,
       ROUND(yield_growth * 100, 1)       AS yield_pct,
       ROUND(rask_calc_growth * 100, 1)   AS rask_pct,
       ROUND(uc_growth * 100, 1)          AS unit_cost_pct,
       ROUND(ucxf_growth * 100, 1)        AS ex_fuel_pct,
       ROUND(uc_fuel_growth * 100, 1)     AS fuel_related_pct,
       ROUND(margin_spread_c, 2)          AS spread_c,
       ROUND(belf * 100, 1)               AS break_even_lf_pct,
       ROUND(volume_effect_sgd_m, 0)      AS volume_sgd_m,
       ROUND(price_effect_sgd_m, 0)       AS price_sgd_m,
       ROUND(cost_effect_sgd_m, 0)        AS cost_sgd_m,
       ROUND(margin_change_sgd_m, 0)      AS margin_change_sgd_m,
       ROUND(volume_contribution * 100, 0) AS volume_share_of_rev_growth_pct
FROM v_period_kpi
WHERE comparable_key IS NOT NULL
ORDER BY sort_order;

--      What-if arithmetic (illustrative; not a forecast). Change scenario_params to explore.
SELECT * FROM v_sensitivity;
-- UPDATE scenario_params SET lf_shock_pp = 1.0, yield_shock_pct = 0, uc_shock_pct = 0 WHERE id = 1;
SELECT * FROM v_scenario;

-- BQ5  Which areas should be prioritised for further efficiency investigation?
SELECT issue_key, weighted_score, rank_dyn, priority_dyn, business_issue
FROM v_priority
ORDER BY rank_dyn;

-- Data quality status
SELECT check_id, status, check_name, ROUND(result, 5) AS result, threshold FROM dq_checks ORDER BY check_id;
