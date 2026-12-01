#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Export the SQL views to exports/*.csv so Power BI (or any BI tool) can import them
instead of recreating DAX measures. Standard library only."""
import csv, os, sqlite3

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DB = os.path.join(BASE, "data", "sia.db")
OUT = os.path.join(BASE, "exports")
OBJECTS = ["v_period_kpi", "v_monthly_kpi", "v_monthly_ytd", "v_region_lf", "v_region_summary",
           "v_priority", "v_sensitivity", "dq_checks", "dim_period", "dim_metric", "dim_month", "dim_region"]

def main():
    os.makedirs(OUT, exist_ok=True)
    con = sqlite3.connect(DB)
    for name in OBJECTS:
        cur = con.execute(f"SELECT * FROM {name}")
        cols = [d[0] for d in cur.description]
        with open(os.path.join(OUT, name + ".csv"), "w", newline="", encoding="utf-8-sig") as fh:
            w = csv.writer(fh); w.writerow(cols)
            for row in cur:
                w.writerow(["" if v is None else v for v in row])
    print(f"exported {len(OBJECTS)} objects to exports/")

if __name__ == "__main__":
    main()
