"""
EcommerceDB Dashboard - Backend API
=====================================
A small FastAPI app that queries EcommerceDB and serves JSON to the React
dashboard frontend. Run this locally alongside your SQL Server instance --
it's not deployed anywhere, just a local dev server.

Requires: fastapi, uvicorn, pyodbc
    pip install fastapi uvicorn pyodbc --break-system-packages

Run with:
    uvicorn main:app --reload --port 8000
"""

import pyodbc
import os
from datetime import date
from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from typing import Optional

# ------------------------------------------------------------------
# Connection config -- loaded from a .env file (never committed to git).
# Copy .env.example to .env in this folder and fill in your own values.
# ------------------------------------------------------------------
load_dotenv()

CONFIG = {
    "server": os.environ.get("DB_SERVER", "localhost"),
    "database": os.environ.get("DB_DATABASE", "EcommerceDB"),
    "uid": os.environ.get("DB_UID", "sa"),
    "pwd": os.environ.get("DB_PWD"),
    "driver": os.environ.get("DB_DRIVER", "{ODBC Driver 18 for SQL Server}"),
}

if not CONFIG["pwd"]:
    raise RuntimeError(
        "DB_PWD is not set. Copy .env.example to .env in this folder "
        "and fill in your SQL Server password before running the app."
    )

CONN_STR = (
    f"DRIVER={CONFIG['driver']};SERVER={CONFIG['server']};DATABASE={CONFIG['database']};"
    f"UID={CONFIG['uid']};PWD={CONFIG['pwd']};TrustServerCertificate=yes;"
)

app = FastAPI(title="EcommerceDB Dashboard API")

# This is a local-only tool (never deployed publicly), and it's loaded both
# from the Vite dev server (http://localhost:5173) and from the packaged
# Electron app (which requests with a file:// origin, sent as "null"). A
# wildcard origin is safe here specifically because this API is never
# exposed outside localhost.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["GET"],
    allow_headers=["*"],
)


def get_connection():
    try:
        return pyodbc.connect(CONN_STR, timeout=5)
    except pyodbc.Error as e:
        raise HTTPException(status_code=503, detail=f"Database connection failed: {e}")


def rows_to_dicts(cursor):
    columns = [col[0] for col in cursor.description]
    return [dict(zip(columns, row)) for row in cursor.fetchall()]


def default_dates(start_date: Optional[str], end_date: Optional[str]):
    """Fall back to a wide-open range when the frontend hasn't set filters yet."""
    return (start_date or "2000-01-01"), (end_date or date.today().isoformat())


@app.get("/api/meta")
def get_meta():
    """
    Channel list and the actual min/max order date in the data, so the
    dashboard's filter bar can set sensible defaults instead of guessing.
    """
    conn = get_connection()
    try:
        cursor = conn.cursor()
        cursor.execute("SELECT ChannelName FROM dbo.Channel ORDER BY ChannelName")
        channels = [row[0] for row in cursor.fetchall()]

        cursor.execute("SELECT MIN(CAST(OrderDate AS DATE)), MAX(CAST(OrderDate AS DATE)) FROM dbo.[Order]")
        min_date, max_date = cursor.fetchone()

        return {
            "channels": channels,
            "minDate": min_date.isoformat() if min_date else None,
            "maxDate": max_date.isoformat() if max_date else None,
        }
    finally:
        conn.close()


