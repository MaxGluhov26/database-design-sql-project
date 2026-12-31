/* =============================================================================
   SocksRock - Custom Socks E-Commerce Database
   01_schema.sql : database, lookup tables, core tables and constraints
   Target: Microsoft SQL Server 2019+ (T-SQL)
   ============================================================================= */

IF DB_ID('SocksRock') IS NULL
    CREATE DATABASE SocksRock;
GO
USE SocksRock;
GO

/* ---------- Drop in reverse dependency order so the script can be re-run ---------- */
DROP VIEW  IF EXISTS dbo.V_ORDER_LINES;
DROP VIEW  IF EXISTS dbo.V_ORDER_SUMMARY;
DROP VIEW  IF EXISTS dbo.V_SOCK_RATINGS;
DROP TABLE IF EXISTS dbo.CART_ITEMS;
DROP TABLE IF EXISTS dbo.REVIEWS;
DROP TABLE IF EXISTS dbo.ORDER_ITEMS;
DROP TABLE IF EXISTS dbo.ORDERS;
DROP TABLE IF EXISTS dbo.CARTS;
DROP TABLE IF EXISTS dbo.CREDIT_CARDS;
DROP TABLE IF EXISTS dbo.ACCOUNTS;
DROP TABLE IF EXISTS dbo.CUSTOM_SOCKS;
DROP TABLE IF EXISTS dbo.SOCKS;
DROP TABLE IF EXISTS dbo.SIZES;
DROP TABLE IF EXISTS dbo.COLORS;
DROP TABLE IF EXISTS dbo.COUNTRIES;
DROP TABLE IF EXISTS dbo.COUPONS;
DROP SEQUENCE IF EXISTS dbo.SEQ_ORDER_NUMBER;
GO

/* =============================================================================
   Lookup tables
   Short, slowly changing lists of allowed values. Using lookup tables instead of
   CHECK (... IN (...)) lets the business add a size / colour / coupon without a
   schema change, and keeps data entry consistent.
   ============================================================================= */

CREATE TABLE dbo.SIZES (
    Size        VARCHAR(7)   NOT NULL CONSTRAINT PK_SIZES PRIMARY KEY,
    Sort_Order  TINYINT      NOT NULL CONSTRAINT UQ_SIZES_SORT UNIQUE
);

CREATE TABLE dbo.COLORS (
    Color       VARCHAR(24)  NOT NULL CONSTRAINT PK_COLORS PRIMARY KEY
);

CREATE TABLE dbo.COUNTRIES (
    Country     VARCHAR(60)  NOT NULL CONSTRAINT PK_COUNTRIES PRIMARY KEY
);

CREATE TABLE dbo.COUPONS (
    Coupon      VARCHAR(20)  NOT NULL CONSTRAINT PK_COUPONS PRIMARY KEY
);
GO

/* =============================================================================
   Products
   SOCKS        - a base design from the catalogue (style + list price)
   CUSTOM_SOCKS - a customer's personalised version of a base design.
                  Weak entity of SOCKS: identified by (ISN, Custom).
                  Size lives here (not on SOCKS) so the same design can be ordered
                  in several sizes within one order.
                  Colours are positional (Color1 = body, Color2 = stripes/pattern,
                  Color3 = toe & heel) rather than a multi-valued list, so a black
                  sock with blue stripes is different from a blue sock with black
                  stripes.
                  Picture stores a URL to the uploaded image, not the image itself.
   ============================================================================= */

CREATE TABLE dbo.SOCKS (
    ISN         INT            NOT NULL CONSTRAINT PK_SOCKS PRIMARY KEY,
    Style       VARCHAR(100)   NOT NULL,
    Price       MONEY          NOT NULL CONSTRAINT CK_SOCKS_PRICE CHECK (Price > 0)
);

CREATE TABLE dbo.CUSTOM_SOCKS (
    ISN          INT           NOT NULL,
    Custom       INT           NOT NULL,
    Size         VARCHAR(7)    NOT NULL,
    Color1       VARCHAR(24)   NOT NULL,
    Color2       VARCHAR(24)   NULL,
    Color3       VARCHAR(24)   NULL,
    Custom_Text  VARCHAR(10)   NULL,
    Picture_URL  VARCHAR(100)  NULL,
    CONSTRAINT PK_CUSTOM_SOCKS PRIMARY KEY (ISN, Custom),
    CONSTRAINT FK_CUSTOM_SOCKS_SOCKS  FOREIGN KEY (ISN)    REFERENCES dbo.SOCKS (ISN),
    CONSTRAINT FK_CUSTOM_SOCKS_SIZE   FOREIGN KEY (Size)   REFERENCES dbo.SIZES (Size),
    CONSTRAINT FK_CUSTOM_SOCKS_COLOR1 FOREIGN KEY (Color1) REFERENCES dbo.COLORS (Color),
    CONSTRAINT FK_CUSTOM_SOCKS_COLOR2 FOREIGN KEY (Color2) REFERENCES dbo.COLORS (Color),
    CONSTRAINT FK_CUSTOM_SOCKS_COLOR3 FOREIGN KEY (Color3) REFERENCES dbo.COLORS (Color),
    CONSTRAINT CK_CUSTOM_SOCKS_URL CHECK (Picture_URL IS NULL OR Picture_URL LIKE 'http%://%')
);
GO

