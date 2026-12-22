"""
PROJECT: Brazilian E-Commerce Sales Analysis (Olist Dataset)
TOOLS: Python, Pandas, NumPy, Matplotlib, Seaborn, SQLAlchemy

IMPORTANT:
This is a reconstructed Python analysis script based on the project workflow
and outputs discussed during the project. It is NOT a recovered copy of the
deleted/original Jupyter Notebook. Review the database credentials, table
columns, and output paths before running.

Prerequisites:
pip install pandas numpy matplotlib seaborn sqlalchemy pymysql
"""

from pathlib import Path
import pandas as pd
import numpy as np
import matplotlib.pyplot as plt
import seaborn as sns
from sqlalchemy import create_engine

# ------------------------------------------------------------
# 1. CONFIGURATION AND MYSQL CONNECTION
# ------------------------------------------------------------

DB_USER = "root"
DB_PASSWORD = "YOUR_MYSQL_PASSWORD"
DB_HOST = "localhost"
DB_PORT = 3306
DB_NAME = "olist_analytics"

OUTPUT_DIR = Path(r"C:\Users\YOUR_USERNAME\Desktop\Olist_Project\analysis_outputs")
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

engine = create_engine(
    f"mysql+pymysql://{DB_USER}:{DB_PASSWORD}@{DB_HOST}:{DB_PORT}/{DB_NAME}"
)

# ------------------------------------------------------------
# 2. LOAD THE NINE CLEAN TABLES
# ------------------------------------------------------------

table_names = [
    "orders_clean",
    "customers_clean",
    "order_items_clean",
    "payments_clean",
    "reviews_clean",
    "products_clean",
    "sellers_clean",
    "geolocation_clean",
    "category_translation_clean",
]

data = {name: pd.read_sql(f"SELECT * FROM {name}", engine)
        for name in table_names}

orders = data["orders_clean"].copy()
customers = data["customers_clean"].copy()
items = data["order_items_clean"].copy()
payments = data["payments_clean"].copy()
reviews = data["reviews_clean"].copy()
products = data["products_clean"].copy()
sellers = data["sellers_clean"].copy()
geolocation = data["geolocation_clean"].copy()
category_translation = data["category_translation_clean"].copy()

# Convert timestamp columns to datetime.
date_columns = [
    "order_purchase_timestamp",
    "order_approved_at",
    "order_delivered_carrier_date",
    "order_delivered_customer_date",
    "order_estimated_delivery_date",
]
for col in date_columns:
    if col in orders.columns:
        orders[col] = pd.to_datetime(orders[col], errors="coerce")

print("Loaded table dimensions:")
for name, frame in data.items():
    print(f"{name}: {frame.shape[0]:,} rows x {frame.shape[1]} columns")

# ------------------------------------------------------------
# 3. DATA QUALITY AUDIT
# ------------------------------------------------------------

missing_summary = pd.DataFrame({
    "missing_count": {name: int(frame.isna().sum().sum())
                      for name, frame in data.items()},
    "row_count": {name: len(frame) for name, frame in data.items()},
})
missing_summary["missing_percentage"] = (
    missing_summary["missing_count"] /
    missing_summary["row_count"].replace(0, np.nan) * 100
).round(2)

print("\nMissing-value summary:")
print(missing_summary)

# Duplicate checks for common business keys.
key_checks = {
    "orders_clean": ("orders", "order_id"),
    "customers_clean": ("customers", "customer_id"),
    "products_clean": ("products", "product_id"),
    "sellers_clean": ("sellers", "seller_id"),
}
for table_name, (label, key) in key_checks.items():
    frame = data[table_name]
    if key in frame.columns:
        print(f"Duplicate {label} {key}: {frame[key].duplicated().sum():,}")

# Inspect selected data-quality conditions.
if "product_category_name" in products.columns:
    print("Products with missing category:",
          products["product_category_name"].isna().sum())

if "product_weight_g" in products.columns:
    print("Products with zero weight:",
          (products["product_weight_g"] == 0).sum())

