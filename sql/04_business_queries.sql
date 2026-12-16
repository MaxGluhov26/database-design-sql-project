/* =============================================================================
   SocksRock - 04_business_queries.sql
   Analytical queries that answer business questions for the SocksRock team.
   Each query starts with the question it answers and how the business uses it.
   Sections:
     A. Aggregations with GROUP BY / HAVING
     B. Nested (sub-)queries
     C. Window functions
     D. Multi-step analysis with CTEs
   ============================================================================= */
USE SocksRock;
GO

/* =============================================================================
   A. AGGREGATIONS WITH GROUP BY / HAVING
   ============================================================================= */

/* A1. Repeat customers per year
   Question : For every customer and year, how many orders did they place, how
              much did they spend and how many different custom designs did
              they buy? Only customers with at least 3 orders that year.
   Use      : Spot loyal customers each year and whether they reorder the same
              design or keep creating new ones. */
SELECT      Customer          = O.Email,
            [Year]            = YEAR(O.Order_Date),
            Orders            = COUNT(DISTINCT O.Order_Number),
            Spending          = SUM(CI.Quantity * S.Price),
            Distinct_Designs  = COUNT(DISTINCT CONCAT(CI.ISN, '-', CI.Custom))
FROM        dbo.ORDERS      AS O
JOIN        dbo.CART_ITEMS  AS CI ON CI.Email = O.Email AND CI.Cart = O.Cart
JOIN        dbo.SOCKS       AS S  ON S.ISN = CI.ISN
GROUP BY    O.Email, YEAR(O.Order_Date)
HAVING      COUNT(DISTINCT O.Order_Number) >= 3
ORDER BY    [Year], Spending DESC;
GO

/* A2. Top 10 coupon customers
   Question : Which 10 customers spent the most on orders where a coupon was
              used (customers with at least 5 coupon orders)?
   Use      : Identify the customers who respond best to coupons and target
              them in the next campaign. */
SELECT TOP (10)
            Customer           = O.Email,
            Coupon_Orders      = COUNT(DISTINCT O.Order_Number),
            Coupon_Spending    = SUM(CI.Quantity * S.Price),
            Avg_Order_Value    = SUM(CI.Quantity * S.Price) / COUNT(DISTINCT O.Order_Number)
FROM        dbo.ORDERS      AS O
JOIN        dbo.CARTS       AS C  ON C.Email = O.Email AND C.Cart = O.Cart
JOIN        dbo.CART_ITEMS  AS CI ON CI.Email = C.Email AND CI.Cart = C.Cart
JOIN        dbo.SOCKS       AS S  ON S.ISN = CI.ISN
WHERE       C.Coupon IS NOT NULL
GROUP BY    O.Email
HAVING      COUNT(DISTINCT O.Order_Number) >= 5
ORDER BY    Coupon_Spending DESC, Customer;
GO

/* A3. Do coupons increase basket size?
   Question : Per year, what is the average order value and pairs per order
              with and without a coupon?
   Use      : Decide whether coupons pay for themselves. */
SELECT      Order_Year,
            Coupon            = CASE Used_Coupon WHEN 1 THEN 'With coupon' ELSE 'No coupon' END,
            Orders            = COUNT(*),
            Avg_Order_Value   = CAST(AVG(Order_Total) AS DECIMAL(10, 2)),
            Avg_Pairs         = CAST(AVG(CAST(Pairs AS DECIMAL(10, 2))) AS DECIMAL(10, 1))
FROM        dbo.V_ORDER_SUMMARY
GROUP BY    Order_Year, Used_Coupon
HAVING      COUNT(*) >= 30          -- ignore years with too few orders to compare
ORDER BY    Order_Year, Used_Coupon DESC;
GO

/* =============================================================================
   B. NESTED QUERIES
   ============================================================================= */

/* B1. Year-over-year change in pairs sold per design
   Question : For every base sock design, how did pairs sold in the latest full
              year in the data compare with the year before?
   Use      : See which designs are gaining or losing popularity and by how much.
   Note     : The reference year is taken from the data (not GETDATE()), so the
              query keeps working on a historical dataset. */
SELECT      S.ISN,
            S.Style,
            Pairs_Last_Year   = ISNULL(LY.Pairs, 0),
            Pairs_Prior_Year  = ISNULL(PY.Pairs, 0),
            YoY_Change        = ISNULL(LY.Pairs, 0) - ISNULL(PY.Pairs, 0),
            YoY_Change_Pct    = CAST(100.0 * (ISNULL(LY.Pairs, 0) - PY.Pairs) / NULLIF(PY.Pairs, 0) AS DECIMAL(6, 1))
