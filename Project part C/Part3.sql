--Not mekunan
--For each customer (spendings, amount of orders, amount of custom) per year
SELECT		[Customer] = A.Email, [Year] = Year(O.OrderDate),
			[Spending] = Sum(S.Price * A.Amount),
			[Amount of Orders] = Count(O.Order_Number),
			[Amount of Customs] = Count(DISTINCT CS.Custom)
FROM		ORDERS AS O	JOIN CARTS AS C			ON O.Cart = C.Cart AND O.Email = C.Email
						JOIN APPEARANCES AS A	ON A.Cart = C.Cart AND A.Email = C.Email
						JOIN CUSTOM_SOCKS AS CS	ON A.Sock = CS.ISN AND A.Customization = CS.Custom
						JOIN SOCKS AS S			ON S.ISN = CS.ISN
GROUP BY	A.Email, Year(O.OrderDate)
ORDER BY	[Year] ASC, [Customer] ASC

--Top 10 Spending customers who used coupon code
SELECT		DISTINCT TOP 10 [Customer] = A.Email,
			[Order Sum] = Sum(S.Price * A.Amount)
FROM		ORDERS AS O	JOIN CARTS AS C			ON O.Cart = C.Cart AND O.Email = C.Email
						JOIN APPEARANCES AS A	ON A.Cart = C.Cart AND A.Email = C.Email
						JOIN CUSTOM_SOCKS AS CS	ON A.Sock = CS.ISN AND A.Customization = CS.Custom
						JOIN SOCKS AS S			ON S.ISN = CS.ISN
WHERE		C.Coupon IS NOT NULL
GROUP BY	O.Order_Number, A.Email
ORDER BY	Sum(S.Price * A.Amount) DESC, A.Email

--MEKUNAN
--For each Sock calculates the difference in sales between this year and the previous year
SELECT		CS.ISN,
			[GAP FROM LAST YEAR] =	((
									SELECT	SUM(A.Amount)
									FROM	APPEARANCES AS A	JOIN CARTS AS C		ON A.Cart = C.Cart AND A.Email = C.Email
																JOIN ORDERS AS O	ON O.Cart = C.Cart AND O.Email = C.Email
									WHERE	YEAR(O.OrderDate) = Year(GetDate()) - 1 AND A.Sock = CS.ISN
									) - (
									SELECT	SUM(A.Amount)
									FROM	APPEARANCES AS A	JOIN CARTS AS C		ON A.Cart = C.Cart AND A.Email = C.Email
																JOIN ORDERS AS O	ON O.Cart = C.Cart AND O.Email = C.Email
									WHERE	YEAR(O.OrderDate) = Year(GetDate()) - 2 AND A.Sock = CS.ISN
									))					  
FROM		CUSTOM_SOCKS AS CS	JOIN SOCKS AS S			ON CS.ISN = S.ISN
								JOIN APPEARANCES AS A	ON A.Sock = CS.ISN
								JOIN CARTS AS C			ON C.Cart = A.Cart AND C.Email = A.Email
								JOIN ORDERS AS O		ON O.Cart = C.Cart AND O.Email = C.Email
GROUP BY	CS.ISN
ORDER BY	[GAP FROM LAST YEAR] ASC

--Countries which ordered more than 10 types of socks, and paid more than the average amount overall
SELECT		O.Address_Country
FROM		CUSTOM_SOCKS AS CS	JOIN SOCKS AS S			ON CS.ISN = S.ISN
								JOIN APPEARANCES AS A	ON A.Sock = CS.ISN AND CS.Custom = A.Customization
								JOIN CARTS AS C			ON C.Cart = A.Cart AND C.Email = A.Email
								JOIN ORDERS AS O		ON O.Cart = C.Cart AND O.Email = C.Email
GROUP BY	O.Address_Country
HAVING		AVG(S.Price * A.Amount) >	(
										SELECT	AVG(S1.Price * A1.Amount)
										FROM	ORDERS AS O1	JOIN CARTS AS C1		ON O1.Cart = C1.Cart
																JOIN APPEARANCES AS A1	ON A1.Cart = C1.Cart AND A1.Email = C1.Email
																JOIN SOCKS AS S1		ON S1.ISN = A1.Sock
										)