if "payment_value" in payments.columns:
    print("Zero-value payment rows:",
          (payments["payment_value"] == 0).sum())

if "payment_installments" in payments.columns:
    print("Zero-installment payment rows:",
          (payments["payment_installments"] == 0).sum())

# ------------------------------------------------------------
# 4. PREPARE ANALYSIS DATAFRAMES
# ------------------------------------------------------------

orders["purchase_year"] = orders["order_purchase_timestamp"].dt.year
orders["purchase_month"] = orders["order_purchase_timestamp"].dt.to_period("M")

# Attach customer attributes to orders.
orders_customers = orders.merge(
    customers[["customer_id", "customer_unique_id", "customer_state"]],
    on="customer_id",
    how="left",
)

# Attach English product category names to items.
items_products = items.merge(
    products[["product_id", "product_category_name"]],
    on="product_id",
    how="left",
)

items_products = items_products.merge(
    category_translation,
    on="product_category_name",
    how="left",
)

if "product_category_name_english" in items_products.columns:
    items_products["product_category"] = (
        items_products["product_category_name_english"]
        .fillna(items_products["product_category_name"])
        .fillna("unknown")
    )
else:
    items_products["product_category"] = (
        items_products["product_category_name"].fillna("unknown")
    )

# ------------------------------------------------------------
# 5. OVERALL BUSINESS KPIs
# ------------------------------------------------------------

total_orders = orders["order_id"].nunique()
delivered_orders = orders.loc[
    orders["order_status"].eq("delivered"), "order_id"
].nunique()
cancelled_orders = orders.loc[
    orders["order_status"].eq("canceled"), "order_id"
].nunique()
unavailable_orders = orders.loc[
    orders["order_status"].eq("unavailable"), "order_id"
].nunique()

total_product_revenue = items["price"].sum()
total_freight_revenue = items["freight_value"].sum()
total_payment_value = payments["payment_value"].sum()
total_unique_customers = customers["customer_unique_id"].nunique()

# AOV: aggregate payment transactions to order level before averaging.
order_payment_totals = payments.groupby("order_id")["payment_value"].sum()
average_order_value = order_payment_totals.mean()

customer_order_counts = (
    orders_customers.groupby("customer_unique_id")["order_id"].nunique()
)
repeat_customers = int((customer_order_counts > 1).sum())
one_time_customers = int((customer_order_counts == 1).sum())
repeat_purchase_rate = (
    repeat_customers / total_unique_customers * 100
    if total_unique_customers else 0
)

average_review_score = reviews["review_score"].mean()
positive_reviews = reviews["review_score"].isin([4, 5]).sum()
negative_reviews = reviews["review_score"].isin([1, 2]).sum()

kpi_summary = pd.DataFrame({
    "KPI": [
        "Total Orders",
        "Delivered Orders",
        "Cancelled Orders",
        "Unavailable Orders",
        "Total Unique Customers",
        "Repeat Customers",
        "One-Time Customers",
        "Repeat Purchase Rate (%)",
        "Total Product Revenue",
        "Total Freight Revenue",
        "Total Payment Value",
        "Average Order Value",
        "Average Review Score",
        "Positive Reviews",
        "Negative Reviews",
    ],
    "Value": [
        total_orders,
        delivered_orders,
        cancelled_orders,
        unavailable_orders,
        total_unique_customers,
        repeat_customers,
        one_time_customers,
        round(repeat_purchase_rate, 2),
        round(total_product_revenue, 2),
        round(total_freight_revenue, 2),
        round(total_payment_value, 2),
        round(average_order_value, 2),
        round(average_review_score, 2),
        int(positive_reviews),
        int(negative_reviews),
    ],
})
print("\nKPI summary:")
print(kpi_summary)

# ------------------------------------------------------------
# 6. MONTHLY SALES ANALYSIS
# ------------------------------------------------------------

