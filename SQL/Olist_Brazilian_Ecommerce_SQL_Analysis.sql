/*
PROJECT: Brazilian E-Commerce Sales Analysis (Olist Dataset)
DATABASE: olist_analytics
DIALECT: MySQL 8.0+

IMPORTANT:
- This is a reconstructed analysis script based on the project tables, fields,
  and results discussed during the project.
- It is not a recovered copy of the deleted original SQL file.
- The nine *_clean tables are assumed to already exist.
- Run sections individually if you prefer. The script does not recreate or
  overwrite your cleaned tables.
*/

USE olist_analytics;

-- ============================================================
-- 1. DATASET VALIDATION
-- ============================================================

SELECT 'orders_clean' AS table_name, COUNT(*) AS row_count FROM orders_clean
UNION ALL
SELECT 'customers_clean', COUNT(*) FROM customers_clean
UNION ALL
SELECT 'order_items_clean', COUNT(*) FROM order_items_clean
UNION ALL
SELECT 'payments_clean', COUNT(*) FROM payments_clean
UNION ALL
SELECT 'reviews_clean', COUNT(*) FROM reviews_clean
UNION ALL
SELECT 'products_clean', COUNT(*) FROM products_clean
UNION ALL
SELECT 'sellers_clean', COUNT(*) FROM sellers_clean
UNION ALL
SELECT 'geolocation_clean', COUNT(*) FROM geolocation_clean
UNION ALL
SELECT 'category_translation_clean', COUNT(*) FROM category_translation_clean;

-- Check order status distribution.
SELECT
    order_status,
    COUNT(DISTINCT order_id) AS total_orders,
    ROUND(
        COUNT(DISTINCT order_id) * 100.0 /
        (SELECT COUNT(DISTINCT order_id) FROM orders_clean),
        2
    ) AS percentage
FROM orders_clean
GROUP BY order_status
ORDER BY total_orders DESC;

-- Check missing delivery timestamps for delivered orders.
SELECT
    COUNT(*) AS delivered_orders,
    SUM(order_delivered_customer_date IS NULL) AS missing_customer_delivery_date,
    SUM(order_delivered_carrier_date IS NULL) AS missing_carrier_delivery_date,
    SUM(order_approved_at IS NULL) AS missing_approval_date
FROM orders_clean
WHERE order_status = 'delivered';

-- ============================================================
-- 2. DATA QUALITY CHECKS
-- ============================================================

-- Missing product category and product dimensions.
SELECT
    COUNT(*) AS total_products,
    SUM(product_category_name IS NULL) AS missing_category,
    SUM(product_weight_g IS NULL) AS missing_weight,
    SUM(product_length_cm IS NULL) AS missing_length,
    SUM(product_height_cm IS NULL) AS missing_height,
    SUM(product_width_cm IS NULL) AS missing_width
FROM products_clean;

-- Zero or invalid product weights.
SELECT *
FROM products_clean
WHERE product_weight_g = 0 OR product_weight_g < 0;

-- Zero-value payment records and zero-installment records.
SELECT
    COUNT(*) AS total_payment_rows,
    SUM(payment_value = 0) AS zero_value_payments,
    SUM(payment_installments = 0) AS zero_installment_payments,
    ROUND(SUM(CASE WHEN payment_installments = 0 THEN payment_value ELSE 0 END), 2)
        AS zero_installment_payment_value
FROM payments_clean;

-- Duplicate review IDs. Multiple records can share a review_id;
-- review_record_id is retained as the record-level identifier where available.
SELECT
    review_id,
    COUNT(*) AS record_count
FROM reviews_clean
GROUP BY review_id
HAVING COUNT(*) > 1
ORDER BY record_count DESC;

-- Check duplicate order IDs in the order table.
SELECT order_id, COUNT(*) AS record_count
FROM orders_clean
GROUP BY order_id
HAVING COUNT(*) > 1;

