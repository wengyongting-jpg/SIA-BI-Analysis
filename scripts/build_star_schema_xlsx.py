#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Write data/SIA初始数据_补全.xlsx: the Power BI import workbook (same table names and column
names as the original star schema) rebuilt from sia.db, extended to Apr-Oct 2026 and with the
two header-duplication bugs fixed. Requires openpyxl."""
import os, sqlite3
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment
from openpyxl.utils import get_column_letter

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
con = sqlite3.connect(os.path.join(BASE, "data", "sia.db"))
wb = Workbook(); wb.remove(wb.active)
HEAD = PatternFill("solid", fgColor="1F3A5F")

def sheet(name, header, rows, widths=None):
    ws = wb.create_sheet(name)
    ws.append(header)
    for r in rows:
        ws.append(list(r))
    for c in ws[1]:
        c.font = Font(bold=True, color="FFFFFF"); c.fill = HEAD
        c.alignment = Alignment(vertical="center")
    ws.freeze_panes = "A2"
    for i, h in enumerate(header, 1):
        longest = max([len(str(h))] + [len(str(r[i - 1])) for r in rows if r[i - 1] is not None] or [8])
        ws.column_dimensions[get_column_letter(i)].width = min(max(10, longest + 2), 60 if not widths else widths.get(h, 60))
    return ws

q = lambda s: con.execute(s).fetchall()

sheet("Dim_Period", ["PeriodKey","PeriodLabel","PeriodType","FiscalYear","Half","Quarter","SortOrder","ComparableKey","IsLatest"],
      q("SELECT * FROM dim_period ORDER BY sort_order"))
sheet("Dim_Metric", ["MetricKey","MetricLabel","Category","Unit","IsPercent","BetterDirection","FormatString"], q("SELECT * FROM dim_metric"))
sheet("Fact_AnnualMetrics", ["MetricKey","PeriodKey","Value"], q("SELECT * FROM fact_annual_metrics ORDER BY metric_key, period_key"))

months = q("SELECT cal_month, month_label, fy_month_no FROM dim_month WHERE fiscal_year = 'FY2026/27' ORDER BY cal_month")
sheet("Dim_Month", ["MonthNum","MonthLabel","FYMonthNo"], months)
sheet("Dim_Year", ["YearKey","YearLabel"], [(2025,"2025"),(2026,"2026")])

monthly = []
for cal_month, _, _ in months:
    for year in (2026, 2025):
        ms = f"{year}-{cal_month:02d}-01"
        for mk in ("ASK","RPK","PAX","PLF"):
            col = {"ASK":"ask","RPK":"rpk","PAX":"pax","PLF":"plf_pub"}[mk]
            v = con.execute(f"SELECT {col} FROM v_monthly WHERE month_start=?", (ms,)).fetchone()[0]
            monthly.append((cal_month, year, mk, v))
sheet("Fact_Monthly", ["MonthNum","YearKey","MetricKey","Value"], monthly)

sheet("Dim_Region", ["RegionKey","RegionName","RegionShort","SortOrder"], q("SELECT * FROM dim_region ORDER BY sort_order"))
reg = []
for cal_month, _, _ in months:
    for year in (2026, 2025):
        ms = f"{year}-{cal_month:02d}-01"
        for rk, lf in con.execute("""SELECT region_key, COALESCE(MAX(CASE WHEN basis='current' THEN lf END), MAX(CASE WHEN basis='prior_year_col' THEN lf END))
                                     FROM fact_region_lf WHERE month_start=? GROUP BY region_key""", (ms,)):
            reg.append((cal_month, year, rk, lf))
sheet("Fact_RegionLF", ["MonthNum","YearKey","RegionKey","LF"], reg)

sheet("Table_Priority", ["IssueKey","BusinessIssue","Impact","Controllability","DataConfidence","Feasibility","WeightedScore","KeyEvidence","Rank","Priority"],
      q("SELECT issue_key, business_issue, impact, controllability, data_confidence, feasibility, weighted_score, key_evidence, rank_dyn, priority_dyn FROM v_priority ORDER BY rank_dyn"))
sheet("Table_Weights", ["WeightName","WeightValue"], q("SELECT * FROM priority_weights"))
sheet("Table_Sensitivity", ["Item","Value","Unit","Logic"], q("SELECT * FROM sensitivity_inputs"))
sheet("Table_DataQuality", ["Check","Result","Threshold","Status","Comment"],
      q("SELECT check_name, result, threshold, status, comment FROM dq_checks ORDER BY check_id"))
sheet("Table_SourceRecon", ["Item","Unit","1H FY25/26","1H FY26/27"], q("SELECT item, unit, h1_fy2526, h1_fy2627 FROM source_recon"))
sheet("Monthly_KPI_History", ["Month","FiscalYear","ASK","RPK","PAX","PLF_published","ASK_PY","RPK_PY","RPK_growth","ASK_growth","DemandCapacityGap_pp","PLF_change_pp"],
      q("SELECT month_label, fiscal_year, ask, rpk, pax, plf_pub, ask_py, rpk_py, rpk_growth, ask_growth, demand_capacity_gap_pp, plf_delta_pp FROM v_monthly_kpi ORDER BY month_start"))

notes = [
 "SIA Mainline BI - Star Schema (补全版 / completed version, import-ready for Power BI)",
 "",
 "What changed vs the original SIA初始数据.xlsx",
 "1. Fact_Monthly / Fact_RegionLF extended from Apr-Sep 2026 to Apr-Oct 2026 using the official monthly PDFs in Raw_Data (Sep-2026 is now an official figure, no longer a secondary source; May-Jul 2026 ASK, previously 'not retrieved', is filled).",
 "2. Fact_Monthly now also carries PAX (passengers carried) for every month.",
 "3. Duplicated header rows removed from Table_Sensitivity and Table_DataQuality (the old DAX had to filter Check <> 'Check' to work around this).",
 "4. Table_DataQuality now holds the 13 checks from sql/05_data_quality.sql (was 4).",
 "5. Table_Priority: scores unchanged (analyst judgement); KeyEvidence for issues A and D updated with Apr-Oct data; WeightedScore / Rank / Priority recalculated from Table_Weights.",
 "6. Monthly_KPI_History (new, optional): 19 months of YoY KPIs from the SQL view v_monthly_kpi.",
 "",
 "Conventions (unchanged)",
 "Percentages stored as decimals (86.1% = 0.861). Units are kept as published (cents/pkm, cents/ask, million pkm). Missing published values stay blank, never 0.",
 "SIA mainline only. Scoot and SIA Group appear only in Table_SourceRecon, for reconciliation.",
 "",
 "Source of truth: data/sia.db (SQLite). Rebuild this file with: python scripts/build_star_schema_xlsx.py",
]
ws = wb.create_sheet("ReadMe")
for n in notes: ws.append([n])
ws.column_dimensions["A"].width = 140
ws["A1"].font = Font(bold=True, size=13)
for r in (3, 9): ws.cell(row=r, column=1).font = Font(bold=True)

out = os.path.join(BASE, "data", "SIA初始数据_补全.xlsx")
wb.save(out); print("saved", out)