monthly_sales = (
    orders.merge(items[["order_id", "price", "freight_value"]],
                 on="order_id", how="inner")
    .groupby("purchase_month", dropna=False)
    .agg(
        total_orders=("order_id", "nunique"),
        product_revenue=("price", "sum"),
        freight_revenue=("freight_value", "sum"),
    )
    .reset_index()
)
monthly_sales["purchase_month"] = monthly_sales["purchase_month"].astype(str)
monthly_sales.to_csv(OUTPUT_DIR / "monthly_sales.csv", index=False)

plt.figure(figsize=(12, 6))
sns.lineplot(data=monthly_sales, x="purchase_month",
             y="product_revenue", marker="o")
plt.title("Monthly Product Revenue Trend")
plt.xlabel("Purchase Month")
plt.ylabel("Product Revenue")
plt.xticks(rotation=45)
plt.tight_layout()
plt.savefig(OUTPUT_DIR / "monthly_sales_trend.png", dpi=300)
plt.close()

# ------------------------------------------------------------
# 7. PRODUCT CATEGORY ANALYSIS
# ------------------------------------------------------------

category_sales = (
    items_products.groupby("product_category")
    .agg(
        total_items=("order_item_id", "count"),
        total_orders=("order_id", "nunique"),
        product_revenue=("price", "sum"),
        freight_revenue=("freight_value", "sum"),
        average_product_price=("price", "mean"),
    )
    .reset_index()
    .sort_values("product_revenue", ascending=False)
)
category_sales.to_csv(OUTPUT_DIR / "category_sales.csv", index=False)

top_categories = category_sales.head(10)
plt.figure(figsize=(12, 7))
sns.barplot(data=top_categories, x="product_revenue",
            y="product_category")
plt.title("Top 10 Product Categories by Revenue")
plt.xlabel("Product Revenue")
plt.ylabel("Product Category")
plt.tight_layout()
plt.savefig(OUTPUT_DIR / "top_categories.png", dpi=300)
plt.close()

# ------------------------------------------------------------
# 8. SELLER ANALYSIS
# ------------------------------------------------------------

seller_items = items.merge(
    sellers[["seller_id", "seller_city", "seller_state"]],
    on="seller_id",
    how="left",
)

seller_sales = (
    seller_items.groupby(["seller_id", "seller_city", "seller_state"])
    .agg(
        total_orders=("order_id", "nunique"),
        total_items=("order_item_id", "count"),
        product_revenue=("price", "sum"),
        freight_revenue=("freight_value", "sum"),
    )
    .reset_index()
    .sort_values("product_revenue", ascending=False)
)
seller_sales.to_csv(OUTPUT_DIR / "seller_sales.csv", index=False)

top_sellers = seller_sales.head(10)
plt.figure(figsize=(12, 7))
sns.barplot(data=top_sellers, x="product_revenue", y="seller_id")
plt.title("Top 10 Sellers by Product Revenue")
plt.xlabel("Product Revenue")
plt.ylabel("Seller ID")
plt.tight_layout()
plt.savefig(OUTPUT_DIR / "top_sellers.png", dpi=300)
plt.close()

seller_state_sales = (
    seller_items.groupby("seller_state")
    .agg(
        total_sellers=("seller_id", "nunique"),
        total_orders=("order_id", "nunique"),
        product_revenue=("price", "sum"),
    )
    .reset_index()
    .sort_values("product_revenue", ascending=False)
)

# ------------------------------------------------------------
# 9. CUSTOMER ANALYSIS
# ------------------------------------------------------------

customer_frequency = customer_order_counts.value_counts().sort_index()
customer_frequency = customer_frequency.rename_axis(
    "order_count"
).reset_index(name="customer_count")
customer_frequency.to_csv(
    OUTPUT_DIR / "customer_frequency.csv", index=False
)

state_customers = (
    orders_customers.groupby("customer_state")
    .agg(
        unique_customers=("customer_unique_id", "nunique"),
        total_orders=("order_id", "nunique"),
    )
    .reset_index()
    .sort_values("total_orders", ascending=False)
)
state_customers.to_csv(OUTPUT_DIR / "state_customers.csv", index=False)

