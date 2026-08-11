"""
EcommerceDB - Synthetic Test Data Generator
=============================================
Populates EcommerceDB with a realistic year of e-commerce activity:
~50 product families (~200-300 SKUs), ~5,000+ orders across 12 months,
channel-appropriate fees, monthly inventory snapshots, and returns.

Requires: pyodbc, faker
    pip install pyodbc faker --break-system-packages

Run AFTER scripts 00, 01, 02, 03 have been executed against EcommerceDB.
This script assumes lookup tables (Channel, FeeType, ProductStatus,
OrderStatus, ReturnReason) are already seeded by 01_database_and_lookups.sql,
but seeds ProductCategory and ChannelFeeSchedule itself, since those were
left empty by design (business-specific, not generic defaults).

Known simplifications (documented, not hidden):
- InventorySnapshot values are independently randomized per month, not
  reconciled against actual units sold -- realistic-looking sample data,
  not a perfect physical inventory simulation.
- Order-level fees (e.g. Shopify payment processing) are applied at the
  line level like everything else, since OrderLineFee only supports line
  granularity in this schema version. A true order-level fee table is a
  reasonable future enhancement, not implemented here.
- Returns are sampled independently of whether an order's OrderStatus is
  'Refunded' -- there's no enforced link between the two yet. This is the
  same gap flagged in vw_ProductProfitability's comments.
"""

import pyodbc
import os
import random
from datetime import date, timedelta
from dotenv import load_dotenv
from faker import Faker

fake = Faker()
random.seed(42)  # reproducible runs

# ------------------------------------------------------------------
# Connection config -- loaded from a .env file (never committed to git).
# Copy .env.example to .env in this same folder and fill in your own values.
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
        "and fill in your SQL Server password before running this script."
    )

CONN_STR = (
    f"DRIVER={CONFIG['driver']};SERVER={CONFIG['server']};DATABASE={CONFIG['database']};"
    f"UID={CONFIG['uid']};PWD={CONFIG['pwd']};TrustServerCertificate=yes;"
)

# ------------------------------------------------------------------
# Scale / scope
# ------------------------------------------------------------------
NUM_FAMILIES = 50
SIZES = ["S", "M", "L", "XL", "XXL"]
COLORS = ["Black", "White", "Navy", "Heather Gray", "Red", "Forest Green", "Royal Blue", "Maroon"]
DAYS_OF_HISTORY = 365
TARGET_ORDER_COUNT = 5200
END_DATE = date.today()
START_DATE = END_DATE - timedelta(days=DAYS_OF_HISTORY)

FAMILY_ADJECTIVES = ["Everyday", "Premium", "Vintage Wash", "Heavyweight", "Organic Cotton",
                     "Classic Fit", "Relaxed Fit", "Lightweight", "Signature", "Essential"]
FAMILY_STYLES = [
    ("Crew Tee", "T-Shirts"), ("V-Neck Tee", "T-Shirts"), ("Pocket Tee", "T-Shirts"),
    ("Graphic Tee", "T-Shirts"), ("Long Sleeve Tee", "Long Sleeve"), ("Henley Shirt", "Long Sleeve"),
    ("Tank Top", "Tank Tops"), ("Muscle Tank", "Tank Tops"),
    ("Pullover Hoodie", "Hoodies & Sweatshirts"), ("Zip-Up Hoodie", "Hoodies & Sweatshirts"),
    ("Crewneck Sweatshirt", "Hoodies & Sweatshirts"), ("Polo Shirt", "Polos"),
]

CHANNEL_WEIGHTS = {"Amazon": 0.70, "Shopify": 0.15, "eBay": 0.10, "Wholesale": 0.05}
ORDER_STATUS_WEIGHTS = {"Delivered": 0.80, "Shipped": 0.10, "Pending": 0.03,
                         "Cancelled": 0.04, "Refunded": 0.03}

# Fee types applied per channel
CHANNEL_FEES = {
    "Amazon": ["Referral Fee", "Fulfillment Fee", "Storage Fee"],
    "Shopify": ["Payment Processing"],
    "eBay": ["Referral Fee"],
    "Wholesale": [],
}

RETURN_RATE = 0.05  # ~5% of eligible order lines get a return record


def weighted_choice(weights_dict):
    items, weights = zip(*weights_dict.items())
    return random.choices(items, weights=weights, k=1)[0]


def random_order_date():
    """Weighted toward Nov/Dec for seasonal apparel bump."""
    days_offset = random.randint(0, DAYS_OF_HISTORY)
    d = START_DATE + timedelta(days=days_offset)
    if d.month in (11, 12) and random.random() < 0.5:
        days_offset = random.randint(int(DAYS_OF_HISTORY * 0.75), DAYS_OF_HISTORY)
        d = START_DATE + timedelta(days=days_offset)
    return d