FROM        dbo.SOCKS AS S
LEFT JOIN   (   SELECT  ISN, Pairs = SUM(Quantity)
                FROM    dbo.V_ORDER_LINES
                WHERE   Order_Year = (SELECT MAX(YEAR(Order_Date)) FROM dbo.ORDERS)
                GROUP BY ISN
            ) AS LY ON LY.ISN = S.ISN
LEFT JOIN   (   SELECT  ISN, Pairs = SUM(Quantity)
                FROM    dbo.V_ORDER_LINES
                WHERE   Order_Year = (SELECT MAX(YEAR(Order_Date)) - 1 FROM dbo.ORDERS)
                GROUP BY ISN
            ) AS PY ON PY.ISN = S.ISN
ORDER BY    YoY_Change DESC;
GO

/* B2. Countries with broad demand and above-average spending
   Question : Which countries ordered more than 10 different sock designs AND
              spent more in total than the average country?
   Use      : Shortlist countries for a local warehouse or production site. */
SELECT      Country,
            Designs_Ordered  = COUNT(DISTINCT ISN),
            Orders           = COUNT(DISTINCT Order_Number),
            Revenue          = SUM(Line_Total)
FROM        dbo.V_ORDER_LINES
GROUP BY    Country
HAVING      COUNT(DISTINCT ISN) > 10
        AND SUM(Line_Total) > (
                SELECT  AVG(Country_Revenue)
                FROM    (   SELECT  Country_Revenue = SUM(Line_Total)
                            FROM    dbo.V_ORDER_LINES
                            GROUP BY Country
                        ) AS Per_Country
            )
ORDER BY    Revenue DESC;
GO

/* =============================================================================
   C. WINDOW FUNCTIONS
   ============================================================================= */

/* C1. Change from the customer's previous order  (LAG)
   Question : For each customer, how much more or less did each order cost
              than their previous order?
   Use      : Find customers whose orders are growing, and those who suddenly
              order less (churn risk). */
SELECT      Email,
            Order_Number,
            Order_Date,
            Order_Total,
            Previous_Total  = LAG(Order_Total) OVER (PARTITION BY Email ORDER BY Order_Date, Order_Number),
            Difference      = Order_Total
                              - LAG(Order_Total) OVER (PARTITION BY Email ORDER BY Order_Date, Order_Number)
FROM        dbo.V_ORDER_SUMMARY
ORDER BY    Email, Order_Date, Order_Number;
GO

/* C2. Yearly customer ranking and spending quartiles  (RANK, NTILE)
   Question : Each year, rank customers by number of orders and split them into
              spending quartiles (1 = top 25%).
   Use      : Compare years: were there many big spenders? Many orders but low
              spend? */
SELECT      Email,
            Full_Name,
            Order_Year,
            Orders,
            Spending,
            Rank_By_Orders    = RANK()   OVER (PARTITION BY Order_Year ORDER BY Orders DESC),
            Spending_Quartile = NTILE(4) OVER (PARTITION BY Order_Year ORDER BY Spending DESC)
FROM        (   SELECT  OS.Email,
                        Full_Name  = CONCAT(A.First_Name, ' ', A.Last_Name),
                        OS.Order_Year,
                        Orders     = COUNT(*),
                        Spending   = SUM(OS.Order_Total)
                FROM    dbo.V_ORDER_SUMMARY AS OS
                JOIN    dbo.ACCOUNTS        AS A ON A.Email = OS.Email
                GROUP BY OS.Email, A.First_Name, A.Last_Name, OS.Order_Year
            ) AS Yearly
ORDER BY    Order_Year, Rank_By_Orders, Spending_Quartile, Email;
GO

/* C3. Is each order above the customer's own history?  (LAG + running AVG)
   Question : For each order, is it bigger than the previous one, and is it
              above the average of all the customer's earlier orders?
   Use      : Track whether a customer's purchasing is trending up or down. */
SELECT      Email,
            Order_Number,
            Order_Date,
            Order_Total,
            Vs_Previous      = CASE
                                 WHEN LAG(Order_Total) OVER W IS NULL THEN NULL
                                 WHEN Order_Total > LAG(Order_Total) OVER W THEN 'Higher'
                                 WHEN Order_Total < LAG(Order_Total) OVER W THEN 'Lower'
                                 ELSE 'Same'
                               END,
            Prior_Avg        = CAST(AVG(Order_Total) OVER (W ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING)
                                    AS DECIMAL(10, 2)),
            Vs_Prior_Avg     = CASE
                                 WHEN LAG(Order_Total) OVER W IS NULL THEN NULL
                                 WHEN Order_Total > AVG(Order_Total) OVER (W ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING)
                                     THEN 'Above'
                                 ELSE 'Below'
                               END
FROM        dbo.V_ORDER_SUMMARY
WINDOW      W AS (PARTITION BY Email ORDER BY Order_Date, Order_Number)   -- SQL Server 2022+
ORDER BY    Email, Order_Date, Order_Number;
GO