-- ============================================================
-- 3. OVERALL BUSINESS KPIs
-- ============================================================

-- Orders and status KPIs.
SELECT
    COUNT(DISTINCT order_id) AS total_orders,
    COUNT(DISTINCT CASE WHEN order_status = 'delivered' THEN order_id END) AS delivered_orders,
    COUNT(DISTINCT CASE WHEN order_status = 'canceled' THEN order_id END) AS cancelled_orders,
    COUNT(DISTINCT CASE WHEN order_status = 'unavailable' THEN order_id END) AS unavailable_orders,
    ROUND(
        COUNT(DISTINCT CASE WHEN order_status = 'canceled' THEN order_id END) * 100.0 /
        COUNT(DISTINCT order_id), 2
    ) AS cancellation_rate_pct
FROM orders_clean;

-- Product revenue and freight revenue.
SELECT
    ROUND(SUM(price), 2) AS total_product_revenue,
    ROUND(SUM(freight_value), 2) AS total_freight_revenue,
    COUNT(*) AS total_items_sold,
    COUNT(DISTINCT order_id) AS orders_with_items,
    COUNT(DISTINCT seller_id) AS sellers_in_order_items
FROM order_items_clean;

-- Payment value and average order value.
-- Payment value is a separate transaction fact; do not add it to item price.
-- AOV is calculated by first summing payment transactions per order.
WITH order_payment_totals AS (
    SELECT
        order_id,
        SUM(payment_value) AS order_payment_total
    FROM payments_clean
    GROUP BY order_id
)
SELECT
    ROUND(SUM(order_payment_total), 2) AS total_payment_value,
    ROUND(AVG(order_payment_total), 2) AS average_order_value,
    COUNT(*) AS orders_with_payment_records
FROM order_payment_totals;

-- Customer KPIs based on customer_unique_id.
WITH customer_order_counts AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id) AS order_count
    FROM customers_clean c
    JOIN orders_clean o
        ON c.customer_id = o.customer_id
    GROUP BY c.customer_unique_id
)
SELECT
    COUNT(*) AS unique_customers,
    SUM(order_count > 1) AS repeat_customers,
    SUM(order_count = 1) AS one_time_customers,
    ROUND(AVG(order_count), 2) AS average_orders_per_customer,
    ROUND(SUM(order_count > 1) * 100.0 / COUNT(*), 2) AS repeat_purchase_rate_pct
FROM customer_order_counts;

-- Review KPIs.
SELECT
    COUNT(*) AS review_records,
    ROUND(AVG(review_score), 2) AS average_review_score,
    SUM(review_score IN (4, 5)) AS positive_reviews,
    ROUND(SUM(review_score IN (4, 5)) * 100.0 / COUNT(*), 2) AS positive_review_pct,
    SUM(review_score = 3) AS neutral_reviews,
    SUM(review_score IN (1, 2)) AS negative_reviews,
    ROUND(SUM(review_score IN (1, 2)) * 100.0 / COUNT(*), 2) AS negative_review_pct
FROM reviews_clean
WHERE review_score IS NOT NULL;

-- ============================================================
-- 4. MONTHLY SALES ANALYSIS
-- ============================================================

SELECT
    DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS purchase_month,
    DATE_FORMAT(o.order_purchase_timestamp, '%b %Y') AS month_year,
    COUNT(DISTINCT o.order_id) AS total_orders,
    ROUND(SUM(oi.price), 2) AS product_revenue,
    ROUND(SUM(oi.freight_value), 2) AS freight_revenue
FROM orders_clean o
JOIN order_items_clean oi
    ON o.order_id = oi.order_id
GROUP BY
    DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m'),
    DATE_FORMAT(o.order_purchase_timestamp, '%b %Y')
ORDER BY purchase_month;