@app.get("/api/overview")
def get_overview(
    start_date: Optional[str] = Query(None),
    end_date: Optional[str] = Query(None),
    channel: Optional[str] = Query(None),
):
    """
    KPI summary plus top/bottom 10 SKUs by NetProfit, filtered by date range
    and optional channel via usp_GetProductProfitabilityByDateRange. KPIs
    are computed by summing the proc's own rows in Python, so there's only
    one source of truth for what's included (no separate unfiltered query
    that could drift out of sync with the filtered one).
    """
    start_date, end_date = default_dates(start_date, end_date)
    conn = get_connection()
    try:
        cursor = conn.cursor()
        cursor.execute(
            "EXEC dbo.usp_GetProductProfitabilityByDateRange @StartDate=?, @EndDate=?, @ChannelName=?",
            start_date, end_date, channel,
        )
        rows = rows_to_dicts(cursor)

        total_units = sum(r["UnitsSold"] or 0 for r in rows)
        total_revenue = sum(float(r["GrossRevenue"] or 0) for r in rows)
        total_profit = sum(float(r["NetProfit"] or 0) for r in rows)
        overall_margin = (total_profit / total_revenue) if total_revenue else None

        kpis = {
            "TotalUnitsSold": total_units,
            "TotalRevenue": round(total_revenue, 2),
            "TotalNetProfit": round(total_profit, 2),
            "OverallMarginPercent": round(overall_margin, 4) if overall_margin is not None else None,
            "TotalSKUCount": len(rows),
        }

        # rows already arrive sorted DESC by NetProfit (proc's own ORDER BY)
        top_skus = rows[:10]
        bottom_skus = list(reversed(rows[-10:])) if len(rows) > 10 else list(reversed(rows))

        return {"kpis": kpis, "topSkus": top_skus, "bottomSkus": bottom_skus}
    finally:
        conn.close()


@app.get("/api/skus")
def get_sku_list():
    """List of all sellable SKUs, for populating the SKU picker dropdown."""
    conn = get_connection()
    try:
        cursor = conn.cursor()
        cursor.execute("""
            SELECT SKU, ProductName
            FROM dbo.Product
            WHERE IsSellable = 1
            ORDER BY ProductName
        """)
        return rows_to_dicts(cursor)
    finally:
        conn.close()


@app.get("/api/sku/{sku}/trend")
def get_sku_trend(sku: str):
    """Monthly profitability trend for a single SKU, from vw_ProductProfitabilityByMonth."""
    conn = get_connection()
    try:
        cursor = conn.cursor()
        cursor.execute("""
            SELECT MonthStartDate, UnitsSold, GrossRevenue, TotalCOGS, TotalFees, NetProfit, MarginPercent
            FROM dbo.vw_ProductProfitabilityByMonth
            WHERE SKU = ?
            ORDER BY MonthStartDate
        """, sku)
        rows = rows_to_dicts(cursor)
        if not rows:
            raise HTTPException(status_code=404, detail=f"No data found for SKU '{sku}'")
        for r in rows:
            r["MonthStartDate"] = r["MonthStartDate"].isoformat()
        return rows
    finally:
        conn.close()


@app.get("/api/channels")
def get_channel_comparison(
    start_date: Optional[str] = Query(None),
    end_date: Optional[str] = Query(None),
):
    """
    Channel-level rollup, filtered by date range. Mirrors
    vw_ChannelProfitability's aggregation logic but with an added date
    filter, since a view can't take parameters -- kept as an inline query
    here rather than a new stored proc, since it's simple enough to not
    warrant one.
    """
    start_date, end_date = default_dates(start_date, end_date)
    conn = get_connection()
    try:
        cursor = conn.cursor()
        cursor.execute("""
            SELECT
                c.ChannelName,
                c.ChannelType,
                SUM(nf.NetUnits) AS UnitsSold,
                CAST(ROUND(SUM(nf.NetRevenue), 2) AS DECIMAL(12,2)) AS GrossRevenue,
                CAST(ROUND(SUM(nf.NetCOGS), 2) AS DECIMAL(12,2)) AS TotalCOGS,
                CAST(ROUND(SUM(nf.NetFees), 2) AS DECIMAL(12,2)) AS TotalFees,
                CAST(ROUND(SUM(nf.NetRevenue) - SUM(nf.NetCOGS) - SUM(nf.NetFees), 2) AS DECIMAL(12,2)) AS NetProfit,
                CASE WHEN SUM(nf.NetRevenue) = 0 THEN NULL
                     ELSE CAST(ROUND((SUM(nf.NetRevenue) - SUM(nf.NetCOGS) - SUM(nf.NetFees)) / SUM(nf.NetRevenue), 4) AS DECIMAL(9,4))
                END AS MarginPercent
            FROM dbo.Channel c
            INNER JOIN dbo.[Order] o ON o.ChannelID = c.ChannelID
            INNER JOIN dbo.OrderLine ol ON ol.OrderID = o.OrderID
            INNER JOIN dbo.vw_OrderLineNetFinancials nf ON nf.OrderLineID = ol.OrderLineID
            WHERE nf.OrderDate >= ? AND nf.OrderDate < DATEADD(DAY, 1, ?)
            GROUP BY c.ChannelID, c.ChannelName, c.ChannelType
            ORDER BY NetProfit DESC
        """, start_date, end_date)
        return rows_to_dicts(cursor)
    finally:
        conn.close()