def main():
    conn = pyodbc.connect(CONN_STR, autocommit=False)
    cursor = conn.cursor()

    print("Connected. Seeding categories and fee schedule...")
    category_ids = seed_categories(cursor)
    channel_ids, status_ids, order_status_ids, fee_type_ids, return_reason_ids = load_lookup_ids(cursor)
    seed_channel_fee_schedule(cursor, channel_ids, fee_type_ids)
    conn.commit()

    print("Generating product families and SKUs...")
    products = generate_products(cursor, category_ids, status_ids)
    conn.commit()
    print(f"  {len(products)} sellable SKUs created across {NUM_FAMILIES} families.")

    print("Generating product cost history...")
    generate_product_costs(cursor, products)
    conn.commit()

    print("Generating orders, order lines, and fees (this is the slow part)...")
    order_lines = generate_orders(cursor, products, channel_ids, order_status_ids, fee_type_ids)
    conn.commit()
    print(f"  {len(order_lines)} order lines created.")

    print("Generating inventory snapshots...")
    generate_inventory_snapshots(cursor, products)
    conn.commit()

    print("Generating returns...")
    generate_returns(cursor, order_lines, return_reason_ids)
    conn.commit()

    print("Done. All data committed.")
    cursor.close()
    conn.close()


def seed_categories(cursor):
    cursor.execute("SELECT COUNT(*) FROM dbo.ProductCategory")
    if cursor.fetchval() > 0:
        print("  ProductCategory already seeded, skipping.")
        cursor.execute("SELECT CategoryName, ProductCategoryID FROM dbo.ProductCategory")
        return {row.CategoryName: row.ProductCategoryID for row in cursor.fetchall()}

    cursor.execute(
        "INSERT INTO dbo.ProductCategory (CategoryName, ParentCategoryID) "
        "OUTPUT INSERTED.ProductCategoryID VALUES ('Apparel', NULL)"
    )
    apparel_id = cursor.fetchval()

    category_ids = {"Apparel": apparel_id}
    subcategories = {"T-Shirts", "Long Sleeve", "Tank Tops", "Hoodies & Sweatshirts", "Polos"}
    for name in subcategories:
        cursor.execute(
            "INSERT INTO dbo.ProductCategory (CategoryName, ParentCategoryID) "
            "OUTPUT INSERTED.ProductCategoryID VALUES (?, ?)",
            name, apparel_id,
        )
        category_ids[name] = cursor.fetchval()
    return category_ids


def load_lookup_ids(cursor):
    def load(table, name_col, id_col):
        cursor.execute(f"SELECT {name_col}, {id_col} FROM dbo.{table}")
        return {row[0]: row[1] for row in cursor.fetchall()}

    channel_ids = load("Channel", "ChannelName", "ChannelID")
    status_ids = load("ProductStatus", "StatusName", "ProductStatusID")
    order_status_ids = load("OrderStatus", "StatusName", "OrderStatusID")
    fee_type_ids = load("FeeType", "FeeTypeName", "FeeTypeID")
    return_reason_ids = load("ReturnReason", "ReasonName", "ReturnReasonID")
    return channel_ids, status_ids, order_status_ids, fee_type_ids, return_reason_ids


def seed_channel_fee_schedule(cursor, channel_ids, fee_type_ids):
    cursor.execute("SELECT COUNT(*) FROM dbo.ChannelFeeSchedule")
    if cursor.fetchval() > 0:
        print("  ChannelFeeSchedule already seeded, skipping.")
        return

    # (ChannelName, FeeTypeName, Amount) -- percent as 0.15 = 15%, else flat dollars
    rates = [
        ("Amazon", "Referral Fee", 0.15),
        ("Amazon", "Fulfillment Fee", 4.50),
        ("Amazon", "Storage Fee", 0.30),
        ("Amazon", "Advertising Spend", 0.85),
        ("Shopify", "Payment Processing", 0.029),
        ("eBay", "Referral Fee", 0.13),
    ]
    for channel_name, fee_name, amount in rates:
        cursor.execute(
            "INSERT INTO dbo.ChannelFeeSchedule "
            "(ChannelID, FeeTypeID, Amount, EffectiveStartDate, EffectiveEndDate) "
            "VALUES (?, ?, ?, ?, NULL)",
            channel_ids[channel_name], fee_type_ids[fee_name], amount, START_DATE,
        )


