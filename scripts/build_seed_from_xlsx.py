#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Rebuild data/seed/*.csv from the original star-schema workbook
(data/SIA_original_star_schema.xlsx).

This closes the loop: the seed CSVs are no longer a one-time export — they are
a reproducible artifact of the original analysis workbook. The output files
match the schema expected by scripts/build_db.py.

Standard library only (openpyxl for reading .xlsx).
"""
import csv
import os
import sys

try:
    from openpyxl import load_workbook
except ImportError:
    sys.exit("openpyxl required: pip install openpyxl")

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
XLSX = os.path.join(BASE, "data", "SIA_original_star_schema.xlsx")
SEED = os.path.join(BASE, "data", "seed")

SHEET_MAP = {
    "dim_period.csv": "Dim_Period",
    "dim_metric.csv": "Dim_Metric",
    "dim_region.csv": "Dim_Region",
    "fact_annual_metrics.csv": "Fact_AnnualMetrics",
    "priority_issues.csv": "Table_Priority",
    "priority_weights.csv": "Table_Weights",
    "sensitivity_inputs.csv": "Table_Sensitivity",
    "source_recon.csv": "Table_SourceRecon",
}


def sheet_to_rows(ws):
    rows = []
    for row in ws.iter_rows(values_only=True):
        # skip fully-empty rows
        if all(c is None for c in row):
            continue
        rows.append(["" if c is None else str(c) for c in row])
    return rows


def write_csv(name, rows):
    path = os.path.join(SEED, name)
    with open(path, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerows(rows)
    print(f"  wrote {name} ({len(rows)} rows)")


def main():
    if not os.path.exists(XLSX):
        sys.exit(f"Missing input: {XLSX}")
    wb = load_workbook(XLSX, data_only=True)
    print(f"Loaded {XLSX}")

    for out_name, sheet_name in SHEET_MAP.items():
        if sheet_name not in wb.sheetnames:
            sys.exit(f"Sheet '{sheet_name}' not found in workbook")
        rows = sheet_to_rows(wb[sheet_name])
        write_csv(out_name, rows)

    print("\nSeed CSVs rebuilt from SIA_original_star_schema.xlsx")


if __name__ == "__main__":
    main()
