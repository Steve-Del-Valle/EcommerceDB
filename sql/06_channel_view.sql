/* ============================================================
   EcommerceDB
   Script 06: Channel Profitability View
   Target: SQL Server 2022
   ============================================================
   Depends on: 00, 01, 02, 03

   Added to support channel-comparison reporting (e.g. the
   dashboard's Channel Comparison tab). Same layered pattern as
   the SKU-level views: built directly on top of
   vw_OrderLineNetFinancials, so cancellation/return netting
   logic stays consistent everywhere.
   ============================================================ */

USE EcommerceDB;
GO

IF OBJECT_ID('dbo.vw_ChannelProfitability', 'V') IS NOT NULL
    DROP VIEW dbo.vw_ChannelProfitability;
GO

CREATE VIEW dbo.vw_ChannelProfitability AS
SELECT
    c.ChannelID,
    c.ChannelName,
    c.ChannelType,
    SUM(nf.NetUnits)                                                          AS UnitsSold,
    CAST(ROUND(SUM(nf.NetRevenue), 2) AS DECIMAL(12,2))                       AS GrossRevenue,
    CAST(ROUND(SUM(nf.NetCOGS), 2) AS DECIMAL(12,2))                          AS TotalCOGS,
    CAST(ROUND(SUM(nf.NetFees), 2) AS DECIMAL(12,2))                          AS TotalFees,
    CAST(ROUND(SUM(nf.NetRevenue) - SUM(nf.NetCOGS) - SUM(nf.NetFees), 2) AS DECIMAL(12,2)) AS NetProfit,
    CASE
        WHEN SUM(nf.NetRevenue) = 0 THEN NULL
        ELSE CAST(ROUND((SUM(nf.NetRevenue) - SUM(nf.NetCOGS) - SUM(nf.NetFees)) / SUM(nf.NetRevenue), 4) AS DECIMAL(9,4))
    END                                                                        AS MarginPercent
FROM dbo.Channel c
INNER JOIN dbo.[Order] o
    ON o.ChannelID = c.ChannelID
INNER JOIN dbo.OrderLine ol
    ON ol.OrderID = o.OrderID
INNER JOIN dbo.vw_OrderLineNetFinancials nf
    ON nf.OrderLineID = ol.OrderLineID
GROUP BY c.ChannelID, c.ChannelName, c.ChannelType;
GO

PRINT 'Script 06 complete: vw_ChannelProfitability created.';
GO