ORDER BY O.Address_Country

--WF
--For each customer, what is the difference in total price compared to previous order
SELECT		Email, Order_Number,
			[Order Total] =	(
							SELECT	SUM(Ap.Amount * S.Price)
							FROM	APPEARANCES Ap	JOIN CUSTOM_SOCKS AS CS	ON CS.ISN = Ap.Sock AND Ap.Customization = CS.Custom
													JOIN SOCKS AS S			ON CS.ISN = S.ISN
													JOIN CARTS AS C			ON C.Cart = Ap.Cart AND C.Email = Ap.Email
							WHERE	O.Cart = C.Cart AND O.Email = C.Email
							),
			[Previous Total] = LAG((
								SELECT	SUM(Ap.Amount * S.Price)
								FROM	APPEARANCES Ap	JOIN CUSTOM_SOCKS AS CS	ON CS.ISN = Ap.Sock AND Ap.Customization = CS.Custom
														JOIN SOCKS AS S			ON CS.ISN = S.ISN
														JOIN CARTS AS C			ON C.Cart = Ap.Cart AND C.Email = Ap.Email
								WHERE	O.Cart = C.Cart AND O.Email = C.Email
								)) OVER(PARTITION BY Email ORDER BY OrderDate DESC),
			[Difference] = ((
							SELECT	SUM(Ap.Amount * S.Price)
							FROM	APPEARANCES Ap	JOIN CUSTOM_SOCKS AS CS	ON CS.ISN = Ap.Sock AND Ap.Customization = CS.Custom
													JOIN SOCKS AS S			ON CS.ISN = S.ISN
													JOIN CARTS AS C			ON C.Cart = Ap.Cart AND C.Email = Ap.Email
							WHERE	O.Cart = C.Cart AND O.Email = C.Email
							) - LAG((
							SELECT	SUM(Ap.Amount * S.Price)
							FROM	APPEARANCES Ap	JOIN CUSTOM_SOCKS AS CS ON CS.ISN = Ap.Sock AND Ap.Customization = CS.Custom
													JOIN SOCKS S			ON CS.ISN = S.ISN
													JOIN CARTS AS C			ON C.Cart = Ap.Cart AND C.Email = Ap.Email
							WHERE	O.Cart = C.Cart AND O.Email = C.Email
							)) OVER(PARTITION BY Email ORDER BY OrderDate DESC))
FROM		ORDERS AS O
ORDER BY	Email ASC, OrderDate DESC

--For each customer give a rank based on amount of their orders and divide them into quartiles of spending
SELECT		Email, [Full Name], [Order Year], [Total Orders], [Order Value], 
			[Rank Per Year] = RANK()   OVER(PARTITION BY [Order Year] ORDER BY [Total Orders] DESC),
			Quartile =		  NTILE(4) OVER(PARTITION BY [Order Year] ORDER BY [Order Value] DESC)
FROM		(
			SELECT		A.Email,
						[Full Name] = CONCAT(A.Name_First, ' ', A.Name_Last),
						[Order Year] = YEAR(O.OrderDate),
						[Total Orders] = COUNT(O.Order_Number),
						[Order Value]= SUM(S.Price * AP.Amount)
			FROM		ORDERS AS O	JOIN CARTS AS C				ON O.Cart = C.Cart AND O.Email = C.Email
									JOIN ACCOUNTS AS A			ON A.Email = C.Email
									JOIN APPEARANCES	AS AP	ON AP.Cart = C.Cart AND AP.Email = C.Email
									JOIN CUSTOM_SOCKS AS CS		ON AP.Sock = CS.ISN AND AP.Customization = CS.Custom
									JOIN SOCKS AS S				ON CS.ISN = S.ISN
			GROUP BY	A.Email, A.Name_First, A.Name_Last, YEAR(O.OrderDate)
			) AS OrderCounts
