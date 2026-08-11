/* ============================================================
   EcommerceDB
   Script 07: Returns Analysis Stored Procedures
   Target: SQL Server 2022
   ============================================================
   Depends on: 00, 01, 02, 03

   Two procs supporting the dashboard's Returns Analysis tab,
   both filterable by date range and optional channel -- same
   parameter shape as usp_GetProductProfitabilityByDateRange, so
   the dashboard's global filter bar can drive all three
   filtered endpoints consistently.
   ============================================================ */

USE EcommerceDB;
GO

IF OBJECT_ID('dbo.usp_GetReturnsByReason', 'P') IS NOT NULL
    DROP PROCEDURE dbo.usp_GetReturnsByReason;
GO

/* ------------------------------------------------------------
   usp_GetReturnsByReason
   Returns grouped by reason within a date range (filtered on
   ReturnDate -- the date the return event happened, not the
   original order date), optionally scoped to one channel.
   ------------------------------------------------------------ */
CREATE PROCEDURE dbo.usp_GetReturnsByReason
    @StartDate    DATE,
    @EndDate      DATE,
    @ChannelName  NVARCHAR(50) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @StartDate > @EndDate
    BEGIN
        RAISERROR('StartDate must be on or before EndDate.', 16, 1);
        RETURN;
    END

    SELECT
        rr.ReturnReasonID,
        rr.ReasonName,
        rr.IsSellerFault,
        COUNT(DISTINCT r.ReturnID)                                     AS ReturnCount,
        SUM(r.QuantityReturned)                                         AS TotalQuantityReturned,
        SUM(CASE WHEN r.Restocked = 1 THEN r.QuantityReturned ELSE 0 END) AS RestockedQuantity,
        CASE
            WHEN SUM(r.QuantityReturned) = 0 THEN NULL
            ELSE CAST(ROUND(
                CAST(SUM(CASE WHEN r.Restocked = 1 THEN r.QuantityReturned ELSE 0 END) AS DECIMAL(10,4))
                / SUM(r.QuantityReturned), 4) AS DECIMAL(9,4))
        END                                                              AS RestockRate
    FROM dbo.[Return] r
    INNER JOIN dbo.ReturnReason rr
        ON rr.ReturnReasonID = r.ReturnReasonID
    INNER JOIN dbo.OrderLine ol
        ON ol.OrderLineID = r.OrderLineID
    INNER JOIN dbo.[Order] o
        ON o.OrderID = ol.OrderID
    INNER JOIN dbo.Channel c
        ON c.ChannelID = o.ChannelID
    WHERE r.ReturnDate >= @StartDate
      AND r.ReturnDate < DATEADD(DAY, 1, @EndDate)
      AND (@ChannelName IS NULL OR c.ChannelName = @ChannelName)
    GROUP BY rr.ReturnReasonID, rr.ReasonName, rr.IsSellerFault
    ORDER BY TotalQuantityReturned DESC;
END
GO

IF OBJECT_ID('dbo.usp_GetReturnsBySku', 'P') IS NOT NULL
    DROP PROCEDURE dbo.usp_GetReturnsBySku;
GO

/* ------------------------------------------------------------
   usp_GetReturnsBySku
   Per-SKU return rate within a date range (filtered on
   OrderDate -- "of what sold in this period, how much came
   back"), optionally scoped to one channel. QuantitySold here
   is the gross quantity ordered, not netted against returns --
   this is intentionally the denominator for a rate calculation,
   not a profitability figure.
   ------------------------------------------------------------ */
CREATE PROCEDURE dbo.usp_GetReturnsBySku
    @StartDate    DATE,
    @EndDate      DATE,
    @ChannelName  NVARCHAR(50) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @StartDate > @EndDate
    BEGIN
        RAISERROR('StartDate must be on or before EndDate.', 16, 1);
        RETURN;
    END

    SELECT
        p.ProductID,
        p.SKU,
        p.ProductName,
        SUM(ol.Quantity)                                     AS QuantitySold,
        SUM(ISNULL(ra.QtyReturned, 0))                        AS QuantityReturned,
        CASE
            WHEN SUM(ol.Quantity) = 0 THEN NULL
            ELSE CAST(ROUND(
                CAST(SUM(ISNULL(ra.QtyReturned, 0)) AS DECIMAL(10,4))
                / SUM(ol.Quantity), 4) AS DECIMAL(9,4))
        END                                                    AS ReturnRate
    FROM dbo.Product p
    INNER JOIN dbo.OrderLine ol
        ON ol.ProductID = p.ProductID
    INNER JOIN dbo.[Order] o
        ON o.OrderID = ol.OrderID
    INNER JOIN dbo.Channel c
        ON c.ChannelID = o.ChannelID
    LEFT JOIN (
        SELECT OrderLineID, SUM(QuantityReturned) AS QtyReturned
        FROM dbo.[Return]
        GROUP BY OrderLineID
    ) ra ON ra.OrderLineID = ol.OrderLineID
    WHERE p.IsSellable = 1
      AND o.OrderDate >= @StartDate
      AND o.OrderDate < DATEADD(DAY, 1, @EndDate)
      AND (@ChannelName IS NULL OR c.ChannelName = @ChannelName)
    GROUP BY p.ProductID, p.SKU, p.ProductName
    HAVING SUM(ISNULL(ra.QtyReturned, 0)) > 0
    ORDER BY ReturnRate DESC;
END
GO

PRINT 'Script 07 complete: usp_GetReturnsByReason, usp_GetReturnsBySku created.';
GO
