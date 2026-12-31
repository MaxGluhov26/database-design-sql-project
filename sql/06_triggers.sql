/* =============================================================================
   SocksRock - 06_triggers.sql
   ============================================================================= */
USE SocksRock;
GO

/* -----------------------------------------------------------------------------
   T_CART_ITEMS_TOTAL
   Keeps CARTS.Cart_Total in sync whenever items are added to, changed in or
   removed from a cart.
   - Set-based: works for multi-row INSERT / UPDATE / DELETE statements.
   - Only the carts touched by the statement are recalculated (taken from both
     the INSERTED and DELETED pseudo-tables, so all three operations are
     covered).
   - A cart that becomes empty gets a total of 0 instead of NULL.
   ----------------------------------------------------------------------------- */
CREATE OR ALTER TRIGGER dbo.T_CART_ITEMS_TOTAL
ON dbo.CART_ITEMS
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    WITH Affected AS (
        SELECT Email, Cart FROM inserted
        UNION
        SELECT Email, Cart FROM deleted
    )
    UPDATE  C
    SET     Cart_Total = ISNULL((
                SELECT  SUM(CI.Quantity * S.Price)
                FROM    dbo.CART_ITEMS AS CI
                JOIN    dbo.SOCKS      AS S ON S.ISN = CI.ISN
                WHERE   CI.Email = C.Email AND CI.Cart = C.Cart), 0)
    FROM    dbo.CARTS AS C
    JOIN    Affected  AS A ON A.Email = C.Email AND A.Cart = C.Cart;
END;
GO

/* -----------------------------------------------------------------------------
   T_SOCKS_PRICE_CART_TOTAL
   A cart shows today's prices, so a price change recalculates every cart that
   holds the repriced design. Past orders keep their own unit prices.
   ----------------------------------------------------------------------------- */
CREATE OR ALTER TRIGGER dbo.T_SOCKS_PRICE_CART_TOTAL
ON dbo.SOCKS
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(Price) RETURN;

    UPDATE  C
    SET     Cart_Total = (
                SELECT  SUM(CI.Quantity * S.Price)
                FROM    dbo.CART_ITEMS AS CI
                JOIN    dbo.SOCKS      AS S ON S.ISN = CI.ISN
                WHERE   CI.Email = C.Email AND CI.Cart = C.Cart)
    FROM    dbo.CARTS AS C
    WHERE   EXISTS (SELECT 1 FROM dbo.CART_ITEMS AS CI
                    JOIN   inserted AS i ON i.ISN = CI.ISN
                    WHERE  CI.Email = C.Email AND CI.Cart = C.Cart);
END;
GO

/* Demo (rolled back, so the data is left unchanged) */
BEGIN TRANSACTION;

    DECLARE @Email VARCHAR(50), @Cart INT, @ISN INT, @Custom INT;
    SELECT TOP (1) @Email = Email, @Cart = Cart, @ISN = ISN, @Custom = Custom
    FROM   dbo.CART_ITEMS
    ORDER BY Email, Cart;

    SELECT Step = 'Before', Email, Cart, Cart_Total FROM dbo.CARTS WHERE Email = @Email AND Cart = @Cart;

    UPDATE dbo.CART_ITEMS SET Quantity = Quantity + 10
    WHERE  Email = @Email AND Cart = @Cart AND ISN = @ISN AND Custom = @Custom;

    SELECT Step = 'After +10 pairs', Email, Cart, Cart_Total FROM dbo.CARTS WHERE Email = @Email AND Cart = @Cart;

ROLLBACK TRANSACTION;
GO