ORDER BY	[Order Year] ASC, [Rank Per Year] ASC, [Quartile] ASC, Email ASC

--For each account, has they spent more than last time and how it's compared to their all time average
SELECT	Account = Email, OrderDate, OrderValue,
		[Compare to Previous] =	(CASE
								WHEN LAG(OrderValue) OVER(	PARTITION BY Email
															ORDER BY OrderDate) IS NULL THEN NULL
								ELSE	(CASE
										WHEN OrderValue > LAG(OrderValue) OVER(	PARTITION BY Email
																				ORDER BY OrderDate)THEN 'More'
										ELSE 'Less' END)END),
		[Above Avg] =	(CASE
						WHEN LAG(OrderValue) OVER(	PARTITION BY Email
													ORDER BY OrderDate) IS NULL THEN NULL
						ELSE	(CASE
								WHEN OrderValue > AVG(OrderValue) OVER(	PARTITION BY Email
																		ORDER BY OrderDate
																		ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) THEN 'Above'
								ELSE 'Below' END) END)
FROM	(
		SELECT		AC.Email, O.Order_Number, O.OrderDate,
					OrderValue= SUM(S.Price * A.Amount)
		FROM		ORDERS AS O	JOIN CARTS AS C			ON O.Cart = C.Cart AND O.Email = C.Email
								JOIN ACCOUNTS AS AC		ON AC.Email = C.Email
								JOIN APPEARANCES AS A	ON A.Cart = C.Cart AND A.Email = C.Email
								JOIN CUSTOM_SOCKS AS CS	ON A.Sock = CS.ISN AND A.Customization = CS.Custom
								JOIN SOCKS AS S			ON CS.ISN = S.ISN
		GROUP BY	AC.Email, O.Order_Number, O.OrderDate
		) AS UniqueOrders

--CTE
--Correlation between ratings and order frequency
WITH
YearlyHighRatedSocks AS (
	SELECT		Sock,
				[Year] = YEAR(DT),
				[Month] = Month(DT),
				[AvgRating] = AVG(Rating)
    FROM		REVIEWS
    GROUP BY	Sock, YEAR(DT), Month(DT)
),
SockOrderFrequency AS (
	SELECT		Sock, Year, Month,
				[AvgOrderInterval] = AVG(ORDER_TIME_DIFF)
    FROM		(
				SELECT		[Sock] = A.Sock,
							[Year] = Year(O.OrderDate),
							[Month] = Month(O.OrderDate),
							[ORDER_TIME_DIFF] = DATEDIFF(DAY, OrderDate, LEAD(OrderDate) OVER (PARTITION BY A.Sock ORDER BY O.OrderDate ASC))
				FROM		APPEARANCES AS A	JOIN CARTS AS C		ON A.Email = C.Email AND A.Cart = C.Cart
												JOIN ORDERS AS O	ON C.Email = O.Email AND C.Cart = O.Cart
				) AS OrderDiffs
	GROUP BY	Sock, Year, Month
),
YearlySockCustomizations AS (
    SELECT		[Sock] = CS.ISN,
				[Year] = YEAR(O.OrderDate),
				[Month] = Month(O.OrderDate),
				[CustomizationCount] = COUNT(CS.ISN)
    FROM		APPEARANCES AS A	JOIN CARTS AS C			ON A.Email = C.Email AND A.Cart = C.Cart
									JOIN ORDERS AS O		ON C.Email = O.Email AND C.Cart = O.Cart
									JOIN CUSTOM_SOCKS AS CS	ON CS.ISN = A.Sock AND CS.Custom = A.Customization
	GROUP BY	CS.ISN, YEAR(O.OrderDate), Month(O.OrderDate)
),
RatingFrequencyStats AS (
	SELECT		YHRS.Sock, YHRS.Year, YHRS.Month,
				[R1] = ISNULL(LAG(YHRS.AvgRating) OVER(PARTITION BY YHRS.Sock ORDER BY YHRS.Year, YHRS.Month), 0),
				[R2] = YHRS.AvgRating,
				[O1] = ISNULL(LAG(SOF.AvgOrderInterval) OVER(PARTITION BY SOF.Sock ORDER BY SOF.Year, SOF.Month), 0),
				[O2] = SOF.AvgOrderInterval
	FROM		YearlyHighRatedSocks AS YHRS
				JOIN SockOrderFrequency AS SOF
				ON YHRS.Sock = SOF.Sock AND YHRS.Year = SOF.Year AND YHRS.Month = SOF.Month
),
RatingFrequencyCorrelation AS (
    SELECT	Sock, Year, Month,
			[RatingOrderCorrelation] =	ISNULL((O2 - O1) / NULLIF((R2 - R1), 0), 0)
	FROM	RatingFrequencyStats
)
SELECT		YHRS.Sock, YHRS.Year, YHRS.Month, YSC.CustomizationCount, YHRS.AvgRating, SOF.AvgOrderInterval, RFC.RatingOrderCorrelation
FROM		YearlyHighRatedSocks AS YHRS	JOIN SockOrderFrequency AS SOF			ON YHRS.Sock = SOF.Sock AND YHRS.Year = SOF.Year AND YHRS.Month = SOF.Month
											JOIN YearlySockCustomizations AS YSC	ON YHRS.Sock = YSC.Sock AND YHRS.Year = YSC.Year AND YHRS.Month = YSC.Month
											JOIN RatingFrequencyCorrelation AS RFC	ON YHRS.Sock = RFC.Sock AND YHRS.Year = RFC.Year AND YHRS.Month = RFC.Month
