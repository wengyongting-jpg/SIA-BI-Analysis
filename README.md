# SIA 主线 BI 项目：Business Performance & Operational Efficiency Analysis

[![CI](https://github.com/wengyongting-jpg/SIA-BI-Analysis/actions/workflows/ci.yml/badge.svg)](https://github.com/wengyongting-jpg/SIA-BI-Analysis/actions/workflows/ci.yml)

基于新加坡航空（SIA）公开披露数据的商业分析项目：数据整理、SQL 指标层、KPI 体系、区域表现、单位经济和问题优先级。**全部使用公开数据，没有自有数据；SIA 主线与酷航 / 集团严格分开，不混用。**

分析周期：1H FY2026/27 对比 1H FY2025/26（4–9 月），月度与区域数据更新到 **2026 年 10 月**（官方月度运营数据）。

## 这版有什么变化

- **指标层从 DAX 换成 SQL**：原 `bbi_v3_measures_optimized.dax / .tmdl` 的全部度量已迁移为 `sql/` 下的视图（对照表见下）。新版不再依赖 Power BI 才能算数。
- **补齐缺失文件**：`data/SIA初始数据_补全.xlsx`、`docs/SIA项目剩余交付文件.docx`、可运行的 `scripts/verify_data.py`。
- **数据用满**：19 份月度 PDF 全部解析（2025 年 4 月–2026 年 10 月）。旧版把 9 月 ASK 当“二手来源”、5–7 月 ASK 当“未取到”，官方 PDF 其实都在 `Raw_Data/`，现已补上并核对。
- **结论随新数据更新**：10 月官方数据显示需求—运力缺口收敛、区域降幅收窄，问题 A 与 D 的证据已更新（评分未改，见交付文件 BQ5）。
- **数据质量检查 4 项 → 13 项**，数值核对脚本 45 项全部通过。

## 目录结构

```
SIA_BI_Project/
├── README.md / README_EN.md
├── Raw_Data/                     原始数据（官方月度运营 PDF ×19、半年业绩整理表）
├── scripts/
│   ├── extract_opstats.py        PDF → CSV（仅 SIA 主线，酷航与集团段落被忽略）
│   ├── build_db.py               建库 sia.db、建视图、跑数据质量检查
│   ├── verify_data.py            45 项数值核对（期望 45/45 通过）
│   ├── export_views.py           导出视图为 CSV，供 Power BI 导入
│   └── build_star_schema_xlsx.py 生成 SIA初始数据_补全.xlsx
├── sql/
│   ├── 01_schema.sql             星型模型
│   ├── 02_kpi_views.sql          KPI 视图（取代大部分 DAX 度量）
│   ├── 03_priority_scenario_views.sql  优先级、敏感性、情景
│   ├── 04_business_questions.sql BQ1–BQ5 查询
│   └── 05_data_quality.sql       13 项数据质量检查
├── data/
│   ├── sia.db                    SQLite 数据库（真源）
│   ├── opstats_monthly.csv / opstats_region_lf.csv   提取结果
│   ├── seed/                     期间级披露数据与分析表的种子 CSV
│   ├── SIA_original_star_schema.xlsx   旧版星型模型（留档）
│   └── SIA初始数据_补全.xlsx       补全版 Power BI 导入表
├── exports/                      视图导出 CSV（Power BI 可直接导入）
├── docs/
│   ├── SIA项目剩余交付文件.docx   KPI 定义、数据字典、BQ1–BQ5 洞察、建议、验收、复现
│   ├── BRD.doc                   业务需求文档（未改动）
│   └── SIA_BI_Analysis_Workbook.xlsx   原分析工作簿（未改动，月度表仍只含 4–8 月）
└── dashboard/                    Power BI 文件（未改动，见“已知限制”）
```

## 快速开始

需要 Python 3.8+ 与 poppler-utils（提供 `pdftotext`）；只有生成 Excel 时需要 `openpyxl`。

```bash
python scripts/extract_opstats.py     # 1. 提取 19 份月报
python scripts/build_db.py            # 2. 建库 + 视图 + 数据质量检查（期望 13/13 PASS）
python scripts/verify_data.py         # 3. 数值核对（期望 45/45 checks passed）
sqlite3 data/sia.db < sql/04_business_questions.sql   # 4. 看 BQ1–BQ5 结果
python scripts/export_views.py        # 5. （可选）导出给 Power BI
```

SQL 方言为 SQLite 3.35+（窗口函数、`LN()`）。迁移到 PostgreSQL / MySQL 8 时，只需改 `.headers` 等客户端指令。

## DAX → SQL 对照

| 原 DAX 度量 | SQL 位置 |
|---|---|
| Metric Value、*PY、*Δ%、PAX/RPK/ASK/YIELD/UC/UCXF/BELF | `v_period_pivot`、`v_period_kpi` |
| PLF Calc、RASK Calc、Margin Spread、UC Fuel、Safety Gap、Demand-Capacity Gap | `v_period_kpi` |
| Revenue / Cost / Profit、Volume / Price / Cost Effect、Bridge Value、Volume / Price Contribution | `v_period_kpi`（`*_sgd_m`、`*_effect_sgd_m`、`volume_contribution`） |
| M ASK、M RPK、M PLF、M RPK Growth、Demand-Capacity Gap M | `v_monthly`、`v_monthly_kpi`、`v_monthly_ytd` |
| Region LF、LF Δ pp、Worst Month、Declining Months、Consecutive Decline Months | `v_region_lf`、`v_region_summary` |
| W Impact … Weighted Score (dyn)、Rank (dyn)、Priority (dyn) | `v_priority` |
| Yield Needed、LF Needed、Scenario Revenue / Cost、Revenue / Margin Impact | `v_sensitivity`、`v_scenario`、`scenario_params` |
| DQ Checks、DQ Passed、DQ Pass Rate | `dq_checks`、`v_dq_summary` |
| DQ Color 等纯展示度量 | 属于展示层，保留在 BI 工具中 |

SQL 版修掉两个旧缺陷：月度度量不再写死 2025 / 2026 年份；`Table_Sensitivity` 与 `Table_DataQuality` 重复的表头行在源头清除，不再靠 `Check <> "Check"` 过滤。

## 主要结论（均可由 SQL 复算，详见交付文件）

- **1H FY2026/27**：运力 +3.9%、需求 +2.6%，客座率 −1.1 个百分点至 85.6%；收益率 +11.8%，单位成本 +15.6%，盈亏平衡客座率 81.8% → 84.6%，安全缓冲 4.9 → 1.0 个百分点。
- **推算旅客利润**（收益率×RPK − 单位成本×ASK，误差约 ±S$50m）：约 S$382m → S$96m；量 +S$175m、价 +S$817m、成本 −S$1,278m。
- **月度**：RPK 同比 4 月 +5.1% → 8 月 +0.5% 后，9–10 月回升到 +3.0% / +3.3%；需求—运力缺口 7 月最大（−3.15pp），10 月收窄到 −0.08pp。
- **区域**（4–10 月，客座率同比）：西南太平洋 −3.8pp、东亚 −1.5pp，7 个月全部下降；欧洲连续 5 个月下降；西亚与非洲每个月上升（平均 +3.7pp）。

结论标注为【事实】（已披露）、【推算】（公式计算）、【假设】（待验证）。所有“原因”均是假设。

## 已知限制

1. **Power BI 文件未修改。** `dashboard/` 里的 pbix 内部仍是 DAX 度量与旧数据（4–9 月）。要改用 SQL 层：在 Power BI 中导入 `exports/` 的 CSV（`v_period_kpi`、`v_monthly_kpi`、`v_region_lf` 等），视觉对象直接引用字段，不再需要写度量。我没有在 Power BI 里打开或改动过这些文件。
2. **没有仪表盘截图。** 需要在 Power BI 里导出各页 PNG / PDF。
3. **`Raw_Data/Cleaned_Data/` 是空文件夹**（上传时即为空）。
4. **`docs/SIA_BI_Analysis_Workbook.xlsx` 保持原样**，月度表只含 4–8 月；月度与区域数据以 `data/sia.db` 与 `SIA初始数据_补全.xlsx` 为准。
5. 只有 SIA 主线的客座率、ASK、RPK、客数，以及半年 / 季度的收益率与成本，**没有分航线、分区域的运力、收入和成本**。
6. 收益率与单位成本只到 0.1 分，不含燃油单位成本的变化在舍入误差内，不能据此判断非燃油成本方向。
7. 优先级评分是分析判断；本版保留原评分，问题 A 的评分建议在 11 月数据出来后复核。

## 数据来源

- Singapore Airlines，Operating Results 月度披露（2025 年 4 月–2026 年 10 月）。
- Singapore Airlines，News Release for Half-Year FY2026/27（2026 年 11 月 11 日）及整理表。

所有原始数据与披露文件版权归 Singapore Airlines 所有；本项目仅用于公开数据的分析与复现，不代表 SIA 官方口径，亦不构成投资建议。
