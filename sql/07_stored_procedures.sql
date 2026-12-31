/* =============================================================================
   SocksRock - 07_stored_procedures.sql
   ============================================================================= */
USE SocksRock;
GO

/* -----------------------------------------------------------------------------
   SP_MONTHLY_PRICE_REVIEW
   Run by the business at the end of every month.
   For the given month it finds
     - the 10 designs with the lowest sales (designs with no sales at all count
       as 0 and come first), and
     - the 10 lowest-rated designs that month, with an average of 3 stars or less.
   Each criterion lowers the price by 5%, so a design that meets both is
   discounted twice (0.95 x 0.95 = 9.75% off).
   Returns one row per discounted design with the reason, old and new price.

   @Apply = 0 (default) is a dry run that only shows the proposed changes.
   @Apply = 1 writes the new prices inside a transaction.
   ----------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.SP_MONTHLY_PRICE_REVIEW
    @Year   INT,
    @Month  INT,
    @Apply  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Month NOT BETWEEN 1 AND 12
        THROW 50010, 'Month must be between 1 and 12.', 1;

    DECLARE @Start DATE = DATEFROMPARTS(@Year, @Month, 1);
    DECLARE @End   DATE = DATEADD(MONTH, 1, @Start);       -- exclusive upper bound

    CREATE TABLE #Candidates (
        ISN            INT          NOT NULL PRIMARY KEY,
        Low_Sales      BIT          NOT NULL DEFAULT 0,
        Low_Rating     BIT          NOT NULL DEFAULT 0,
        Avg_Rating     DECIMAL(3,2) NULL
    );

    -- 1. Lowest sales (all designs considered, unsold designs = 0 pairs)
    INSERT INTO #Candidates (ISN, Low_Sales)
    SELECT TOP (10) S.ISN, 1
    FROM   dbo.SOCKS AS S
    LEFT JOIN (SELECT ISN, Pairs = SUM(Quantity)
               FROM   dbo.V_ORDER_LINES
               WHERE  Order_Date >= @Start AND Order_Date < @End
               GROUP BY ISN) AS M ON M.ISN = S.ISN
    ORDER BY ISNULL(M.Pairs, 0), S.ISN;

    -- 2. Lowest ratings (<= 3 stars); MERGE marks designs that meet both criteria
    MERGE #Candidates AS T
    USING (SELECT TOP (10) ISN, Avg_Rating = AVG(CAST(Rating AS DECIMAL(3,2)))
           FROM   dbo.REVIEWS
           WHERE  Review_Date >= @Start AND Review_Date < @End
           GROUP BY ISN
           HAVING AVG(CAST(Rating AS DECIMAL(3,2))) <= 3
           ORDER BY AVG(CAST(Rating AS DECIMAL(3,2))), ISN) AS R
    ON T.ISN = R.ISN
    WHEN MATCHED THEN
        UPDATE SET Low_Rating = 1, Avg_Rating = R.Avg_Rating
    WHEN NOT MATCHED THEN
        INSERT (ISN, Low_Rating, Avg_Rating) VALUES (R.ISN, 1, R.Avg_Rating);

    -- 3. Result: proposed (or applied) prices
    SELECT  S.ISN,
            S.Style,
            Reason     = CASE WHEN C.Low_Sales = 1 AND C.Low_Rating = 1 THEN 'Low sales + low rating'
                              WHEN C.Low_Sales = 1 THEN 'Low sales'
                              ELSE 'Low rating' END,
            Pairs_Sold = ISNULL(M.Pairs, 0),
            C.Avg_Rating,
            Old_Price  = S.Price,
            New_Price  = CAST(ROUND(S.Price * POWER(0.95, CAST(C.Low_Sales AS INT) + CAST(C.Low_Rating AS INT)), 2) AS MONEY)
    INTO    #Result
    FROM    #Candidates AS C
    JOIN    dbo.SOCKS   AS S ON S.ISN = C.ISN
    LEFT JOIN (SELECT ISN, Pairs = SUM(Quantity)
               FROM   dbo.V_ORDER_LINES
               WHERE  Order_Date >= @Start AND Order_Date < @End
               GROUP BY ISN) AS M ON M.ISN = C.ISN;

    IF @Apply = 1
    BEGIN
        BEGIN TRANSACTION;
            UPDATE S
            SET    Price = R.New_Price
            FROM   dbo.SOCKS AS S
            JOIN   #Result   AS R ON R.ISN = S.ISN;
        COMMIT TRANSACTION;
    END;

    SELECT   ISN, Style, Reason, Pairs_Sold, Avg_Rating, Old_Price, New_Price,
             Applied = @Apply
    FROM     #Result
    ORDER BY Reason, ISN;
END;
GO

-- Example: preview the April 2023 price review without changing anything
EXEC dbo.SP_MONTHLY_PRICE_REVIEW @Year = 2023, @Month = 4;
GO


/* -----------------------------------------------------------------------------
   SP_UPSERT_CART_ITEMS   (MERGE + TRY/CATCH + table-valued parameter)
   Called by the website every time a shopper changes their cart. Receives the
   cart lines that changed and in one statement
     - updates the quantity of designs already in the cart, and
     - inserts designs that were just added.
   Everything runs in a transaction: if any line breaks a rule (for example
   fewer than 12 pairs, or an unknown design), nothing is saved and the error is
   re-thrown to the caller after it is logged.
   ----------------------------------------------------------------------------- */
