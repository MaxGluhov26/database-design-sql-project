/* =============================================================================
   SocksRock - 08_data_quality_checks.sql
   Read-only checks for rules that a single CHECK or foreign key cannot express.
   Every check should report 0 failing rows.
   ============================================================================= */
USE SocksRock;
GO

SELECT  Check_Name, Failing_Rows
FROM (
    SELECT  Check_Name   = 'Orders with no lines',
            Failing_Rows = COUNT(*)
    FROM    dbo.ORDERS AS O
    WHERE   NOT EXISTS (SELECT 1 FROM dbo.ORDER_ITEMS AS I WHERE I.Order_Number = O.Order_Number)

    UNION ALL
    SELECT  'Orders paid with an expired card', COUNT(*)
    FROM    dbo.ORDERS AS O
    JOIN    dbo.CREDIT_CARDS AS K ON K.Card_ID = O.Card_ID
    WHERE   O.Order_Date > K.Expiration_Date

    UNION ALL
    SELECT  'Cards used by more than one account', COUNT(*)
    FROM    (SELECT Card_ID FROM dbo.ORDERS
             GROUP BY Card_ID HAVING COUNT(DISTINCT Email) > 1) AS Shared

    UNION ALL
    SELECT  'Orders placed before the account existed', COUNT(*)
    FROM    dbo.ORDERS AS O
    JOIN    dbo.ACCOUNTS AS A ON A.Email = O.Email
    WHERE   O.Order_Date < A.Join_Date

    UNION ALL
    SELECT  '"Verified" reviews with no earlier purchase', COUNT(*)
    FROM    dbo.REVIEWS AS R
    WHERE   R.Verified_Customer = 1
      AND   NOT EXISTS (SELECT 1 FROM dbo.V_ORDER_LINES AS L
                        WHERE  L.Email = R.Email AND L.ISN = R.ISN
                          AND  L.Order_Date <= CAST(R.Review_Date AS DATE))

    UNION ALL
    SELECT  'Cart totals that do not match their items', COUNT(*)
    FROM    dbo.CARTS AS C
    WHERE   C.Cart_Total <> ISNULL((SELECT SUM(CI.Quantity * S.Price)
                                    FROM   dbo.CART_ITEMS AS CI
                                    JOIN   dbo.SOCKS      AS S ON S.ISN = CI.ISN
                                    WHERE  CI.Email = C.Email AND CI.Cart = C.Cart), 0)
) AS Checks;
GO