/* =============================================================================
   Customers and payment
   ACCOUNTS     - one row per registered e-mail. Passwords are never stored in
                  clear text: only a SHA-256 hash (NULL for guest accounts).
   CREDIT_CARDS - payment cards used at checkout. Only a surrogate key, the last
                  four digits and the expiry date are kept: the full number
                  stays with the payment provider. Each order is paid with one
                  card and a card can pay for many orders. The card is linked
                  to the order only (not also to the account) to avoid a
                  redundant relationship: the account is already reachable
                  through ORDERS -> CARTS -> ACCOUNTS.
                  CVV is deliberately NOT stored: PCI-DSS forbids keeping the
                  security code after the payment is authorised.
   ============================================================================= */

CREATE TABLE dbo.ACCOUNTS (
    Email          VARCHAR(50)    NOT NULL CONSTRAINT PK_ACCOUNTS PRIMARY KEY,
    Join_Date      DATE           NOT NULL,
    First_Name     VARCHAR(20)    NOT NULL,
    Last_Name      VARCHAR(50)    NULL,
    Phone_Number   VARCHAR(15)    NOT NULL,
    Password_Hash  VARBINARY(32)  NULL,
    CONSTRAINT CK_ACCOUNTS_EMAIL CHECK (Email LIKE '_%@_%._%'),
    -- International format: +<1-3 digit country code> <2 digit area>-<7 digits>
    CONSTRAINT CK_ACCOUNTS_PHONE CHECK (
           Phone_Number LIKE '+[0-9] [0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9][0-9]'
        OR Phone_Number LIKE '+[0-9][0-9] [0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9][0-9]'
        OR Phone_Number LIKE '+[0-9][0-9][0-9] [0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9][0-9]')
);

CREATE TABLE dbo.CREDIT_CARDS (
    Card_ID          INT          NOT NULL CONSTRAINT PK_CREDIT_CARDS PRIMARY KEY,
    Last_Four        CHAR(4)      NOT NULL,
    Expiration_Date  DATE         NOT NULL,          -- last day of the expiry month
    CONSTRAINT CK_CREDIT_CARDS_LAST_FOUR CHECK (Last_Four LIKE '[0-9][0-9][0-9][0-9]')
);
GO

/* =============================================================================
   Shopping flow
   CARTS       - a customer can keep several carts (saved / abandoned carts are
                 kept so the site remembers them). Weak entity of ACCOUNTS.
                 Cart_Total is maintained by trigger T_CART_ITEMS_TOTAL.
   CART_ITEMS  - which customised sock appears in which cart, and how many pairs.
                 Minimum order is 12 pairs per design.
   ORDERS      - checking out a cart. The same cart can be re-ordered later,
                 so CARTS : ORDERS is 1 : 0..N. The order stores the shipping
                 address, the free-text comment, the coupon and the card used.
   ORDER_ITEMS - what was actually bought: a snapshot of the cart lines and
                 their unit price at checkout. Later price changes or cart
                 edits never alter a past order.
   ============================================================================= */

CREATE TABLE dbo.CARTS (
    Email       VARCHAR(50)  NOT NULL,
    Cart        INT          NOT NULL,
    Coupon      VARCHAR(20)  NULL,
    Cart_Total  MONEY        NOT NULL CONSTRAINT DF_CARTS_TOTAL DEFAULT (0),
    CONSTRAINT PK_CARTS PRIMARY KEY (Email, Cart),
    CONSTRAINT FK_CARTS_ACCOUNTS FOREIGN KEY (Email)  REFERENCES dbo.ACCOUNTS (Email),
    CONSTRAINT FK_CARTS_COUPONS  FOREIGN KEY (Coupon) REFERENCES dbo.COUPONS (Coupon)
);

CREATE TABLE dbo.CART_ITEMS (
    ISN       INT          NOT NULL,
    Custom    INT          NOT NULL,
    Email     VARCHAR(50)  NOT NULL,
    Cart      INT          NOT NULL,
    Quantity  INT          NOT NULL CONSTRAINT CK_CART_ITEMS_MIN_QTY CHECK (Quantity >= 12),
    CONSTRAINT PK_CART_ITEMS PRIMARY KEY (ISN, Custom, Email, Cart),
    CONSTRAINT FK_CART_ITEMS_CUSTOM_SOCKS FOREIGN KEY (ISN, Custom) REFERENCES dbo.CUSTOM_SOCKS (ISN, Custom),
    CONSTRAINT FK_CART_ITEMS_CARTS        FOREIGN KEY (Email, Cart) REFERENCES dbo.CARTS (Email, Cart)
);