-- Highest-revenue month.
WITH monthly_sales AS (
    SELECT
        DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS purchase_month,
        COUNT(DISTINCT o.order_id) AS total_orders,
        SUM(oi.price) AS product_revenue
    FROM orders_clean o
    JOIN order_items_clean oi
        ON o.order_id = oi.order_id
    GROUP BY DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m')
)
SELECT *
FROM monthly_sales
ORDER BY product_revenue DESC
LIMIT 1;

-- ============================================================
-- 5. PRODUCT CATEGORY ANALYSIS
-- ============================================================

SELECT
    COALESCE(ct.product_category_name_english, p.product_category_name, 'unknown') AS product_category,
    COUNT(*) AS total_items_sold,
    COUNT(DISTINCT oi.order_id) AS total_orders,
    ROUND(SUM(oi.price), 2) AS product_revenue,
    ROUND(SUM(oi.freight_value), 2) AS freight_revenue,
    ROUND(AVG(oi.price), 2) AS average_product_price
FROM order_items_clean oi
JOIN products_clean p
    ON oi.product_id = p.product_id
LEFT JOIN category_translation_clean ct
    ON p.product_category_name = ct.product_category_name
GROUP BY
    COALESCE(ct.product_category_name_english, p.product_category_name, 'unknown')
ORDER BY product_revenue DESC;

-- Top 10 product categories by revenue.
SELECT
    COALESCE(ct.product_category_name_english, p.product_category_name, 'unknown') AS product_category,
    ROUND(SUM(oi.price), 2) AS product_revenue
FROM order_items_clean oi
JOIN products_clean p
    ON oi.product_id = p.product_id
LEFT JOIN category_translation_clean ct
    ON p.product_category_name = ct.product_category_name
GROUP BY
    COALESCE(ct.product_category_name_english, p.product_category_name, 'unknown')
ORDER BY product_revenue DESC
LIMIT 10;

-- ============================================================
-- 6. SELLER ANALYSIS
-- ============================================================

-- Seller-level revenue and volume.
SELECT
    s.seller_id,
    s.seller_city,
    s.seller_state,
    COUNT(DISTINCT oi.order_id) AS total_orders,
    COUNT(*) AS total_items,
    ROUND(SUM(oi.price), 2) AS product_revenue,
    ROUND(SUM(oi.freight_value), 2) AS freight_revenue
FROM sellers_clean s
JOIN order_items_clean oi
    ON s.seller_id = oi.seller_id
GROUP BY s.seller_id, s.seller_city, s.seller_state
ORDER BY product_revenue DESC;

-- Top 10 sellers by product revenue.
SELECT
    s.seller_id,
    s.seller_city,
    s.seller_state,
    COUNT(DISTINCT oi.order_id) AS total_orders,
    ROUND(SUM(oi.price), 2) AS product_revenue
FROM sellers_clean s
JOIN order_items_clean oi
    ON s.seller_id = oi.seller_id
GROUP BY s.seller_id, s.seller_city, s.seller_state
ORDER BY product_revenue DESC
LIMIT 10;

-- Revenue by seller state.
SELECT
    s.seller_state,
    COUNT(DISTINCT s.seller_id) AS total_sellers,
    COUNT(DISTINCT oi.order_id) AS total_orders,
    ROUND(SUM(oi.price), 2) AS product_revenue
FROM sellers_clean s
JOIN order_items_clean oi
    ON s.seller_id = oi.seller_id
GROUP BY s.seller_state
ORDER BY product_revenue DESC;

-- Top 10 seller cities by revenue.
SELECT
    s.seller_city,
    s.seller_state,
    COUNT(DISTINCT s.seller_id) AS total_sellers,
    ROUND(SUM(oi.price), 2) AS product_revenue
FROM sellers_clean s
JOIN order_items_clean oi
    ON s.seller_id = oi.seller_id
GROUP BY s.seller_city, s.seller_state
ORDER BY product_revenue DESC
LIMIT 10;

-- ============================================================
-- 7. CUSTOMER ANALYSIS
-- ============================================================

