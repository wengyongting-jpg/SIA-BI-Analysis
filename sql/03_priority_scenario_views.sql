-- =====================================================================
-- 03_priority_scenario_views.sql | priority scoring, sensitivity, what-if scenario
-- Replaces the DAX groups: W Impact ... Priority (dyn); LF/Yield/UC Shock, Scenario Revenue,
-- Revenue Impact, Scenario Cost, Margin Impact, Yield Needed (restore PY Gap),
-- Yield Needed Δ%, LF Needed at Current Yield.
-- All amounts are illustrative arithmetic on published figures, NOT forecasts or targets.
-- =====================================================================
DROP VIEW IF EXISTS v_scenario;
DROP VIEW IF EXISTS v_sensitivity;
DROP VIEW IF EXISTS v_priority;

-- ---------------------------------------------------------------------
-- v_priority: weighted score = sum(score x weight) / sum(weights). Edit priority_weights
-- or priority_issues and re-query; rank and priority label recalculate.
-- Thresholds (analyst assumption): P1 >= 3.5, P2 >= 3.25, otherwise P3.
-- ---------------------------------------------------------------------
CREATE VIEW v_priority AS
WITH w AS (
    SELECT
        MAX(CASE WHEN weight_name = 'Business Impact'             THEN weight_value END) AS w_impact,
        MAX(CASE WHEN weight_name = 'Controllability'             THEN weight_value END) AS w_ctrl,
        MAX(CASE WHEN weight_name = 'Data Confidence'             THEN weight_value END) AS w_conf,
        MAX(CASE WHEN weight_name = 'Implementation Feasibility'  THEN weight_value END) AS w_feas
    FROM priority_weights
),
s AS (
    SELECT i.*,
           (i.impact * w.w_impact + i.controllability * w.w_ctrl
            + i.data_confidence * w.w_conf + i.feasibility * w.w_feas)
           / (w.w_impact + w.w_ctrl + w.w_conf + w.w_feas) AS weighted_score
    FROM priority_issues i CROSS JOIN w
)
SELECT
    issue_key, business_issue, impact, controllability, data_confidence, feasibility,
    ROUND(weighted_score, 2) AS weighted_score,
    DENSE_RANK() OVER (ORDER BY ROUND(weighted_score, 2) DESC) AS rank_dyn,
    CASE WHEN weighted_score >= 3.5  THEN 'P1 – act now'
         WHEN weighted_score >= 3.25 THEN 'P2 – analyse then act'
         ELSE 'P3 – monitor' END AS priority_dyn,
    key_evidence
FROM s;

-- ---------------------------------------------------------------------
-- v_sensitivity: what-if arithmetic for the latest half-year (period flagged is_latest).
-- ---------------------------------------------------------------------
CREATE VIEW v_sensitivity AS
SELECT
    k.period_key,
    k.ask, k.yield_c, k.uc, k.plf_pub, k.belf,
    k.safety_gap_py_pp                                    AS prior_year_safety_gap_pp,
    k.ask * 0.01 * k.yield_c / 100.0                      AS value_of_1pp_lf_sgd_m,       -- upper bound (average yield)
    -k.plf_delta_pp * k.ask * 0.01 * k.yield_c / 100.0    AS revenue_forgone_from_lf_change_sgd_m,
    k.uc / (k.plf_pub - k.safety_gap_py_pp / 100.0)       AS yield_needed_to_restore_py_gap_c,
    k.uc / (k.plf_pub - k.safety_gap_py_pp / 100.0) / k.yield_c - 1 AS yield_needed_increase_pct,
    k.belf + k.safety_gap_py_pp / 100.0                   AS lf_needed_at_current_yield,
    k.volume_contribution, k.price_contribution
FROM v_period_kpi k
JOIN dim_period p USING (period_key)
WHERE p.is_latest = 1;

-- ---------------------------------------------------------------------
-- v_scenario: shocks come from scenario_params (one row). Example:
--   UPDATE scenario_params SET lf_shock_pp = 1.0, yield_shock_pct = 0, uc_shock_pct = 0;
--   SELECT * FROM v_scenario;
-- Scenario revenue = yield x (1 + yield shock) x ASK x (LF + LF shock) / 100.
-- ---------------------------------------------------------------------
CREATE VIEW v_scenario AS
WITH b AS (
    SELECT k.period_key, k.ask, k.yield_c, k.uc, k.plf_calc,
           k.revenue_sgd_m AS base_revenue, k.cost_sgd_m AS base_cost
    FROM v_period_kpi k JOIN dim_period p USING (period_key) WHERE p.is_latest = 1
),
s AS (
    SELECT b.*, sp.lf_shock_pp, sp.yield_shock_pct / 100.0 AS ys, sp.uc_shock_pct / 100.0 AS us,
           b.yield_c * (1 + sp.yield_shock_pct / 100.0)
             * (b.ask * (b.plf_calc + sp.lf_shock_pp / 100.0)) / 100.0 AS scenario_revenue,
           b.uc * (1 + sp.uc_shock_pct / 100.0) * b.ask / 100.0       AS scenario_cost
    FROM b CROSS JOIN scenario_params sp
)
SELECT
    period_key, lf_shock_pp, ys * 100 AS yield_shock_pct, us * 100 AS uc_shock_pct,
    base_revenue, scenario_revenue,
    scenario_revenue - base_revenue                                   AS revenue_impact_sgd_m,
    base_cost, scenario_cost,
    (scenario_revenue - base_revenue) - (scenario_cost - base_cost)   AS margin_impact_sgd_m
FROM s;
