"""Draw the README chart from the order-lines export used by Power BI.

Needs `pip install pandas matplotlib`.  Usage:  python scripts/make_charts.py
"""
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
lines = pd.read_csv(ROOT / "powerbi" / "data" / "order_lines.csv", parse_dates=["Order_Date"])
revenue = lines.groupby(lines.Order_Date.dt.year).Line_Total.sum() / 1e6

fig, ax = plt.subplots(figsize=(9, 3.6), dpi=200)
bars = ax.bar(revenue.index.astype(str), revenue.values, width=0.62, color="#2a78d6")
ax.bar_label(bars, labels=[f"${v:.2f}M" if v < 1 else f"${v:.1f}M" for v in revenue.values],
             padding=3, fontsize=9, color="#0b0b0b")
ax.set_title(f"Revenue by year, ${revenue.sum():.1f}M in total (synthetic data)",
             loc="left", fontsize=12, color="#0b0b0b")
ax.spines[["top", "right", "left"]].set_visible(False)
ax.spines["bottom"].set_color("#c3c2b7")
ax.tick_params(length=0, labelsize=9, colors="#52514e")
ax.set_yticks([])
fig.tight_layout()
out = ROOT / "docs" / "images" / "revenue_by_year.png"
fig.savefig(out, facecolor="white")
print("wrote", out.relative_to(ROOT))
