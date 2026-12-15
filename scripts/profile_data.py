import json
from pathlib import Path

import pandas as pd

from datetime import datetime

signup_by_id = {}

def parse_order_ts(value):
    formats = [
        "%Y-%m-%d %H:%M:%S",
        "%Y-%m-%dT%H:%M:%SZ",
        "%d/%m/%Y %H:%M",
        "%m-%d-%Y",
        "%Y/%m/%d",
        "%Y-%m-%d",
    ]

    for fmt in formats:
        try:
            return datetime.strptime(value, fmt)
        except ValueError:
            continue

    return pd.NaT

known_customers = set()
known_products = set()
known_orders = set()

for batch in ["batch_01", "batch_02"]:
    path = Path("data/raw") / batch

    print(f"\n{'=' * 50}")
    print(f"BATCH: {batch}")
    print("=" * 50)

    # 1. Load source data
    with open(path / "customers.json", encoding="utf-8") as file:
        payload = json.load(file)

    customers = pd.json_normalize(payload["records"])
    products = pd.read_csv(path / "products.csv")
    orders = pd.read_csv(path / "orders.csv")
    items = pd.read_csv(path / "order_items.csv")

    # 2. Basic profiling
    for name, df, key in [
        ("customers.json", customers, "customer_id"),
        ("products.csv", products, "product_id"),
        ("orders.csv", orders, "order_id"),
        ("order_items.csv", items, "order_item_id"),
    ]:
        print(f"\n--- {name} ---")
        print("Rows:", len(df))
        print("Distinct keys:", df[key].nunique())
        print("Exact duplicates:", df.duplicated().sum())
        print("Missing values:\n", df.isna().sum())
        print("Data types:\n", df.dtypes)

    # 3. Empty string checks
    print("\n--- Empty string checks ---")

    print(
        "Blank phones:",
        customers["phone"].fillna("").str.strip().eq("").sum()
    )

    # 4. Categorical inconsistencies
    print("\n--- Categorical checks ---")

    for df, column in [
        (customers, "address.country"),
        (customers, "segment"),
        (products, "category"),
        (products, "is_active"),
        (orders, "status"),
        (orders, "channel"),
        (orders, "currency"),
    ]:
        print(f"\n{column}:")
        print(df[column].value_counts(dropna=False))

    # 5. Numeric anomalies
    print("\n--- Numeric and range checks ---")

    print(
        "Prices containing $:",
        products["list_price"].astype(str)
        .str.contains("$", regex=False).sum()
    )

    print(
        "Negative quantities:",
        (items["quantity"] < 0).sum()
    )

    print(
        "Negative unit prices:",
        (items["unit_price"] < 0).sum()
    )

    print(
        "Invalid discounts:",
        (~items["discount_pct"].between(0, 100)).sum()
    )
    
    # 6. Referential integrity checks
    print(f"\n--- Referential integrity: {batch} ---")

    known_customers.update(customers["customer_id"])
    known_products.update(products["product_id"])
    known_orders.update(orders["order_id"])

    unique_orders = orders.drop_duplicates()
    unique_items = items.drop_duplicates()

    print(
        "Orders with unknown customers:",
        (~unique_orders["customer_id"]
         .isin(known_customers)).sum()
    )

    print(
        "Items with unknown products:",
        (~unique_items["product_id"]
         .isin(known_products)).sum()
    )

    print(
        "Items with unknown orders:",
        (~unique_items["order_id"]
         .isin(known_orders)).sum()
    )
    
    # 7. Temporal integrity
    print(f"\n--- Temporal integrity: {batch} ---")

    signup_by_id.update(
        zip(
            customers["customer_id"],
            pd.to_datetime(customers["signup_date"], utc=True)
        )
    )

    temporal = orders.drop_duplicates().copy()

    temporal["parsed_order_ts"] = pd.to_datetime(
        temporal["order_ts"].map(parse_order_ts),
        utc=True
    )

    temporal["parsed_ingested_at"] = pd.to_datetime(
        temporal["ingested_at"],
        utc=True
    )

    temporal["signup_date"] = temporal["customer_id"].map(
        signup_by_id
    )

    future_orders = (
        temporal["parsed_order_ts"] >
        temporal["parsed_ingested_at"]
    )

    pre_signup = (
        temporal["parsed_order_ts"] <
        temporal["signup_date"]
    )

    print("Unparseable order dates:",
          temporal["parsed_order_ts"].isna().sum())

    print("Future orders:", future_orders.sum())

    print("Orders before signup:", pre_signup.sum())

    # Investigate previously orphaned customer references
    if batch == "batch_01":
        previous_orphans = temporal[
            temporal["signup_date"].isna()
        ].copy()
        
        initial_customers = customers.drop_duplicates(
            "customer_id"
        ).copy()

        initial_products = products.copy()
        initial_order_ids = set(orders["order_id"])
        initial_customer_ids = set(customers["customer_id"])

    else:
        recovered_signup = previous_orphans[
            "customer_id"
        ].map(signup_by_id)

        print("Previous orphan orders now matching a customer:",
              recovered_signup.notna().sum())

        print("Matched orphan orders preceding signup:",
              (
                  previous_orphans["parsed_order_ts"]
                  < recovered_signup
              ).sum())
        
        print("\n--- Cross-batch changes ---")

        customer_changes = customers.merge(
            initial_customers,
            on="customer_id",
            suffixes=("_new", "_old")
        )

        product_changes = products.merge(
            initial_products,
            on="product_id",
            suffixes=("_new", "_old")
        )

        new_orders = temporal[
            ~temporal["order_id"].isin(initial_order_ids)
        ]

        print("Existing customers received:",
              len(customer_changes))

        print("New customers:",
              (~customers["customer_id"]
               .isin(initial_customer_ids)).sum())

        print("Customer segment changes:",
              (customer_changes["segment_new"] !=
               customer_changes["segment_old"]).sum())

        print("Existing products received:",
              len(product_changes))

        print("Product cost changes:",
              (product_changes["unit_cost_new"] !=
               product_changes["unit_cost_old"]).sum())

        print("Existing order IDs received:",
              temporal.loc[
                  temporal["order_id"].isin(initial_order_ids),
                  "order_id"
              ].nunique())

        print("New order IDs:", new_orders["order_id"].nunique())

        print("Late-arriving historical orders:",
              (new_orders["parsed_order_ts"] <
               pd.Timestamp("2026-01-01", tz="UTC")).sum())

        print("Pre-signup orders for new customers:",
              (
                  pre_signup &
                  ~temporal["customer_id"].isin(initial_customer_ids)
              ).sum())

        print("Conflicting order timestamp ties:",
              temporal.groupby(["order_id", "ingested_at"])
              .size().gt(1).sum())
        
    # Financial impact of pre-signup orders
    eligible_orders = temporal[
        temporal["status"].str.lower().eq("delivered")
        & ~future_orders
        & temporal["signup_date"].notna()
    ]

    financial = items.drop_duplicates().merge(
        eligible_orders[["order_id", "parsed_order_ts", "signup_date"]],
        on="order_id",
        validate="many_to_one"
    )

    financial = financial[
        (financial["quantity"] > 0)
        & financial["product_id"].isin(known_products)
        & (financial["unit_price"] >= 0)
        & financial["discount_pct"].between(0, 100)
    ].copy()

    financial["net_revenue"] = (
        financial["quantity"]
        * financial["unit_price"]
        * (1 - financial["discount_pct"] / 100)
    )

    affected = financial[
        financial["parsed_order_ts"] < financial["signup_date"]
    ]

    total = financial["net_revenue"].sum()
    lost = affected["net_revenue"].sum()

    print(f"\n--- Financial impact: {batch} ---")
    print("Eligible revenue:", round(total, 2))
    print("Pre-signup revenue:", round(lost, 2))
    print("Affected revenue %:", round(lost / total * 100, 2) if total else 0)