ORDER BY	YHRS.Sock, YHRS.Year, YHRS.Month



--VIEW
--JOINS Orders, Carts, Appearances, CustomSocks, Socks
--Calculates total amount per order
DROP VIEW V_ORDER_DETAILS
CREATE VIEW V_ORDER_DETAILS AS
	SELECT	O.Order_Number, O.OrderDate,
			Customer = C.Email, AC.JoinDate, C.Cart, C.Coupon,
			Sock = CS.ISN, S.Style, CS.Custom, CS.Size, CS.Color1, CS.Color2, CS.Color3, CS.Text, CS.Picture,
			S.Price, A.Amount, [Total Price] = S.Price * A.Amount,
			[Country] = O.Address_Country, [City] = O.Address_City
	FROM	ORDERS AS O	JOIN CARTS AS C			ON O.Cart = C.Cart AND O.Email = C.Email
						JOIN APPEARANCES AS A	ON A.Cart = C.Cart AND A.Email = C.Email
						JOIN CUSTOM_SOCKS AS CS	ON A.Sock = CS.ISN AND A.Customization = CS.Custom
						JOIN SOCKS AS S			ON S.ISN = CS.ISN
						JOIN ACCOUNTS AS AC		ON AC.Email = C.Email

SELECT *
FROM V_ORDER_DETAILS

--Functions
--Scalar Fucntion that recieves Sock ISN and returns the country which spent the most on it
DROP FUNCTION F_COUNTRY_BIG_SPENDER
CREATE FUNCTION F_COUNTRY_BIG_SPENDER (@Sock INT) RETURNS VARCHAR(60) AS BEGIN
	DECLARE @C AS VARCHAR(60)
	SELECT		TOP 1	@C = Country
	FROM		V_ORDER_DETAILS
	WHERE		Sock = @Sock
	ORDER BY	[Total Price]
	RETURN @C
END
SELECT Country = dbo.F_COUNTRY_BIG_SPENDER(70975415)

--Tabular Function that
DROP FUNCTION F_Underperform_Cities
CREATE FUNCTION F_Underperform_Cities (@Sales INT) RETURNS TABLE AS RETURN
	SELECT		Country, City
	FROM		V_ORDER_DETAILS
	GROUP BY	Country, City
	HAVING		Sum([Total Price]) < @Sales

SELECT	*
FROM	dbo.F_Underperform_Cities(100000)

