#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Build data/sia.db (SQLite) from the seed CSVs and the extracted monthly CSVs, then create
the SQL views and run the data-quality checks.

Standard library only. Order:  python scripts/extract_opstats.py  ->  python scripts/build_db.py
"""
import csv
import os
import sqlite3
from datetime import date

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(BASE, "data")
SEED = os.path.join(DATA, "seed")
SQLDIR = os.path.join(BASE, "sql")
DB = os.path.join(DATA, "sia.db")


def read_csv(path):
    with open(path, newline="", encoding="utf-8") as fh:
        r = csv.reader(fh)
        header = next(r)
        return header, [row for row in r if row]


def val(x):
    """Blank -> NULL (missing stays missing, never 0); numeric strings -> float/int."""
    if x is None or x == "":
        return None
    try:
        f = float(x)
        return int(f) if f.is_integer() and "." not in x else f
    except ValueError:
        return x


def load(con, table, path, cols=None):
    _, rows = read_csv(path)
    if cols is not None:
        rows = [[r[i] for i in cols] for r in rows]
    n = len(rows[0])
    con.executemany(f"INSERT INTO {table} VALUES ({','.join('?' * n)})", [[val(c) for c in r] for r in rows])


def run_sql(con, name):
    with open(os.path.join(SQLDIR, name), encoding="utf-8") as fh:
        con.executescript(fh.read())


def main():
    if os.path.exists(DB):
        os.remove(DB)
    con = sqlite3.connect(DB)
    run_sql(con, "01_schema.sql")

    # dimensions and published period facts (seed CSVs exported once from the original star schema)
    load(con, "dim_period", os.path.join(SEED, "dim_period.csv"))
    load(con, "dim_metric", os.path.join(SEED, "dim_metric.csv"))
    load(con, "dim_region", os.path.join(SEED, "dim_region.csv"))
    load(con, "fact_annual_metrics", os.path.join(SEED, "fact_annual_metrics.csv"))
    load(con, "priority_issues", os.path.join(SEED, "priority_issues.csv"), cols=[0, 1, 2, 3, 4, 5, 7])
    load(con, "priority_weights", os.path.join(SEED, "priority_weights.csv"))
    load(con, "sensitivity_inputs", os.path.join(SEED, "sensitivity_inputs.csv"))
    load(con, "source_recon", os.path.join(SEED, "source_recon.csv"))

    # monthly facts extracted from the official monthly PDFs
    _, mon = read_csv(os.path.join(DATA, "opstats_monthly.csv"))
    _, reg = read_csv(os.path.join(DATA, "opstats_region_lf.csv"))
    months = sorted({r[0] for r in mon} | {r[0] for r in reg})
    for ms in months:
        y, m, _ = (int(p) for p in ms.split("-"))
        fy_start = y if m >= 4 else y - 1
        con.execute(
            "INSERT INTO dim_month VALUES (?,?,?,?,?,?)",
            (ms, y, m, date(y, m, 1).strftime("%b-%Y"), f"FY{fy_start}/{str(fy_start + 1)[2:]}",
             m - 3 if m >= 4 else m + 9),
        )
    con.executemany("INSERT INTO fact_monthly VALUES (?,?,?,?,?,?,?)",
                    [[r[0], r[1], r[2], val(r[3]), val(r[4]), r[5] or None, r[6]] for r in mon])
    con.executemany("INSERT INTO fact_region_lf VALUES (?,?,?,?,?,?)",
                    [[r[0], r[1], r[2], val(r[3]), val(r[4]), r[5]] for r in reg])
    con.commit()

    for name in ("02_kpi_views.sql", "03_priority_scenario_views.sql", "05_data_quality.sql"):
        run_sql(con, name)
    con.commit()

    n_fail = con.execute("SELECT failed FROM v_dq_summary").fetchone()[0]
    checks, passed, failed, info = con.execute("SELECT * FROM v_dq_summary").fetchone()
    print(f"sia.db built: {len(months)} months in dim_month | data-quality {passed}/{checks} PASS, {failed} FAIL, {info} INFO")
    con.close()
    return 1 if n_fail else 0


if __name__ == "__main__":
    raise SystemExit(main())
