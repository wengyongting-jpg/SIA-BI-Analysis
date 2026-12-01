#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Numerical verification. Standard library only.

Rebuilds data/sia.db from the seed + monthly CSVs, then checks that the SQL views reproduce
the figures in docs/SIA_BI_Analysis_Workbook.xlsx (KPI_Calc / Sensitivity / Priority_Scoring),
that the monthly figures tie to the half-year disclosure, that the new Sep-Oct 2026 data and
the regional summary behave as expected, and that every data-quality check in dq_checks passes.

Run from anywhere:   python scripts/verify_data.py        (expected: all checks passed)
"""
import os
import sqlite3
import subprocess
import sys

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DB = os.path.join(BASE, "data", "sia.db")

results = []


def check(label, actual, expected, tol=1e-3):
    ok = actual is not None and abs(actual - expected) <= tol
    results.append(ok)
    print(("PASS  " if ok else "FAIL  ") + f"{label}: got {actual if actual is None else round(actual, 5)}, expected {expected} (tol {tol})")


def check_eq(label, actual, expected):
    ok = actual == expected
    results.append(ok)
    print(("PASS  " if ok else "FAIL  ") + f"{label}: got {actual!r}, expected {expected!r}")


def main():
    rc = subprocess.run([sys.executable, os.path.join(BASE, "scripts", "build_db.py")], capture_output=True, text=True)
    print(rc.stdout.strip())
    if rc.returncode != 0:
        print("build_db reported failing data-quality checks")
    con = sqlite3.connect(DB)

    def one(sql, *args):
        r = con.execute(sql, args).fetchone()
        return None if r is None else r[0]

    def kpi(period, col):
        return one(f"SELECT {col} FROM v_period_kpi WHERE period_key = ?", period)

    H = "1H FY26/27"
    # ---- 1H FY26/27 vs 1H FY25/26 (workbook KPI_Calc) ----
    check("1H pax growth", kpi(H, "pax_growth"), 0.03, 0.0006)
    check("1H RPK growth", kpi(H, "rpk_growth"), 0.026, 0.0006)
    check("1H ASK growth", kpi(H, "ask_growth"), 0.039, 0.0006)
    check("1H load-factor change (pp)", kpi(H, "plf_delta_pp"), -1.1, 0.01)
    check("1H yield growth", kpi(H, "yield_growth"), 0.118, 0.0006)
    check("1H RASK (calc) growth", kpi(H, "rask_calc_growth"), 0.104, 0.0006)
    check("1H unit cost growth", kpi(H, "uc_growth"), 0.156, 0.0006)
    check("1H ex-fuel unit cost growth", kpi(H, "ucxf_growth"), -0.016, 0.0006)
    check("1H fuel-related unit cost growth", kpi(H, "uc_fuel_growth"), 0.517, 0.0006)
    check("1H break-even LF change (pp)", kpi(H, "belf_delta_pp"), 2.8, 0.01)
    check("1H safety gap (pp)", kpi(H, "safety_gap_pp"), 1.0, 0.01)
    check("1H safety gap change (pp)", kpi(H, "safety_gap_delta_pp"), -3.9, 0.01)
    check("1H unit margin spread change (c)", kpi(H, "margin_spread_delta_c"), -0.41, 0.006)
    check("1H demand-capacity gap (pp)", kpi(H, "demand_capacity_gap_pp"), -1.343, 0.001)
    check("1H derived passenger revenue (S$m)", kpi(H, "revenue_sgd_m"), 7729.16, 0.01)
    check("1H derived passenger margin (S$m)", kpi(H, "margin_sgd_m"), 96.403, 0.01)
    # ---- quarters and full year ----
    check("Q1 FY26/27 safety gap (pp)", kpi("Q1 FY26/27", "safety_gap_pp"), -1.7, 0.01)
    check("Q1 FY26/27 derived margin (S$m)", kpi("Q1 FY26/27", "margin_sgd_m"), -77.735, 0.01)
    check("Q2 FY26/27 unit cost growth", kpi("Q2 FY26/27", "uc_growth"), 0.10, 0.0006)
    check("FY25/26 load-factor change (pp)", kpi("FY2025/26", "plf_delta_pp"), 0.8, 0.01)
    # ---- P&L bridge must add up exactly ----
    bridge = one("SELECT volume_effect_sgd_m + price_effect_sgd_m + cost_effect_sgd_m - margin_change_sgd_m FROM v_period_kpi WHERE period_key = ?", H)
    check("1H bridge components sum to margin change", bridge, 0.0, 1e-6)
    chg = one("SELECT margin_sgd_m - margin_py_sgd_m - margin_change_sgd_m FROM v_period_kpi WHERE period_key = ?", H)
    check("1H bridge margin change = current - prior margin", chg, 0.0, 1e-6)
    # ---- sensitivity (workbook Sensitivity sheet) ----
    s = lambda col: one(f"SELECT {col} FROM v_sensitivity")
    check("value of 1pp load factor (S$m)", s("value_of_1pp_lf_sgd_m"), 90.272, 0.01)
    check("revenue forgone from LF change (S$m)", s("revenue_forgone_from_lf_change_sgd_m"), 99.299, 0.01)
    check("yield needed to restore prior gap (c)", s("yield_needed_to_restore_py_gap_c"), 12.887, 0.001)
    check("LF needed at current yield", s("lf_needed_at_current_yield"), 0.895, 0.0005)
    check("volume share of revenue growth", s("volume_contribution"), 0.1867, 0.0005)
    # ---- monthly data: 19 months, tie-out to half-year, Sep/Oct 2026 now official ----
    check_eq("months with YoY comparison", one("SELECT COUNT(*) FROM v_monthly_kpi"), 19)
    check("Apr-2026 ASK (million skm)", one("SELECT ask FROM v_monthly WHERE month_start='2026-04-01'"), 12015.2, 0.05)
    check("May-2026 ASK, previously 'not retrieved'", one("SELECT ask FROM v_monthly WHERE month_start='2026-05-01'"), 12360.5, 0.05)
    check("Jun-2026 ASK, previously 'not retrieved'", one("SELECT ask FROM v_monthly WHERE month_start='2026-06-01'"), 12115.9, 0.05)
    check("Jul-2026 ASK, previously 'not retrieved'", one("SELECT ask FROM v_monthly WHERE month_start='2026-07-01'"), 12443.5, 0.05)
    check("Sep-2026 ASK (official release)", one("SELECT ask FROM v_monthly WHERE month_start='2026-09-01'"), 12042.8, 0.05)
    check("Oct-2026 load-factor change (pp)", one("SELECT plf_delta_pp FROM v_monthly_kpi WHERE month_start='2026-10-01'"), 0.0, 0.01)
    check("Oct-2026 demand-capacity gap (pp)", one("SELECT demand_capacity_gap_pp FROM v_monthly_kpi WHERE month_start='2026-10-01'"), -0.08, 0.01)
    check("Apr-Oct 2026 YTD load factor", one("SELECT ytd_plf FROM v_monthly_ytd WHERE month_start='2026-10-01'"), 0.8579, 0.0005)
    # ---- regional summary FY2026/27 (Apr-Oct) ----
    reg = lambda r, c: one(f"SELECT {c} FROM v_region_summary WHERE fiscal_year='FY2026/27' AND region_key=?", r)
    check_eq("South West Pacific: months with decline", reg("South West Pacific", "declining_months"), 7)
    check_eq("East Asia: months with decline", reg("East Asia", "declining_months"), 7)
    check_eq("Europe: consecutive decline months", reg("Europe", "consecutive_decline_months"), 5)
    check_eq("West Asia & Africa: months with decline", reg("West Asia & Africa", "declining_months"), 0)
    check("South West Pacific average change (pp)", reg("South West Pacific", "avg_delta_pp"), -3.81, 0.01)
    # ---- priority scoring ----
    ranks = [tuple(r) for r in con.execute("SELECT issue_key, rank_dyn FROM v_priority ORDER BY rank_dyn")]
    check_eq("priority ranking B,A,C,D,E, continuous 1-5", ranks, [("B", 1), ("A", 2), ("C", 3), ("D", 4), ("E", 5)])
    check("priority score B", one("SELECT weighted_score FROM v_priority WHERE issue_key='B'"), 3.85, 0.005)
    check("priority score A", one("SELECT weighted_score FROM v_priority WHERE issue_key='A'"), 3.65, 0.005)
    # ---- data quality table ----
    check_eq("data-quality checks passed", tuple(con.execute("SELECT passed, failed FROM v_dq_summary").fetchone()), (13, 0))

    passed, total = sum(results), len(results)
    print(f"\n{passed}/{total} checks passed")
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
