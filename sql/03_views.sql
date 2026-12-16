/* =============================================================================
   SocksRock - 03_views.sql
   Reusable views. Each view has one clearly defined grain so that totals are
   never inflated by a one-to-many join.
   ============================================================================= */
USE SocksRock;
GO

/* -----------------------------------------------------------------------------
   V_ORDER_LINES  (grain: one row per order x customised sock)
   Flat view of the sales process: who ordered what, where, when and for how
   much. This is the fact table used by the queries, functions and Power BI.
   ----------------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.V_ORDER_LINES AS
SELECT  O.Order_Number,
        O.Order_Date,
        Order_Year   = YEAR(O.Order_Date),
        O.Email,
        A.Join_Date,
        O.Cart,
        C.Coupon,
        Used_Coupon  = CAST(CASE WHEN C.Coupon IS NULL THEN 0 ELSE 1 END AS BIT),
        CI.ISN,
        S.Style,
        CI.Custom,
        CS.Size,
        CS.Color1, CS.Color2, CS.Color3,
        CS.Custom_Text,
        S.Price,
        CI.Quantity,
        Line_Total   = CI.Quantity * S.Price,
        O.Country,
        O.City
FROM    dbo.ORDERS        AS O
JOIN    dbo.CARTS         AS C  ON C.Email = O.Email AND C.Cart = O.Cart
JOIN    dbo.ACCOUNTS      AS A  ON A.Email = O.Email
JOIN    dbo.CART_ITEMS    AS CI ON CI.Email = C.Email AND CI.Cart = C.Cart
JOIN    dbo.CUSTOM_SOCKS  AS CS ON CS.ISN = CI.ISN AND CS.Custom = CI.Custom
JOIN    dbo.SOCKS         AS S  ON S.ISN = CS.ISN;
GO

/* -----------------------------------------------------------------------------
   V_ORDER_SUMMARY  (grain: one row per order)
   ----------------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.V_ORDER_SUMMARY AS
SELECT  Order_Number,
        Order_Date,
        Order_Year,
        Email,
        Country,
        City,
        Coupon,
        Used_Coupon,
        Lines        = COUNT(*),
        Designs      = COUNT(DISTINCT ISN),
        Pairs        = SUM(Quantity),
        Order_Total  = SUM(Line_Total)
FROM    dbo.V_ORDER_LINES
GROUP BY Order_Number, Order_Date, Order_Year, Email, Country, City, Coupon, Used_Coupon;
GO

/* -----------------------------------------------------------------------------
   V_SOCK_RATINGS  (grain: one row per base sock design)
   Kept separate from the sales views: joining reviews straight onto order lines
   would repeat every order line once per review and inflate revenue.
   ----------------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.V_SOCK_RATINGS AS
SELECT  S.ISN,
        S.Style,
        S.Price,
        Reviews           = COUNT(R.Review),
        Avg_Rating        = CAST(AVG(CAST(R.Rating AS DECIMAL(3, 2))) AS DECIMAL(3, 2)),
        Verified_Reviews  = SUM(CAST(R.Verified_Customer AS INT)),
        Low_Ratings       = SUM(CASE WHEN R.Rating <= 2 THEN 1 ELSE 0 END)
FROM    dbo.SOCKS        AS S
LEFT JOIN dbo.REVIEWS    AS R ON R.ISN = S.ISN
GROUP BY S.ISN, S.Style, S.Price;
GO
