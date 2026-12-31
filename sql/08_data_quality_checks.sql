/* =============================================================================
   SocksRock - 08_data_quality_checks.sql
   Read-only checks for rules the schema does not enforce. The data is synthetic,
   so these show what an analyst should know before trusting a number.
   ============================================================================= */
USE SocksRock;
GO

SELECT  Check_Name, Failing_Rows, Out_Of
FROM (
    SELECT  Check_Name   = 'Orders paid with a card that had already expired',
            Failing_Rows = SUM(CASE WHEN O.Order_Date > K.Expiration_Date THEN 1 ELSE 0 END),
            Out_Of       = COUNT(*)
    FROM    dbo.ORDERS AS O
    JOIN    dbo.CREDIT_CARDS AS K ON K.Card_Number = O.Card_Number

    UNION ALL
    SELECT  'Cards used by more than one account',
            SUM(CASE WHEN Accounts > 1 THEN 1 ELSE 0 END),
            COUNT(*)
    FROM    (SELECT Card_Number, Accounts = COUNT(DISTINCT Email)
             FROM   dbo.ORDERS GROUP BY Card_Number) AS PerCard

    UNION ALL
    SELECT  '"Verified customer" reviews with no order for that design',
            SUM(V.Missing),
            COUNT(*)
    FROM    (SELECT Missing = CASE WHEN EXISTS (SELECT 1 FROM dbo.V_ORDER_LINES AS L
                                                WHERE  L.Email = R.Email AND L.ISN = R.ISN)
                                   THEN 0 ELSE 1 END
             FROM   dbo.REVIEWS AS R
             WHERE  R.Verified_Customer = 1) AS V

    UNION ALL
    SELECT  'Orders whose cart has no items',
            SUM(E.Empty_Order),
            COUNT(*)
    FROM    (SELECT Empty_Order = CASE WHEN EXISTS (SELECT 1 FROM dbo.CART_ITEMS AS CI
                                                    WHERE  CI.Email = O.Email AND CI.Cart = O.Cart)
                                       THEN 0 ELSE 1 END
             FROM   dbo.ORDERS AS O) AS E
) AS Checks;
GO