-- Order numbers for new checkouts (the seed script moves it past the loaded orders)
CREATE SEQUENCE dbo.SEQ_ORDER_NUMBER AS INT START WITH 1 INCREMENT BY 1;

CREATE TABLE dbo.ORDERS (
    Order_Number   INT           NOT NULL CONSTRAINT PK_ORDERS PRIMARY KEY,
    Order_Date     DATE          NOT NULL,
    Country        VARCHAR(60)   NOT NULL,
    City           VARCHAR(60)   NULL,
    Street         VARCHAR(60)   NULL,
    House_Number   INT           NULL CONSTRAINT CK_ORDERS_HOUSE CHECK (House_Number > 0),
    Comment        VARCHAR(250)  NULL,
    Coupon         VARCHAR(20)   NULL,
    Card_ID        INT           NOT NULL,
    Email          VARCHAR(50)   NOT NULL,
    Cart           INT           NOT NULL,
    CONSTRAINT FK_ORDERS_COUNTRIES    FOREIGN KEY (Country)     REFERENCES dbo.COUNTRIES (Country),
    CONSTRAINT FK_ORDERS_COUPONS      FOREIGN KEY (Coupon)      REFERENCES dbo.COUPONS (Coupon),
    CONSTRAINT FK_ORDERS_CREDIT_CARDS FOREIGN KEY (Card_ID)     REFERENCES dbo.CREDIT_CARDS (Card_ID),
    CONSTRAINT FK_ORDERS_CARTS        FOREIGN KEY (Email, Cart) REFERENCES dbo.CARTS (Email, Cart)
);

CREATE TABLE dbo.ORDER_ITEMS (
    Order_Number  INT    NOT NULL,
    ISN           INT    NOT NULL,
    Custom        INT    NOT NULL,
    Quantity      INT    NOT NULL CONSTRAINT CK_ORDER_ITEMS_MIN_QTY CHECK (Quantity >= 12),
    Unit_Price    MONEY  NOT NULL CONSTRAINT CK_ORDER_ITEMS_PRICE CHECK (Unit_Price > 0),
    CONSTRAINT PK_ORDER_ITEMS PRIMARY KEY (Order_Number, ISN, Custom),
    CONSTRAINT FK_ORDER_ITEMS_ORDERS       FOREIGN KEY (Order_Number) REFERENCES dbo.ORDERS (Order_Number),
    CONSTRAINT FK_ORDER_ITEMS_CUSTOM_SOCKS FOREIGN KEY (ISN, Custom)  REFERENCES dbo.CUSTOM_SOCKS (ISN, Custom)
);

CREATE TABLE dbo.REVIEWS (
    Review             INT           NOT NULL CONSTRAINT PK_REVIEWS PRIMARY KEY,
    Review_Date        DATETIME2(0)  NOT NULL,
    Rating             TINYINT       NOT NULL CONSTRAINT CK_REVIEWS_RATING CHECK (Rating BETWEEN 1 AND 5),
    Review_Text        VARCHAR(250)  NULL,
    Verified_Customer  BIT           NOT NULL CONSTRAINT DF_REVIEWS_VERIFIED DEFAULT (0),
    ISN                INT           NOT NULL,
    Email              VARCHAR(50)   NOT NULL,
    CONSTRAINT FK_REVIEWS_SOCKS    FOREIGN KEY (ISN)   REFERENCES dbo.SOCKS (ISN),
    CONSTRAINT FK_REVIEWS_ACCOUNTS FOREIGN KEY (Email) REFERENCES dbo.ACCOUNTS (Email)
);
GO

/* =============================================================================
   Indexes on foreign keys used by the analytical queries
   (SQL Server does not index foreign keys automatically)
   ============================================================================= */
CREATE INDEX IX_ORDERS_CART        ON dbo.ORDERS (Email, Cart) INCLUDE (Order_Date, Country);
CREATE INDEX IX_ORDER_ITEMS_SOCK   ON dbo.ORDER_ITEMS (ISN, Custom) INCLUDE (Quantity, Unit_Price);
CREATE INDEX IX_ORDERS_DATE        ON dbo.ORDERS (Order_Date);
CREATE INDEX IX_CART_ITEMS_CART    ON dbo.CART_ITEMS (Email, Cart) INCLUDE (Quantity);
CREATE INDEX IX_REVIEWS_SOCK       ON dbo.REVIEWS (ISN, Review_Date) INCLUDE (Rating);
CREATE INDEX IX_CUSTOM_SOCKS_SIZE  ON dbo.CUSTOM_SOCKS (Size);
GO
