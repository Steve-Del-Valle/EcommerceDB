# EcommerceDB Dashboard

A local, interactive dashboard for EcommerceDB — a FastAPI backend querying SQL Server directly, and a React frontend with five tabs: Overview, SKU Deep-Dive, Channel Comparison, Returns Analysis, and Inventory. Runs entirely on your own machine, alongside your local SQL Server instance.

**Two important things before you start:**

* **Don't run the backend two ways at once.** Either run it manually (`uvicorn main:app ...`, "browser mode" below) *or* let Electron start it automatically ("desktop app mode" below) — not both. They'll fight over port 8000 and one will fail with "address already in use."
* **Folder names in this repo are lowercase** (`backend/`, `frontend/`, `electron/`). This matters on Linux/macOS, which are case-sensitive. If you rename any of these folders, you must also update the matching paths in `dashboard/electron/main.js`.

## Prerequisites

* `sql/00` through `sql/09` already run against `EcommerceDB` (`09` adds the inventory views)
* `generate_test_data.py` already run, so there is data to display
* Python 3 with `pyodbc`
* Node.js and npm

---

## 1. Running as a Desktop App (Electron)

Instead of running the backend and frontend separately and opening a browser tab, you can run this as a real desktop program in its own window.

### One-time setup

```bash
cd dashboard/frontend
npm run build
```

This builds the static frontend into `dashboard/frontend/dist`.

Then:

```bash
cd ../electron
npm install
```

### Every time you want to run it

```bash
cd dashboard/electron
npm start
```

This automatically starts the FastAPI backend in the background and opens the dashboard in its own native window. Closing the window shuts the backend down too, leaving no orphaned processes.

If you change the React code, re-run `npm run build` in `frontend/` before `npm start` in `electron/`, since the desktop app loads the built static files rather than the live development server.

### Prerequisites for Electron mode

* `python3` must be on your `PATH` with `fastapi`, `uvicorn`, `pyodbc`, and `python-dotenv` installed.
* `dashboard/backend/.env` must exist and contain your actual database credentials. Electron automates **starting** the backend; it does not configure the database connection.

---

## 2. Running in a Browser (Manual Mode)

### 2.1 Start the backend

```bash
cd dashboard/backend
pip install -r requirements.txt --break-system-packages
```

Copy `.env.example` to `.env` in this folder:

```bash
cp .env.example .env
```

Then edit `.env` and enter your actual SQL Server credentials:

```text
DB_SERVER=localhost
DB_DATABASE=EcommerceDB
DB_UID=sa
DB_PWD=your_actual_password_here
DB_DRIVER={ODBC Driver 18 for SQL Server}
```

> **Security:** `.env` is excluded from version control via `.gitignore`, so local credentials such as database passwords are not committed to the repository. Only the `.env.example` template, containing placeholder values, is committed.

Then run:

```bash
uvicorn main:app --reload --port 8000
```

Leave this terminal running.

You should see something like:

```text
Uvicorn running on http://127.0.0.1:8000
```

You can sanity-check the backend by visiting:

```text
http://localhost:8000/api/health
```

It should return:

```json
{"status": "ok"}
```

FastAPI also auto-generates interactive API documentation at:

```text
http://localhost:8000/docs
```

where you can try each endpoint directly.

### 2.2 Start the frontend

In a **second terminal**:

```bash
cd dashboard/frontend
npm install
npm run dev
```

Open the URL it prints, typically:

```text
http://localhost:5173
```

---

## Global Filters

Overview, Channel Comparison, and Returns Analysis all share a filter bar at the top — date range and channel — similar to a parameter control in Tableau.

Changing a filter re-queries the backend and updates every chart and table in that tab immediately. Filters persist as you switch between those three tabs.

SKU Deep-Dive has its own independent SKU picker instead, since it is already a per-SKU time series.

---

## What Each Tab Shows

* **Overview** — KPI summary (total units, revenue, net profit, overall margin) plus top/bottom 10 SKUs by net profit, filtered by the global date range and channel via `usp_GetProductProfitabilityByDateRange`.

* **SKU Deep-Dive** — Pick any SKU from the dropdown and see its full-history monthly revenue/profit trend, sourced from `vw_ProductProfitabilityByMonth`.

* **Channel Comparison** — Revenue and profit broken down by sales channel (Amazon, Shopify, eBay, Wholesale), filtered by the global date range.

* **Returns Analysis** — Return volume and restock rate by reason, a seller-fault vs. buyer-fault split, and the top 20 SKUs by return rate, via the `usp_GetReturnsByReason` / `usp_GetReturnsBySku` procedures (`sql/07_returns_procedures.sql`).

* **Inventory** — Current stock level per SKU (most recent snapshot), a low-stock filter (flags anything at or below 30 units), and a whole-catalog stock trend chart, from `vw_CurrentInventory` and `vw_InventoryTrend` (`sql/09_inventory_views.sql`).

---

## Other Features

* **CSV export** — Every table in the dashboard has an "Export CSV" button that downloads exactly what's currently shown, respecting active filters and any in-table toggles such as "low stock only."

* **Dark mode** — Toggle in the top-right corner. Follows your OS theme by default and remembers your choice between launches.

---

## Notes

* This is a local development tool, not something deployed publicly. CORS is intentionally wide open (`allow_origins=["*"]`), which is acceptable here because the API is intended to run locally and is not exposed outside `localhost`.

* If a tab shows a connection error, double-check that the backend terminal is still running and that `dashboard/backend/.env` contains the correct credentials.

* All profitability math (cancellation exclusion and return netting) lives in the SQL views, not in the frontend or API code. The dashboard is a thin display layer on top of logic that already lives in the database.
# EcommerceDB Dashboard

