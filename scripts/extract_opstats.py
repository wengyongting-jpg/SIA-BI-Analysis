#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Extract SIA *mainline* (Singapore Airlines only; Scoot and Group blocks are ignored)
monthly operating statistics from the monthly PDFs in Raw_Data/Monthly_Operations.

Each monthly release has two columns: the current year and the same month of the prior
year, plus the reported change. Both columns are kept, tagged by `basis`:
    current        -> value from the release of that month
    prior_year_col -> value for month-1yr, as restated in the following year's release
Keeping both makes cross-release consistency checks possible (see sql/05_data_quality.sql).

Requires: poppler-utils (`pdftotext`). Standard library otherwise.
Outputs : data/opstats_monthly.csv, data/opstats_region_lf.csv
"""
import csv
import os
import re
import subprocess
import sys
from datetime import date

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PDF_DIR = os.path.join(BASE, "Raw_Data", "Monthly_Operations")
OUT_DIR = os.path.join(BASE, "data")

MONTHS = {m: i for i, m in enumerate(
    ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"], 1)}
REGION_MAP = {
    "east asia": "East Asia",
    "the americas": "Americas",
    "europe": "Europe",
    "south west pacific": "South West Pacific",
    "west asia and africa": "West Asia & Africa",
}
NUM = r"-?[\d,]+(?:\.\d+)?"
LINE = re.compile(
    r"^\s*(?P<label>[A-Za-z][A-Za-z %\-\(\)/&]*?)\s{2,}"
    r"(?P<cur>" + NUM + r")\s+(?P<py>" + NUM + r")\s+(?P<chg>" + NUM + r")\s*(?P<unit>%|pts?)\s*$")
METRIC_LABELS = {
    "available seat-km (million)": ("ASK", 1.0),
    "revenue passenger-km (million)": ("RPK", 1.0),
    "passengers carried (thousand)": ("PAX", 1.0),
    "passenger load factor (%)": ("PLF", 0.01),   # stored as fraction, like the star schema
}


def f(x):
    return float(x.replace(",", ""))


def parse_pdf(path):
    txt = subprocess.run(["pdftotext", "-layout", path, "-"], capture_output=True, text=True, check=True).stdout
    # keep only the SINGAPORE AIRLINES block (stop at SCOOT or GROUP, whichever comes first)
    start = txt.index("SINGAPORE AIRLINES")
    # Defensive: SCOOT is the standard delimiter, but if SIA ever reorders
    # the release we also accept "GROUP" or "SIA GROUP" as a fallback cut.
    candidates = []
    for marker in ("SCOOT", "SIA GROUP", "GROUP"):
        try:
            candidates.append(txt.index(marker, start))
        except ValueError:
            pass
    if not candidates:
        sys.exit(f"Parse problem in {os.path.basename(path)}: no SCOOT/GROUP delimiter after SINGAPORE AIRLINES")
    end = min(candidates)
    block = txt[start:end]
    metrics, regions = {}, {}
    for line in block.splitlines():
        m = LINE.match(line)
        if not m:
            continue
        label = m.group("label").strip().lower()
        cur, py, chg = f(m.group("cur")), f(m.group("py")), f(m.group("chg"))
        if label in METRIC_LABELS:
            key, scale = METRIC_LABELS[label]
            metrics[key] = (round(cur * scale, 6), round(py * scale, 6), chg, m.group("unit"))
        elif label in REGION_MAP:
            regions[REGION_MAP[label]] = (cur / 100.0, py / 100.0, chg)
    return metrics, regions


def main():
    mon_rows, reg_rows = [], []
    files = sorted(x for x in os.listdir(PDF_DIR) if x.startswith("opstats-") and x.endswith(".pdf"))
    for fn in files:
        mm, yy = re.match(r"opstats-([a-z]{3})(\d{2})\.pdf", fn).groups()
        cur_month = date(2000 + int(yy), MONTHS[mm], 1)
        py_month = date(cur_month.year - 1, cur_month.month, 1)
        metrics, regions = parse_pdf(os.path.join(PDF_DIR, fn))
        if set(metrics) != {"ASK", "RPK", "PAX", "PLF"} or len(regions) != 5:
            sys.exit(f"Parse problem in {fn}: metrics={sorted(metrics)} regions={sorted(regions)}")
        for key, (cur, py, chg, unit) in metrics.items():
            mon_rows.append([cur_month.isoformat(), "current", key, cur, chg, unit, fn])
            mon_rows.append([py_month.isoformat(), "prior_year_col", key, py, "", "", fn])
        for rk, (cur, py, chg) in regions.items():
            reg_rows.append([cur_month.isoformat(), "current", rk, round(cur, 4), chg, fn])
            reg_rows.append([py_month.isoformat(), "prior_year_col", rk, round(py, 4), "", fn])
    with open(os.path.join(OUT_DIR, "opstats_monthly.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["month_start", "basis", "metric_key", "value", "reported_change", "change_unit", "source_file"])
        w.writerows(mon_rows)
    with open(os.path.join(OUT_DIR, "opstats_region_lf.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["month_start", "basis", "region_key", "lf", "reported_change_pp", "source_file"])
        w.writerows(reg_rows)
    print(f"{len(files)} PDFs parsed -> {len(mon_rows)} monthly rows, {len(reg_rows)} regional rows")


if __name__ == "__main__":
    main()
