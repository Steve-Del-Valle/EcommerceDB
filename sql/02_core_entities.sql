/* ============================================================
   EcommerceDB
   Script 02: Core Entities
   Target: SQL Server 2022
   ============================================================
   Depends on: 01_database_and_lookups.sql
   ============================================================ */

USE EcommerceDB;
GO

/* ------------------------------------------------------------
   Teardown (reverse dependency order)
   Drops everything this script owns before recreating, so the
   script can be re-run safely any number of times. Individual
   CREATE blocks below no longer need their own DROP -- doing
   it once, in the right order, up front avoids the FK-blocked-
   drop errors that happen when tables are dropped out of order.
   ------------------------------------------------------------ */
IF OBJECT_ID('dbo.Return', 'U') IS NOT NULL DROP TABLE dbo.[Return];
IF OBJECT_ID('dbo.InventorySnapshot', 'U') IS NOT NULL DROP TABLE dbo.InventorySnapshot;
IF OBJECT_ID('dbo.OrderLineFee', 'U') IS NOT NULL DROP TABLE dbo.OrderLineFee;
IF OBJECT_ID('dbo.OrderLine', 'U') IS NOT NULL DROP TABLE dbo.OrderLine;
IF OBJECT_ID('dbo.[Order]', 'U') IS NOT NULL DROP TABLE dbo.[Order];
IF OBJECT_ID('dbo.ProductCost', 'U') IS NOT NULL DROP TABLE dbo.ProductCost;
IF OBJECT_ID('dbo.Product', 'U') IS NOT NULL DROP TABLE dbo.Product;
GO

/* ------------------------------------------------------------
   Product
   Self-referencing parent/child model:
     - A PARENT row (ParentProductID IS NULL, IsSellable = 0)
       represents the product family, e.g. "T-Shirt - Classic
       Crew". It groups variations but is never itself ordered.
     - A CHILD row (ParentProductID = parent's ProductID,
       IsSellable = 1) is an actual purchasable SKU/variation,
       e.g. Small/Red, Medium/Blue.
     - A STANDALONE product with no variations is simply a
       child-shaped row with ParentProductID NULL and
       IsSellable = 1 -- no family record needed.
   Size/Color are kept simple as nullable attribute columns on
   the child row for v1. If a third variation dimension shows
   up later (material, pack size, etc.) this is the spot to
   pull out into a generic ProductAttribute table.
   ------------------------------------------------------------ */
CREATE TABLE dbo.Product (
    ProductID           INT IDENTITY(1,1) PRIMARY KEY,
    SKU                  NVARCHAR(50)    NULL,   -- required for sellable rows only
    ProductName          NVARCHAR(150)   NOT NULL,
    ParentProductID      INT             NULL,
    ProductCategoryID    INT             NOT NULL,
    ProductStatusID      INT             NOT NULL,
    IsSellable           BIT             NOT NULL DEFAULT 1,
    Size                 NVARCHAR(20)    NULL,
    Color                NVARCHAR(30)    NULL,
    UPC                  NVARCHAR(20)    NULL,
    DateAdded            DATETIME2(0)    NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT FK_Product_Parent
        FOREIGN KEY (ParentProductID) REFERENCES dbo.Product(ProductID),
    CONSTRAINT FK_Product_Category
        FOREIGN KEY (ProductCategoryID) REFERENCES dbo.ProductCategory(ProductCategoryID),
    CONSTRAINT FK_Product_Status
        FOREIGN KEY (ProductStatusID) REFERENCES dbo.ProductStatus(ProductStatusID),
    CONSTRAINT CK_Product_SellableRequiresSKU
        CHECK (IsSellable = 0 OR SKU IS NOT NULL),
    CONSTRAINT CK_Product_ParentNotSellable
        CHECK (ParentProductID IS NULL OR IsSellable = 1)
);
GO

-- SKU must be unique, but only enforced where populated (parent grouping rows have no SKU)
CREATE UNIQUE INDEX UQ_Product_SKU ON dbo.Product(SKU) WHERE SKU IS NOT NULL;
GO

/* ------------------------------------------------------------
   ProductCost
   Effective-dated COGS history per sellable SKU. Same pattern
   as ChannelFeeSchedule -- new supplier cost gets a new row
   with a new EffectiveStartDate rather than overwriting, so
   past orders always calculate margin against the cost that
   was actually in effect at time of sale.
   ------------------------------------------------------------ */
CREATE TABLE dbo.ProductCost (
    ProductCostID        INT IDENTITY(1,1) PRIMARY KEY,
    ProductID             INT             NOT NULL,
    UnitCost               DECIMAL(10,2)   NOT NULL,
    EffectiveStartDate     DATE            NOT NULL,
    EffectiveEndDate       DATE            NULL,      -- NULL = currently in effect
    CONSTRAINT FK_ProductCost_Product
        FOREIGN KEY (ProductID) REFERENCES dbo.Product(ProductID),
    CONSTRAINT CK_ProductCost_DateRange
        CHECK (EffectiveEndDate IS NULL OR EffectiveEndDate >= EffectiveStartDate),
    CONSTRAINT CK_ProductCost_NonNegative
        CHECK (UnitCost >= 0)
);
GO

/* ------------------------------------------------------------
   [Order]
   Order header. "Order" is a reserved word, so bracket it
   consistently everywhere it's referenced.
   ------------------------------------------------------------ */
