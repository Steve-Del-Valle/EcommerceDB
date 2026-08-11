/* ============================================================
   EcommerceDB
   Script 03: Views
   Target: SQL Server 2022
   ============================================================
   Depends on: 00, 01, 02

   Layered design:
     vw_OrderLineNetFinancials  (line-level, netting logic lives here once)
       -> vw_ProductProfitability          (rolled up by SKU)
       -> vw_ProductProfitabilityByMonth   (rolled up by SKU + month)

   Netting rules (the "how a return actually works" logic):
   - Cancelled orders are excluded entirely -- they never
     shipped, so they never really "sold."
   - Every returned unit loses its revenue, regardless of
     whether it was restocked -- the customer got their money
     back either way.
   - COGS is only recovered for units that were actually
     restocked (Return.Restocked = 1). A damaged/defective
     return that gets discarded still cost the business the
     unit -- that COGS stays as a sunk cost.
   - Referral Fee is refunded proportionally on returned units
     (standard Amazon-style policy: marketplace commission is
     returned when an item is returned). Fulfillment Fee,
     Storage Fee, Payment Processing, and Advertising Spend are
     NOT refunded -- those costs were already incurred doing
     the work of shipping/storing/acquiring the sale, return or
     not. This mirrors how Amazon settlement reports actually
     treat FBA returns.
   - Assumes a Return row exists whenever a real return happened.
     Nothing in the schema enforces that a Refunded order has a
     matching Return record -- that's a data-integrity
     expectation, not a hard constraint.
   ============================================================ */

USE EcommerceDB;
GO

IF OBJECT_ID('dbo.vw_ProductProfitabilityByMonth', 'V') IS NOT NULL
    DROP VIEW dbo.vw_ProductProfitabilityByMonth;
GO
IF OBJECT_ID('dbo.vw_ProductProfitability', 'V') IS NOT NULL
    DROP VIEW dbo.vw_ProductProfitability;
GO
IF OBJECT_ID('dbo.vw_OrderLineNetFinancials', 'V') IS NOT NULL
    DROP VIEW dbo.vw_OrderLineNetFinancials;
GO

/* ------------------------------------------------------------
   vw_OrderLineNetFinancials
   One row per order line, with returns/cancellations already
   netted out. Every view built on top of this one inherits the
   same netting logic automatically -- change the rule once here,
   both rollups stay consistent.
   ------------------------------------------------------------ */
CREATE VIEW dbo.vw_OrderLineNetFinancials AS
WITH ReturnAgg AS (
    SELECT
        OrderLineID,
        SUM(QuantityReturned) AS QtyReturned,
        SUM(CASE WHEN Restocked = 1 THEN QuantityReturned ELSE 0 END) AS QtyRestocked
    FROM dbo.[Return]
    GROUP BY OrderLineID
),
LineCost AS (
    SELECT
        ol.OrderLineID,
        ol.ProductID,
        o.OrderDate,
        ol.Quantity,
        ol.UnitSalePrice,
        ol.DiscountAmount,
        pc.UnitCost,
        ISNULL(ra.QtyReturned, 0)  AS QtyReturned,
        ISNULL(ra.QtyRestocked, 0) AS QtyRestocked
    FROM dbo.OrderLine ol
    INNER JOIN dbo.[Order] o
        ON o.OrderID = ol.OrderID
    INNER JOIN dbo.OrderStatus os
        ON os.OrderStatusID = o.OrderStatusID
    LEFT JOIN ReturnAgg ra
        ON ra.OrderLineID = ol.OrderLineID
    OUTER APPLY (
        SELECT TOP 1 pc.UnitCost
        FROM dbo.ProductCost pc
        WHERE pc.ProductID = ol.ProductID
          AND CAST(o.OrderDate AS DATE) >= pc.EffectiveStartDate
          AND (pc.EffectiveEndDate IS NULL OR CAST(o.OrderDate AS DATE) <= pc.EffectiveEndDate)
        ORDER BY pc.EffectiveStartDate DESC
    ) pc
    WHERE os.StatusName <> 'Cancelled'
),
FeeTotal AS (
    SELECT
        olf.OrderLineID,
        SUM(
            CASE
                WHEN ft.FeeTypeName = 'Referral Fee' AND ol.Quantity > 0
                    THEN olf.FeeAmount * (1.0 - (CAST(ISNULL(ra.QtyReturned, 0) AS DECIMAL(10,4)) / ol.Quantity))
                ELSE olf.FeeAmount
            END
        ) AS NetLineFees
    FROM dbo.OrderLineFee olf
    INNER JOIN dbo.FeeType ft
        ON ft.FeeTypeID = olf.FeeTypeID
    INNER JOIN dbo.OrderLine ol
        ON ol.OrderLineID = olf.OrderLineID
    LEFT JOIN ReturnAgg ra
        ON ra.OrderLineID = olf.OrderLineID
    GROUP BY olf.OrderLineID
)
SELECT
    lc.OrderLineID,
    lc.ProductID,
    lc.OrderDate,
    (lc.Quantity - lc.QtyReturned)                                             AS NetUnits,
    -- revenue per unit (post line-discount), applied to units not returned
    ((lc.UnitSalePrice * lc.Quantity - lc.DiscountAmount) / NULLIF(lc.Quantity, 0))
        * (lc.Quantity - lc.QtyReturned)                                       AS NetRevenue,
    -- COGS charged for everything except units actually restocked
    lc.UnitCost * (lc.Quantity - lc.QtyRestocked)                              AS NetCOGS,
    ISNULL(ft.NetLineFees, 0)                                                  AS NetFees
FROM LineCost lc
LEFT JOIN FeeTotal ft
    ON ft.OrderLineID = lc.OrderLineID;
GO

/* ------------------------------------------------------------
   vw_ProductProfitability
   Per-SKU rollup, net of cancellations and returns.
   ------------------------------------------------------------ */
CREATE VIEW dbo.vw_ProductProfitability AS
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
WHERE p.IsSellable = 1
GROUP BY p.ProductID, p.SKU, p.ProductName;
GO

/* ------------------------------------------------------------
   vw_ProductProfitabilityByMonth
   Same rollup, sliced by calendar month -- built for spotting
   margin erosion or volume trends over time per SKU.
   ------------------------------------------------------------ */
CREATE VIEW dbo.vw_ProductProfitabilityByMonth AS
SELECT
    p.ProductID,
    p.SKU,
    p.ProductName,
    DATEFROMPARTS(YEAR(nf.OrderDate), MONTH(nf.OrderDate), 1)  AS MonthStartDate,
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
WHERE p.IsSellable = 1
GROUP BY p.ProductID, p.SKU, p.ProductName,
         DATEFROMPARTS(YEAR(nf.OrderDate), MONTH(nf.OrderDate), 1);
GO

PRINT 'Script 03 complete: vw_OrderLineNetFinancials, vw_ProductProfitability, vw_ProductProfitabilityByMonth created.';
GO
