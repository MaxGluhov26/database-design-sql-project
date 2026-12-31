from docx import Document
from docx.shared import Pt, Inches, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
import re
import os
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/'
d=Document()
st=d.styles['Normal']; st.font.name='Calibri'; st.font.size=Pt(11)
for s,sz in (('Heading 1',18),('Heading 2',14),('Heading 3',12)):
    d.styles[s].font.name='Calibri'; d.styles[s].font.size=Pt(sz); d.styles[s].font.color.rgb=RGBColor(0x1F,0x4E,0x79)
def p(t,b=False,i=False):
    x=d.add_paragraph(); r=x.add_run(t); r.bold=b; r.italic=i; return x
def bl(items):
    for t in items: d.add_paragraph(t,style='List Bullet')
def code(t):
    x=d.add_paragraph(); r=x.add_run(t); r.font.name='Consolas'; r.font.size=Pt(8.5)
def table(rows,widths=None,header=True):
    t=d.add_table(rows=len(rows),cols=len(rows[0])); t.style='Light Grid Accent 1'
    for i,row in enumerate(rows):
        for j,c in enumerate(row):
            cell=t.cell(i,j); cell.text=''; r=cell.paragraphs[0].add_run(str(c)); r.font.size=Pt(9); r.bold=(i==0 and header)
    d.add_paragraph()
def img(path,w=6.3):
    d.add_picture(R+path,width=Inches(w)); d.paragraphs[-1].alignment=WD_ALIGN_PARAGRAPH.CENTER

t=d.add_heading('SocksRock: Database Design and Analytics',0)
p('A relational database for a custom-socks e-commerce business: conceptual design, logical and physical design in SQL Server, analytical SQL, advanced T-SQL objects and Power BI reporting.',i=True)

p('A Databases course project by a team of three (I, Max, built almost all of it), based on the public website socksrock.com. It is not affiliated with that business, and all data is synthetic.')
d.add_heading('1. Overview',1)
p('SocksRock is an online business, founded in 2003 in the United States, that designs, manufactures and sells custom socks. Its customers are mostly sports teams and companies, along with many individual buyers. Customers pick a base design, choose a size and up to three colours, optionally add text or a picture, and order at least 12 pairs of each design.')
p('This project models that business end to end:')
bl(['Business analysis and the ordering process (section 2)',
    'Conceptual design as an entity-relationship diagram and the logical model derived from it (section 3)',
    'A physical SQL Server database with constraints, lookup tables, indexes and 10 years of synthetic data (section 4)',
    'Analytical queries with group-by, nested queries, window functions and CTEs (section 5)',
    'A view layer, user-defined functions, a trigger and stored procedures (section 6)',
    'A two-page Power BI report for management and operations (section 7)',
    'Notes on using generative AI tools during the work (section 8)'])
p('The database holds 200 customer accounts, 4,583 carts, 6,890 orders and about 20,000 cart lines. The data is synthetic and covers 2015 to 2024.')
d.add_heading('Business goals',2)
bl(['Personalisation as the unique value: customers get a product that carries their own identity.',
    'Focus on sports teams, youth clubs and small organisations, who reorder regularly.',
    'Local manufacturing in the United States, which supports quality and fair employment.'])
d.add_heading('Compared with similar sites',2)
p('Custom Ink and Zazzle are broad personalisation marketplaces with advanced design tools. SocksRock focuses only on socks and sports accessories, stresses US production and offers a simpler design flow, which gives it an edge with customers who want a specialist.')

d.add_heading('2. Business process',1)
p('A customer browses base designs (promotions are shown on the home page), chooses a design and size, picks up to three colours and optionally adds text and a picture. Every design must be ordered in at least 12 pairs. Designs go into a cart that is saved to the customer account, so the cart can be completed later or ordered again. At checkout the customer signs in, optionally applies a coupon (some coupons are offered to every visitor, for example during Black November), enters the delivery address and a delivery comment, and pays by credit card.')
img('docs/diagrams/business_process.png',2.6)

