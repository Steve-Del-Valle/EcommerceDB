/* ============================================================
   EcommerceDB
   Script 01: Database Creation & Lookup Tables
   Target: SQL Server 2022
   ============================================================
   Purpose: Foundational lookup/reference tables that drive the
   flexibility of the schema (multi-channel, configurable fee
   types, product/order status, return reasons). These are
   seeded with a small set of sane defaults so the schema is
   usable immediately, but every list is designed to be
   extended by the business without a schema change.
   ============================================================ */

USE master;
GO

IF DB_ID('EcommerceDB') IS NULL
BEGIN
    CREATE DATABASE EcommerceDB;
END
GO

USE EcommerceDB;
GO

/* ------------------------------------------------------------
   Channel
   Sales channel the order originated from. Kept generic on
   purpose -- Amazon, Shopify, eBay, wholesale, a physical POS,
   etc. This is the table that keeps the whole schema from
   being locked to a single marketplace.
   ------------------------------------------------------------ */
IF OBJECT_ID('dbo.Channel', 'U') IS NOT NULL DROP TABLE dbo.Channel;
GO
CREATE TABLE dbo.Channel (
    ChannelID       INT IDENTITY(1,1) PRIMARY KEY,
    ChannelName     NVARCHAR(50)    NOT NULL,
    ChannelType     NVARCHAR(30)    NOT NULL,   -- Marketplace, DTC, Wholesale, POS
    IsActive        BIT             NOT NULL DEFAULT 1,
    DateAdded       DATETIME2(0)    NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_Channel_ChannelName UNIQUE (ChannelName)
);
GO

/* ------------------------------------------------------------
   FeeType
   Master list of fee kinds a channel can charge. Generic by
   design so Amazon referral/FBA fees and Shopify payment
   processing fees live in the same structure. CalculationMethod
   tells the app/reporting layer how to interpret Amount:
   'Percent' = percent of line revenue, 'Flat' = flat per-unit
   or per-order amount, depending on AppliesTo.
   ------------------------------------------------------------ */
IF OBJECT_ID('dbo.FeeType', 'U') IS NOT NULL DROP TABLE dbo.FeeType;
GO
CREATE TABLE dbo.FeeType (
    FeeTypeID           INT IDENTITY(1,1) PRIMARY KEY,
    FeeTypeName          NVARCHAR(50)   NOT NULL,
    CalculationMethod    NVARCHAR(10)   NOT NULL,   -- Percent, Flat
    AppliesTo            NVARCHAR(10)   NOT NULL,   -- Line, Order
    Description           NVARCHAR(200)  NULL,
    IsActive              BIT            NOT NULL DEFAULT 1,
    CONSTRAINT CK_FeeType_CalculationMethod
        CHECK (CalculationMethod IN ('Percent','Flat')),
    CONSTRAINT CK_FeeType_AppliesTo
        CHECK (AppliesTo IN ('Line','Order'))
);
GO

/* ------------------------------------------------------------
   ChannelFeeSchedule
   Ties a FeeType to a specific Channel with an effective-dated
   rate. This is what lets referral fee % or processing fee %
   change over time without losing historical accuracy on past
   orders -- same pattern as ProductCost history in script 02.
   ------------------------------------------------------------ */
IF OBJECT_ID('dbo.ChannelFeeSchedule', 'U') IS NOT NULL DROP TABLE dbo.ChannelFeeSchedule;
GO
CREATE TABLE dbo.ChannelFeeSchedule (
    ChannelFeeScheduleID  INT IDENTITY(1,1) PRIMARY KEY,
    ChannelID             INT             NOT NULL,
    FeeTypeID             INT             NOT NULL,
    Amount                DECIMAL(10,4)   NOT NULL,   -- percent as e.g. 0.1500, or flat currency
    EffectiveStartDate    DATE            NOT NULL,
    EffectiveEndDate      DATE            NULL,       -- NULL = currently in effect
    CONSTRAINT FK_ChannelFeeSchedule_Channel
        FOREIGN KEY (ChannelID) REFERENCES dbo.Channel(ChannelID),
    CONSTRAINT FK_ChannelFeeSchedule_FeeType
        FOREIGN KEY (FeeTypeID) REFERENCES dbo.FeeType(FeeTypeID),
    CONSTRAINT CK_ChannelFeeSchedule_DateRange
        CHECK (EffectiveEndDate IS NULL OR EffectiveEndDate >= EffectiveStartDate)
);
GO

