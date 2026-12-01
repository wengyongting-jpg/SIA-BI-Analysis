# SIA Mainline BI Project: Business Performance & Operational Efficiency Analysis

[![CI](https://github.com/wengyongting-jpg/SIA-BI-Analysis/actions/workflows/ci.yml/badge.svg)](https://github.com/wengyongting-jpg/SIA-BI-Analysis/actions/workflows/ci.yml)

A business-analysis project built on **publicly disclosed** Singapore Airlines (SIA) data: data engineering, a SQL metric layer, a KPI framework, regional performance, unit economics and issue prioritisation. No proprietary data. **SIA mainline is kept strictly separate from Scoot and the SIA Group.**

Focus period: 1H FY2026/27 vs 1H FY2025/26 (Apr-Sep). Monthly and regional data run to **October 2026** (official monthly operating statistics).

## What changed in this version

- **Metric layer moved from DAX to SQL.** Every measure in the old `bbi_v3_measures_optimized.dax/.tmdl` now lives in a view under `sql/`. The numbers no longer depend on Power BI.
- **Missing deliverables added:** `data/SIA初始数据_补全.xlsx`, `docs/SIA项目剩余交付文件.docx` (KPI definitions, data dictionary, BQ1-BQ5 findings, recommendations, acceptance, reproduction), and a working `scripts/verify_data.py`.
- **All the data is used.** 19 monthly PDFs are parsed (Apr 2025 - Oct 2026). The earlier version treated Sep-2026 ASK as an unverified secondary-source figure and May-Jul 2026 ASK as "not retrieved"; the official PDFs were already in `Raw_Data/` and are now loaded and reconciled.
- **Findings updated with the new data.** October shows the demand-capacity gap closing and regional declines narrowing, which changes the evidence for issues A and D (scores unchanged; see BQ5 in the deliverables document).
- **Data-quality checks: 4 -> 13**, and a 45-check numerical verification script that passes in full.

## Repository layout

```
SIA_BI_Project/
├── Raw_Data/        official monthly operating PDFs (x19) and the half-year results sheet
├── scripts/         extract_opstats.py, build_db.py, verify_data.py, export_views.py, build_star_schema_xlsx.py
├── sql/             01_schema, 02_kpi_views, 03_priority_scenario_views, 04_business_questions, 05_data_quality
├── data/            sia.db (SQLite, source of truth), extracted CSVs, seed/, completed star-schema workbook
├── exports/         view exports as CSV (import-ready for Power BI or any BI tool)
├── docs/            deliverables document (Chinese), BRD, original analysis workbook (unchanged)
└── dashboard/       Power BI files (unchanged; see Known limitations)
```

## Quick start

Requires Python 3.8+ and poppler-utils (`pdftotext`). `openpyxl` is only needed to regenerate the Excel file.

```bash
python scripts/extract_opstats.py      # parse the 19 monthly PDFs
python scripts/build_db.py             # build sia.db, views, run data-quality checks (expect 13/13 PASS)
python scripts/verify_data.py          # numerical verification (expect 45/45 checks passed)
sqlite3 data/sia.db < sql/04_business_questions.sql
python scripts/export_views.py         # optional: CSVs for Power BI
```

SQL dialect: SQLite 3.35+ (window functions, `LN()`). For PostgreSQL / MySQL 8 only the client dot-commands in `04_business_questions.sql` need to change.

## Headline findings (all reproducible in SQL)

Labels: **Fact** = published, **Derived** = computed from published figures, **Hypothesis** = needs validation.

- **Fact, 1H FY2026/27:** capacity (ASK) +3.9%, demand (RPK) +2.6%, load factor -1.1pp to 85.6%; yield +11.8%, unit cost +15.6%; break-even load factor 81.8% -> 84.6%; safety gap 4.9 -> 1.0pp.
- **Derived:** passenger margin (yield x RPK - unit cost x ASK, about +/- S$50m rounding error) falls from roughly S$382m to S$96m: volume +S$175m, price +S$817m, cost -S$1,278m.
- **Fact, monthly:** RPK growth slows from +5.1% (Apr) to +0.5% (Aug), then recovers to +3.0% / +3.3% (Sep / Oct). The demand-capacity gap peaks at -3.15pp in Jul and narrows to -0.08pp in Oct.
- **Fact, regions (Apr-Oct load factor YoY):** South West Pacific -3.8pp and East Asia -1.5pp, down in all 7 months; Europe down 5 consecutive months; West Asia & Africa up every month (+3.7pp average).
- **Hypothesis:** every explanation of *why* is a hypothesis; the public data cannot separate, for example, a demand recovery from a capacity adjustment in October.

## DAX -> SQL map

| DAX measure group | SQL object |
|---|---|
| Metric Value, PY, growth, per-metric measures | `v_period_pivot`, `v_period_kpi` |
| PLF/RASK calc, margin spread, fuel unit cost, safety gap, demand-capacity gap | `v_period_kpi` |
| Revenue/cost/profit, volume-price-cost bridge, volume/price contribution | `v_period_kpi` |
| Monthly ASK/RPK/PLF, growth, gap (no hard-coded years) | `v_monthly`, `v_monthly_kpi`, `v_monthly_ytd` |
| Regional LF, decline streaks | `v_region_lf`, `v_region_summary` |
| Dynamic weighted score, rank, priority | `v_priority` |
| Yield/LF needed, scenario revenue/cost/margin | `v_sensitivity`, `v_scenario`, `scenario_params` |
| Data-quality counts | `dq_checks`, `v_dq_summary` |

Two old defects are fixed at the source: monthly measures no longer hard-code 2025/2026, and the duplicated header rows in the sensitivity and data-quality tables are removed.

## Known limitations

1. **The Power BI files were not modified.** The `.pbix` files in `dashboard/` still contain DAX measures and the earlier Apr-Sep data. To move the dashboard onto the SQL layer, import the CSVs in `exports/` and bind visuals to the fields directly. I have not opened or edited the `.pbix` files.
2. No dashboard screenshots are included; export PNG/PDF pages from Power BI.
3. `Raw_Data/Cleaned_Data/` was empty in the uploaded package.
4. `docs/SIA_BI_Analysis_Workbook.xlsx` is unchanged and its monthly sheet still covers Apr-Aug only; use `data/sia.db` or the completed star-schema workbook for monthly and regional data.
5. Only mainline load factor, ASK, RPK and passengers (monthly) and half-year/quarter yield and unit cost are disclosed. There is **no regional or route-level capacity, revenue or cost**, so regional profitability cannot be assessed.
6. Yield and unit cost are published to 0.1 cent, so the ex-fuel unit-cost change sits inside rounding error and says nothing reliable about non-fuel cost direction.
7. Priority scores are analyst judgement and are unchanged; issue A should be re-scored once November data is out.

## Sources

- Singapore Airlines, monthly Operating Results (Apr 2025 - Oct 2026).
- Singapore Airlines, News Release for Half-Year FY2026/27 (11 Nov 2026), and the compiled results sheet.

All underlying data and disclosure documents are the property of Singapore Airlines. This project uses them solely for analysis and reproducibility of public figures; it does not represent SIA's official position and is not investment advice.