d.add_heading('3. Conceptual and logical design',1)
d.add_heading('3.1 Entity-relationship diagram',2)
p('The diagram below is the physical data model in crow\'s-foot notation (PK = primary key, FK = foreign key; dashed lines are lookup tables). Source: docs/diagrams/erd.dot, rendered with Graphviz and viewable in any browser as erd.svg.')
img('docs/diagrams/erd.png',6.5)
d.add_heading('3.2 Entities and relationships',2)
table([['Entity','Purpose'],
 ['SOCKS','Catalogue design: style and list price. Base product only; there is no per-size price.'],
 ['CUSTOM_SOCKS','A customer\'s personalised version of a design: size, up to three colours, optional text and picture URL. Weak entity of SOCKS, identified by (ISN, Custom).'],
 ['ACCOUNTS','Registered customer, identified by e-mail. A person may hold several accounts.'],
 ['CARTS','A shopping cart, weak entity of ACCOUNTS. Customers can keep several carts and may apply one coupon per cart.'],
 ['CART_ITEMS','Which customised sock is in which cart and how many pairs (minimum 12). Replaces the original "Appears in" relationship attribute.'],
 ['ORDERS','Checkout of a cart: date, delivery address, comment, coupon and the card used. A cart can be ordered more than once.'],
 ['ORDER_ITEMS','What each order actually bought, with the unit price at checkout. Past orders never change when prices or carts do.'],
 ['CREDIT_CARDS','Payment cards used for orders: last four digits and expiry only.'],
 ['REVIEWS','A customer review of a design: date, 1 to 5 rating, text and a verified-purchase flag.'],
 ['SIZES, COLORS, COUNTRIES, COUPONS','Lookup tables with the allowed values.']],header=True)
d.add_heading('3.3 Main modelling decisions',2)
bl(['Size lives on CUSTOM_SOCKS, not on SOCKS. A customer can order the same design in size S and size L in one order, which a size on the base product would forbid.',
    'Colours are three positional columns (body, pattern, toe and heel), not a list. A black sock with blue stripes is a different product from a blue sock with black stripes, and a list would lose that.',
    'Only socks that are customised are ordered. The ordering process only covers personalised socks, so plain catalogue socks are not ordered directly. A first design that modelled both was simplified.',
    'The credit card links to the order only. A direct card-to-account relationship would be redundant, because the account is reachable through ORDERS, CARTS and ACCOUNTS.',
    'A cart is a separate entity from an order. Customers add items without buying, and the site remembers abandoned carts. This is also what makes abandoned-cart analysis possible.',
    'Orders keep a snapshot of their lines, unit prices and coupon (ORDER_ITEMS and ORDERS.Coupon), written by SP_CHECKOUT_CART.',
    'Picture_URL stores a link to the image rather than the image itself.',
    'Full card numbers and security codes are not stored. The database keeps a surrogate key, the last four digits and the expiry date.',
    'Passwords are stored only as a SHA-256 hash. In a production system a salted slow hash (for example bcrypt or Argon2) would be used.'])
d.add_heading('3.4 Logical model',2)
code('SOCKS (ISN, Style, Price)\nCUSTOM_SOCKS (ISN(SOCKS), Custom, Size(SIZES), Color1(COLORS), Color2(COLORS), Color3(COLORS), Custom_Text, Picture_URL)\nACCOUNTS (Email, Join_Date, First_Name, Last_Name, Phone_Number, Password_Hash)\nCARTS (Email(ACCOUNTS), Cart, Coupon(COUPONS), Cart_Total)\nCART_ITEMS ({ISN, Custom}(CUSTOM_SOCKS), {Email, Cart}(CARTS), Quantity)\nCREDIT_CARDS (Card_ID, Last_Four, Expiration_Date)\nORDERS (Order_Number, Order_Date, Country(COUNTRIES), City, Street, House_Number, Comment, Coupon(COUPONS), Card_ID(CREDIT_CARDS), {Email, Cart}(CARTS))\nORDER_ITEMS (Order_Number(ORDERS), {ISN, Custom}(CUSTOM_SOCKS), Quantity, Unit_Price)\nREVIEWS (Review, Review_Date, Rating, Review_Text, Verified_Customer, ISN(SOCKS), Email(ACCOUNTS))\nSIZES (Size, Sort_Order)   COLORS (Color)   COUNTRIES (Country)   COUPONS (Coupon)')
p('Normalisation: the tables are in third normal form, with one deliberate exception: CARTS.Cart_Total is a stored total that the trigger maintains. A person can hold several accounts, so no attribute of ACCOUNTS depends on anything but the e-mail key. Lookup tables remove repeated value lists and keep the data consistent.')
d.add_heading('3.5 Field types and estimated row size',2)
table([['Table','Fields (type, bytes)','Row size'],
 ['SOCKS','ISN INT 4, Style VARCHAR(100) 102, Price MONEY 8','114'],
 ['CUSTOM_SOCKS','ISN 4, Custom 4, Size VARCHAR(7) 9, Color1-3 VARCHAR(24) 26 each, Custom_Text VARCHAR(10) 12, Picture_URL VARCHAR(100) 102','209'],
 ['ACCOUNTS','Email VARCHAR(50) 52, Join_Date DATE 3, First_Name 22, Last_Name 52, Phone_Number VARCHAR(15) 17, Password_Hash VARBINARY(32) 34','180'],
 ['CARTS','Email 52, Cart INT 4, Coupon VARCHAR(20) 22, Cart_Total MONEY 8','86'],
 ['CART_ITEMS','ISN 4, Custom 4, Email 52, Cart 4, Quantity 4','68'],
 ['CREDIT_CARDS','Card_ID INT 4, Last_Four CHAR(4) 4, Expiration_Date DATE 3','11'],
 ['ORDERS','Order_Number 4, Order_Date 3, Country VARCHAR(60) 62, City VARCHAR(60) 62, Street VARCHAR(60) 62, House_Number 4, Comment VARCHAR(250) 252, Coupon 22, Card_ID 4, Email 52, Cart 4','531'],
 ['ORDER_ITEMS','Order_Number 4, ISN 4, Custom 4, Quantity 4, Unit_Price MONEY 8','24'],
 ['REVIEWS','Review 4, Review_Date DATETIME2(0) 6, Rating TINYINT 1, Review_Text VARCHAR(250) 252, Verified_Customer BIT 1, ISN 4, Email 52','320']])