CREATE TABLE dbo.[Order] (
    OrderID                 INT IDENTITY(1,1) PRIMARY KEY,
    ChannelID                INT             NOT NULL,
    OrderStatusID            INT             NOT NULL,
    MarketplaceOrderNumber   NVARCHAR(50)    NULL,   -- e.g. Amazon Order ID
    OrderDate                DATETIME2(0)    NOT NULL,
    CONSTRAINT FK_Order_Channel
        FOREIGN KEY (ChannelID) REFERENCES dbo.Channel(ChannelID),
    CONSTRAINT FK_Order_Status
        FOREIGN KEY (OrderStatusID) REFERENCES dbo.OrderStatus(OrderStatusID)
);
GO

/* ------------------------------------------------------------
   OrderLine
   One row per SKU sold within an order. Only sellable products
   can appear here -- enforced in application/generator logic
   (a CHECK can't reach across tables without a trigger, so this
   is documented here as a load-time rule, not a hard constraint).
   ------------------------------------------------------------ */
CREATE TABLE dbo.OrderLine (
    OrderLineID          INT IDENTITY(1,1) PRIMARY KEY,
    OrderID                INT             NOT NULL,
    ProductID              INT             NOT NULL,
    Quantity                INT             NOT NULL,
    UnitSalePrice           DECIMAL(10,2)   NOT NULL,
    DiscountAmount          DECIMAL(10,2)   NOT NULL DEFAULT 0,
    CONSTRAINT FK_OrderLine_Order
        FOREIGN KEY (OrderID) REFERENCES dbo.[Order](OrderID),
    CONSTRAINT FK_OrderLine_Product
        FOREIGN KEY (ProductID) REFERENCES dbo.Product(ProductID),
    CONSTRAINT CK_OrderLine_QuantityPositive
        CHECK (Quantity > 0),
    CONSTRAINT CK_OrderLine_PriceNonNegative
        CHECK (UnitSalePrice >= 0 AND DiscountAmount >= 0)
);
GO

/* ------------------------------------------------------------
   OrderLineFee
   Allocates a specific fee (sourced from ChannelFeeSchedule at
   time of sale) down to the order line. FeeAmount is stored as
   a calculated dollar value at load time -- not recalculated
   later -- so historical margin never shifts if a fee schedule
   changes after the fact.
   ------------------------------------------------------------ */
CREATE TABLE dbo.OrderLineFee (
    OrderLineFeeID     INT IDENTITY(1,1) PRIMARY KEY,
    OrderLineID          INT             NOT NULL,
    FeeTypeID             INT             NOT NULL,
    FeeAmount              DECIMAL(10,2)   NOT NULL,
    CONSTRAINT FK_OrderLineFee_OrderLine
        FOREIGN KEY (OrderLineID) REFERENCES dbo.OrderLine(OrderLineID),
    CONSTRAINT FK_OrderLineFee_FeeType
        FOREIGN KEY (FeeTypeID) REFERENCES dbo.FeeType(FeeTypeID),
    CONSTRAINT CK_OrderLineFee_NonNegative
        CHECK (FeeAmount >= 0)
);
GO

/* ------------------------------------------------------------
   InventorySnapshot
   Point-in-time on-hand quantity per sellable SKU, optionally
   split by channel/location (e.g. Amazon FBA warehouse stock
   vs. seller-fulfilled stock at home base).
   ------------------------------------------------------------ */
CREATE TABLE dbo.InventorySnapshot (
    InventorySnapshotID   INT IDENTITY(1,1) PRIMARY KEY,
    ProductID               INT             NOT NULL,
    ChannelID                INT             NULL,   -- NULL = combined/home-base stock
    SnapshotDate              DATE            NOT NULL,
    QuantityOnHand             INT             NOT NULL,
    CONSTRAINT FK_InventorySnapshot_Product
        FOREIGN KEY (ProductID) REFERENCES dbo.Product(ProductID),
    CONSTRAINT FK_InventorySnapshot_Channel
        FOREIGN KEY (ChannelID) REFERENCES dbo.Channel(ChannelID),
    CONSTRAINT CK_InventorySnapshot_NonNegative
        CHECK (QuantityOnHand >= 0)
);
GO

/* ------------------------------------------------------------
   Return
   ------------------------------------------------------------ */
CREATE TABLE dbo.[Return] (
    ReturnID            INT IDENTITY(1,1) PRIMARY KEY,
    OrderLineID           INT             NOT NULL,
    ReturnReasonID         INT             NOT NULL,
    ReturnDate               DATE            NOT NULL,
    QuantityReturned          INT             NOT NULL,
    Restocked                  BIT             NOT NULL DEFAULT 0,
    CONSTRAINT FK_Return_OrderLine
        FOREIGN KEY (OrderLineID) REFERENCES dbo.OrderLine(OrderLineID),
    CONSTRAINT FK_Return_ReturnReason
        FOREIGN KEY (ReturnReasonID) REFERENCES dbo.ReturnReason(ReturnReasonID),
    CONSTRAINT CK_Return_QuantityPositive
        CHECK (QuantityReturned > 0)
);
GO

PRINT 'Script 02 complete: core entities created (Product hierarchy, cost history, orders, inventory, returns).';
GO
