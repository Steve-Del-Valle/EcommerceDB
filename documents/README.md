# EcommerceDB

A general-purpose, multi-channel e-commerce database designed for accurate
per-SKU profitability tracking — built as a portfolio project inspired by
watching a real Amazon seller run this analysis manually in Excel.

The core question this schema answers: **for any SKU, over any time period,
what did we actually sell it for, what did it cost us, what did the channel
take in fees, and what's left over?**

## Why this exists

Spreadsheets fall apart fast once a seller has more than a handful of SKUs,
multiple sales channels, changing supplier costs, and marketplace fees that
shift over time. Recalculating true per-unit margin by hand — factoring in
referral fees, fulfillment fees, storage fees, ad spend, and returns — is
exactly the kind of problem a properly normalized database solves and a
spreadsheet doesn't.

This project models that problem generically. It's built with an Amazon
seller in mind (since that's the real-world workflow it's based on), but
the schema is channel-agnostic by design — Shopify, eBay, wholesale, or any
other sales channel plugs into the same structure without changes.

## Tech stack

- **SQL Server 2022** — schema, constraints, views
- **Python** (`pyodbc`, `Faker`) — synthetic test data generator, using the
  `OUTPUT INSERTED` ID-capture pattern to keep every foreign key valid as
  data is built up from lookups → products → orders → fees → returns

## Repository structure

```
sql/
  00_drop_and_create_database.sql   Drops & recreates the database from scratch
  01_database_and_lookups.sql       Lookup/reference tables (Channel, FeeType, etc.)
  02_core_entities.sql              Product, Order, OrderLine, Fees, Inventory, Returns
  03_views.sql                      Profitability views (see below)
generate_test_data.py               Synthetic data generator
DESIGN_DECISIONS.md                 Why the schema is shaped the way it is
CHANGELOG.md                        Build history
```

## Schema highlights

- **Parent/child product variations** — a "T-Shirt" family groups Small/
  Medium/Large × Color variations, each with its own real SKU, the way an
  actual Amazon catalog works.
- **Effective-dated cost & fee history** — `ProductCost` and
  `ChannelFeeSchedule` are both date-ranged, so a supplier price increase or
  a marketplace fee change never corrupts the margin calculation on past
  orders. Margin is always calculated against what was true *at the time of
  sale*.
- **Layered views** — `vw_OrderLineNetFinancials` does the netting logic
  once at the line level (cancellations excluded, returns netted against
  revenue/COGS/fees); `vw_ProductProfitability` and
  `vw_ProductProfitabilityByMonth` both roll up from that single source of
  truth, so the netting rules can't drift out of sync between the two.
- **Realistic return handling** — a returned unit always loses its revenue,
  but COGS is only recovered if the item was actually restocked, and only
  the Referral Fee is refunded proportionally (Fulfillment/Storage/Ad Spend
  are treated as sunk costs) — mirroring how Amazon actually settles
  returns.

## Building from scratch

Run in order against a SQL Server 2022 instance:

```
sql/00_drop_and_create_database.sql
sql/01_database_and_lookups.sql
sql/02_core_entities.sql
sql/03_views.sql
```

Then populate with a year of realistic synthetic activity:

```bash
python3 generate_test_data.py
```

(Edit the `CONFIG` block at the top of the script with your own connection
details first.)

## Example query

```sql
SELECT TOP 20 *
FROM dbo.vw_ProductProfitability
ORDER BY NetProfit DESC;
```

## Roadmap / possible next steps

- Order-level fee table (some fees, like payment processing, are naturally
  order-scoped rather than line-scoped — the current schema approximates
  this at the line level)
- Multi-location / per-channel inventory splits (e.g. FBA vs. seller-
  fulfilled stock)
- Ad campaign-level tracking (currently ad spend is a flat per-unit
  allocation, not tied to actual campaign performance)
- A BI/dashboard layer on top of the views
