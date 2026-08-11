# Changelog

All notable changes to this project are documented here.

## [0.1.0] - 2026-07-25

### Added
- Initial database build: `EcommerceDB` on SQL Server 2022
- Script 00: drop-and-recreate database utility
- Script 01: lookup/reference tables — `Channel`, `FeeType`,
  `ChannelFeeSchedule`, `ProductCategory`, `ProductStatus`, `OrderStatus`,
  `ReturnReason` — seeded with generic defaults
- Script 02: core entities — self-referencing `Product` (parent/child SKU
  variations), effective-dated `ProductCost`, `[Order]`, `OrderLine`,
  `OrderLineFee`, `InventorySnapshot`, `[Return]`
- Script 03: views — `vw_OrderLineNetFinancials` (line-level netting base),
  `vw_ProductProfitability` (per-SKU rollup), `vw_ProductProfitabilityByMonth`
  (per-SKU, per-month rollup)
- `generate_test_data.py` — synthetic data generator producing ~50 product
  families (~200-300 SKUs), ~5,200 orders across 12 months, channel-specific
  fees, monthly inventory snapshots, and returns
- `README.md`, `DESIGN_DECISIONS.md`

### Design changes made during initial build
- Renamed database from `EcommerceProfitDB` to `EcommerceDB` to keep scope
  open beyond pure profit analysis
- Reworked database drop/create into a dedicated Script 00, separate from
  Script 01's table creation, after iterating on where that responsibility
  should live
- Fixed reserved-keyword syntax errors on `[Order]` and `[Return]` table
  references
- Added a reverse-dependency-order teardown block to Script 02 so it can be
  safely re-run without foreign-key-blocked drop errors
- Reworked `vw_ProductProfitability` from a single flat view into a layered
  structure (`vw_OrderLineNetFinancials` as a shared base) after identifying
  that Cancelled orders and unreturned-but-refunded units were overstating
  profit