p('A VARCHAR field takes its declared length plus 2 bytes. Field sizes reflect the real data: city names up to 18 characters, custom text up to 5 characters, phone numbers in the form +CCC AA-NNNNNNN.',i=True)

d.add_heading('4. Physical design in SQL Server',1)
p('The database is built from the scripts in the sql folder. Script 00_build_all.sql runs the others in order and is the only file needed to rebuild the database from scratch. It was tested on SQL Server 2022; the scripts are in T-SQL.')
table([['Script','Contents'],
 ['01_schema.sql','Database, lookup tables, core tables, constraints and indexes'],
 ['02_seed_data.sql','Generated from the CSV files in sql/seed_data/ by scripts/generate_seed_sql.py'],
 ['03_views.sql','V_ORDER_LINES, V_ORDER_SUMMARY, V_SOCK_RATINGS'],
 ['04_business_queries.sql','Analytical queries (section 5)'],
 ['05_functions.sql','One scalar and one table-valued function'],
 ['06_triggers.sql','Triggers that maintain CARTS.Cart_Total'],
 ['07_stored_procedures.sql','Monthly price review, checkout and cart upsert procedures'],
 ['08_data_quality_checks.sql','Cross-table checks; every one should report zero failing rows']])
d.add_heading('4.1 Integrity rules',2)
table([['Rule','Implementation'],
 ['Price must be positive','CHECK on SOCKS.Price'],
 ['Minimum 12 pairs per design in a cart','CHECK on CART_ITEMS.Quantity'],
 ['Rating is a whole number from 1 to 5','TINYINT column with a CHECK'],
 ['Valid e-mail format','CHECK on ACCOUNTS.Email'],
 ['International phone format','CHECK with LIKE patterns for 1 to 3 digit country codes'],
 ['Only the last four card digits are kept','CHAR(4) column with a CHECK'],
 ['Picture is a URL','CHECK on CUSTOM_SOCKS.Picture_URL'],
 ['Sizes, colours, countries and coupons come from fixed lists','Foreign keys to lookup tables']])
d.add_heading('4.2 Lookup tables',2)
p('SIZES is a short ordered list (X-Small to X-Large). COLORS holds the 31 available colours used by three different columns. COUNTRIES (40 values) keeps addresses consistent. COUPONS (40 values) is updated often by the marketing team without any schema change.')
d.add_heading('4.3 Indexes',2)
p('SQL Server does not index foreign keys automatically. Indexes were added on the columns that the analytical queries join and filter on: order date, the order-to-cart link, cart items by cart, order items by sock, reviews by design and date, and custom socks by size.')
d.add_heading('4.4 Data',2)
p('The synthetic dataset covers 10 years and grows from 26 orders in 2015 to 2,181 in 2024: 6,890 orders in total, shipped to 40 countries. 88% of carts carry a coupon and 1,023 carts were never ordered. The data was cleaned for this version: orders with no lines removed, one unexpired card per paying account, the verified flag kept only where a purchase came before the review, a colour typo fixed, e-mail addresses moved to example.com and passwords replaced by hashes.')