/* ------------------------------------------------------------
   ProductCategory
   Simple self-referencing category tree (Category > Subcategory).
   ------------------------------------------------------------ */
IF OBJECT_ID('dbo.ProductCategory', 'U') IS NOT NULL DROP TABLE dbo.ProductCategory;
GO
CREATE TABLE dbo.ProductCategory (
    ProductCategoryID     INT IDENTITY(1,1) PRIMARY KEY,
    CategoryName          NVARCHAR(50)    NOT NULL,
    ParentCategoryID      INT             NULL,
    CONSTRAINT FK_ProductCategory_Parent
        FOREIGN KEY (ParentCategoryID) REFERENCES dbo.ProductCategory(ProductCategoryID)
);
GO

/* ------------------------------------------------------------
   ProductStatus
   Active, Discontinued, Seasonal, etc.
   ------------------------------------------------------------ */
IF OBJECT_ID('dbo.ProductStatus', 'U') IS NOT NULL DROP TABLE dbo.ProductStatus;
GO
CREATE TABLE dbo.ProductStatus (
    ProductStatusID   INT IDENTITY(1,1) PRIMARY KEY,
    StatusName        NVARCHAR(30)    NOT NULL UNIQUE
);
GO

/* ------------------------------------------------------------
   OrderStatus
   Pending, Shipped, Delivered, Cancelled, Refunded, etc.
   ------------------------------------------------------------ */
IF OBJECT_ID('dbo.OrderStatus', 'U') IS NOT NULL DROP TABLE dbo.OrderStatus;
GO
CREATE TABLE dbo.OrderStatus (
    OrderStatusID     INT IDENTITY(1,1) PRIMARY KEY,
    StatusName        NVARCHAR(30)    NOT NULL UNIQUE
);
GO

/* ------------------------------------------------------------
   ReturnReason
   ------------------------------------------------------------ */
IF OBJECT_ID('dbo.ReturnReason', 'U') IS NOT NULL DROP TABLE dbo.ReturnReason;
GO
CREATE TABLE dbo.ReturnReason (
    ReturnReasonID    INT IDENTITY(1,1) PRIMARY KEY,
    ReasonName        NVARCHAR(50)    NOT NULL UNIQUE,
    IsSellerFault     BIT             NOT NULL DEFAULT 0  -- damaged/wrong item shipped vs. buyer's remorse
);
GO

/* ------------------------------------------------------------
   Seed data -- small, sane defaults. Expand freely.
   ------------------------------------------------------------ */
INSERT INTO dbo.Channel (ChannelName, ChannelType) VALUES
    ('Amazon',   'Marketplace'),
    ('Shopify',  'DTC'),
    ('eBay',     'Marketplace'),
    ('Wholesale','Wholesale');
GO

INSERT INTO dbo.FeeType (FeeTypeName, CalculationMethod, AppliesTo, Description) VALUES
    ('Referral Fee',        'Percent', 'Line',  'Marketplace commission on sale price'),
    ('Fulfillment Fee',     'Flat',    'Line',  'Per-unit pick/pack/ship fee (e.g. FBA)'),
    ('Storage Fee',         'Flat',    'Line',  'Monthly storage cost allocated per unit'),
    ('Payment Processing',  'Percent', 'Order', 'Payment gateway processing fee'),
    ('Advertising Spend',   'Flat',    'Line',  'Allocated PPC/ad spend attributed to a SKU');
GO

INSERT INTO dbo.ProductStatus (StatusName) VALUES
    ('Active'), ('Discontinued'), ('Seasonal'), ('Pending Launch');
GO

INSERT INTO dbo.OrderStatus (StatusName) VALUES
    ('Pending'), ('Shipped'), ('Delivered'), ('Cancelled'), ('Refunded');
GO

INSERT INTO dbo.ReturnReason (ReasonName, IsSellerFault) VALUES
    ('Wrong Item Shipped', 1),
    ('Damaged in Transit', 1),
    ('Defective Product',  1),
    ('No Longer Needed',   0),
    ('Ordered by Mistake', 0),
    ('Better Price Found', 0);
GO

PRINT 'Script 01 complete: database and lookup tables created and seeded.';
GO