--Trigger
DROP TRIGGER T_UpdateCost
ALTER TABLE CARTS DROP COLUMN Cart_Total
ALTER TABLE CARTS
	ADD Cart_Total Real
CREATE TRIGGER T_UpdateCost ON APPEARANCES AFTER INSERT, UPDATE, DELETE AS BEGIN
	UPDATE CARTS
		SET Cart_Total =	(
							SELECT	SUM(Ap.Amount * S.Price)
							FROM	APPEARANCES AS Ap	JOIN CUSTOM_SOCKS AS CS	ON Ap.Sock = CS.ISN AND Ap.Customization = CS.Custom
														JOIN SOCKS AS S			ON CS.ISN = S.ISN
							WHERE	Ap.Cart = CARTS.Cart AND Ap.Email = CARTS.Email
							)
		WHERE CARTS.Cart IN	(
							SELECT	DISTINCT Ap.Cart
							FROM	APPEARANCES AS Ap	JOIN INSERTED AS i	ON Ap.Email = i.Email AND Ap.Cart = i.Cart
														JOIN DELETED AS d	ON Ap.Email = d.Email AND Ap.Cart = d.Cart
							)
END

SELECT	*
FROM	CARTS
WHERE	Email LIKE 'ChrMer@gmail.com'
		AND Cart = 14
UPDATE APPEARANCES
	SET		Amount = 20
	WHERE	Sock = 14388603
		AND	Customization = 108357
		AND Email LIKE 'ChrMer@gmail.com'
		AND Cart = 14
SELECT	*
FROM	CARTS
WHERE	Email LIKE 'ChrMer@gmail.com'
		AND Cart = 14
UPDATE APPEARANCES
	SET		Amount = 19
	WHERE	Sock = 14388603
		AND	Customization = 108357
		AND Email LIKE 'ChrMer@gmail.com'
		AND Cart = 14

--Stored Procedure
DROP PROCEDURE SP_LowerPrice
CREATE PROCEDURE SP_LowerPrice @Year INT, @Month INT AS BEGIN
    DECLARE @startDate AS DATE
    DECLARE @endDate AS DATE

    -- Calculate the first and last day of input month
	SET @startDate = Convert(DATE, Concat(@Year, '-', @Month, '-', '01'))
	SET @endDate = DateAdd(Day, -1, DateAdd(Month, 1, @startDate))

    -- Create a temporary table to store selected socks
	IF (SELECT Object_ID('TempSelectedSocks')) IS NOT NULL DROP TABLE TempSelectedSocks
    CREATE TABLE TempSelectedSocks (
        SockID INT PRIMARY KEY,
        DiscountType VARCHAR(10),-- Type of discount: 'Low Sales', 'Low Rating', 'Both'
		Rating INT,
		Sales INT,
		OldPrice Money,
		NewPrice Money
    )

    -- Insert socks with low sales into TempSelectedSocks
    INSERT INTO TempSelectedSocks (SockID, DiscountType, Rating, Sales, OldPrice, NewPrice)
		SELECT		TOP 10 Sock, 'Low Sales', NULL, Sum(Amount), Price, 0
		FROM		V_ORDER_DETAILS
		WHERE		OrderDate BETWEEN @startDate AND @endDate
		GROUP BY	Sock, Price
		ORDER BY	Sum(Amount) ASC

    -- Insert socks with low ratings into TempSelectedSocks
	MERGE TempSelectedSocks AS TSS
	USING	(
			SELECT		TOP 10 [SockID] = R.Sock,
						[DiscountType] = 'Low Rating',
						[Rating] = AVG(R.Rating), [Sales] = NULL, S.Price, [NewPrice] = 0
			FROM		REVIEWS AS R JOIN SOCKS AS S ON R.Sock = S.ISN
			WHERE		DT BETWEEN @startDate AND @endDate
			GROUP BY	R.Sock, S.Price
			HAVING		AVG(R.Rating) <= 3
			ORDER BY	AVG(R.Rating) ASC
			) AS LR--LowRating
	ON TSS.SockID = LR.SockID
	WHEN MATCHED		THEN	UPDATE--Socks that Appear twice, are discounted twice
								SET	DiscountType = 'Both',
									Rating = LR.Rating
	WHEN NOT MATCHED	THEN	INSERT (SockID, DiscountType, Rating, Sales, OldPrice, NewPrice)
								VALUES (LR.SockId, 'Low Rating', LR.Rating, LR.Sales, LR.Price, 0);

    -- Update the prices in SOCKS table
    UPDATE SOCKS
		SET		Price = Price * 0.95
		WHERE	ISN IN	(
						SELECT	SockID
						FROM	TempSelectedSocks
						)

    -- Apply additional discount for socks with both criteria
    UPDATE SOCKS
		SET		Price = Price * 0.95
		WHERE	ISN IN	(
						SELECT	SockID
						FROM	TempSelectedSocks
						WHERE	DiscountType LIKE 'Both'
						)

	--Update NewPrice and output the table
	UPDATE TempSelectedSocks
		SET		NewPrice =	(
							SELECT	Price
							FROM	SOCKS
							WHERE	TempSelectedSocks.SockID = SOCKS.ISN
							)