# ------------------------------------------------------------
# 10. DELIVERY PERFORMANCE
# ------------------------------------------------------------

delivery = orders.loc[
    orders["order_status"].eq("delivered")
].copy()

delivery = delivery.dropna(subset=[
    "order_purchase_timestamp",
    "order_delivered_customer_date",
    "order_estimated_delivery_date",
])

delivery["delivery_hours"] = (
    delivery["order_delivered_customer_date"] -
    delivery["order_purchase_timestamp"]
).dt.total_seconds() / 3600

delivery["delivery_days"] = delivery["delivery_hours"] / 24

# Compare calendar dates for on-time / late status.
delivery["delivery_performance"] = np.where(
    delivery["order_delivered_customer_date"].dt.date <=
    delivery["order_estimated_delivery_date"].dt.date,
    "On Time",
    "Late",
)

delivery["delay_days"] = (
    delivery["order_delivered_customer_date"].dt.normalize() -
    delivery["order_estimated_delivery_date"].dt.normalize()
).dt.days

on_time_count = (delivery["delivery_performance"] == "On Time").sum()
late_count = (delivery["delivery_performance"] == "Late").sum()
on_time_rate = on_time_count / len(delivery) * 100 if len(delivery) else 0
late_rate = late_count / len(delivery) * 100 if len(delivery) else 0
average_delivery_days = delivery["delivery_days"].mean()
average_late_days = delivery.loc[
    delivery["delivery_performance"].eq("Late"), "delay_days"
].mean()

delivery_summary = pd.DataFrame({
    "delivery_performance": ["On Time", "Late"],
    "orders": [on_time_count, late_count],
    "percentage": [round(on_time_rate, 2), round(late_rate, 2)],
})
delivery_summary.to_csv(
    OUTPUT_DIR / "delivery_performance.csv", index=False
)

plt.figure(figsize=(7, 5))
sns.barplot(data=delivery_summary, x="delivery_performance", y="orders")
plt.title("On-Time vs Late Deliveries")
plt.xlabel("Delivery Performance")
plt.ylabel("Number of Orders")
plt.tight_layout()
plt.savefig(OUTPUT_DIR / "delivery_performance.png", dpi=300)
plt.close()

# Monthly delivery performance.
delivery["purchase_month"] = (
    delivery["order_purchase_timestamp"].dt.to_period("M").astype(str)
)
monthly_delivery = (
    delivery.groupby("purchase_month")
    .agg(
        delivered_orders=("order_id", "nunique"),
        on_time_orders=("delivery_performance",
                        lambda x: (x == "On Time").sum()),
        late_orders=("delivery_performance",
                     lambda x: (x == "Late").sum()),
    )
    .reset_index()
)
monthly_delivery["late_rate_pct"] = (
    monthly_delivery["late_orders"] /
    monthly_delivery["delivered_orders"] * 100
).round(2)
monthly_delivery.to_csv(OUTPUT_DIR / "monthly_delivery.csv", index=False)

# ------------------------------------------------------------
# 11. DELIVERY AND REVIEW SATISFACTION
# ------------------------------------------------------------

delivery_reviews = delivery[
    ["order_id", "delivery_performance"]
].merge(
    reviews[["order_id", "review_score"]],
    on="order_id",
    how="inner",
)

delivery_satisfaction = (
    delivery_reviews.groupby("delivery_performance")
    .agg(
        reviewed_orders=("order_id", "nunique"),
        average_review_score=("review_score", "mean"),
        negative_reviews=("review_score",
                          lambda x: x.isin([1, 2]).sum()),
    )
    .reset_index()
)
delivery_satisfaction["average_review_score"] = (
    delivery_satisfaction["average_review_score"].round(2)
)
delivery_satisfaction["negative_review_rate_pct"] = (
    delivery_satisfaction["negative_reviews"] /
    delivery_satisfaction["reviewed_orders"] * 100
).round(2)
delivery_satisfaction.to_csv(
    OUTPUT_DIR / "delivery_satisfaction.csv", index=False
)

