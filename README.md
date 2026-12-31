# SocksRock: Database Design and Analytics

**You pick the sock, the colours and the text. This is the database that has to keep track of it all, and the analysis of what sells.**

*A Databases course project · 2024 · team of three*

![Revenue by year](docs/images/revenue_by_year.png)

---

## The short version

SocksRock sells custom socks online. Customers pick a base design, choose a size and up to three colours, optionally add text or a picture, and order at least 12 pairs. It was a team project and I built almost all of it. I modelled the business from start to finish: the ordering process, the data model, a working SQL Server database, analytical queries, and a two-page Power BI report on top. This repo is the cleaned-up English version of our three course submissions.

It's a course exercise based on the public site socksrock.com. I'm not affiliated with them, and every order, customer and card number here is made up.

| | |
|---|---|
| **Tools** | SQL Server 2022 (T-SQL) · Power BI (PBIP, DAX) · Python (pandas, python-docx) · Graphviz |
| **Skills** | Relational modelling (ERD, normalisation) · constraints and indexing · GROUP BY/HAVING, nested queries, window functions, CTEs · views, UDFs, triggers, stored procedures · KPI and dashboard design |

## What's in the database

- **Core model:** 200 customer accounts, 4,583 carts, 7,000 orders and about 20,000 cart lines. The data is synthetic and covers 2015 to 2024.
- **Sales view:** 6,890 orders with items are used for the reports. Orders ship to 40 countries.
- **Integrity in the database itself:** CHECK constraints for positive prices, the 12-pair minimum, ratings from 1 to 5, e-mail and phone formats, and foreign keys to lookup tables (sizes, colours, countries, coupons).
- **Logic in the database:** a trigger keeps each cart total up to date, a monthly price-review procedure (dry run by default), and a cart upsert procedure that uses a table-valued parameter and rolls back the whole call if any line breaks a rule.

![SocksRock entity-relationship diagram](docs/diagrams/erd.png)

## Some findings from the analysis

| Question | What the queries showed |
|---|---|
| Do coupons raise the basket? | No consistent effect. Average order value with a coupon was higher in some years (2021, 2023, 2024) and lower in others (2019, 2020, 2022). |
| Does a design's rating drive its sales? | Barely. The correlation between rating and yearly sales is about 0.17. |
| Which designs grew most in the latest year? | Vintage (+104%), Christmas Theme (+75%) and Music Theme (+71%). Gradient grew the least (+13%). |
| Where is revenue coming from? | Revenue grew every year and more than doubled between 2022 and 2024. Total revenue in the data is about $17.8M. |

Full query list and reasoning: [`sql/04_business_queries.sql`](sql/04_business_queries.sql). Each query starts with the business question it answers.

Here's one of the queries. It compares each order with the customer's own history:

```sql
SELECT  Email, Order_Number, Order_Total,
        Prior_Avg = AVG(Order_Total) OVER (W ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING)
FROM    dbo.V_ORDER_SUMMARY
WINDOW  W AS (PARTITION BY Email ORDER BY Order_Date, Order_Number);
```

## Things worth knowing before you trust a number

- **The data has holes.** 4,839 of 7,000 orders were paid with an already expired card, all 151 cards are shared between accounts, and 29 of 316 "verified customer" reviews have no matching order. [`sql/08_data_quality_checks.sql`](sql/08_data_quality_checks.sql) counts these.
- **There's no price history.** Orders are valued at today's list price, so applying a price change would rewrite past revenue. If I redid it, each order line would store its price at checkout.
- **The first version had real bugs.** The first cart-total trigger only worked on updates, and the value checks were triggers that printed an error and let the bad row through. The version here uses a set-based trigger and CHECK constraints.

## The Power BI report

The report is a Power BI Project (PBIP), so it's stored as plain text and works with Git.

| Page | Who it's for | What it answers |
|---|---|---|
| **Executive dashboard** | Management | Revenue, orders, average order value and rating, the effect of coupons, top countries and top styles. |
| **Operations report** | Production planners | Pairs sold by style and size as a production plan, monthly seasonality (December peaks), and the style performance table. |

Chart choices were deliberate: no pie chart with many slices, and quantity shows as a second series on the same chart so no chart repeats another.

## How the data model came together

- **Size lives on the custom sock, not on the base design.** That way one order can contain the same design in size S and size L.
- **Colours are three positional columns, not a list.** A black sock with blue stripes is a different product from the reverse.
- **Cart and order are separate entities.** Customers can leave items in a cart without buying, and the site remembers abandoned carts (973 of them in the data).
- **Credit cards link to the order, not the account.** The account is reachable through orders and carts already, so a direct link would only repeat data.
- **CVV is never stored, and passwords are stored only as hashes.** In a production system I'd use a salted slow hash such as bcrypt or Argon2.

The full write-up with the reasoning, field sizes and limits is in [`docs/SocksRock_Database_Project_Report.docx`](docs/SocksRock_Database_Project_Report.docx).

## Repo map

| Folder | What's inside |
|---|---|
| [`sql/`](sql/) | The database: schema, seed data, views, queries, functions, trigger, stored procedures and data-quality checks. Start with `00_build_all.sql`. |
| [`sql/seed_data/`](sql/seed_data/) | The CSV files the seed script is generated from. |
| [`scripts/`](scripts/) | Python: seed-data generator, Power BI data export, and the report builder. |
| [`powerbi/`](powerbi/) | The Power BI project (PBIP, semantic model, report) and the CSV data it reads. |
| [`docs/`](docs/) | The written report and the diagrams (ERD and business process), as `.dot`, `.svg` and `.png`. |

## Run it yourself

```bash
# From the sql folder, with SQL Server 2019+ (2022 is needed for the WINDOW clause in query C3)
sqlcmd -S localhost -E -C -i 00_build_all.sql
```

To open the report, install Power BI Desktop, open `powerbi/SocksRock_Sales.pbip`, and point the `DataFolder` parameter at the `powerbi/data` folder.
