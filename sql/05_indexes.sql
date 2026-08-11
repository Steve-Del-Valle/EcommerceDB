/* ============================================================
   EcommerceDB
   Script 05: Indexes
   Target: SQL Server 2022
   ============================================================
   Depends on: 00, 01, 02, 03, 04

   Why this script exists: SQL Server automatically creates an
   index on a table's PRIMARY KEY, but it does NOT automatically
   index FOREIGN KEY columns. Every join in this schema (and
   there are a lot, given the layered view design) is joining on
   an FK column that has no index unless one is added here --
   meaning every join would otherwise force a full table scan on
   the child table as it grows. This script adds targeted
   indexes on FK columns and on columns used heavily in WHERE
   clauses (OrderDate, effective-dated ranges), each with a
   comment explaining which query pattern it's speeding up.
   ============================================================ */

USE EcommerceDB;
GO

/* ------------------------------------------------------------
   [Order] -- supports date-range filtering (the stored proc
   and both profitability views filter/join on OrderDate) and
   channel/status filtering.
   ------------------------------------------------------------ */
DROP INDEX IF EXISTS IX_Order_OrderDate ON dbo.[Order];
CREATE INDEX IX_Order_OrderDate ON dbo.[Order] (OrderDate);
GO

DROP INDEX IF EXISTS IX_Order_ChannelID ON dbo.[Order];
CREATE INDEX IX_Order_ChannelID ON dbo.[Order] (ChannelID);
GO

DROP INDEX IF EXISTS IX_Order_OrderStatusID ON dbo.[Order];
CREATE INDEX IX_Order_OrderStatusID ON dbo.[Order] (OrderStatusID);
GO

/* ------------------------------------------------------------
   OrderLine -- the most heavily joined table in the schema.
   Every view and the stored proc join back to Order via OrderID
   and out to Product via ProductID.
   ------------------------------------------------------------ */
DROP INDEX IF EXISTS IX_OrderLine_OrderID ON dbo.OrderLine;
CREATE INDEX IX_OrderLine_OrderID ON dbo.OrderLine (OrderID);
GO

DROP INDEX IF EXISTS IX_OrderLine_ProductID ON dbo.OrderLine;
CREATE INDEX IX_OrderLine_ProductID ON dbo.OrderLine (ProductID);
GO

/* ------------------------------------------------------------
   OrderLineFee -- vw_OrderLineNetFinancials aggregates fees
   per OrderLineID and filters/joins on FeeTypeID to identify
   Referral Fee for the return-netting calculation.
   ------------------------------------------------------------ */
DROP INDEX IF EXISTS IX_OrderLineFee_OrderLineID ON dbo.OrderLineFee;
CREATE INDEX IX_OrderLineFee_OrderLineID ON dbo.OrderLineFee (OrderLineID);
GO

DROP INDEX IF EXISTS IX_OrderLineFee_FeeTypeID ON dbo.OrderLineFee;
CREATE INDEX IX_OrderLineFee_FeeTypeID ON dbo.OrderLineFee (FeeTypeID);
GO

/* ------------------------------------------------------------
   ProductCost -- the OUTER APPLY in vw_OrderLineNetFinancials
   runs this lookup once per order line: find the most recent
   cost row for a ProductID where EffectiveStartDate <= the
   order date. A composite index on (ProductID, EffectiveStartDate)
   lets that seek instead of scan, which matters a lot once this
   runs across tens of thousands of order lines.
   ------------------------------------------------------------ */
DROP INDEX IF EXISTS IX_ProductCost_ProductID_EffectiveStartDate ON dbo.ProductCost;
CREATE INDEX IX_ProductCost_ProductID_EffectiveStartDate
    ON dbo.ProductCost (ProductID, EffectiveStartDate)
    INCLUDE (UnitCost, EffectiveEndDate);
GO

/* ------------------------------------------------------------
   ChannelFeeSchedule -- looked up by (ChannelID, FeeTypeID)
   filtered to the currently-active row (EffectiveEndDate IS
   NULL) both by the data generator and conceptually by any
   future fee-calculation logic.
   ------------------------------------------------------------ */
DROP INDEX IF EXISTS IX_ChannelFeeSchedule_Channel_FeeType ON dbo.ChannelFeeSchedule;
CREATE INDEX IX_ChannelFeeSchedule_Channel_FeeType
    ON dbo.ChannelFeeSchedule (ChannelID, FeeTypeID, EffectiveEndDate)
    INCLUDE (Amount);
GO

/* ------------------------------------------------------------
   Return -- vw_OrderLineNetFinancials' ReturnAgg CTE groups by
   OrderLineID; ReturnReasonID supports any future reporting on
   return reasons (e.g. "what % of returns are seller-fault?").
   ------------------------------------------------------------ */
DROP INDEX IF EXISTS IX_Return_OrderLineID ON dbo.[Return];
CREATE INDEX IX_Return_OrderLineID ON dbo.[Return] (OrderLineID);
GO

DROP INDEX IF EXISTS IX_Return_ReturnReasonID ON dbo.[Return];
CREATE INDEX IX_Return_ReturnReasonID ON dbo.[Return] (ReturnReasonID);
GO

/* ------------------------------------------------------------
   InventorySnapshot and Product -- supports inventory lookups
   by SKU and the parent/child product hierarchy traversal.
   ------------------------------------------------------------ */
DROP INDEX IF EXISTS IX_InventorySnapshot_ProductID ON dbo.InventorySnapshot;
CREATE INDEX IX_InventorySnapshot_ProductID ON dbo.InventorySnapshot (ProductID);
GO

DROP INDEX IF EXISTS IX_Product_ParentProductID ON dbo.Product;
CREATE INDEX IX_Product_ParentProductID ON dbo.Product (ParentProductID);
GO

DROP INDEX IF EXISTS IX_Product_ProductCategoryID ON dbo.Product;
CREATE INDEX IX_Product_ProductCategoryID ON dbo.Product (ProductCategoryID);
GO

DROP INDEX IF EXISTS IX_Product_ProductStatusID ON dbo.Product;
CREATE INDEX IX_Product_ProductStatusID ON dbo.Product (ProductStatusID);
GO

PRINT 'Script 05 complete: FK and query-pattern indexes created.';
GO