d.add_heading('5. Analytical queries',1)
p('The file sql/04_business_queries.sql has the queries below. Every query starts with the business question and how the result is used. The sales queries run against the views, which have a fixed grain so that totals are never double-counted. D1 also reads REVIEWS for the ratings.')
table([['Query','Technique','Business question'],
 ['A1','GROUP BY + HAVING','Repeat customers: customers with at least 3 orders in a year, with spending and distinct designs'],
 ['A2','GROUP BY + HAVING + TOP','Top 10 coupon customers (at least 5 coupon orders)'],
 ['A3','GROUP BY + HAVING','Do coupon orders have bigger baskets? Average order value and pairs, with and without a coupon, per year'],
 ['B1','Nested queries','Year-over-year change in pairs sold per design, relative to the latest year in the data'],
 ['B2','Nested query in HAVING','Countries that ordered more than 10 designs and spent more than the average country'],
 ['C1','LAG','Change from the customer\'s previous order'],
 ['C2','RANK, NTILE','Yearly customer ranking by orders, split into spending quartiles'],
 ['C3','LAG, running AVG, named WINDOW','Is each order above the customer\'s previous order and above their historical average?'],
 ['D1','5 chained CTEs','Do better-rated designs sell more? Rating, sales, variants and reorder gaps per design per year, segmented into Star, Hidden gem, Popular but weak and Review / discontinue']])
d.add_heading('Selected results',2)
bl(['A2: the top coupon customer placed 50 coupon orders worth $150,403.',
    'A3: coupons do not clearly lift order value. In 2021 orders without a coupon were smaller ($2,256 against $2,552), in 2024 they were also smaller ($2,472 against $2,645), but in 2019 they were larger ($2,788 against $2,565). Only 11% of orders are placed without a coupon, so the comparison is thin for the early years; the HAVING clause drops the years with too few orders.',
    'B1: in the latest year the whole business sold about 56% more pairs and every design grew. By percentage the leaders were Vintage (+104%), Animal Print (+88%) and Modern (+78%); Christmas Theme and Vintage added the most pairs. Gradient grew the least (+13%).',
    'D1: the correlation between a design\'s rating and its yearly sales (relative to the year average) is about 0.17. It rests on a median of 2 reviews per design per year, so it is weak evidence either way.',
    'Coupons have no discount value in the data, so their profitability cannot be measured.'])
d.add_heading('Example: query D1 (CTE)',2)
code('WITH YearlyRatings AS (...),\n     OrderGaps AS (... LAG(Order_Date) OVER (PARTITION BY ISN ORDER BY Order_Date) ...),\n     YearlySales AS (...),\n     Combined AS (... AVG(...) OVER (PARTITION BY Year) ...),\n     Stats AS (... Pearson correlation ...)\nSELECT ..., Segment = CASE ... END FROM Combined CROSS JOIN Stats;')
p('Window functions compare each design with the other designs in the same year, because total sales grow every year and a fixed overall average would label every recent design a star. The full query is in the script.',i=True)

d.add_heading('6. Views, functions, trigger and stored procedures',1)
d.add_heading('6.1 Views',2)
table([['View','Grain','Use'],
 ['V_ORDER_LINES','One row per order and customised sock','Flat view of the sales process; the fact table for reports. Includes year, coupon flag and line total.'],
 ['V_ORDER_SUMMARY','One row per order','Order totals, pairs and designs; used by customer-level queries.'],
 ['V_SOCK_RATINGS','One row per design','Review count, average rating, verified and low ratings. Kept apart from sales because joining reviews onto order lines would repeat every order line once per review and inflate revenue.']])
d.add_heading('6.2 Functions',2)
bl(['F_TOP_COUNTRY_FOR_SOCK(@ISN) is a scalar function that returns the country that spent the most on a design. The business can decide where a price increase or promotion works best.',
    'F_UNDERPERFORMING_CITIES(@Max_Revenue, @Year) is an inline table-valued function that returns the cities whose revenue is below a threshold, optionally for one year. The business can decide where to start a campaign or stop shipping.'])
d.add_heading('6.3 Trigger',2)
p('T_CART_ITEMS_TOTAL keeps CARTS.Cart_Total up to date after any insert, update or delete on CART_ITEMS. It is set-based, recalculates only the carts touched by the statement and sets an emptied cart to 0. A second trigger, T_SOCKS_PRICE_CART_TOTAL, recalculates affected carts when a price changes. Order numbers come from a sequence. The script demonstrates it inside a transaction that is rolled back.')
d.add_heading('6.4 Stored procedures',2)
bl(['SP_MONTHLY_PRICE_REVIEW(@Year, @Month, @Apply = 0) runs at month end. It finds the 10 designs with the lowest sales (designs with no sales count as 0) and the 10 designs rated 3 stars or below, with a MERGE that marks designs meeting both. Each criterion lowers the price by 5%, so a design in both lists is discounted twice. By default it is a dry run that only returns the proposal (design, reason, old and new price); with @Apply = 1 it updates the prices inside a transaction.',
    'SP_CHECKOUT_CART turns a cart into an order in one transaction: it copies the lines, current prices and coupon, and rejects an empty cart or an expired card. Because orders keep their own prices, the price review does not change past revenue.',
    'SP_UPSERT_CART_ITEMS(@Items) takes a table-valued parameter with the cart lines that changed and uses MERGE to update existing lines and insert new ones, in one transaction with TRY/CATCH. If any line breaks a rule (for example fewer than 12 pairs) nothing is saved, the error is logged and re-thrown to the caller.'])