DROP PROCEDURE IF EXISTS dbo.SP_UPSERT_CART_ITEMS;
DROP TYPE      IF EXISTS dbo.CartItemsInput;
GO
CREATE TYPE dbo.CartItemsInput AS TABLE (
    ISN       INT          NOT NULL,
    Custom    INT          NOT NULL,
    Email     VARCHAR(50)  NOT NULL,
    Cart      INT          NOT NULL,
    Quantity  INT          NOT NULL,
    PRIMARY KEY (ISN, Custom, Email, Cart)
);
GO

CREATE PROCEDURE dbo.SP_UPSERT_CART_ITEMS
    @Items dbo.CartItemsInput READONLY
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        MERGE dbo.CART_ITEMS WITH (HOLDLOCK) AS T   -- no duplicate inserts from two requests at once
        USING @Items AS N
           ON T.ISN = N.ISN AND T.Custom = N.Custom AND T.Email = N.Email AND T.Cart = N.Cart
        WHEN MATCHED AND T.Quantity <> N.Quantity THEN
            UPDATE SET Quantity = N.Quantity
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (ISN, Custom, Email, Cart, Quantity)
            VALUES (N.ISN, N.Custom, N.Email, N.Cart, N.Quantity);

        DECLARE @Changed INT = @@ROWCOUNT;
        COMMIT TRANSACTION;
        PRINT CONCAT('Cart updated: ', @Changed, ' line(s) inserted or changed.');
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        PRINT CONCAT('Cart update rejected (error ', ERROR_NUMBER(), '): ', ERROR_MESSAGE());
        THROW;   -- let the application know the update failed
    END CATCH
END;
GO

/* Demo (inside a transaction that is rolled back, so the data is left unchanged) */
BEGIN TRANSACTION;
    DECLARE @Ok  dbo.CartItemsInput;
    DECLARE @Bad dbo.CartItemsInput;

    -- valid: change the quantity of an existing line to 24 pairs
    INSERT INTO @Ok
    SELECT TOP (1) ISN, Custom, Email, Cart, 24 FROM dbo.CART_ITEMS ORDER BY Email, Cart;
    EXEC dbo.SP_UPSERT_CART_ITEMS @Items = @Ok;

    -- invalid: 5 pairs is below the 12-pair minimum -> the whole call is rejected
    INSERT INTO @Bad
    SELECT TOP (1) ISN, Custom, Email, Cart, 5 FROM dbo.CART_ITEMS ORDER BY Email DESC, Cart;
    BEGIN TRY
        EXEC dbo.SP_UPSERT_CART_ITEMS @Items = @Bad;
    END TRY
    BEGIN CATCH
        SELECT Caught_Error = ERROR_MESSAGE();
    END CATCH
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
GO