END
EXECUTE SP_LowerPrice 2023, 4
SELECT		*
FROM		TempSelectedSocks
ORDER BY	SockID ASC

DROP VIEW V_ORDERS_RATINGS
CREATE VIEW V_ORDERS_RATINGS AS
	SELECT	O.Order_Number, O.OrderDate,
			Customer = C.Email, AC.JoinDate, C.Cart, C.Coupon,
			Sock = CS.ISN, S.Style, CS.Custom, CS.Size, CS.Color1, CS.Color2, CS.Color3, [Custom Text] = CS.Text, CS.Picture,
			S.Price, A.Amount, [Total Price] = S.Price * A.Amount,
			[Country] = O.Address_Country, [City] = O.Address_City,
			R.Review, [Review DT] = R.DT, R.Rating, R.Verified_Customer, [Review Text] = R.Text
	FROM	ORDERS AS O	JOIN CARTS AS C			ON O.Cart = C.Cart AND O.Email = C.Email
						JOIN APPEARANCES AS A	ON A.Cart = C.Cart AND A.Email = C.Email
						JOIN CUSTOM_SOCKS AS CS	ON A.Sock = CS.ISN AND A.Customization = CS.Custom
						JOIN SOCKS AS S			ON S.ISN = CS.ISN
						JOIN ACCOUNTS AS AC		ON AC.Email = C.Email
						JOIN REVIEWS AS R		ON S.ISN = R.Sock AND AC.Email = R.Customer

SELECT	*
FROM	V_ORDERS_RATINGS


--Merge+Try/Catch
DROP PROCEDURE SP_MergeIntoAppearances
DROP TYPE AppearancesInput
CREATE TYPE AppearancesInput AS TABLE(
	Sock INT,
	Customization INT,
	Email VARCHAR(50),
	Cart INT,
	Amount INT
)
CREATE PROCEDURE SP_MergeIntoAppearances @NewData AppearancesInput READONLY AS BEGIN
    BEGIN TRY
        MERGE INTO APPEARANCES AS A
        USING @NewData AS ND
        ON 
            A.Sock = ND.Sock AND
            A.Customization = ND.Customization AND
            A.Email = ND.Email AND
            A.Cart = ND.Cart
        WHEN MATCHED THEN
            UPDATE SET A.Amount = ND.Amount
        WHEN NOT MATCHED THEN
            INSERT (Sock, Customization, Email, Cart, Amount)
            VALUES (ND.Sock, ND.Customization, ND.Email, ND.Cart, ND.Amount);

        PRINT 'The data was successfully merged into the APPEARANCES table.'
    END TRY
    BEGIN CATCH
        PRINT 'An error occurred while merging data into the APPEARANCES table.'
        PRINT ERROR_MESSAGE()
    END CATCH
END


