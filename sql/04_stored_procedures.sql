/* ============================================================
   EcommerceDB
   Script 04: Stored Procedures
   Target: SQL Server 2022
   ============================================================
   Depends on: 00, 01, 02, 03
   ============================================================ */

USE EcommerceDB;
GO

IF OBJECT_ID('dbo.usp_GetProductProfitabilityByDateRange', 'P') IS NOT NULL
    DROP PROCEDURE dbo.usp_GetProductProfitabilityByDateRange;
GO

/* ------------------------------------------------------------
   usp_GetProductProfitabilityByDateRange
   Per-SKU profitability for an arbitrary date range, with
   optional SKU and channel filters. Built directly on top of
   vw_OrderLineNetFinancials (the line-level netting base) rather
   than the pre-aggregated vw_ProductProfitability, so the date
   filter is applied BEFORE aggregation -- this gives correct
   results for any arbitrary range (e.g. "last 45 days" or a
   custom fiscal quarter), not just whole calendar months.

   Parameters:
     @StartDate    Inclusive start of the date range
     @EndDate      Inclusive end of the date range
     @SKU          Optional -- filter to a single SKU
     @ChannelName  Optional -- filter to a single sales channel
                   (e.g. 'Amazon'). Must match Channel.ChannelName.

   Example usage:
     EXEC dbo.usp_GetProductProfitabilityByDateRange
          @StartDate = '2026-01-01', @EndDate = '2026-03-31';

     EXEC dbo.usp_GetProductProfitabilityByDateRange
          @StartDate = '2026-01-01', @EndDate = '2026-12-31',
          @ChannelName = 'Amazon';
   ------------------------------------------------------------ */
CREATE PROCEDURE dbo.usp_GetProductProfitabilityByDateRange
    @StartDate    DATE,
    @EndDate      DATE,
    @SKU          NVARCHAR(50)  = NULL,
    @ChannelName  NVARCHAR(50)  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @StartDate > @EndDate
    BEGIN
        RAISERROR('StartDate must be on or before EndDate.', 16, 1);
        RETURN;
    END

    IF @ChannelName IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Channel WHERE ChannelName = @ChannelName)
    BEGIN
        RAISERROR('ChannelName %s does not match any row in dbo.Channel.', 16, 1, @ChannelName);
        RETURN;
    END

    SELECT
        p.ProductID,
        p.SKU,
        p.ProductName,
        SUM(nf.NetUnits)                                                          AS UnitsSold,
        CAST(ROUND(SUM(nf.NetRevenue), 2) AS DECIMAL(12,2))                       AS GrossRevenue,
        CAST(ROUND(SUM(nf.NetCOGS), 2) AS DECIMAL(12,2))                          AS TotalCOGS,
        CAST(ROUND(SUM(nf.NetFees), 2) AS DECIMAL(12,2))                          AS TotalFees,
        CAST(ROUND(SUM(nf.NetRevenue) - SUM(nf.NetCOGS) - SUM(nf.NetFees), 2) AS DECIMAL(12,2)) AS NetProfit,
        CASE
            WHEN SUM(nf.NetRevenue) = 0 THEN NULL
            ELSE CAST(ROUND((SUM(nf.NetRevenue) - SUM(nf.NetCOGS) - SUM(nf.NetFees)) / SUM(nf.NetRevenue), 4) AS DECIMAL(9,4))
        END                                                                        AS MarginPercent
    FROM dbo.Product p
    INNER JOIN dbo.vw_OrderLineNetFinancials nf
        ON nf.ProductID = p.ProductID
    INNER JOIN dbo.OrderLine ol
        ON ol.OrderLineID = nf.OrderLineID
    INNER JOIN dbo.[Order] o
        ON o.OrderID = ol.OrderID
    INNER JOIN dbo.Channel c
        ON c.ChannelID = o.ChannelID
    WHERE p.IsSellable = 1
      AND nf.OrderDate >= @StartDate
      AND nf.OrderDate < DATEADD(DAY, 1, @EndDate)   -- exclusive upper bound makes @EndDate inclusive
                                                       -- even though OrderDate carries a time component
      AND (@SKU IS NULL OR p.SKU = @SKU)
      AND (@ChannelName IS NULL OR c.ChannelName = @ChannelName)
    GROUP BY p.ProductID, p.SKU, p.ProductName
    ORDER BY NetProfit DESC;
END
GO

PRINT 'Script 04 complete: usp_GetProductProfitabilityByDateRange created.';
GO
