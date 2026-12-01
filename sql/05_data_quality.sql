-- =====================================================================
-- 05_data_quality.sql | reconciliations and completeness checks, written to dq_checks
-- Re-run any time after loading data. Thresholds are analyst assumptions based on the
-- one-decimal rounding of published figures (SIA publishes yield / RASK / unit cost to 0.1c).
-- =====================================================================
DELETE FROM dq_checks;

-- 1-3 | Annual-level identities (same checks as the original workbook, now in SQL)
INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 1, 'PLF: RPK/ASK vs published, max |diff| across 8 periods (pp)',
       r, 0.10, CASE WHEN r <= 0.10 THEN 'PASS' ELSE 'FAIL' END,
       'Published PLF equals RPK/ASK within rounding.'
FROM (SELECT MAX(ABS(plf_calc - plf_pub)) * 100 AS r FROM v_period_kpi);

INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 2, 'RASK: yield x PLF vs published RASK, max |diff| (c/ask)',
       r, 0.10, CASE WHEN r <= 0.10 THEN 'PASS' ELSE 'FAIL' END,
       'Within one-decimal rounding of inputs. Q1 RASK is not published (NULL, excluded).'
FROM (SELECT MAX(ABS(rask_calc - rask_pub)) AS r FROM v_period_kpi WHERE rask_pub IS NOT NULL);

INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 3, 'Break-even LF: unit cost / yield vs published, max |diff| (pp)',
       r, 0.30, CASE WHEN r <= 0.30 THEN 'PASS' ELSE 'FAIL' END,
       'Company definition (unit cost / yield) confirmed.'
FROM (SELECT MAX(ABS(uc / yield_c - belf)) * 100 AS r FROM v_period_kpi);

-- 4-5 | Cross-brand reconciliation (SIA + Scoot derived passenger revenue vs Group published)
INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 4, '1H FY26/27: SIA + Scoot derived passenger revenue vs Group passenger flown revenue (% diff)',
       d, 0.005, CASE WHEN d <= 0.005 THEN 'PASS' ELSE 'FAIL' END,
       'Used only as a check. SIA and Scoot are never mixed in KPIs.'
FROM (SELECT ABS((k.revenue_sgd_m + sy.h1_fy2627 * sr.h1_fy2627 / 100.0) / sg.h1_fy2627 - 1) AS d
      FROM v_period_kpi k, source_recon sy, source_recon sr, source_recon sg
      WHERE k.period_key = '1H FY26/27' AND sy.item = 'Scoot yield'
        AND sr.item = 'Scoot RPK' AND sg.item = 'SIA Group passenger flown revenue');

INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 5, '1H FY25/26: same reconciliation (% diff)',
       d, 0.005, CASE WHEN d <= 0.005 THEN 'PASS' ELSE 'FAIL' END, 'Used only as a check.'
FROM (SELECT ABS((k.revenue_sgd_m + sy.h1_fy2526 * sr.h1_fy2526 / 100.0) / sg.h1_fy2526 - 1) AS d
      FROM v_period_kpi k, source_recon sy, source_recon sr, source_recon sg
      WHERE k.period_key = '1H FY25/26' AND sy.item = 'Scoot yield'
        AND sr.item = 'Scoot RPK' AND sg.item = 'SIA Group passenger flown revenue');

-- 6-7 | Monthly data completeness (every month of every monthly release was parsed)
INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 6, 'Monthly traffic: months x metrics with a value (current basis), expected 19 x 4',
       n, 76, CASE WHEN n = 76 THEN 'PASS' ELSE 'FAIL' END,
       'Apr 2025 - Oct 2026 official releases, ASK / RPK / PAX / PLF. No NULL filled with 0.'
FROM (SELECT COUNT(*) AS n FROM fact_monthly WHERE basis = 'current' AND value IS NOT NULL);

INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 7, 'Regional LF: months x regions with a value (current basis), expected 19 x 5',
       n, 95, CASE WHEN n = 95 THEN 'PASS' ELSE 'FAIL' END,
       'Five SIA route regions per month. Regional ASK / RPK / revenue are NOT published.'
FROM (SELECT COUNT(*) AS n FROM fact_region_lf WHERE basis = 'current' AND lf IS NOT NULL);