def generate_products(cursor, category_ids, status_ids):
    active_id = status_ids["Active"]
    discontinued_id = status_ids["Discontinued"]
    seasonal_id = status_ids["Seasonal"]

    products = []
    used_family_names = set()

    for i in range(NUM_FAMILIES):
        for _ in range(20):
            adj = random.choice(FAMILY_ADJECTIVES)
            style, category_name = random.choice(FAMILY_STYLES)
            family_name = f"{adj} {style}"
            if family_name not in used_family_names:
                used_family_names.add(family_name)
                break

        status_id = random.choices(
            [active_id, discontinued_id, seasonal_id], weights=[0.85, 0.07, 0.08]
        )[0]

        cursor.execute(
            "INSERT INTO dbo.Product "
            "(SKU, ProductName, ParentProductID, ProductCategoryID, ProductStatusID, IsSellable) "
            "OUTPUT INSERTED.ProductID "
            "VALUES (NULL, ?, NULL, ?, ?, 0)",
            family_name, category_ids[category_name], status_id,
        )
        parent_id = cursor.fetchval()

        base_cost = round(random.uniform(3.00, 9.00), 2)
        markup = random.uniform(2.5, 4.0)

        num_sizes = random.randint(3, 5)
        num_colors = random.randint(2, 5)
        chosen_sizes = random.sample(SIZES, num_sizes)
        chosen_colors = random.sample(COLORS, num_colors)

        family_sku_prefix = "".join(w[0] for w in family_name.split())[:4].upper()

        for size in chosen_sizes:
            for color in chosen_colors:
                sku = f"{family_sku_prefix}-{size}-{color[:3].upper()}-{random.randint(1000,9999)}"
                size_upcharge = 0.50 if size in ("XL", "XXL") else 0.0
                unit_cost = round(base_cost + size_upcharge, 2)
                unit_price = round((unit_cost * markup) - 0.01, 2)

                cursor.execute(
                    "INSERT INTO dbo.Product "
                    "(SKU, ProductName, ParentProductID, ProductCategoryID, ProductStatusID, "
                    "IsSellable, Size, Color, UPC) "
                    "OUTPUT INSERTED.ProductID "
                    "VALUES (?, ?, ?, ?, ?, 1, ?, ?, ?)",
                    sku, f"{family_name} - {size}/{color}", parent_id,
                    category_ids[category_name], status_id, size, color,
                    fake.ean13(),
                )
                child_id = cursor.fetchval()
                products.append({
                    "ProductID": child_id,
                    "SKU": sku,
                    "base_cost": unit_cost,
                    "price": unit_price,
                })
    return products


def generate_product_costs(cursor, products):
    for p in products:
        cursor.execute(
            "INSERT INTO dbo.ProductCost (ProductID, UnitCost, EffectiveStartDate, EffectiveEndDate) "
            "VALUES (?, ?, ?, NULL)",
            p["ProductID"], p["base_cost"], START_DATE,
        )

        if random.random() < 0.30:
            bump_date = START_DATE + timedelta(days=random.randint(150, 240))
            new_cost = round(p["base_cost"] * random.uniform(1.05, 1.20), 2)

            cursor.execute(
                "UPDATE dbo.ProductCost SET EffectiveEndDate = ? "
                "WHERE ProductID = ? AND EffectiveEndDate IS NULL",
                bump_date - timedelta(days=1), p["ProductID"],
            )
            cursor.execute(
                "INSERT INTO dbo.ProductCost (ProductID, UnitCost, EffectiveStartDate, EffectiveEndDate) "
                "VALUES (?, ?, ?, NULL)",
                p["ProductID"], new_cost, bump_date,
            )
            p["price"] = round(p["price"] * random.uniform(1.03, 1.10), 2)


_fee_rate_cache = {}
_fee_method_cache = {}


def get_fee_rate(cursor, channel_id, fee_type_id):
    key = (channel_id, fee_type_id)
    if key not in _fee_rate_cache:
        cursor.execute(
            "SELECT Amount FROM dbo.ChannelFeeSchedule "
            "WHERE ChannelID = ? AND FeeTypeID = ? AND EffectiveEndDate IS NULL",
            channel_id, fee_type_id,
        )
        row = cursor.fetchone()
        _fee_rate_cache[key] = float(row[0]) if row else 0.0
    return _fee_rate_cache[key]


def get_fee_method(cursor, fee_type_id):
    if fee_type_id not in _fee_method_cache:
        cursor.execute("SELECT CalculationMethod FROM dbo.FeeType WHERE FeeTypeID = ?", fee_type_id)
        _fee_method_cache[fee_type_id] = cursor.fetchone()[0]
    return _fee_method_cache[fee_type_id]


