"""Generate PNG dashboard screenshots from exports/ CSVs (final data, Oct 2026).

Output: dashboard/screenshots/*.png
"""
from __future__ import annotations
from pathlib import Path
import pandas as pd
import matplotlib.pyplot as plt
import matplotlib.ticker as mtick

ROOT = Path(__file__).resolve().parent.parent
EX = ROOT / "exports"
OUT = ROOT / "dashboard" / "screenshots"
OUT.mkdir(parents=True, exist_ok=True)

# Editorial dark palette — matches README tone
BG = "#141210"
PANEL = "#1d1a17"
TEXT = "#f2ede4"
MUTED = "#9a8f80"
ACCENT = "#D93D09"   # warm orange
ACCENT2 = "#508C53"  # green for positive
NEUTRAL = "#7a7268"

plt.rcParams.update({
    "font.family": "DejaVu Sans",
    "axes.facecolor": PANEL,
    "figure.facecolor": BG,
    "savefig.facecolor": BG,
    "axes.edgecolor": NEUTRAL,
    "axes.labelcolor": TEXT,
    "xtick.color": TEXT,
    "ytick.color": TEXT,
    "text.color": TEXT,
    "axes.titlecolor": TEXT,
    "grid.color": "#2a2622",
    "grid.linestyle": "--",
    "grid.linewidth": 0.5,
})


def style_ax(ax, title: str, sub: str | None = None):
    ax.set_title(title, loc="left", fontsize=14, fontweight="bold", pad=14)
    if sub:
        ax.text(0, 1.02, sub, transform=ax.transAxes, fontsize=9, color=MUTED)
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.grid(True, axis="y")


# --- Load data ---
period = pd.read_csv(EX / "v_period_kpi.csv")
monthly = pd.read_csv(EX / "v_monthly_kpi.csv")
region = pd.read_csv(EX / "v_region_lf.csv")
priority = pd.read_csv(EX / "v_priority.csv")

# --- Page 1: KPI overview ---
fig, axes = plt.subplots(2, 2, figsize=(14, 9))
fig.suptitle("SIA Mainline — 1H FY2026/27 vs 1H FY2025/26", fontsize=18, fontweight="bold", x=0.02, ha="left", y=0.98)

h = period[period.period_key == "1H FY26/27"].iloc[0]
p = period[period.period_key == "1H FY25/26"].iloc[0]

# (a) ASK / RPK / Pax YoY
ax = axes[0, 0]
metrics = ["ASK", "RPK", "Pax"]
curr = [h.ask_growth * 100, h.rpk_growth * 100, h.pax_growth * 100]
bars = ax.bar(metrics, curr, color=[ACCENT, ACCENT2, NEUTRAL])
ax.axhline(0, color=TEXT, linewidth=0.8)
ax.yaxis.set_major_formatter(mtick.PercentFormatter(decimals=1))
style_ax(ax, "Capacity & demand growth", "1H YoY")
for b, v in zip(bars, curr):
    ax.text(b.get_x() + b.get_width()/2, v + (0.3 if v >= 0 else -0.8), f"{v:+.1f}%", ha="center", fontsize=10)

# (b) PLF
ax = axes[0, 1]
ax.bar(["1H FY25/26", "1H FY26/27"], [p.plf_pub * 100, h.plf_pub * 100], color=[NEUTRAL, ACCENT])
ax.set_ylim(80, 90)
ax.yaxis.set_major_formatter(mtick.PercentFormatter(decimals=1))
style_ax(ax, "Passenger load factor", "Published")
for i, v in enumerate([p.plf_pub * 100, h.plf_pub * 100]):
    ax.text(i, v + 0.2, f"{v:.1f}%", ha="center", fontsize=10)
ax.annotate(f"−1.1pp", xy=(1, h.plf_pub * 100), xytext=(1.15, h.plf_pub * 100 + 1), color=ACCENT, fontsize=10)

# (c) Yield vs unit cost
ax = axes[1, 0]
ax.bar(["Yield", "Unit cost", "Unit cost ex-fuel"], [h.yield_growth * 100, h.uc_growth * 100, h.ucxf_growth * 100],
       color=[ACCENT2, ACCENT, NEUTRAL])
ax.axhline(0, color=TEXT, linewidth=0.8)
ax.yaxis.set_major_formatter(mtick.PercentFormatter(decimals=1))
style_ax(ax, "Yield vs unit cost growth", "1H YoY, cents per ASK/RPK")
for i, v in enumerate([h.yield_growth * 100, h.uc_growth * 100, h.ucxf_growth * 100]):
    ax.text(i, v + (0.3 if v >= 0 else -0.8), f"{v:+.1f}%", ha="center", fontsize=10)

# (d) Margin bridge
ax = axes[1, 1]
labels = ["Prior\nmargin", "Volume", "Price", "Cost", "Current\nmargin"]
prior = p.margin_sgd_m
volume = h.volume_effect_sgd_m
price = h.price_effect_sgd_m
cost = h.cost_effect_sgd_m  # negative
curr = h.margin_sgd_m
ax.bar(labels, [prior, volume, price, cost, curr],
       color=[NEUTRAL, ACCENT2, ACCENT2, ACCENT, ACCENT])