A local, interactive dashboard for EcommerceDB — a FastAPI backend querying
SQL Server directly, and a React frontend with five tabs: Overview,
SKU Deep-Dive, Channel Comparison, Returns Analysis, and Inventory. Runs
entirely on your own machine, alongside your local SQL Server instance.

**Two important things before you start:**
- **Don't run the backend two ways at once.** Either run it manually
  (`uvicorn main:app ...`, "browser mode" below) *or* let Electron start it
  automatically ("desktop app mode" below) — not both. They'll fight over
  port 8000 and one will fail with "address already in use."
- **Folder names in this repo are lowercase** (`backend/`, `frontend/`,
  `electron/`). This matters on Linux/macOS, which are case-sensitive. If
  you rename any of these folders, you must also update the matching paths
  in `dashboard/electron/main.js`.

## Prerequisites

- `sql/00` through `sql/09` already run against `EcommerceDB` (09 adds the
  inventory views)
- `generate_test_data.py` already run, so there's data to look at
- Python 3 with `pyodbc` (already set up if you ran the data generator)
- Node.js and npm

## Running as a desktop app (Electron)

Instead of running the backend and frontend separately and opening a
browser tab, you can run this as a real desktop program in its own window.

**One-time setup:**

```bash
cd dashboard/frontend
npm run build          # builds the static frontend into dashboard/frontend/dist

cd ../electron
npm install
```

**Every time you want to run it:**

```bash
cd dashboard/electron
npm start
```

This automatically starts the FastAPI backend in the background and opens
the dashboard in its own native window (title bar, no browser chrome, no
"localhost:5173" in an address bar). Closing the window shuts the backend
down too -- no orphaned processes left running.

If you change the React code, re-run `npm run build` in `frontend/` before
`npm start` in `electron/`, since the desktop app loads the built static
files, not the live dev server.

**Prerequisites for this mode specifically:**
- `python3` must be on your PATH with `fastapi`, `uvicorn`, `pyodbc`, and
  `python-dotenv` already installed (same as the manual backend setup above)
- `dashboard/backend/.env` still needs to exist with your real password,
  same as before -- Electron just automates *starting* the backend, not
  configuring it

## Running in a browser instead (manual mode)

## 1. Start the backend

```bash
cd dashboard/backend
pip install -r requirements.txt --break-system-packages
```

Copy `.env.example` to `.env` in this folder and fill in your actual SQL
Server password (same one you used for `generate_test_data.py`):

```bash
cp .env.example .env
```

Then edit `.env`:

```
DB_SERVER=localhost
DB_DATABASE=EcommerceDB
DB_UID=sa
DB_PWD=your_actual_password_here
DB_DRIVER={ODBC Driver 18 for SQL Server}
```

Security: .env is excluded from version control via .gitignore, so local credentials such as database passwords are not committed to the repository. Only the .env.example template, containing placeholder values, is committed.

Then run:

```bash
uvicorn main:app --reload --port 8000
```

Leave this running. You should see something like `Uvicorn running on
http://127.0.0.1:8000`. You can sanity-check it's working by visiting
`http://localhost:8000/api/health` in a browser — it should return
`{"status": "ok"}`.

FastAPI also auto-generates interactive API docs at
`http://localhost:8000/docs`, where you can try each endpoint directly.

## 2. Start the frontend

In a **second terminal**:

```bash
cd dashboard/frontend
npm install
npm run dev
```

Open the URL it prints (typically `http://localhost:5173`).

## Global filters

Overview, Channel Comparison, and Returns Analysis all share a filter bar
at the top -- date range and channel -- similar to a parameter control in
Tableau. Changing a filter re-queries the backend and updates every chart
and table in that tab immediately. Filters persist as you switch between
those three tabs (SKU Deep-Dive has its own independent SKU picker instead,
since it's already a per-SKU time series).

## What each tab shows

- **Overview** — KPI summary (total units, revenue, net profit, overall
  margin) plus top/bottom 10 SKUs by net profit, filtered by the global
  date range and channel via `usp_GetProductProfitabilityByDateRange`.
- **SKU deep-dive** — pick any SKU from the dropdown, see its full-history
  monthly revenue/profit trend, sourced from `vw_ProductProfitabilityByMonth`.
- **Channel comparison** — revenue and profit broken down by sales channel
  (Amazon, Shopify, eBay, Wholesale), filtered by the global date range.
- **Returns analysis** — return volume and restock rate by reason, a
  seller-fault vs. buyer-fault split, and the top 20 SKUs by return rate,
  via the new `usp_GetReturnsByReason` / `usp_GetReturnsBySku` procedures
  (`sql/07_returns_procedures.sql`).
- **Inventory** — current stock level per SKU (most recent snapshot),
  a low-stock filter (flags anything at or below 30 units), and a
  whole-catalog stock trend chart, from `vw_CurrentInventory` and
  `vw_InventoryTrend` (`sql/09_inventory_views.sql`).

## Other features

- **CSV export** — every table in the dashboard has an "Export CSV" button
  that downloads exactly what's currently shown (respecting active filters
  and any in-table toggles like "low stock only").
- **Dark mode** — toggle in the top-right corner. Follows your OS theme by
  default and remembers your choice between launches.

## Notes

- This is a local dev tool, not something deployed publicly — CORS is
  intentionally wide open (`allow_origins=["*"]`), which is safe here only
  because this API is never exposed outside `localhost`.
- If a tab shows a connection error, double check the backend terminal is
  still running and `dashboard/backend/.env` has your correct password.
- All the profitability math (cancellation exclusion, return netting) lives
  in the SQL views, not in the frontend or API code — the dashboard is a
  thin display layer on top of logic that already lives in the database.