DECLARE @NewData AppearancesInput
INSERT INTO @NewData (Sock, Customization, Email, Cart, Amount)
VALUES 
    (14388603, 108357, 'LilDon@gmail.com', 1, 14),
    (14388603, 449230, 'ChrSte@gmail.com', 13, 5)
EXEC SP_MergeIntoAppearances @NewData


--Try/Catch
DROP TRIGGER T_CK_VALID_PRICE
DROP TRIGGER T_CK_FORMAT_EMAIL
DROP TRIGGER T_CK_VALID_CVV
DROP TRIGGER T_CK_VALID_RATING
DROP TRIGGER T_CK_MIN_AMOUNT
CREATE TRIGGER T_CK_VALID_PRICE ON SOCKS AFTER INSERT, UPDATE AS BEGIN
	BEGIN TRY
		IF EXISTS	(
					SELECT	Price
					FROM	INSERTED
					WHERE	Price <= 0
					)
		THROW 50000, 'Constraint CK_VALID_PRICE violated: Price must be positive real number', 1
	END TRY
	BEGIN CATCH
		PRINT 'Error: Constraint CK_VALID_PRICE failed'
		PRINT ERROR_MESSAGE()
	END CATCH
END

CREATE TRIGGER T_CK_FORMAT_EMAIL ON ACCOUNTS AFTER INSERT, UPDATE AS BEGIN
	BEGIN TRY
		IF EXISTS	(
					SELECT	Email
					FROM	INSERTED
					WHERE	Email NOT LIKE '%@%.%'
					)
		THROW 50001, 'Constraint CK_FORMAT_EMAIL violated: Email must be in format %@%.%,', 1
	END TRY
	BEGIN CATCH
		PRINT 'Error: Constraint CK_FORMAT_EMAIL failed'
		PRINT ERROR_MESSAGE()
	END CATCH
END

CREATE TRIGGER T_CK_VALID_CVV ON CREDIT_CARDS AFTER INSERT, UPDATE AS BEGIN
	BEGIN TRY
		IF EXISTS	(
					SELECT	CVV
					FROM	INSERTED
					WHERE	CVV NOT LIKE '[0-9][0-9][0-9]'
					)
		THROW 50002, 'Constraint CK_VALID_CVV violated: CVV must be exactly 3 digits long', 1
	END TRY
	BEGIN CATCH
		PRINT 'Error: Constraint CK_VALID_CVV failed'
		PRINT ERROR_MESSAGE()
	END CATCH
END

CREATE TRIGGER T_CK_VALID_RATING ON REVIEWS AFTER INSERT, UPDATE AS BEGIN
	BEGIN TRY
		IF EXISTS	(
					SELECT	Rating
					FROM	INSERTED
					WHERE	Rating < 1
						OR	Rating > 5
					)
		THROW 50003, 'Constraint CK_VALID_RATING violated: Rating must be a whole number between 1 and 5', 1
	END TRY
	BEGIN CATCH
		PRINT 'Error: Constraint CK_VALID_RATING failed'
		PRINT ERROR_MESSAGE()
	END CATCH
END

CREATE TRIGGER T_CK_MIN_AMOUNT ON APPEARANCES AFTER INSERT, UPDATE AS BEGIN
	BEGIN TRY
		IF EXISTS	(
					SELECT	Amount
					FROM	INSERTED
					WHERE	Amount < 12
					)
		THROW 50004, 'Constraint CK_MIN_AMOUNT violated: Amount of socks must be 12 or more', 1
	END TRY
	BEGIN CATCH
		PRINT 'Error: Constraint CK_MIN_AMOUNT failed'
		PRINT ERROR_MESSAGE()
	END CATCH
END

ALTER TABLE APPEARANCES DROP CONSTRAINT CK_MIN_AMOUNT
ALTER TABLE APPEARANCES ADD CONSTRAINT CK_MIN_AMOUNT CHECK (Amount >= 12)
INSERT INTO APPEARANCES(Sock, Customization, Email, Cart, Amount)
VALUES(14405519, 102136, 'MaxBon@gmail.com', 2, 10)