ax.axhline(0, color=TEXT, linewidth=0.8)
style_ax(ax, "Passenger margin bridge", "S$ millions; derived (yield×RPK − UC×ASK)")
for i, v in enumerate([prior, volume, price, cost, curr]):
    ax.text(i, v + (15 if v >= 0 else -30), f"{v:+.0f}" if i in (1,2,3) else f"{v:.0f}", ha="center", fontsize=9)

plt.tight_layout(rect=[0, 0, 1, 0.96])
plt.savefig(OUT / "01_kpi_overview.png", dpi=140, bbox_inches="tight")
plt.close()

# --- Page 2: Monthly trend ---
fig, axes = plt.subplots(2, 1, figsize=(14, 9), sharex=True)
fig.suptitle("Monthly trend — Apr 2025 → Oct 2026", fontsize=18, fontweight="bold", x=0.02, ha="left", y=0.98)

ax = axes[0]
ax.plot(monthly.month_label, monthly.plf_pub * 100, marker="o", color=ACCENT, linewidth=2, label="PLF (current)")
ax.plot(monthly.month_label, monthly.plf_pub_py * 100, marker="o", color=NEUTRAL, linewidth=1.5, linestyle="--", label="PLF (prior year)")
ax.yaxis.set_major_formatter(mtick.PercentFormatter(decimals=0))
style_ax(ax, "Load factor by month")
ax.legend(loc="lower left", frameon=False)
plt.setp(ax.get_xticklabels(), rotation=45, ha="right")

ax = axes[1]
colors = [ACCENT if v < 0 else ACCENT2 for v in monthly.demand_capacity_gap_pp]
ax.bar(monthly.month_label, monthly.demand_capacity_gap_pp, color=colors)
ax.axhline(0, color=TEXT, linewidth=0.8)
style_ax(ax, "Demand–capacity gap", "RPK growth − ASK growth, pp (negative = demand lagging)")
plt.setp(ax.get_xticklabels(), rotation=45, ha="right")

plt.tight_layout(rect=[0, 0, 1, 0.96])
plt.savefig(OUT / "02_monthly_trend.png", dpi=140, bbox_inches="tight")
plt.close()

# --- Page 3: Regional ---
fig, ax = plt.subplots(figsize=(14, 7))
sub = region[(region.fiscal_year == "FY2026/27")].copy()
pivot = sub.pivot(index="month_label", columns="region_key", values="lf_delta_pp")
# reorder months
order = sub[["month_label"]].drop_duplicates().merge(
    pd.DataFrame({"month_label": sub.month_label.unique()}), on="month_label"
)
pivot = pivot.reindex(sub[["month_label"]].drop_duplicates().month_label.tolist())
colors = {"East Asia": ACCENT, "South West Pacific": "#E4C8A1", "Europe": "#EDA735",
          "Americas": NEUTRAL, "West Asia & Africa": ACCENT2}
for col in pivot.columns:
    ax.plot(pivot.index, pivot[col], marker="o", linewidth=2, label=col, color=colors.get(col, NEUTRAL))
ax.axhline(0, color=TEXT, linewidth=0.8)
ax.yaxis.set_major_formatter(mtick.PercentFormatter(decimals=0))
ax.set_ylabel("Load factor YoY (pp)")
style_ax(ax, "Regional load factor — YoY change (pp)", "Apr–Oct FY2026/27 vs prior year")
ax.legend(loc="lower left", frameon=False, ncol=5)
plt.setp(ax.get_xticklabels(), rotation=45, ha="right")
plt.tight_layout()
plt.savefig(OUT / "03_regional.png", dpi=140, bbox_inches="tight")
plt.close()

# --- Page 4: Priority ---
fig, ax = plt.subplots(figsize=(14, 7))
p = priority.sort_values("weighted_score", ascending=True)
ax.barh(p.issue_key + " — " + p.business_issue.str.slice(0, 60) + "…", p.weighted_score,
        color=[ACCENT if "P1" in x else ("#EDA735" if "P2" in x else NEUTRAL) for x in p.priority_dyn])
ax.set_xlabel("Weighted score (impact × controllability × confidence × feasibility)")
ax.set_xlim(0, 5)
style_ax(ax, "Issue priority — 1H FY2026/27", "Ranked by composite score; P1 = act now, P2 = analyse then act, P3 = monitor")
for i, (s, pr) in enumerate(zip(p.weighted_score, p.priority_dyn)):
    ax.text(s + 0.05, i, pr, va="center", fontsize=9, color=TEXT)
plt.tight_layout()
plt.savefig(OUT / "04_priority.png", dpi=140, bbox_inches="tight")
plt.close()

print("Generated:")
for f in sorted(OUT.glob("*.png")):
    print(" ", f.relative_to(ROOT), f.stat().st_size, "bytes")
