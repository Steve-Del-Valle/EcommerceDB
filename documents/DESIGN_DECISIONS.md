# Design Decisions

This document records the reasoning behind non-obvious schema choices, and
is honest about the limitations that were deliberately accepted rather than
solved — because knowing where the edges are is part of the design, not a
gap in it.

## Product hierarchy: self-referencing parent/child

A "T-Shirt" family (e.g. Classic Crew Tee) is represented as one non-sellable
**parent** row, with each Small/Medium/Large × Color combination as its own
**child** row carrying a real SKU. This is enforced structurally:

- `CK_Product_SellableRequiresSKU` — a sellable row must have a SKU
- `CK_Product_ParentNotSellable` — a row with children can't itself be sellable
- A filtered unique index on `SKU` (`WHERE SKU IS NOT NULL`) so parent rows,
  which intentionally have no SKU, don't collide on uniqueness

**Known limitation:** nothing in the schema stops an `OrderLine` from
pointing at a parent (SKU-less) product row instead of a child. A `CHECK`
constraint can't reach across tables in SQL Server, and a trigger felt like
more machinery than this project needs. The rule is enforced by the data
generator instead — only child/standalone `ProductID`s are ever used when
populating `OrderLine`. Worth knowing if this schema were ever handed to an
application layer that inserts orders directly.

## Effective-dated cost and fee history

Both `ProductCost` (COGS per SKU) and `ChannelFeeSchedule` (fee rates per
channel) use an `EffectiveStartDate` / `EffectiveEndDate` pattern instead of
a single current value. When a supplier raises prices or Amazon changes its
referral fee percentage, a new row is added rather than overwriting the old
one. This means profitability calculated for an order placed six months ago
still uses the cost and fee rates that were actually true six months ago —
not today's rates. Same pattern used for role history in the GriefSupportDB
project.

## Layered views instead of duplicated logic

`vw_OrderLineNetFinancials` does all of the netting work — cancellation
exclusion, return netting against revenue/COGS/fees — exactly once, at the
line level. Both `vw_ProductProfitability` (by SKU) and
`vw_ProductProfitabilityByMonth` (by SKU and month) are simple `GROUP BY`
rollups on top of that single view. If the netting rules ever change, they
change in one place, and both rollups stay consistent automatically instead
of risking drift between two independently-written aggregations.

## Return and cancellation netting logic

This was the most consequential design decision in the project, because it
directly determines whether the profitability numbers can be trusted.

- **Cancelled orders are excluded entirely.** They never shipped, so they
  never really "sold" — including them would overstate volume and revenue
  for orders that generated no actual transaction.
- **Every returned unit loses its revenue**, whether or not it was
  restocked. The customer got their money back either way, so the revenue
  shouldn't count regardless of what happened to the physical item.
- **COGS is only recovered for restocked returns.** A return that comes
  back sellable genuinely returns the inventory cost to the business. A
  damaged or defective return that gets discarded does not — that unit's
  cost was a real, permanent loss, and the view keeps it as a sunk cost
  rather than pretending it was recovered.
- **Referral Fee is refunded proportionally on returned units; other fees
  are not.** This mirrors how Amazon actually settles returns — the
  marketplace commission comes back, but the fulfillment fee (the cost of
  the labor to pick/pack/ship) and storage fee are not refunded, because
  that work already happened regardless of the return.

**Known limitation:** the schema doesn't enforce that a `Refunded` order
actually has a matching `Return` record — there's no foreign key or trigger
tying `Order.OrderStatusID = 'Refunded'` to the existence of `Return` rows.
The view's netting logic only fires based on actual `Return` records, so a
`Refunded` order without one would still show full revenue. This is
documented here as a data-integrity assumption rather than something
silently papered over.

## Reserved keyword collisions

`ORDER` and `RETURN` are both reserved words in T-SQL. Every reference to
these tables is bracketed (`dbo.[Order]`, `dbo.[Return]`) — including in
`DROP TABLE`, `CREATE TABLE`, and every `FOREIGN KEY` reference. Missing a
bracket anywhere in the chain produces a syntax error, not a silent bug, so
this was caught quickly during development, but it's a good reminder to
watch for when writing ad hoc queries against this schema later.

## Fee granularity: line-level only

`FeeType.AppliesTo` distinguishes fees that conceptually belong to a single
line item (Referral Fee, Fulfillment Fee) from fees that are naturally
order-scoped (Payment Processing, charged once per transaction regardless
of line count). The current schema only supports fee storage at the line
level (`OrderLineFee`), so order-scoped fees are approximated by applying
them to individual lines. This is called out as a real simplification, not
a solved problem — a true order-level fee table is a reasonable next
iteration if this schema were extended further.
