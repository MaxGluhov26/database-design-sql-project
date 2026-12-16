/* =============================================================================
   SocksRock - 05_functions.sql
   User-defined functions
   ============================================================================= */
USE SocksRock;
GO

/* -----------------------------------------------------------------------------
   F_TOP_COUNTRY_FOR_SOCK  (scalar)
   Input : @ISN - a base sock design
   Output: the country that spent the most on that design (ties -> alphabetical)
   Use   : Where could the price of a specific design be raised, or where should
           it be promoted first?
   ----------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.F_TOP_COUNTRY_FOR_SOCK (@ISN INT)
RETURNS VARCHAR(60)
AS
BEGIN
    DECLARE @Country VARCHAR(60);

    SELECT TOP (1) @Country = Country
    FROM     dbo.V_ORDER_LINES
    WHERE    ISN = @ISN
    GROUP BY Country
    ORDER BY SUM(Line_Total) DESC, Country;

    RETURN @Country;
END;
GO

-- Example: top country for every design
SELECT  ISN, Style, Top_Country = dbo.F_TOP_COUNTRY_FOR_SOCK(ISN)
FROM    dbo.SOCKS
ORDER BY Style;
GO

/* -----------------------------------------------------------------------------
   F_UNDERPERFORMING_CITIES  (inline table-valued)
   Input : @Max_Revenue - revenue threshold
           @Year        - optional year filter (NULL = all years)
   Output: every city whose revenue is below the threshold, with its order count
   Use   : Decide where to launch a local campaign, or where shipping is not
           worth it. Is there a major city that sells less than expected?
   ----------------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.F_UNDERPERFORMING_CITIES (@Max_Revenue MONEY, @Year INT = NULL)
RETURNS TABLE
AS
RETURN
    SELECT   Country,
             City,
             Orders  = COUNT(DISTINCT Order_Number),
             Revenue = SUM(Line_Total)
    FROM     dbo.V_ORDER_LINES
    WHERE    @Year IS NULL OR Order_Year = @Year
    GROUP BY Country, City
    HAVING   SUM(Line_Total) < @Max_Revenue;
GO

-- Example: cities that brought in less than $10,000 in 2024
SELECT   *
FROM     dbo.F_UNDERPERFORMING_CITIES(10000, 2024)
ORDER BY Revenue;
GO