# ------------------------------------------------------------
# 12. PAYMENT ANALYSIS
# ------------------------------------------------------------

payment_analysis = (
    payments.groupby("payment_type")
    .agg(
        payment_transactions=("payment_type", "size"),
        orders=("order_id", "nunique"),
        total_payment_value=("payment_value", "sum"),
        average_transaction_value=("payment_value", "mean"),
    )
    .reset_index()
    .sort_values("total_payment_value", ascending=False)
)
payment_analysis.to_csv(OUTPUT_DIR / "payment_analysis.csv", index=False)

installment_analysis = (
    payments.groupby("payment_installments")
    .agg(
        payment_transactions=("payment_installments", "size"),
        total_payment_value=("payment_value", "sum"),
    )
    .reset_index()
    .sort_values("payment_installments")
)
installment_analysis.to_csv(
    OUTPUT_DIR / "installment_analysis.csv", index=False
)

plt.figure(figsize=(9, 5))
sns.barplot(data=payment_analysis, x="payment_type",
            y="total_payment_value")
plt.title("Payment Value by Payment Method")
plt.xlabel("Payment Method")
plt.ylabel("Payment Value")
plt.xticks(rotation=30)
plt.tight_layout()
plt.savefig(OUTPUT_DIR / "payment_analysis.png", dpi=300)
plt.close()

# ------------------------------------------------------------
# 13. ORDER STATUS AND CANCELLATION ANALYSIS
# ------------------------------------------------------------

order_status_analysis = (
    orders["order_status"].value_counts()
    .rename_axis("order_status")
    .reset_index(name="total_orders")
)
order_status_analysis["percentage"] = (
    order_status_analysis["total_orders"] /
    order_status_analysis["total_orders"].sum() * 100
).round(2)
order_status_analysis.to_csv(
    OUTPUT_DIR / "order_status_analysis.csv", index=False
)

cancellation_by_state = (
    orders_customers.assign(
        is_cancelled=orders_customers["order_status"].eq("canceled")
    )
    .groupby("customer_state")
    .agg(
        total_orders=("order_id", "nunique"),
        cancelled_orders=("is_cancelled", "sum"),
    )
    .reset_index()
)
cancellation_by_state["cancellation_rate_pct"] = (
    cancellation_by_state["cancelled_orders"] /
    cancellation_by_state["total_orders"] * 100
).round(2)
cancellation_by_state.to_csv(
    OUTPUT_DIR / "state_cancellations.csv", index=False
)

# ------------------------------------------------------------
# 14. REVIEW SCORE ANALYSIS
# ------------------------------------------------------------

review_analysis = (
    reviews["review_score"].value_counts()
    .sort_index()
    .rename_axis("review_score")
    .reset_index(name="review_count")
)
review_analysis["percentage"] = (
    review_analysis["review_count"] /
    review_analysis["review_count"].sum() * 100
).round(2)
review_analysis.to_csv(OUTPUT_DIR / "review_analysis.csv", index=False)

plt.figure(figsize=(8, 5))
sns.countplot(data=reviews, x="review_score")
plt.title("Review Score Distribution")
plt.xlabel("Review Score")
plt.ylabel("Number of Reviews")
plt.tight_layout()
plt.savefig(OUTPUT_DIR / "review_score_distribution.png", dpi=300)
plt.close()

# ------------------------------------------------------------
# 15. EXPORT FINAL KPI SUMMARY AND CHECK RESULTS
# ------------------------------------------------------------

kpi_summary.to_csv(OUTPUT_DIR / "final_kpi_summary.csv", index=False)

print("\nAnalysis completed.")
print(f"Average delivery time (elapsed days): {average_delivery_days:.2f}")
print(f"On-time delivery rate: {on_time_rate:.2f}%")
print(f"Late delivery rate: {late_rate:.2f}%")
print(f"Average late delay (days): {average_late_days:.2f}")
print(f"Outputs saved to: {OUTPUT_DIR}")

# Close database connection pool.
engine.dispose()
