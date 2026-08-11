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
  03_views.sql                      Profitability views (layered netting logic)
  04_stored_procedures.sql          Date-range/channel-filtered profitability proc
  05_indexes.sql                    Indexes on FK columns and filtered columns
  06_channel_view.sql               Channel-level profitability rollup
  07_returns_procedures.sql         Returns-by-reason / returns-by-SKU procs
  08_returns_index.sql              Supporting index for the returns procs
  09_inventory_views.sql            Current stock level + stock trend views
generate_test_data.py               Synthetic data generator
dashboard/                          Interactive dashboard (see dashboard/README.md)
DESIGN_DECISIONS.md                 Why the schema is shaped the way it is
CHANGELOG.md                        Build history
.env.example                        Template for database credentials (copy to .env)
```

**Note on folder names:** everything in this repo uses lowercase folder
names (`sql/`, `dashboard/`, `dashboard/backend/`, etc.). This matters on
Linux/macOS, where the filesystem is case-sensitive — `SQL/` and `sql/` are
different folders as far as the OS is concerned. If you rename any folder,
update the paths in `dashboard/electron/main.js` to match.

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

## Getting started from scratch

This sequence has been tested end-to-end. Follow it in order.

### 1. Build the database

Run these against a SQL Server 2022 instance, in order:

```
sql/00_drop_and_create_database.sql
sql/01_database_and_lookups.sql
sql/02_core_entities.sql
sql/03_views.sql
sql/04_stored_procedures.sql
sql/05_indexes.sql
sql/06_channel_view.sql
sql/07_returns_procedures.sql
sql/08_returns_index.sql
sql/09_inventory_views.sql
```

### 2. Configure credentials (two separate `.env` files)

There are **two** `.env.example` files in this repo, and both need to be
copied and filled in with your real SQL Server password: one at the
project root (used by `generate_test_data.py`) and one in
`dashboard/backend/` (used by the API). They are not shared — setting one
does not set the other.

```bash
cp .env.example .env
# edit .env, set DB_PWD to your real password

cd dashboard/backend
cp .env.example .env
# edit this .env too, same password
cd ../..
```

### 3. Generate test data

```bash
pip install pyodbc faker python-dotenv --break-system-packages
python3 generate_test_data.py
```

Produces a year of realistic synthetic activity: ~50 product families
(~200-300 SKUs), ~5,000+ orders, channel-specific fees, monthly inventory
snapshots, and returns. Should finish with `Done. All data committed.`

### 4. Run the dashboard

Full instructions in `dashboard/README.md`, but the short version:

```bash
cd dashboard/backend
pip install -r requirements.txt --break-system-packages
```

```bash
cd ../frontend
npm install
npm run build

cd ../electron
npm install
npm start
```

`npm start` launches the backend automatically and opens the dashboard in
its own window — no need to run `uvicorn` manually alongside it. (If you
were testing the API on its own with `uvicorn main:app --reload --port
8000`, stop that process first — Electron starts its own copy on the same
port and the two will conflict.)

## Troubleshooting

- **"address already in use" on port 8000** — something else (often a
  manually-started `uvicorn` from testing the API directly) is already
  running on that port. Stop it, then retry.
- **Electron shows a blank window** — usually means the frontend wasn't
  rebuilt after a code change. Run `npm run build` in `dashboard/frontend`
  again, then restart Electron.
- **`spawn ... ENOENT` when running `npm start`** — the working directory
  Electron is trying to launch the backend from doesn't exist, usually
  because a folder got renamed/recased and `dashboard/electron/main.js`
  wasn't updated to match. Check the `backendDir` and `frontendPath` lines
  in that file against your actual folder names.
- **`503` on every dashboard request / "Database connection failed"** — the
  backend is running but can't reach SQL Server. Check
  `dashboard/backend/.env` has your real password (not the placeholder
  `your_password_here`), and that SQL Server is actually running.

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
- A hosted/deployed version of the dashboard, so it can be viewed without
  cloning and running SQL Server locally
