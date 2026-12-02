# SIA 主线 BI：Business Performance & Operational Efficiency Analysis

[![CI](https://github.com/wengyongting-jpg/SIA-BI-Analysis/actions/workflows/ci.yml/badge.svg)](https://github.com/wengyongting-jpg/SIA-BI-Analysis/actions/workflows/ci.yml)

基于新加坡航空（SIA）公开披露数据的商业分析：一个可复现的 SQL 指标层 + KPI / 区域 / 单位经济 / 问题优先级分析。仅使用公开数据，SIA 主线与酷航 / 集团严格分开。

分析周期：1H FY2026/27 vs 1H FY2025/26（4–9 月）；月度与区域数据更新至 **2026 年 10 月**（官方月度运营披露）。

## 30 秒运行

依赖：Python 3.8+、poppler-utils（提供 `pdftotext`）；生成 Excel 时另需 `openpyxl`。SQL 方言为 SQLite 3.35+。

```bash
python scripts/extract_opstats.py     # 解析 19 份官方月报 → CSV
python scripts/build_db.py            # 建 sia.db + 视图 + 13 项数据质量检查（期望 13/13 PASS）
python scripts/verify_data.py         # 45 项数值核对（期望 45/45 通过）
sqlite3 data/sia.db < sql/04_business_questions.sql   # 查看 BQ1–BQ5
python scripts/export_views.py        # 可选：导出视图 CSV，供 Power BI 直接导入
```

## 项目结构

```
Raw_Data/     官方月度运营 PDF ×19、半年业绩整理表
scripts/      提取 / 建库 / 核对 / 导出 脚本
sql/          01_schema → 05_data_quality（星型模型、KPI、优先级、BQ、数据质量）
data/         sia.db（SQLite 真源）、提取 CSV、星型模型 Excel
exports/      视图导出 CSV（BI 工具可直接导入）
docs/         KPI 定义、数据字典、BQ1–BQ5 洞察、建议、验收、复现
dashboard/     Power BI 文件（见"已知边界"）
```

## 证据

- 数值核对 **45 / 45 通过**（`scripts/verify_data.py`）。
- 数据质量检查 **13 / 13 通过**（`sql/05_data_quality.sql`）。
- 全部 KPI 与 BQ 结论均可由 `sql/04_business_questions.sql` 在 `data/sia.db` 上复算。

### 主要结论（均可在 SQL 复算）

标注约定：**事实** = 已披露；**推算** = 由披露公式计算；**假设** = 待验证。所有"原因"表述均为假设。

- **事实 · 1H FY2026/27**：运力 +3.9%、需求 +2.6%，客座率 −1.1pp 至 85.6%；收益率 +11.8%，单位成本 +15.6%；盈亏平衡客座率 81.8% → 84.6%；安全缓冲 4.9 → 1.0pp。
- **推算 · 旅客利润**（收益率×RPK − 单位成本×ASK，误差 ±S$50m）：约 S$382m → S$96m；量 +S$175m、价 +S$817m、成本 −S$1,278m。
- **事实 · 月度**：RPK 同比 4 月 +5.1% → 8 月 +0.5% 后，9–10 月回升至 +3.0% / +3.3%；需求—运力缺口 7 月最大（−3.15pp），10 月收窄至 −0.08pp。
- **事实 · 区域**（4–10 月，客座率同比）：西南太平洋 −3.8pp、东亚 −1.5pp，7 个月全部下降；欧洲连续 5 个月下降；西亚与非洲每月上升（平均 +3.7pp）。

## 已知边界

1. **Power BI 文件未改。** `dashboard/` 内 `.pbix` 仍是 DAX 度量与旧数据（4–9 月）。要切到 SQL 层：在 Power BI 中导入 `exports/` 的 CSV（`v_period_kpi`、`v_monthly_kpi`、`v_region_lf` 等），视觉对象直接引用字段。
2. **没有仪表盘截图。** 需在 Power BI 中导出各页 PNG / PDF。
3. `Raw_Data/Cleaned_Data/` 上传时即为空文件夹。
4. `docs/SIA_BI_Analysis_Workbook.xlsx` 月度表仅含 4–8 月；月度与区域数据以 `data/sia.db` 与 `SIA初始数据_补全.xlsx` 为准。
5. 仅披露主线客座率、ASK、RPK、客数，以及半年 / 季度的收益率与单位成本；**没有分航线、分区域的运力、收入和成本**，因此无法评估区域盈利。
6. 收益率与单位成本只披露到 0.1 分，非燃油单位成本变化落在舍入误差内，无法据此判断非燃油成本方向。
7. 优先级评分为分析判断；问题 A 的评分建议在 11 月数据出来后复核。

## 数据来源

- Singapore Airlines，Operating Results 月度披露（2025 年 4 月 – 2026 年 10 月）。
- Singapore Airlines，News Release for Half-Year FY2026/27（2026-11-11）及整理表。

所有原始数据与披露文件版权归 Singapore Airlines 所有；本项目仅用于公开数据的分析与复现，不代表 SIA 官方口径，亦不构成投资建议。