@app.get("/api/returns")
def get_returns_analysis(
    start_date: Optional[str] = Query(None),
    end_date: Optional[str] = Query(None),
    channel: Optional[str] = Query(None),
):
    """
    Returns analysis: breakdown by reason plus top-20 SKUs by return rate,
    both filtered by date range and optional channel. KPIs computed from
    the by-reason result set in Python.
    """
    start_date, end_date = default_dates(start_date, end_date)
    conn = get_connection()
    try:
        cursor = conn.cursor()

        cursor.execute(
            "EXEC dbo.usp_GetReturnsByReason @StartDate=?, @EndDate=?, @ChannelName=?",
            start_date, end_date, channel,
        )
        by_reason = rows_to_dicts(cursor)

        total_returns = sum(r["ReturnCount"] or 0 for r in by_reason)
        total_qty_returned = sum(r["TotalQuantityReturned"] or 0 for r in by_reason)
        total_restocked = sum(r["RestockedQuantity"] or 0 for r in by_reason)
        seller_fault_qty = sum(r["TotalQuantityReturned"] or 0 for r in by_reason if r["IsSellerFault"])
        overall_restock_rate = (total_restocked / total_qty_returned) if total_qty_returned else None
        seller_fault_rate = (seller_fault_qty / total_qty_returned) if total_qty_returned else None

        kpis = {
            "TotalReturns": total_returns,
            "TotalQuantityReturned": total_qty_returned,
            "OverallRestockRate": round(overall_restock_rate, 4) if overall_restock_rate is not None else None,
            "SellerFaultRate": round(seller_fault_rate, 4) if seller_fault_rate is not None else None,
        }

        cursor.execute(
            "EXEC dbo.usp_GetReturnsBySku @StartDate=?, @EndDate=?, @ChannelName=?",
            start_date, end_date, channel,
        )
        by_sku = rows_to_dicts(cursor)[:20]

        return {"kpis": kpis, "byReason": by_reason, "bySku": by_sku}
    finally:
        conn.close()


LOW_STOCK_THRESHOLD = 30


@app.get("/api/inventory")
def get_inventory():
    """
    Current stock level per SKU (most recent snapshot), from
    vw_CurrentInventory. Flags anything at or below LOW_STOCK_THRESHOLD.
    """
    conn = get_connection()
    try:
        cursor = conn.cursor()
        cursor.execute("""
            SELECT SKU, ProductName, ProductStatus, SnapshotDate, QuantityOnHand
            FROM dbo.vw_CurrentInventory
            ORDER BY QuantityOnHand ASC
        """)
        rows = rows_to_dicts(cursor)
        for r in rows:
            r["SnapshotDate"] = r["SnapshotDate"].isoformat()
            r["IsLowStock"] = r["QuantityOnHand"] <= LOW_STOCK_THRESHOLD

        total_units = sum(r["QuantityOnHand"] for r in rows)
        low_stock_count = sum(1 for r in rows if r["IsLowStock"])

        cursor.execute("""
            SELECT SnapshotDate, TotalQuantityOnHand
            FROM dbo.vw_InventoryTrend
            ORDER BY SnapshotDate
        """)
        trend = rows_to_dicts(cursor)
        for r in trend:
            r["SnapshotDate"] = r["SnapshotDate"].isoformat()

        return {
            "kpis": {
                "TotalSKUCount": len(rows),
                "TotalUnitsOnHand": total_units,
                "LowStockCount": low_stock_count,
                "LowStockThreshold": LOW_STOCK_THRESHOLD,
            },
            "items": rows,
            "trend": trend,
        }
    finally:
        conn.close()


@app.get("/api/health")
def health_check():
    """Quick check that the API is up and can reach the database."""
    conn = get_connection()
    conn.close()
    return {"status": "ok"}