-- 8 | Monthly PLF identity
INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 8, 'Monthly PLF: RPK/ASK vs published, max |diff| across 19 months (pp)',
       r, 0.10, CASE WHEN r <= 0.10 THEN 'PASS' ELSE 'FAIL' END,
       'Monthly published PLF ties to RPK/ASK within rounding.'
FROM (SELECT MAX(ABS(rpk / ask - plf_pub)) * 100 AS r FROM v_monthly
      WHERE month_start >= '2025-04-01');

-- 9 | Printed YoY change vs recomputed YoY (same release, current vs prior-year column)
INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 9, 'Monthly YoY: printed change vs recomputed for ASK / RPK / PAX, max |diff| (pp)',
       r, 0.10, CASE WHEN r <= 0.10 THEN 'PASS' ELSE 'FAIL' END,
       'Rounded to one decimal in the release.'
FROM (SELECT MAX(ABS((a.value / b.value - 1) * 100 - a.reported_change)) AS r
      FROM fact_monthly a
      JOIN fact_monthly b ON b.source_file = a.source_file AND b.metric_key = a.metric_key
                         AND b.basis = 'prior_year_col'
      WHERE a.basis = 'current' AND a.metric_key IN ('ASK', 'RPK', 'PAX'));

-- 10 | Cross-release consistency: month known from its own release AND restated as the
--      prior-year column of the following year's release (Apr - Oct 2025)
INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 10, 'Cross-release restatements: values that differ between a month''s own release and next year''s prior-year column',
       n, 0, CASE WHEN n = 0 THEN 'PASS' ELSE 'INFO' END,
       'Compared for ASK / RPK / PAX / PLF over the months present in both. INFO = restated, check source.'
FROM (SELECT COUNT(*) AS n
      FROM fact_monthly a
      JOIN fact_monthly b ON b.month_start = a.month_start AND b.metric_key = a.metric_key
                         AND b.basis = 'prior_year_col'
      WHERE a.basis = 'current' AND ABS(a.value - b.value) > 1e-9);

-- 11-12 | Lineage: monthly figures add up to the published half-year totals
INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 11, '1H FY26/27: sum of Apr-Sep 2026 monthly ASK vs published half-year ASK (% diff)',
       d, 0.001, CASE WHEN d <= 0.001 THEN 'PASS' ELSE 'FAIL' END,
       'Monthly releases tie to the half-year disclosure.'
FROM (SELECT ABS(m.s / k.ask - 1) AS d
      FROM (SELECT SUM(ask) AS s FROM v_monthly WHERE month_start BETWEEN '2026-04-01' AND '2026-09-01') m,
           v_period_kpi k WHERE k.period_key = '1H FY26/27');

INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 12, '1H FY26/27: sum of Apr-Sep 2026 monthly RPK vs published half-year RPK (% diff)',
       d, 0.001, CASE WHEN d <= 0.001 THEN 'PASS' ELSE 'FAIL' END,
       'Monthly releases tie to the half-year disclosure.'
FROM (SELECT ABS(m.s / k.rpk - 1) AS d
      FROM (SELECT SUM(rpk) AS s FROM v_monthly WHERE month_start BETWEEN '2026-04-01' AND '2026-09-01') m,
           v_period_kpi k WHERE k.period_key = '1H FY26/27');

-- 13 | Previously unverified secondary-source figure now checked against the official release
INSERT INTO dq_checks (check_id, check_name, result, threshold, status, comment)
SELECT 13, 'Sep-2026 SIA ASK: secondary-source figure (12,042.8) vs official monthly release (abs diff, million skm)',
       d, 0.05, CASE WHEN d <= 0.05 THEN 'PASS' ELSE 'FAIL' END,
       'The earlier workbook flagged Sep-2026 ASK as secondary-source and unverified; the official PDF is in Raw_Data and now supplies it.'
FROM (SELECT ABS(ask - 12042.8) AS d FROM v_monthly WHERE month_start = '2026-09-01');

CREATE VIEW IF NOT EXISTS v_dq_summary AS
SELECT COUNT(*) AS checks,
       SUM(CASE WHEN status = 'PASS' THEN 1 ELSE 0 END) AS passed,
       SUM(CASE WHEN status = 'FAIL' THEN 1 ELSE 0 END) AS failed,
       SUM(CASE WHEN status = 'INFO' THEN 1 ELSE 0 END) AS info
FROM dq_checks;
