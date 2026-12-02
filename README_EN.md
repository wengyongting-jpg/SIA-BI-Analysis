# SIA Mainline BI: Business Performance & Operational Efficiency Analysis

[![CI](https://github.com/wengyongting-jpg/SIA-BI-Analysis/actions/workflows/ci.yml/badge.svg)](https://github.com/wengyongting-jpg/SIA-BI-Analysis/actions/workflows/ci.yml)

A reproducible business-analysis project built on **publicly disclosed** Singapore Airlines (SIA) data: a SQL metric layer plus KPI / regional / unit-economics / issue-prioritisation analysis. No proprietary data. SIA mainline is kept strictly separate from Scoot and the SIA Group.

Focus period: 1H FY2026/27 vs 1H FY2025/26 (Apr–Sep). Monthly and regional data run to **October 2026** (official monthly operating disclosures).

## 30-second run

Requires Python 3.8+ and poppler-utils (`pdftotext`); `openpyxl` only to regenerate the Excel file. SQL dialect: SQLite 3.35+.

```bash
python scripts/extract_opstats.py      # parse the 19 official monthly PDFs → CSV
python scripts/build_db.py             # build sia.db + views + 13 data-quality checks (expect 13/13 PASS)
python scripts/verify_data.py          # 45 numerical checks (expect 45/45 passed)
sqlite3 data/sia.db < sql/04_business_questions.sql   # BQ1–BQ5
python scripts/export_views.py         # optional: CSV exports for Power BI
```

## Layout

```
Raw_Data/     official monthly operating PDFs ×19 and the half-year results sheet
scripts/      extract / build / verify / export
sql/          01_schema → 05_data_quality (star model, KPI, priority, BQ, DQ)
data/         sia.db (SQLite source of truth), extracted CSVs, star-schema Excel
exports/      view exports as CSV (import-ready for any BI tool)
docs/         KPI definitions, data dictionary, BQ1–BQ5 findings, recommendations, acceptance, reproduction
dashboard/    Power BI files (see Known boundaries)
```

## Evidence

- Numerical verification: **45 / 45 passed** (`scripts/verify_data.py`).
- Data-quality checks: **13 / 13 passed** (`sql/05_data_quality.sql`).
- Every KPI and BQ conclusion is reproducible by running `sql/04_business_questions.sql` against `data/sia.db`.

### Headline findings (all reproducible in SQL)

Labels: **Fact** = published; **Derived** = computed from published figures; **Hypothesis** = needs validation. Every statement about *why* is a hypothesis.

- **Fact · 1H FY2026/27:** capacity (ASK) +3.9%, demand (RPK) +2.6%, load factor −1.1pp to 85.6%; yield +11.8%, unit cost +15.6%; break-even load factor 81.8% → 84.6%; safety gap 4.9 → 1.0pp.
- **Derived · passenger margin** (yield × RPK − unit cost × ASK, ±S$50m rounding): roughly S$382m → S$96m; volume +S$175m, price +S$817m, cost −S$1,278m.
- **Fact · monthly:** RPK growth slows from +5.1% (Apr) to +0.5% (Aug), then recovers to +3.0% / +3.3% (Sep / Oct). Demand-capacity gap peaks at −3.15pp in Jul and narrows to −0.08pp in Oct.
- **Fact · regions (Apr–Oct load factor YoY):** South West Pacific −3.8pp and East Asia −1.5pp, down in all 7 months; Europe down 5 consecutive months; West Asia & Africa up every month (+3.7pp average).

## Known boundaries

1. **Power BI files unchanged.** `.pbix` files in `dashboard/` still contain DAX measures and the earlier Apr–Sep data. To move the dashboard onto the SQL layer, import the CSVs in `exports/` (`v_period_kpi`, `v_monthly_kpi`, `v_region_lf`, etc.) and bind visuals directly to the fields.
2. **No dashboard screenshots** are included; export PNG/PDF pages from Power BI.
3. `Raw_Data/Cleaned_Data/` was empty in the uploaded package.
4. `docs/SIA_BI_Analysis_Workbook.xlsx` monthly sheet covers Apr–Aug only; use `data/sia.db` or the completed star-schema workbook for monthly and regional data.
5. Only mainline load factor, ASK, RPK and passengers (monthly) and half-year/quarter yield and unit cost are disclosed. There is **no regional or route-level capacity, revenue or cost**, so regional profitability cannot be assessed.
6. Yield and unit cost are published to 0.1 cent, so the ex-fuel unit-cost change sits inside rounding error and says nothing reliable about non-fuel cost direction.
7. Priority scores are analyst judgement; issue A should be re-scored once November data is out.

## Sources

- Singapore Airlines, monthly Operating Results (Apr 2025 – Oct 2026).
- Singapore Airlines, News Release for Half-Year FY2026/27 (11 Nov 2026), and the compiled results sheet.

All underlying data and disclosure documents are the property of Singapore Airlines. This project uses them solely for analysis and reproducibility of public figures; it does not represent SIA's official position and is not investment advice.
