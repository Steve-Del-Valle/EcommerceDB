/* ============================================================
   EcommerceDB
   Script 09: Inventory Views
   Target: SQL Server 2022
   ============================================================
   Depends on: 00, 01, 02

   Supports the dashboard's Inventory tab: current stock level
   per SKU (most recent snapshot) and a whole-catalog stock trend
   over time.
   ============================================================ */

USE EcommerceDB;
GO

IF OBJECT_ID('dbo.vw_CurrentInventory', 'V') IS NOT NULL
    DROP VIEW dbo.vw_CurrentInventory;
GO

/* ------------------------------------------------------------
   vw_CurrentInventory
   Most recent InventorySnapshot row per sellable SKU. Uses
   ROW_NUMBER() partitioned by ProductID, ordered by SnapshotDate
   descending, and keeps only rank 1 -- the standard "latest row
   per group" pattern.
   ------------------------------------------------------------ */
CREATE VIEW dbo.vw_CurrentInventory AS
WITH RankedSnapshots AS (
    SELECT
        ProductID,
        SnapshotDate,
        QuantityOnHand,
        ROW_NUMBER() OVER (PARTITION BY ProductID ORDER BY SnapshotDate DESC) AS rn
    FROM dbo.InventorySnapshot
)
SELECT
    p.ProductID,
    p.SKU,
    p.ProductName,
    ps.StatusName AS ProductStatus,
    rs.SnapshotDate,
    rs.QuantityOnHand
FROM dbo.Product p
INNER JOIN dbo.ProductStatus ps
    ON ps.ProductStatusID = p.ProductStatusID
INNER JOIN RankedSnapshots rs
    ON rs.ProductID = p.ProductID AND rs.rn = 1
WHERE p.IsSellable = 1;
GO

IF OBJECT_ID('dbo.vw_InventoryTrend', 'V') IS NOT NULL
    DROP VIEW dbo.vw_InventoryTrend;
GO

/* ------------------------------------------------------------
   vw_InventoryTrend
   Total units on hand across the whole catalog, by snapshot
   date -- a simple whole-business stock-level trend line.
   ------------------------------------------------------------ */
CREATE VIEW dbo.vw_InventoryTrend AS
SELECT
    SnapshotDate,
    SUM(QuantityOnHand) AS TotalQuantityOnHand
FROM dbo.InventorySnapshot
GROUP BY SnapshotDate;
GO

PRINT 'Script 09 complete: vw_CurrentInventory, vw_InventoryTrend created.';
GO