-- Orders and customer count by customer state.
SELECT
    c.customer_state,
    COUNT(DISTINCT c.customer_unique_id) AS unique_customers,
    COUNT(DISTINCT o.order_id) AS total_orders
FROM customers_clean c
JOIN orders_clean o
    ON c.customer_id = o.customer_id
GROUP BY c.customer_state
ORDER BY total_orders DESC;

-- Customer purchase frequency.
WITH customer_order_counts AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id) AS order_count
    FROM customers_clean c
    JOIN orders_clean o
        ON c.customer_id = o.customer_id
    GROUP BY c.customer_unique_id
)
SELECT
    order_count,
    COUNT(*) AS customer_count
FROM customer_order_counts
GROUP BY order_count
ORDER BY order_count;

-- ============================================================
-- 8. DELIVERY PERFORMANCE ANALYSIS
-- ============================================================

-- On-time and late delivery counts.
-- Compare calendar dates, not timestamp hours, for on-time classification.
SELECT
    COUNT(*) AS delivered_orders_with_dates,
    SUM(DATE(order_delivered_customer_date) <= DATE(order_estimated_delivery_date)) AS on_time_orders,
    SUM(DATE(order_delivered_customer_date) > DATE(order_estimated_delivery_date)) AS late_orders,
    ROUND(
        SUM(DATE(order_delivered_customer_date) <= DATE(order_estimated_delivery_date))
        * 100.0 / COUNT(*), 2
    ) AS on_time_delivery_rate_pct,
    ROUND(
        SUM(DATE(order_delivered_customer_date) > DATE(order_estimated_delivery_date))
        * 100.0 / COUNT(*), 2
    ) AS late_delivery_rate_pct
FROM orders_clean
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
  AND order_estimated_delivery_date IS NOT NULL;

-- Average elapsed delivery time in days (hours divided by 24).
SELECT
    ROUND(
        AVG(TIMESTAMPDIFF(HOUR, order_purchase_timestamp, order_delivered_customer_date)) / 24,
        2
    ) AS average_delivery_time_days
FROM orders_clean
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
  AND order_purchase_timestamp IS NOT NULL;

-- Average delay for late deliveries only.
SELECT
    ROUND(
        AVG(
            DATEDIFF(
                DATE(order_delivered_customer_date),
                DATE(order_estimated_delivery_date)
            )
        ), 2
    ) AS average_late_delivery_days
FROM orders_clean
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
  AND order_estimated_delivery_date IS NOT NULL
  AND DATE(order_delivered_customer_date) > DATE(order_estimated_delivery_date);

-- Monthly delivery performance.
SELECT
    DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS purchase_month,
    COUNT(*) AS delivered_orders_with_dates,
    SUM(DATE(order_delivered_customer_date) <= DATE(order_estimated_delivery_date)) AS on_time_orders,
    SUM(DATE(order_delivered_customer_date) > DATE(order_estimated_delivery_date)) AS late_orders,
    ROUND(
        SUM(DATE(order_delivered_customer_date) > DATE(order_estimated_delivery_date))
        * 100.0 / COUNT(*), 2
    ) AS late_delivery_rate_pct
FROM orders_clean
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
  AND order_estimated_delivery_date IS NOT NULL
GROUP BY DATE_FORMAT(order_purchase_timestamp, '%Y-%m')
ORDER BY purchase_month;

-- ============================================================
-- 9. DELIVERY AND CUSTOMER SATISFACTION
-- ============================================================

