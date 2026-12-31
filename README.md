# SocksRock: Database Design and Analytics

**You pick the sock, the colours and the text. This is the database that keeps track of it all, and the analysis of what sells.**

*A Databases course project · 2024 · team of three*

![Power BI executive dashboard: revenue, orders, countries, styles and coupons](docs/images/powerbi_executive_dashboard.png)

![Power BI operations report: pairs by style and size, and monthly seasonality](docs/images/powerbi_operations_report.png)

SocksRock sells custom socks online: you pick a base design, a size, up to three colours, maybe some text or a picture, and order at least 12 pairs. It was a team project and I built almost all of it, from the ordering process and data model to a SQL Server database, analytical queries and a two-page Power BI report.

It's a course exercise based on the public site socksrock.com. I'm not affiliated with them. All the data is made up, and I cleaned it for this version (card expiry, review verification, typos, empty orders).

**Tools:** SQL Server 2022 (T-SQL), Power BI (PBIP, DAX), Python, Graphviz

## Questions I asked the data

**Which designs grew most in the latest year?** The whole business sold about 56% more pairs, so the interesting part is who beat that.

| Design | Pairs, 2023 | Pairs, 2024 | Growth |
|---|---:|---:|---:|
| Vintage | 5,099 | 10,413 | +104% |
| Animal Print | 4,705 | 8,858 | +88% |
| Modern | 5,965 | 10,637 | +78% |

**Who are the best coupon customers?** (top 3 of 10)

| Customer | Coupon orders | Spent | Average order |
|---|---:|---:|---:|
| AyuMax@example.com | 50 | $150,403 | $3,008 |
| MyaBoo@example.com | 44 | $137,016 | $3,114 |
| JakDun@example.com | 42 | $130,536 | $3,108 |

**Is each order bigger than the customer's usual?** A named window keeps this short:

```sql
SELECT  Email, Order_Number, Order_Date, Order_Total,
        Prior_Avg = CAST(AVG(Order_Total) OVER (W ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS DECIMAL(10,2))
FROM    dbo.V_ORDER_SUMMARY
WINDOW  W AS (PARTITION BY Email ORDER BY Order_Date, Order_Number)
ORDER BY Email, Order_Date;
```

| Email | Order | Date | Total | Average before it |
|---|---:|---|---:|---:|
| AarBes@example.com | 6706 | 2017-07-20 | 2,529.00 | NULL |
| AarBes@example.com | 5594 | 2017-09-17 | 1,012.00 | 2,529.00 |
| AarBes@example.com | 4785 | 2017-11-14 | 2,938.70 | 1,770.50 |

**Do coupon orders have bigger baskets?** No consistent pattern: higher in 2021, 2023 and 2024, lower in 2019, 2020 and 2022. The data has no discount values, so I can't say whether coupons pay off.

**Do better-rated designs sell more?** Barely (correlation about 0.17), and that rests on a median of 2 reviews per design per year, so I wouldn't bet on it.

All the queries, each starting with its business question, are in [`sql/04_business_queries.sql`](sql/04_business_queries.sql).

## Things the database takes care of

- **Views with one clear grain.** Order lines, orders and ratings are separate, so a join never counts revenue twice.
- **History stays put.** Checkout copies the lines, prices and coupon onto the order. A later price change leaves past revenue alone.
- **Bad input is rejected.** CHECK constraints and foreign keys guard the rules, and the cart upsert saves everything or nothing.
- **Price changes are previewed first.** The monthly review is a dry run unless you ask it to apply.
- **Checks you can run.** [`sql/08_data_quality_checks.sql`](sql/08_data_quality_checks.sql) covers cross-table rules and should report zero everywhere.
- **No card numbers.** Only the last four digits and expiry are stored. Passwords are hashes (in production I'd use bcrypt or Argon2).

## Design choices

- **Size lives on the custom sock, not the design,** so one order can have the same design in S and in L.
- **Three colour columns, not a list.** A black sock with blue stripes isn't a blue sock with black stripes.
- **Carts and orders are separate,** which keeps abandoned carts around to study (1,023 of them).

![Entity-relationship diagram](docs/diagrams/erd.png)

The [ordering process diagram](docs/diagrams/business_process.png) shows where all this starts.

## The Power BI report

It's saved as a Power BI Project (PBIP), so every measure and visual is plain text in Git. The **Executive dashboard** covers revenue, orders, ratings, coupons, countries and styles. The **Operations report** covers pairs by style and size and monthly seasonality, for production planning.

## Run it yourself

With SQL Server 2022, from the `sql` folder:

```bash
sqlcmd -S localhost -E -C -i 00_build_all.sql
```

No SQL Server? From the repo root, with Docker:

```bash
docker run -d --name socksrock -e ACCEPT_EULA=Y -e MSSQL_SA_PASSWORD='Str0ng!Passw0rd' -v "$PWD:/repo" mcr.microsoft.com/mssql/server:2022-latest
sleep 30
docker exec -w /repo/sql socksrock /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P 'Str0ng!Passw0rd' -C -b -i 00_build_all.sql
```

For the report, open `powerbi/SocksRock_Sales.pbip` in Power BI Desktop, go to **Transform data > Edit parameters**, and set `DataFolder` (default `C:\SocksRock\powerbi\data\`) to your `powerbi\data` folder, ending with a backslash.

## What's where

| Folder | Inside |
|---|---|
| [`sql/`](sql/) | Schema, seed data, views, queries, functions, trigger, procedures and checks |
| [`scripts/`](scripts/) | Python: seed generator, Power BI export and report builder |
| [`powerbi/`](powerbi/) | The Power BI project and the CSV files it reads |
| [`docs/`](docs/) | [Full report (PDF)](docs/SocksRock_Database_Project_Report.pdf) and diagrams |