def generate_orders(cursor, products, channel_ids, order_status_ids, fee_type_ids):
    order_lines = []
    weights = [random.paretovariate(1.5) for _ in products]

    for _ in range(TARGET_ORDER_COUNT):
        channel_name = weighted_choice(CHANNEL_WEIGHTS)
        channel_id = channel_ids[channel_name]
        status_name = weighted_choice(ORDER_STATUS_WEIGHTS)
        order_status_id = order_status_ids[status_name]
        order_date = random_order_date()
        marketplace_order_number = f"{random.randint(100,999)}-{random.randint(1000000,9999999)}-{random.randint(1000000,9999999)}"

        cursor.execute(
            "INSERT INTO dbo.[Order] (ChannelID, OrderStatusID, MarketplaceOrderNumber, OrderDate) "
            "OUTPUT INSERTED.OrderID VALUES (?, ?, ?, ?)",
            channel_id, order_status_id, marketplace_order_number, order_date,
        )
        order_id = cursor.fetchval()

        num_lines = random.choices([1, 2, 3], weights=[0.65, 0.25, 0.10])[0]
        chosen_products = random.choices(products, weights=weights, k=num_lines)

        for prod in chosen_products:
            quantity = random.choices([1, 2, 3], weights=[0.75, 0.18, 0.07])[0]
            unit_price = prod["price"]
            discount = round(unit_price * random.choice([0, 0, 0, 0.05, 0.10]), 2) * quantity

            cursor.execute(
                "INSERT INTO dbo.OrderLine (OrderID, ProductID, Quantity, UnitSalePrice, DiscountAmount) "
                "OUTPUT INSERTED.OrderLineID VALUES (?, ?, ?, ?, ?)",
                order_id, prod["ProductID"], quantity, unit_price, discount,
            )
            order_line_id = cursor.fetchval()
            line_revenue = round(unit_price * quantity - discount, 2)

            for fee_name in CHANNEL_FEES[channel_name]:
                fee_type_id = fee_type_ids[fee_name]
                rate = get_fee_rate(cursor, channel_id, fee_type_id)
                method = get_fee_method(cursor, fee_type_id)
                fee_amount = round(line_revenue * rate, 2) if method == "Percent" else round(rate * quantity, 2)
                cursor.execute(
                    "INSERT INTO dbo.OrderLineFee (OrderLineID, FeeTypeID, FeeAmount) VALUES (?, ?, ?)",
                    order_line_id, fee_type_id, fee_amount,
                )

            if channel_name == "Amazon" and random.random() < 0.40:
                ad_fee_type_id = fee_type_ids["Advertising Spend"]
                rate = get_fee_rate(cursor, channel_id, ad_fee_type_id)
                fee_amount = round(rate * quantity, 2)
                cursor.execute(
                    "INSERT INTO dbo.OrderLineFee (OrderLineID, FeeTypeID, FeeAmount) VALUES (?, ?, ?)",
                    order_line_id, ad_fee_type_id, fee_amount,
                )

            order_lines.append({
                "OrderLineID": order_line_id,
                "OrderDate": order_date,
                "Quantity": quantity,
                "OrderStatus": status_name,
            })

    return order_lines


def generate_inventory_snapshots(cursor, products):
    snapshot_dates = [START_DATE + timedelta(days=30 * i) for i in range(13)
                       if START_DATE + timedelta(days=30 * i) <= END_DATE]
    for p in products:
        on_hand = random.randint(50, 300)
        for snap_date in snapshot_dates:
            on_hand = max(0, on_hand + random.randint(-40, 60))
            cursor.execute(
                "INSERT INTO dbo.InventorySnapshot (ProductID, ChannelID, SnapshotDate, QuantityOnHand) "
                "VALUES (?, NULL, ?, ?)",
                p["ProductID"], snap_date, on_hand,
            )


def generate_returns(cursor, order_lines, return_reason_ids):
    reason_weights = {
        "Wrong Item Shipped": 0.15, "Damaged in Transit": 0.15, "Defective Product": 0.15,
        "No Longer Needed": 0.20, "Ordered by Mistake": 0.20, "Better Price Found": 0.15,
    }
    seller_fault = {"Wrong Item Shipped", "Damaged in Transit", "Defective Product"}

    eligible = [ol for ol in order_lines if ol["OrderStatus"] in ("Delivered", "Refunded")]
    sample_size = int(len(eligible) * RETURN_RATE)

    for ol in random.sample(eligible, min(sample_size, len(eligible))):
        reason_name = weighted_choice(reason_weights)
        return_date = ol["OrderDate"] + timedelta(days=random.randint(2, 30))
        if return_date > END_DATE:
            continue
        qty_returned = random.randint(1, ol["Quantity"])
        restocked = 0 if reason_name in seller_fault and random.random() < 0.6 else 1

        cursor.execute(
            "INSERT INTO dbo.[Return] (OrderLineID, ReturnReasonID, ReturnDate, QuantityReturned, Restocked) "
            "VALUES (?, ?, ?, ?, ?)",
            ol["OrderLineID"], return_reason_ids[reason_name], return_date, qty_returned, restocked,
        )


if __name__ == "__main__":
    main()
