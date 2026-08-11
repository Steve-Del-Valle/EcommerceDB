# Entity Relationship Diagram

This renders automatically on GitHub (Mermaid support is built into GitHub's
markdown renderer). Paste this file's contents into
[mermaid.live](https://mermaid.live) for an interactive view, or view it
locally in any Markdown preview that supports Mermaid (e.g. VS Code with the
Markdown Preview Mermaid Support extension).

```mermaid
erDiagram
  CHANNEL ||--o{ CHANNELFEESCHEDULE : has
  FEETYPE ||--o{ CHANNELFEESCHEDULE : rates
  FEETYPE ||--o{ ORDERLINEFEE : applies_to
  PRODUCTCATEGORY ||--o{ PRODUCTCATEGORY : parent_of
  PRODUCTCATEGORY ||--o{ PRODUCT : categorizes
  PRODUCTSTATUS ||--o{ PRODUCT : status_of
  PRODUCT ||--o{ PRODUCT : parent_of
  PRODUCT ||--o{ PRODUCTCOST : priced_over_time
  PRODUCT ||--o{ ORDERLINE : sold_as
  PRODUCT ||--o{ INVENTORYSNAPSHOT : tracked_in
  CHANNEL ||--o{ ORDER : placed_on
  CHANNEL ||--o{ INVENTORYSNAPSHOT : location_of
  ORDERSTATUS ||--o{ ORDER : status_of
  ORDER ||--o{ ORDERLINE : contains
  ORDERLINE ||--o{ ORDERLINEFEE : charged
  ORDERLINE ||--o{ RETURN : returned_as
  RETURNREASON ||--o{ RETURN : reason_for

  CHANNEL {
    int ChannelID PK
    string ChannelName
    string ChannelType
  }
  FEETYPE {
    int FeeTypeID PK
    string FeeTypeName
    string CalculationMethod
    string AppliesTo
  }
  CHANNELFEESCHEDULE {
    int ChannelFeeScheduleID PK
    int ChannelID FK
    int FeeTypeID FK
    decimal Amount
    date EffectiveStartDate
    date EffectiveEndDate
  }
  PRODUCTCATEGORY {
    int ProductCategoryID PK
    string CategoryName
    int ParentCategoryID FK
  }
  PRODUCTSTATUS {
    int ProductStatusID PK
    string StatusName
  }
  ORDERSTATUS {
    int OrderStatusID PK
    string StatusName
  }
  RETURNREASON {
    int ReturnReasonID PK
    string ReasonName
    bit IsSellerFault
  }
  PRODUCT {
    int ProductID PK
    string SKU
    string ProductName
    int ParentProductID FK
    bit IsSellable
    string Size
    string Color
  }
  PRODUCTCOST {
    int ProductCostID PK
    int ProductID FK
    decimal UnitCost
    date EffectiveStartDate
    date EffectiveEndDate
  }
  ORDER {
    int OrderID PK
    int ChannelID FK
    int OrderStatusID FK
    datetime OrderDate
    string MarketplaceOrderNumber
  }
  ORDERLINE {
    int OrderLineID PK
    int OrderID FK
    int ProductID FK
    int Quantity
    decimal UnitSalePrice
    decimal DiscountAmount
  }
  ORDERLINEFEE {
    int OrderLineFeeID PK
    int OrderLineID FK
    int FeeTypeID FK
    decimal FeeAmount
  }
  INVENTORYSNAPSHOT {
    int InventorySnapshotID PK
    int ProductID FK
    int ChannelID FK
    date SnapshotDate
    int QuantityOnHand
  }
  RETURN {
    int ReturnID PK
    int OrderLineID FK
    int ReturnReasonID FK
    date ReturnDate
    int QuantityReturned
    bit Restocked
  }
```

## Reading the parent/child Product relationship

`PRODUCT ||--o{ PRODUCT : parent_of` is a self-referencing relationship. A
non-sellable parent row (e.g. "Classic Fit Henley Shirt") groups one or more
sellable child rows, each a real SKU/variation (e.g. "Classic Fit Henley
Shirt - XL/White"). See `DESIGN_DECISIONS.md` for the constraints that
enforce this structurally.