/* =============================================================================
   D. MULTI-STEP ANALYSIS WITH CTEs
   ============================================================================= */

/* D1. Do better-rated designs sell more?
   Question : For every design and year, compare the average rating with pairs
              sold, number of personalised variants ordered and how often the
              design is ordered (average days between orders). Then measure
              the overall correlation between rating and sales and flag the
              outliers.
   Use      : Find designs worth producing more of (high rating, low sales =
              under-marketed) and designs to fix or drop (low rating, high sales).
   Steps    :
     YearlyRatings   - average rating and review count per design per year
     OrderGaps       - days between consecutive orders of the same design (LAG)
     YearlySales     - pairs sold, variants and average gap per design per year
     Combined        - ratings and sales side by side, with the yearly averages
     Stats           - correlation between rating and (year-relative) sales */
WITH
YearlyRatings AS (
    SELECT      ISN,
                [Year]      = YEAR(Review_Date),
                Avg_Rating  = AVG(CAST(Rating AS DECIMAL(4, 2))),
                Reviews     = COUNT(*)
    FROM        dbo.REVIEWS
    GROUP BY    ISN, YEAR(Review_Date)
),
OrderGaps AS (
    SELECT      ISN,
                Order_Year,
                Order_Date,
                Days_Since_Previous = DATEDIFF(DAY,
                                        LAG(Order_Date) OVER (PARTITION BY ISN ORDER BY Order_Date),
                                        Order_Date)
    FROM        (SELECT DISTINCT ISN, Order_Year, Order_Date, Order_Number FROM dbo.V_ORDER_LINES) AS D
),
YearlySales AS (
    SELECT      L.ISN,
                [Year]             = L.Order_Year,
                Pairs_Sold         = SUM(L.Quantity),
                Variants_Ordered   = COUNT(DISTINCT L.Custom),
                Avg_Days_Between   = (SELECT AVG(CAST(G.Days_Since_Previous AS DECIMAL(8, 2)))
                                      FROM   OrderGaps AS G
                                      WHERE  G.ISN = L.ISN AND G.Order_Year = L.Order_Year)
    FROM        dbo.V_ORDER_LINES AS L
    GROUP BY    L.ISN, L.Order_Year
),
Combined AS (
    SELECT      R.ISN, R.[Year], R.Avg_Rating, R.Reviews,
                S.Pairs_Sold, S.Variants_Ordered, S.Avg_Days_Between,
                -- compare each design with the other designs in the SAME year,
                -- because total sales grow every year
                Year_Avg_Rating = AVG(R.Avg_Rating) OVER (PARTITION BY R.[Year]),
                Year_Avg_Pairs  = AVG(CAST(S.Pairs_Sold AS DECIMAL(12, 2))) OVER (PARTITION BY R.[Year])
    FROM        YearlyRatings AS R
    JOIN        YearlySales   AS S ON S.ISN = R.ISN AND S.[Year] = R.[Year]
),
Stats AS (
    -- Pearson correlation between a design's rating and its sales relative to the year average
    SELECT      Correlation = (AVG(Avg_Rating * Rel_Pairs) - AVG(Avg_Rating) * AVG(Rel_Pairs))
                              / NULLIF(STDEVP(Avg_Rating) * STDEVP(Rel_Pairs), 0)
    FROM        (SELECT Avg_Rating, Rel_Pairs = Pairs_Sold / Year_Avg_Pairs FROM Combined) AS X
)
SELECT      C.ISN,
            S.Style,
            C.[Year],
            Avg_Rating        = CAST(C.Avg_Rating AS DECIMAL(3, 2)),
            C.Reviews,
            C.Pairs_Sold,
            Pairs_Vs_Year_Avg = CAST(C.Pairs_Sold / C.Year_Avg_Pairs AS DECIMAL(4, 2)),
            C.Variants_Ordered,
            Avg_Days_Between  = CAST(C.Avg_Days_Between AS DECIMAL(6, 1)),
            Segment = CASE
                        WHEN C.Avg_Rating >= C.Year_Avg_Rating AND C.Pairs_Sold >= C.Year_Avg_Pairs THEN 'Star'
                        WHEN C.Avg_Rating >= C.Year_Avg_Rating THEN 'Hidden gem - promote'
                        WHEN C.Pairs_Sold >= C.Year_Avg_Pairs  THEN 'Popular but weak - improve'
                        ELSE 'Review / discontinue'
                      END,
            Rating_Sales_Correlation = CAST(St.Correlation AS DECIMAL(5, 3))
FROM        Combined AS C
JOIN        dbo.SOCKS AS S ON S.ISN = C.ISN
CROSS JOIN  Stats    AS St
ORDER BY    C.ISN, C.[Year];
GO