WITH delivery_status AS (
    SELECT
        order_id,
        CASE
            WHEN DATE(order_delivered_customer_date) <= DATE(order_estimated_delivery_date)
                THEN 'On Time'
            WHEN DATE(order_delivered_customer_date) > DATE(order_estimated_delivery_date)
                THEN 'Late'
        END AS delivery_performance
    FROM orders_clean
    WHERE order_status = 'delivered'
      AND order_delivered_customer_date IS NOT NULL
      AND order_estimated_delivery_date IS NOT NULL
)
SELECT
    ds.delivery_performance,
    COUNT(DISTINCT r.order_id) AS reviewed_orders,
    ROUND(AVG(r.review_score), 2) AS average_review_score,
    SUM(r.review_score IN (1, 2)) AS negative_review_records,
    ROUND(
        SUM(r.review_score IN (1, 2)) * 100.0 / COUNT(*), 2
    ) AS negative_review_rate_pct
FROM delivery_status ds
JOIN reviews_clean r
    ON ds.order_id = r.order_id
WHERE ds.delivery_performance IS NOT NULL
  AND r.review_score IS NOT NULL
GROUP BY ds.delivery_performance;

-- ============================================================
-- 10. PAYMENT ANALYSIS
-- ============================================================

SELECT
    payment_type,
    COUNT(*) AS payment_transactions,
    COUNT(DISTINCT order_id) AS orders,
    ROUND(SUM(payment_value), 2) AS total_payment_value,
    ROUND(AVG(payment_value), 2) AS average_transaction_value,
    ROUND(
        COUNT(*) * 100.0 / (SELECT COUNT(*) FROM payments_clean),
        2
    ) AS transaction_share_pct
FROM payments_clean
GROUP BY payment_type
ORDER BY total_payment_value DESC;

-- Payment installments.
SELECT
    payment_installments,
    COUNT(*) AS payment_transactions,
    ROUND(SUM(payment_value), 2) AS total_payment_value
FROM payments_clean
GROUP BY payment_installments
ORDER BY payment_installments;

-- Payment method order counts and value.
SELECT
    payment_type,
    COUNT(DISTINCT order_id) AS total_orders,
    ROUND(SUM(payment_value), 2) AS total_payment_value
FROM payments_clean
GROUP BY payment_type
ORDER BY total_payment_value DESC;

-- ============================================================
-- 11. ORDER CANCELLATION ANALYSIS
-- ============================================================

-- Cancellation count and rate by customer state.
SELECT
    c.customer_state,
    COUNT(DISTINCT o.order_id) AS total_orders,
    COUNT(DISTINCT CASE WHEN o.order_status = 'canceled' THEN o.order_id END)
        AS cancelled_orders,
    ROUND(
        COUNT(DISTINCT CASE WHEN o.order_status = 'canceled' THEN o.order_id END)
        * 100.0 / COUNT(DISTINCT o.order_id),
        2
    ) AS cancellation_rate_pct
FROM orders_clean o
JOIN customers_clean c
    ON o.customer_id = c.customer_id
GROUP BY c.customer_state
ORDER BY cancellation_rate_pct DESC;

-- ============================================================
-- 12. PRODUCT PRICE AND ORDER ITEM METRICS
-- ============================================================

SELECT
    ROUND(AVG(price), 2) AS average_product_price,
    ROUND(AVG(freight_value), 2) AS average_freight_cost,
    ROUND(MIN(price), 2) AS lowest_product_price,
    ROUND(MAX(price), 2) AS highest_product_price,
    COUNT(*) AS total_items_sold,
    COUNT(DISTINCT order_id) AS orders_with_items,
    ROUND(COUNT(*) * 1.0 / COUNT(DISTINCT order_id), 2) AS average_items_per_order
FROM order_items_clean;

-- ============================================================
-- 13. OPTIONAL: BUILD A MONTH/YEAR FIELD FOR REPORTING
-- ============================================================

SELECT
    order_id,
    order_purchase_timestamp,
    YEAR(order_purchase_timestamp) AS purchase_year,
    MONTH(order_purchase_timestamp) AS purchase_month_number,
    DATE_FORMAT(order_purchase_timestamp, '%b %Y') AS purchase_month_year
FROM orders_clean;

-- ============================================================
-- END OF RECONSTRUCTED PROJECT ANALYSIS SCRIPT
-- ============================================================
