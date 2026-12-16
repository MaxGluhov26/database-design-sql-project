"""Export the CSV files used by the Power BI project from the SocksRock database.

Requires a running SQL Server with the database built (sql/00_build_all.sql) and
`pip install pymssql`.

Usage:  python scripts/export_powerbi_data.py <server> <user> <password>
"""
import csv
import sys
from pathlib import Path

import pymssql

OUT = Path(__file__).resolve().parent.parent / "powerbi" / "data"
QUERIES = {
    "order_lines": "SELECT Order_Number, Order_Date, Email, Coupon, Used_Coupon = CAST(Used_Coupon AS INT), ISN, Custom, Size, Price, Quantity, Line_Total, Country, City FROM dbo.V_ORDER_LINES ORDER BY Order_Number, ISN, Custom",
    "socks": "SELECT ISN, Style, Current_Price = Price FROM dbo.SOCKS ORDER BY ISN",
    "customers": "SELECT Email, Join_Date, Full_Name = CONCAT(First_Name, ' ', Last_Name) FROM dbo.ACCOUNTS ORDER BY Email",
    "reviews": "SELECT Review, Review_Date = CAST(Review_Date AS DATE), Rating, Verified_Customer = CAST(Verified_Customer AS INT), ISN, Email FROM dbo.REVIEWS ORDER BY Review",
    "sizes": "SELECT Size, Sort_Order FROM dbo.SIZES ORDER BY Sort_Order",
}

server, user, password = sys.argv[1:4]
conn = pymssql.connect(server, user, password, "SocksRock")
OUT.mkdir(parents=True, exist_ok=True)
for name, sql in QUERIES.items():
    cur = conn.cursor()
    cur.execute(sql)
    with open(OUT / f"{name}.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow([d[0] for d in cur.description])
        for row in cur:
            w.writerow(["" if v is None else (f"{v:.2f}" if hasattr(v, "quantize") else v) for v in row])
    print("wrote", name)