d.add_heading('7. Power BI report',1)
p('The report is a Power BI Project (the multi-file .pbip format, which is plain text and works with version control) in the powerbi folder. It reads the CSV files exported from the views (powerbi/data, created by scripts/export_powerbi_data.py) and uses a star-schema model: an order-lines fact table with Socks, Customers, Sizes and Date dimensions, plus a Reviews table. Measures (revenue, pairs sold, orders, average order value, customers, year-over-year growth and coupon share) are defined once in the model.')
d.add_heading('Page 1: Executive Dashboard',2)
p('Audience: senior management. Low granularity, quick picture of the business and the effect of coupons.')
bl(['Cards: revenue ($17.8M), orders (6,890), average order value ($2,581) and average rating (2.98)',
    'Revenue (columns) and pairs sold (line) by year: revenue grew every year and more than doubled between 2022 and 2024',
    'Top 10 countries by revenue (Myanmar, Bolivia and Belize lead)',
    'Top 10 styles: revenue as columns and pairs sold as markers. Revenue and quantity share one chart without a second chart repeating the same data',
    'Average order value with and without a coupon, from 2019 (the years with at least 30 orders in each group)',
    'Year slicer'])
img('docs/images/powerbi_executive_dashboard.png',6.3)
d.add_heading('Page 2: Operations Report',2)
p('Audience: production and operations managers. High granularity, to plan what to make, in which sizes and when.')
bl(['Pivot of pairs sold by style and size, with totals, as a production plan',
    'Seasonality: pairs sold by month (a clear rise towards the end of the year, with a peak of 104,000 pairs in December)',
    'Pairs sold by size, evenly spread (183,000 to 198,000 pairs per size)',
    'Style performance table: revenue and average rating per style',
    'Slicers for year, country, coupon and size'])
img('docs/images/powerbi_operations_report.png',6.3)
p('Chart choices: a pie chart with many categories was avoided (the styles and sizes are shown as sorted bars, a pivot table and a column chart), and the quantity is shown by a second series in the same chart, so no chart repeats information that another chart already shows. To explore it interactively, open the project in Power BI Desktop (File > Open > SocksRock_Sales.pbip). The data folder path is a parameter (DataFolder) that can be changed in Transform data > Edit parameters.')

d.add_heading('8. Use of generative AI',1)
p('ChatGPT and a course assistant were used as part of the project. The AI was asked to propose a conceptual data model for the same business. The comparison with the team\'s own diagram showed:')
bl(['The AI draft produced fewer entities, was drawn as a flowchart rather than as an entity-relationship diagram, had no weak entities or inheritance, and had no review entity, although reviews are an integral part of the site.',
    'It had no cardinality explanation on the relationships.',
    'It did suggest that personalisation should be a subtype of a sock, which changed the team\'s own design from a weak entity to a dependent entity of SOCKS.'])
p('For query optimisation, the assistant\'s rewrite of the cart total trigger (a table variable of affected carts and SET NOCOUNT ON) was a real improvement and was adopted in the final trigger. Its proposed rewrite of the price-review procedure was not faster than the team\'s own version, so it was not used. The main strengths of these tools are speed and the range of options they propose; the main weakness is subtle errors, which have to be checked by someone who understands the topic, so the saving is smaller than it looks.')

d.add_heading('9. How to run the project',1)
bl(['Install SQL Server 2019 or later (a free Developer edition or a Docker image works).',
    'From the sql folder run:  sqlcmd -S localhost -E -C -i 00_build_all.sql  (SQLCMD mode in SSMS also works; version 2022 is needed for the named WINDOW clause in query C3).',
    'To regenerate the seed data from the CSV files run: python scripts/generate_seed_sql.py',
    'Open powerbi/SocksRock_Sales.pbip in Power BI Desktop and set the DataFolder parameter to the absolute path of the powerbi/data folder.'])
d.save(R+'docs/SocksRock_Database_Project_Report.docx')
print('saved')
