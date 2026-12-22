-- =============================================================================
-- sql/analyse.sql : Business Analysis (Sales, Delivery, Satisfaction, Sellers)
-- Database        : PostgreSQL (olist_dw)
-- Run order       : creation.sql -> etl.sql -> quality_checks.sql -> analyse.sql
--
-- Execution:
--   * CLI (all tables): psql -U postgres -d olist_dw -f sql/analyse.sql -o results.txt
--   * GUI (pgAdmin / DBeaver): every query is self-contained and can run individually.
--
-- Shared Definitions (keep identical in Power BI & docs/interpretations.md):
--   1. Revenue          = SUM(price) from dw.fact_order_items (freight reported separately).
--   2. Commercial scope = Delivered orders (s.is_delivered = TRUE), matching ml/training_set.sql.
--                         Q0.1, Q0.2, Q3.1a, and Q3.1b cover all statuses for reconciliation.
--   3. Monthly trends   = 2017-01-01 to 2018-08-31 (complete months only).
--   4. Late delivery    = is_late = 1 (already NULL in dw.fact_orders for non-delivered orders,
--                         the 8 delivered orders missing a delivery date, and the 23 orders
--                         delivered before carrier pickup).
--   5. Unhappy customer = latest_review_score <= 2 (aligned with ML target `mecontent`).
--   6. Anti-double-counting:
--        - Never join fact_order_items directly to fact_payments; aggregate to order_id first.
--        - Delivery & review KPIs are evaluated at order grain (or deduplicated per entity/order).
--        - Ratios are computed as ratios of sums, never averages of averages.
-- =============================================================================


-- =============================================================================
-- SECTION 0 : EXECUTIVE OVERVIEW & RECONCILIATION
-- =============================================================================

-- Q0.1 : Global KPI snapshot — All Orders vs. Delivered Orders
-- Reconciliation target for "All orders" (docs/data_quality.md):
--   99,441 orders | 112,650 items | 13,591,643.70 BRL price |
--   2,251,909.54 BRL freight | 16,008,872.12 BRL payments
WITH items_by_order AS (
    SELECT
        oi.order_id,
        SUM(oi.price) AS order_price,
        SUM(oi.freight_value) AS order_freight,
        SUM(oi.item_count) AS order_items
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
),
payments_by_order AS (
    SELECT
        p.order_id,
        SUM(p.payment_value) AS order_payment
    FROM dw.fact_payments p
    GROUP BY p.order_id
),
order_base AS (
    SELECT
        o.order_id,
        o.customer_key,
        s.is_delivered,
        o.delivery_days,
        o.delay_days,
        o.is_late,
        o.latest_review_score,
        i.order_price,
        i.order_freight,
        i.order_items,
        p.order_payment
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    LEFT JOIN items_by_order i ON i.order_id = o.order_id
    LEFT JOIN payments_by_order p ON p.order_id = o.order_id
)
SELECT
    'All orders' AS scope,
    COUNT(*) AS total_orders,
    COUNT(DISTINCT customer_key) AS unique_customers,
    COUNT(order_items) AS orders_with_items,
    COUNT(order_payment) AS orders_with_payment,
    COALESCE(SUM(order_items), 0) AS items_sold,
    COALESCE(SUM(order_price), 0) AS item_revenue_brl,
    COALESCE(SUM(order_freight), 0) AS freight_brl,
    COALESCE(SUM(order_price), 0) + COALESCE(SUM(order_freight), 0) AS gross_item_freight_brl,
    COALESCE(SUM(order_payment), 0) AS payment_total_brl,
    ROUND(SUM(order_price) / NULLIF(COUNT(order_items), 0), 2) AS avg_basket_item_brl,
    ROUND((SUM(order_price) + SUM(order_freight)) / NULLIF(COUNT(order_items), 0), 2) AS avg_gross_basket_brl,
    ROUND(SUM(order_items)::numeric / NULLIF(COUNT(order_items), 0), 2) AS avg_items_per_order,
    ROUND(100.0 * SUM(order_freight) / NULLIF(SUM(order_price), 0), 2) AS freight_to_price_pct,
    COUNT(delivery_days) AS valid_delivery_orders,
    ROUND(AVG(delivery_days), 2) AS avg_delivery_days,
    COALESCE(SUM(is_late), 0) AS late_orders,
    ROUND(100.0 * SUM(is_late) / NULLIF(COUNT(is_late), 0), 2) AS late_rate_pct,
    COUNT(latest_review_score) AS reviewed_orders,
    ROUND(AVG(latest_review_score), 2) AS avg_review_score,
    ROUND(100.0 * COUNT(*) FILTER (WHERE latest_review_score <= 2)
          / NULLIF(COUNT(latest_review_score), 0), 2) AS unhappy_rate_pct
FROM order_base
UNION ALL
SELECT
    'Delivered orders' AS scope,
    COUNT(*) AS total_orders,
    COUNT(DISTINCT customer_key) AS unique_customers,
    COUNT(order_items) AS orders_with_items,
    COUNT(order_payment) AS orders_with_payment,
    COALESCE(SUM(order_items), 0) AS items_sold,
    COALESCE(SUM(order_price), 0) AS item_revenue_brl,
    COALESCE(SUM(order_freight), 0) AS freight_brl,
    COALESCE(SUM(order_price), 0) + COALESCE(SUM(order_freight), 0) AS gross_item_freight_brl,
    COALESCE(SUM(order_payment), 0) AS payment_total_brl,
    ROUND(SUM(order_price) / NULLIF(COUNT(order_items), 0), 2) AS avg_basket_item_brl,
    ROUND((SUM(order_price) + SUM(order_freight)) / NULLIF(COUNT(order_items), 0), 2) AS avg_gross_basket_brl,
    ROUND(SUM(order_items)::numeric / NULLIF(COUNT(order_items), 0), 2) AS avg_items_per_order,
    ROUND(100.0 * SUM(order_freight) / NULLIF(SUM(order_price), 0), 2) AS freight_to_price_pct,
    COUNT(delivery_days) AS valid_delivery_orders,
    ROUND(AVG(delivery_days), 2) AS avg_delivery_days,
    COALESCE(SUM(is_late), 0) AS late_orders,
    ROUND(100.0 * SUM(is_late) / NULLIF(COUNT(is_late), 0), 2) AS late_rate_pct,
    COUNT(latest_review_score) AS reviewed_orders,
    ROUND(AVG(latest_review_score), 2) AS avg_review_score,
    ROUND(100.0 * COUNT(*) FILTER (WHERE latest_review_score <= 2)
          / NULLIF(COUNT(latest_review_score), 0), 2) AS unhappy_rate_pct
FROM order_base
WHERE is_delivered = TRUE;


-- Q0.2 : Order volume, revenue, payment, and satisfaction breakdown by order status
WITH items_by_order AS (
    SELECT
        oi.order_id,
        SUM(oi.price) AS order_price,
        SUM(oi.freight_value) AS order_freight
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
),
payments_by_order AS (
    SELECT
        p.order_id,
        SUM(p.payment_value) AS order_payment
    FROM dw.fact_payments p
    GROUP BY p.order_id
),
status_agg AS (
    SELECT
        s.order_status,
        s.is_delivered,
        s.is_canceled,
        COUNT(*) AS order_count,
        COUNT(i.order_id) AS orders_with_items,
        COALESCE(SUM(i.order_price), 0) AS item_revenue_brl,
        COALESCE(SUM(i.order_freight), 0) AS freight_brl,
        COALESCE(SUM(p.order_payment), 0) AS payment_total_brl,
        COUNT(o.latest_review_score) AS reviewed_orders,
        ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2)
              / NULLIF(COUNT(o.latest_review_score), 0), 2) AS unhappy_rate_pct
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    LEFT JOIN items_by_order i ON i.order_id = o.order_id
    LEFT JOIN payments_by_order p ON p.order_id = o.order_id
    GROUP BY s.order_status, s.is_delivered, s.is_canceled
)
SELECT
    order_status,
    is_delivered,
    is_canceled,
    order_count,
    ROUND(100.0 * order_count / NULLIF(SUM(order_count) OVER (), 0), 2) AS order_share_pct,
    orders_with_items,
    item_revenue_brl,
    ROUND(100.0 * item_revenue_brl / NULLIF(SUM(item_revenue_brl) OVER (), 0), 2) AS revenue_share_pct,
    freight_brl,
    payment_total_brl,
    reviewed_orders,
    avg_review_score,
    unhappy_rate_pct
FROM status_agg
ORDER BY order_count DESC, order_status ASC;


-- =============================================================================
-- SECTION 1 : SALES (Delivered Orders Scope)
-- =============================================================================

-- Q1.1 : Monthly sales trend, MoM growth, and cumulative revenue (complete months)
WITH items_by_order AS (
    SELECT
        oi.order_id,
        SUM(oi.price) AS order_price,
        SUM(oi.freight_value) AS order_freight,
        SUM(oi.item_count) AS order_items
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
),
monthly AS (
    SELECT
        d.year,
        d.month,
        to_char(MIN(d.full_date), 'YYYY-MM') AS year_month,
        MIN(d.full_date) AS first_order_date,
        MAX(d.full_date) AS last_order_date,
        COUNT(DISTINCT d.full_date) AS active_days,
        COUNT(*) AS order_count,
        COUNT(DISTINCT o.customer_key) AS unique_customers,
        COALESCE(SUM(i.order_items), 0) AS items_sold,
        COALESCE(SUM(i.order_price), 0) AS revenue_brl,
        COALESCE(SUM(i.order_freight), 0) AS freight_brl,
        ROUND(SUM(i.order_price) / NULLIF(COUNT(i.order_id), 0), 2) AS avg_basket_brl,
        ROUND(SUM(i.order_items)::numeric / NULLIF(COUNT(i.order_id), 0), 2) AS avg_items_per_order
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    JOIN dw.dim_date d ON d.date_key = o.purchase_date_key
    LEFT JOIN items_by_order i ON i.order_id = o.order_id
    WHERE s.is_delivered = TRUE
      AND d.full_date >= DATE '2017-01-01'
      AND d.full_date < DATE '2018-09-01'
    GROUP BY d.year, d.month
)
SELECT
    year_month,
    first_order_date,
    last_order_date,
    active_days,
    order_count,
    unique_customers,
    items_sold,
    revenue_brl,
    freight_brl,
    revenue_brl + freight_brl AS gross_value_brl,
    avg_basket_brl,
    avg_items_per_order,
    LAG(revenue_brl) OVER (ORDER BY year, month) AS prev_month_revenue_brl,
    ROUND(
        100.0 * (revenue_brl - LAG(revenue_brl) OVER (ORDER BY year, month))
        / NULLIF(LAG(revenue_brl) OVER (ORDER BY year, month), 0),
        2
    ) AS mom_growth_pct,
    SUM(revenue_brl) OVER (ORDER BY year, month) AS cumulative_revenue_brl
FROM monthly
ORDER BY year, month;


-- Q1.2 : Quarterly revenue summary with full-quarter YoY growth
WITH items_by_order AS (
    SELECT
        oi.order_id,
        SUM(oi.price) AS order_price,
        SUM(oi.freight_value) AS order_freight
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
),
quarterly AS (
    SELECT
        d.year,
        d.quarter,
        COUNT(DISTINCT d.month) AS active_months,
        COUNT(*) AS order_count,
        COALESCE(SUM(i.order_price), 0) AS revenue_brl,
        COALESCE(SUM(i.order_freight), 0) AS freight_brl,
        ROUND(SUM(i.order_price) / NULLIF(COUNT(i.order_id), 0), 2) AS avg_basket_brl
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    JOIN dw.dim_date d ON d.date_key = o.purchase_date_key
    LEFT JOIN items_by_order i ON i.order_id = o.order_id
    WHERE s.is_delivered = TRUE
    GROUP BY d.year, d.quarter
)
SELECT
    cur.year || '-Q' || cur.quarter AS year_quarter,
    cur.active_months,
    cur.order_count,
    cur.revenue_brl,
    cur.freight_brl,
    cur.avg_basket_brl,
    prev.revenue_brl AS same_quarter_prev_year_brl,
    CASE
        WHEN cur.active_months = 3 AND prev.active_months = 3
        THEN ROUND(100.0 * (cur.revenue_brl - prev.revenue_brl) / NULLIF(prev.revenue_brl, 0), 2)
    END AS yoy_growth_pct
FROM quarterly cur
LEFT JOIN quarterly prev
    ON prev.year = cur.year - 1
   AND prev.quarter = cur.quarter
ORDER BY cur.year, cur.quarter;


-- Q1.3 : Top 15 product categories by delivered revenue (plus 'unknown' explicitly)
WITH category_sales AS (
    SELECT
        COALESCE(p.category_en, 'unknown') AS category_en,
        COUNT(DISTINCT oi.order_id) AS order_count,
        SUM(oi.item_count) AS items_sold,
        SUM(oi.price) AS revenue_brl,
        SUM(oi.freight_value) AS freight_brl,
        ROUND(SUM(oi.price) / NULLIF(SUM(oi.item_count), 0), 2) AS avg_item_price_brl,
        ROUND(100.0 * SUM(oi.freight_value) / NULLIF(SUM(oi.price), 0), 2) AS freight_to_price_pct
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
    JOIN dw.dim_product p ON p.product_key = oi.product_key
    WHERE s.is_delivered = TRUE
    GROUP BY COALESCE(p.category_en, 'unknown')
),
ranked AS (
    SELECT
        category_en,
        order_count,
        items_sold,
        revenue_brl,
        freight_brl,
        avg_item_price_brl,
        freight_to_price_pct,
        ROUND(100.0 * revenue_brl / NULLIF(SUM(revenue_brl) OVER (), 0), 2) AS revenue_share_pct,
        ROUND(
            100.0 * SUM(revenue_brl) OVER (ORDER BY revenue_brl DESC, category_en ASC)
            / NULLIF(SUM(revenue_brl) OVER (), 0),
            2
        ) AS cumulative_share_pct,
        RANK() OVER (ORDER BY revenue_brl DESC) AS revenue_rank,
        COUNT(*) OVER () AS total_categories
    FROM category_sales
)
SELECT
    revenue_rank,
    total_categories,
    category_en,
    order_count,
    items_sold,
    revenue_brl,
    revenue_share_pct,
    cumulative_share_pct,
    freight_brl,
    freight_to_price_pct,
    avg_item_price_brl
FROM ranked
WHERE revenue_rank <= 15
   OR category_en = 'unknown'
ORDER BY revenue_rank, category_en;


-- Q1.4a : Delivered sales by customer region (order-time dim_location)
WITH items_by_order AS (
    SELECT
        oi.order_id,
        SUM(oi.price) AS order_price,
        SUM(oi.freight_value) AS order_freight,
        SUM(oi.item_count) AS order_items
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
),
region_sales AS (
    SELECT
        l.region,
        COUNT(*) AS order_count,
        COUNT(DISTINCT o.customer_key) AS unique_customers,
        COALESCE(SUM(i.order_items), 0) AS items_sold,
        COALESCE(SUM(i.order_price), 0) AS revenue_brl,
        COALESCE(SUM(i.order_freight), 0) AS freight_brl,
        ROUND(SUM(i.order_price) / NULLIF(COUNT(i.order_id), 0), 2) AS avg_basket_brl,
        ROUND(SUM(i.order_freight) / NULLIF(COUNT(i.order_id), 0), 2) AS avg_freight_per_order_brl,
        ROUND(100.0 * SUM(i.order_freight) / NULLIF(SUM(i.order_price), 0), 2) AS freight_to_price_pct
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    JOIN dw.dim_location l ON l.location_key = o.location_key
    LEFT JOIN items_by_order i ON i.order_id = o.order_id
    WHERE s.is_delivered = TRUE
    GROUP BY l.region
)
SELECT
    region,
    order_count,
    ROUND(100.0 * order_count / NULLIF(SUM(order_count) OVER (), 0), 2) AS order_share_pct,
    unique_customers,
    items_sold,
    revenue_brl,
    ROUND(100.0 * revenue_brl / NULLIF(SUM(revenue_brl) OVER (), 0), 2) AS revenue_share_pct,
    avg_basket_brl,
    freight_brl,
    avg_freight_per_order_brl,
    freight_to_price_pct
FROM region_sales
ORDER BY revenue_brl DESC;


-- Q1.4b : Delivered sales by customer state (all 27 Brazilian states)
WITH items_by_order AS (
    SELECT
        oi.order_id,
        SUM(oi.price) AS order_price,
        SUM(oi.freight_value) AS order_freight,
        SUM(oi.item_count) AS order_items
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
),
state_sales AS (
    SELECT
        l.state,
        l.region,
        COUNT(*) AS order_count,
        COUNT(DISTINCT o.customer_key) AS unique_customers,
        COALESCE(SUM(i.order_items), 0) AS items_sold,
        COALESCE(SUM(i.order_price), 0) AS revenue_brl,
        COALESCE(SUM(i.order_freight), 0) AS freight_brl,
        ROUND(SUM(i.order_price) / NULLIF(COUNT(i.order_id), 0), 2) AS avg_basket_brl,
        ROUND(100.0 * SUM(i.order_freight) / NULLIF(SUM(i.order_price), 0), 2) AS freight_to_price_pct
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    JOIN dw.dim_location l ON l.location_key = o.location_key
    LEFT JOIN items_by_order i ON i.order_id = o.order_id
    WHERE s.is_delivered = TRUE
    GROUP BY l.state, l.region
)
SELECT
    state,
    region,
    order_count,
    unique_customers,
    items_sold,
    revenue_brl,
    ROUND(100.0 * revenue_brl / NULLIF(SUM(revenue_brl) OVER (), 0), 2) AS revenue_share_pct,
    ROUND(
        100.0 * SUM(revenue_brl) OVER (ORDER BY revenue_brl DESC, state ASC)
        / NULLIF(SUM(revenue_brl) OVER (), 0),
        2
    ) AS cumulative_share_pct,
    avg_basket_brl,
    freight_brl,
    freight_to_price_pct
FROM state_sales
ORDER BY revenue_brl DESC, state ASC;


-- Q1.5a : Payment mix on delivered orders (separate fact table, no item join)
WITH pay_agg AS (
    SELECT
        p.payment_type,
        COUNT(*) AS payment_rows,
        COUNT(DISTINCT p.order_id) AS order_count,
        SUM(p.payment_value) AS payment_total_brl,
        ROUND(AVG(p.payment_value), 2) AS avg_payment_value_brl,
        ROUND(AVG(p.installments), 2) AS avg_installments,
        MAX(p.installments) AS max_installments,
        COUNT(*) FILTER (WHERE p.installments IS NULL) AS null_installment_rows,
        COUNT(*) FILTER (WHERE p.payment_value <= 0) AS non_positive_value_rows
    FROM dw.fact_payments p
    JOIN dw.fact_orders o ON o.order_id = p.order_id
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    WHERE s.is_delivered = TRUE
    GROUP BY p.payment_type
)
SELECT
    payment_type,
    payment_rows,
    order_count,
    payment_total_brl,
    ROUND(100.0 * payment_total_brl / NULLIF(SUM(payment_total_brl) OVER (), 0), 2) AS payment_share_pct,
    avg_payment_value_brl,
    avg_installments,
    max_installments,
    null_installment_rows,
    non_positive_value_rows
FROM pay_agg
ORDER BY payment_total_brl DESC;


-- Q1.5b : Credit card installment buckets (delivered orders)
WITH cc_buckets AS (
    SELECT
        CASE
            WHEN p.installments IS NULL THEN 7
            WHEN p.installments = 1 THEN 1
            WHEN p.installments BETWEEN 2 AND 3 THEN 2
            WHEN p.installments BETWEEN 4 AND 6 THEN 3
            WHEN p.installments BETWEEN 7 AND 10 THEN 4
            WHEN p.installments BETWEEN 11 AND 12 THEN 5
            ELSE 6
        END AS sort_order,
        CASE
            WHEN p.installments IS NULL THEN 'Unknown (NULL)'
            WHEN p.installments = 1 THEN '1x'
            WHEN p.installments BETWEEN 2 AND 3 THEN '2-3x'
            WHEN p.installments BETWEEN 4 AND 6 THEN '4-6x'
            WHEN p.installments BETWEEN 7 AND 10 THEN '7-10x'
            WHEN p.installments BETWEEN 11 AND 12 THEN '11-12x'
            ELSE '13x+'
        END AS installment_bucket,
        COUNT(*) AS payment_rows,
        SUM(p.payment_value) AS payment_total_brl,
        ROUND(AVG(p.payment_value), 2) AS avg_payment_value_brl
    FROM dw.fact_payments p
    JOIN dw.fact_orders o ON o.order_id = p.order_id
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    WHERE s.is_delivered = TRUE
      AND p.payment_type = 'credit_card'
    GROUP BY 1, 2
)
SELECT
    installment_bucket,
    payment_rows,
    ROUND(100.0 * payment_rows / NULLIF(SUM(payment_rows) OVER (), 0), 2) AS tx_share_pct,
    payment_total_brl,
    ROUND(100.0 * payment_total_brl / NULLIF(SUM(payment_total_brl) OVER (), 0), 2) AS value_share_pct,
    avg_payment_value_brl
FROM cc_buckets
ORDER BY sort_order;


-- Q1.6 : Customer retention (one-time vs. repeat buyers via dim_customer / customer_unique_id)
WITH items_by_order AS (
    SELECT
        oi.order_id,
        SUM(oi.price) AS order_price
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
),
customer_stats AS (
    SELECT
        o.customer_key,
        COUNT(*) AS total_orders,
        COUNT(i.order_id) AS orders_with_items,
        COALESCE(SUM(i.order_price), 0) AS customer_revenue_brl
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    LEFT JOIN items_by_order i ON i.order_id = o.order_id
    WHERE s.is_delivered = TRUE
    GROUP BY o.customer_key
),
segmented AS (
    SELECT
        CASE
            WHEN total_orders = 1 THEN 1
            WHEN total_orders = 2 THEN 2
            ELSE 3
        END AS sort_order,
        CASE
            WHEN total_orders = 1 THEN '1 order (one-time)'
            WHEN total_orders = 2 THEN '2 orders (repeat)'
            ELSE '3+ orders (loyal)'
        END AS customer_segment,
        COUNT(*) AS customer_count,
        SUM(total_orders) AS order_count,
        SUM(orders_with_items) AS orders_with_items,
        SUM(customer_revenue_brl) AS revenue_brl
    FROM customer_stats
    GROUP BY 1, 2
)
SELECT
    customer_segment,
    customer_count,
    ROUND(100.0 * customer_count / NULLIF(SUM(customer_count) OVER (), 0), 2) AS customer_share_pct,
    order_count,
    ROUND(100.0 * order_count / NULLIF(SUM(order_count) OVER (), 0), 2) AS order_share_pct,
    revenue_brl,
    ROUND(100.0 * revenue_brl / NULLIF(SUM(revenue_brl) OVER (), 0), 2) AS revenue_share_pct,
    ROUND(revenue_brl / NULLIF(customer_count, 0), 2) AS avg_revenue_per_customer_brl,
    ROUND(revenue_brl / NULLIF(orders_with_items, 0), 2) AS avg_basket_brl
FROM segmented
ORDER BY sort_order;


-- Q1.7a : Day-of-week purchasing pattern (ISO day: 1 = Monday ... 7 = Sunday)
WITH items_by_order AS (
    SELECT
        oi.order_id,
        SUM(oi.price) AS order_price
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
),
dow AS (
    SELECT
        d.day_of_week,
        CASE d.day_of_week
            WHEN 1 THEN 'Monday'
            WHEN 2 THEN 'Tuesday'
            WHEN 3 THEN 'Wednesday'
            WHEN 4 THEN 'Thursday'
            WHEN 5 THEN 'Friday'
            WHEN 6 THEN 'Saturday'
            WHEN 7 THEN 'Sunday'
        END AS day_name,
        d.is_weekend,
        COUNT(*) AS order_count,
        COALESCE(SUM(i.order_price), 0) AS revenue_brl,
        ROUND(SUM(i.order_price) / NULLIF(COUNT(i.order_id), 0), 2) AS avg_basket_brl
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    JOIN dw.dim_date d ON d.date_key = o.purchase_date_key
    LEFT JOIN items_by_order i ON i.order_id = o.order_id
    WHERE s.is_delivered = TRUE
    GROUP BY d.day_of_week, d.is_weekend
)
SELECT
    day_of_week,
    day_name,
    is_weekend,
    order_count,
    ROUND(100.0 * order_count / NULLIF(SUM(order_count) OVER (), 0), 2) AS order_share_pct,
    revenue_brl,
    ROUND(100.0 * revenue_brl / NULLIF(SUM(revenue_brl) OVER (), 0), 2) AS revenue_share_pct,
    avg_basket_brl
FROM dow
ORDER BY day_of_week;


-- Q1.7b : Weekday vs. weekend rollup (exact ratio-of-sums basket)
WITH items_by_order AS (
    SELECT
        oi.order_id,
        SUM(oi.price) AS order_price
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
),
wk AS (
    SELECT
        CASE WHEN d.is_weekend THEN 'Weekend' ELSE 'Weekday' END AS day_type,
        d.is_weekend,
        COUNT(*) AS order_count,
        COALESCE(SUM(i.order_price), 0) AS revenue_brl,
        ROUND(SUM(i.order_price) / NULLIF(COUNT(i.order_id), 0), 2) AS avg_basket_brl
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    JOIN dw.dim_date d ON d.date_key = o.purchase_date_key
    LEFT JOIN items_by_order i ON i.order_id = o.order_id
    WHERE s.is_delivered = TRUE
    GROUP BY 1, 2
)
SELECT
    day_type,
    order_count,
    ROUND(100.0 * order_count / NULLIF(SUM(order_count) OVER (), 0), 2) AS order_share_pct,
    revenue_brl,
    ROUND(100.0 * revenue_brl / NULLIF(SUM(revenue_brl) OVER (), 0), 2) AS revenue_share_pct,
    avg_basket_brl
FROM wk
ORDER BY is_weekend;


-- =============================================================================
-- SECTION 2 : DELIVERY (Order Grain, Valid Delivered Orders)
-- =============================================================================

-- Q2.1a : Overall delivery KPI summary and distribution percentiles
SELECT
    COUNT(*) AS delivered_orders_total,
    COUNT(o.delivery_days) AS valid_delivery_orders,
    COUNT(*) - COUNT(o.delivery_days) AS excluded_missing_or_inconsistent,
    ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS median_delivery_days,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS p90_delivery_days,
    ROUND((PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS p95_delivery_days,
    MIN(o.delivery_days) AS min_delivery_days,
    MAX(o.delivery_days) AS max_delivery_days,
    ROUND(AVG(o.delay_days), 2) AS avg_delay_days,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY o.delay_days))::numeric, 1) AS median_delay_days,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY o.delay_days))::numeric, 1) AS p90_delay_days,
    COALESCE(SUM(o.is_late), 0) AS late_orders,
    COUNT(o.is_late) - COALESCE(SUM(o.is_late), 0) AS on_time_or_early_orders,
    ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
    ROUND(100.0 * (COUNT(o.is_late) - SUM(o.is_late)) / NULLIF(COUNT(o.is_late), 0), 2) AS on_time_rate_pct,
    ROUND(AVG(o.delay_days) FILTER (WHERE o.is_late = 1), 2) AS avg_days_late_when_late,
    ROUND(AVG(o.delay_days) FILTER (WHERE o.is_late = 0), 2) AS avg_days_early_when_on_time
FROM dw.fact_orders o
JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
WHERE s.is_delivered = TRUE;


-- Q2.1b : Operational delay-bucket distribution (valid delivered orders)
WITH delay_buckets AS (
    SELECT
        CASE
            WHEN o.delay_days < -7 THEN 1
            WHEN o.delay_days BETWEEN -7 AND -1 THEN 2
            WHEN o.delay_days = 0 THEN 3
            WHEN o.delay_days BETWEEN 1 AND 3 THEN 4
            WHEN o.delay_days BETWEEN 4 AND 7 THEN 5
            WHEN o.delay_days BETWEEN 8 AND 14 THEN 6
            ELSE 7
        END AS sort_order,
        CASE
            WHEN o.delay_days < -7 THEN '> 7 days early'
            WHEN o.delay_days BETWEEN -7 AND -1 THEN '1-7 days early'
            WHEN o.delay_days = 0 THEN 'On time (0 days)'
            WHEN o.delay_days BETWEEN 1 AND 3 THEN '1-3 days late'
            WHEN o.delay_days BETWEEN 4 AND 7 THEN '4-7 days late'
            WHEN o.delay_days BETWEEN 8 AND 14 THEN '8-14 days late'
            ELSE '15+ days late'
        END AS delay_bucket,
        COUNT(*) AS valid_delivery_orders,
        ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
        ROUND(AVG(o.delay_days), 2) AS avg_delay_days
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    WHERE s.is_delivered = TRUE
      AND o.delay_days IS NOT NULL
    GROUP BY 1, 2
)
SELECT
    delay_bucket,
    valid_delivery_orders,
    ROUND(100.0 * valid_delivery_orders / NULLIF(SUM(valid_delivery_orders) OVER (), 0), 2) AS order_share_pct,
    ROUND(
        100.0 * SUM(valid_delivery_orders) OVER (ORDER BY sort_order)
        / NULLIF(SUM(valid_delivery_orders) OVER (), 0),
        2
    ) AS cumulative_share_pct,
    avg_delivery_days,
    avg_delay_days
FROM delay_buckets
ORDER BY sort_order;


-- Q2.2 : Monthly delivery performance trend (by purchase month, complete months)
SELECT
    to_char(MIN(d.full_date), 'YYYY-MM') AS year_month,
    COUNT(o.delivery_days) AS valid_delivery_orders,
    ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS median_delivery_days,
    ROUND(AVG(o.delay_days), 2) AS avg_delay_days,
    COALESCE(SUM(o.is_late), 0) AS late_orders,
    ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct
FROM dw.fact_orders o
JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
JOIN dw.dim_date d ON d.date_key = o.purchase_date_key
WHERE s.is_delivered = TRUE
  AND o.delivery_days IS NOT NULL
  AND d.full_date >= DATE '2017-01-01'
  AND d.full_date < DATE '2018-09-01'
GROUP BY d.year, d.month
ORDER BY d.year, d.month;


-- Q2.3a : Delivery performance by customer region
WITH items_by_order AS (
    SELECT
        oi.order_id,
        SUM(oi.freight_value) AS order_freight
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
)
SELECT
    l.region,
    COUNT(o.delivery_days) AS valid_delivery_orders,
    ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS median_delivery_days,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS p90_delivery_days,
    ROUND(AVG(o.delay_days), 2) AS avg_delay_days,
    COALESCE(SUM(o.is_late), 0) AS late_orders,
    ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
    ROUND(AVG(i.order_freight), 2) AS avg_freight_per_order_brl
FROM dw.fact_orders o
JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
JOIN dw.dim_location l ON l.location_key = o.location_key
LEFT JOIN items_by_order i ON i.order_id = o.order_id
WHERE s.is_delivered = TRUE
  AND o.delivery_days IS NOT NULL
GROUP BY l.region
ORDER BY late_rate_pct DESC, avg_delivery_days DESC;


-- Q2.3b : Delivery performance by customer state (all 27 states; >=100-order states ranked first)
WITH items_by_order AS (
    SELECT
        oi.order_id,
        SUM(oi.freight_value) AS order_freight
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
),
state_deliv AS (
    SELECT
        l.state,
        l.region,
        COUNT(o.delivery_days) AS valid_delivery_orders,
        (COUNT(o.delivery_days) >= 100) AS sample_100_plus,
        ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
        ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS median_delivery_days,
        ROUND(AVG(o.delay_days), 2) AS avg_delay_days,
        COALESCE(SUM(o.is_late), 0) AS late_orders,
        ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
        ROUND(AVG(i.order_freight), 2) AS avg_freight_per_order_brl
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    JOIN dw.dim_location l ON l.location_key = o.location_key
    LEFT JOIN items_by_order i ON i.order_id = o.order_id
    WHERE s.is_delivered = TRUE
      AND o.delivery_days IS NOT NULL
    GROUP BY l.state, l.region
)
SELECT
    state,
    region,
    sample_100_plus,
    valid_delivery_orders,
    avg_delivery_days,
    median_delivery_days,
    avg_delay_days,
    late_orders,
    late_rate_pct,
    avg_freight_per_order_brl
FROM state_deliv
ORDER BY sample_100_plus DESC, late_rate_pct DESC, valid_delivery_orders DESC;


-- Q2.4a : Same-state vs. cross-state vs. mixed orders (order grain)
WITH order_route AS (
    SELECT
        oi.order_id,
        CASE
            WHEN BOOL_AND(lc.state = ls.state) THEN 'Same-state only'
            WHEN NOT BOOL_OR(lc.state = ls.state) THEN 'Cross-state only'
            ELSE 'Mixed (same & cross-state)'
        END AS shipping_route,
        SUM(oi.freight_value) AS order_freight
    FROM dw.fact_order_items oi
    JOIN dw.dim_location lc ON lc.location_key = oi.location_key
    JOIN dw.dim_location ls ON ls.location_key = oi.seller_location_key
    GROUP BY oi.order_id
),
agg AS (
    SELECT
        r.shipping_route,
        COUNT(*) AS valid_delivery_orders,
        ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
        ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS median_delivery_days,
        ROUND(AVG(o.delay_days), 2) AS avg_delay_days,
        COALESCE(SUM(o.is_late), 0) AS late_orders,
        ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
        ROUND(AVG(r.order_freight), 2) AS avg_freight_per_order_brl,
        ROUND(AVG(o.latest_review_score), 2) AS avg_review_score
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    JOIN order_route r ON r.order_id = o.order_id
    WHERE s.is_delivered = TRUE
      AND o.delivery_days IS NOT NULL
    GROUP BY r.shipping_route
)
SELECT
    shipping_route,
    valid_delivery_orders,
    ROUND(100.0 * valid_delivery_orders / NULLIF(SUM(valid_delivery_orders) OVER (), 0), 2) AS order_share_pct,
    avg_delivery_days,
    median_delivery_days,
    avg_delay_days,
    late_orders,
    late_rate_pct,
    avg_freight_per_order_brl,
    avg_review_score
FROM agg
ORDER BY late_rate_pct DESC;


-- Q2.4b : Top 15 seller_state -> customer_state corridors by late order volume (min 100 orders)
WITH order_corridors AS (
    SELECT DISTINCT
        oi.order_id,
        ls.state AS seller_state,
        lc.state AS customer_state
    FROM dw.fact_order_items oi
    JOIN dw.dim_location ls ON ls.location_key = oi.seller_location_key
    JOIN dw.dim_location lc ON lc.location_key = oi.location_key
)
SELECT
    c.seller_state,
    c.customer_state,
    c.seller_state || ' -> ' || c.customer_state AS corridor,
    COUNT(*) AS valid_delivery_orders,
    ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
    ROUND(AVG(o.delay_days), 2) AS avg_delay_days,
    COALESCE(SUM(o.is_late), 0) AS late_orders,
    ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct
FROM order_corridors c
JOIN dw.fact_orders o ON o.order_id = c.order_id
JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
WHERE s.is_delivered = TRUE
  AND o.delivery_days IS NOT NULL
GROUP BY c.seller_state, c.customer_state
HAVING COUNT(*) >= 100
ORDER BY late_orders DESC, late_rate_pct DESC
LIMIT 15;


-- Q2.5 : Top 15 highest-late-rate product categories (deduplicated order-category grain, min 100 orders)
WITH order_categories AS (
    SELECT
        oi.order_id,
        COALESCE(p.category_en, 'unknown') AS category_en,
        AVG(p.weight_g) AS order_cat_avg_weight_g
    FROM dw.fact_order_items oi
    JOIN dw.dim_product p ON p.product_key = oi.product_key
    GROUP BY oi.order_id, COALESCE(p.category_en, 'unknown')
)
SELECT
    oc.category_en,
    COUNT(*) AS valid_delivery_orders,
    ROUND(AVG(oc.order_cat_avg_weight_g), 0) AS avg_product_weight_g,
    ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS median_delivery_days,
    ROUND(AVG(o.delay_days), 2) AS avg_delay_days,
    COALESCE(SUM(o.is_late), 0) AS late_orders,
    ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
    ROUND(AVG(o.latest_review_score), 2) AS avg_review_score
FROM order_categories oc
JOIN dw.fact_orders o ON o.order_id = oc.order_id
JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
WHERE s.is_delivered = TRUE
  AND o.delivery_days IS NOT NULL
GROUP BY oc.category_en
HAVING COUNT(*) >= 100
ORDER BY late_rate_pct DESC, avg_delivery_days DESC
LIMIT 15;


-- Q2.6 : Delivery and freight performance by total order weight class
-- Orders with any missing/invalid item weight are grouped into 'Unknown' rather than understated.
WITH order_weight AS (
    SELECT
        oi.order_id,
        CASE
            WHEN COUNT(*) = COUNT(p.weight_g) THEN SUM(p.weight_g)
            ELSE NULL
        END AS total_weight_g,
        SUM(oi.freight_value) AS order_freight
    FROM dw.fact_order_items oi
    JOIN dw.dim_product p ON p.product_key = oi.product_key
    GROUP BY oi.order_id
),
bucketed AS (
    SELECT
        CASE
            WHEN w.total_weight_g IS NULL THEN 6
            WHEN w.total_weight_g <= 500 THEN 1
            WHEN w.total_weight_g <= 2000 THEN 2
            WHEN w.total_weight_g <= 5000 THEN 3
            WHEN w.total_weight_g <= 10000 THEN 4
            ELSE 5
        END AS sort_order,
        CASE
            WHEN w.total_weight_g IS NULL THEN 'Unknown (missing weight)'
            WHEN w.total_weight_g <= 500 THEN 'Light (<= 500 g)'
            WHEN w.total_weight_g <= 2000 THEN 'Small (501 g - 2 kg)'
            WHEN w.total_weight_g <= 5000 THEN 'Medium (2 - 5 kg)'
            WHEN w.total_weight_g <= 10000 THEN 'Heavy (5 - 10 kg)'
            ELSE 'Very heavy (> 10 kg)'
        END AS weight_class,
        COUNT(*) AS valid_delivery_orders,
        ROUND(AVG(w.order_freight), 2) AS avg_freight_per_order_brl,
        ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
        ROUND(AVG(o.delay_days), 2) AS avg_delay_days,
        COALESCE(SUM(o.is_late), 0) AS late_orders,
        ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    JOIN order_weight w ON w.order_id = o.order_id
    WHERE s.is_delivered = TRUE
      AND o.delivery_days IS NOT NULL
    GROUP BY 1, 2
)
SELECT
    weight_class,
    valid_delivery_orders,
    ROUND(100.0 * valid_delivery_orders / NULLIF(SUM(valid_delivery_orders) OVER (), 0), 2) AS order_share_pct,
    avg_freight_per_order_brl,
    avg_delivery_days,
    avg_delay_days,
    late_orders,
    late_rate_pct
FROM bucketed
ORDER BY sort_order;


-- =============================================================================
-- SECTION 3 : CUSTOMER SATISFACTION (Order Grain, Latest Review per Order)
-- =============================================================================

-- Q3.1a : Overall review score distribution and coverage (all orders)
WITH scores AS (
    SELECT
        COALESCE(o.latest_review_score, 0) AS sort_order,
        COALESCE(o.latest_review_score::text, 'No review') AS review_score,
        COUNT(*) AS order_count,
        COUNT(*) FILTER (WHERE s.is_delivered) AS delivered_count,
        COUNT(*) FILTER (WHERE s.is_canceled) AS canceled_count,
        COUNT(*) FILTER (WHERE s.order_status = 'unavailable') AS unavailable_count,
        COUNT(*) FILTER (WHERE NOT s.is_delivered AND NOT s.is_canceled
                           AND s.order_status <> 'unavailable') AS other_status_count
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    GROUP BY 1, 2
)
SELECT
    review_score,
    order_count,
    ROUND(100.0 * order_count / NULLIF(SUM(order_count) OVER (), 0), 2) AS pct_of_all_orders,
    CASE
        WHEN sort_order > 0 THEN ROUND(
            100.0 * order_count
            / NULLIF(SUM(CASE WHEN sort_order > 0 THEN order_count ELSE 0 END) OVER (), 0),
            2
        )
        ELSE NULL
    END AS pct_of_reviewed_orders,
    delivered_count,
    canceled_count,
    unavailable_count,
    other_status_count
FROM scores
ORDER BY sort_order;


-- Q3.1b : Review coverage and satisfaction by order status
SELECT
    s.order_status,
    COUNT(*) AS total_orders,
    COUNT(o.latest_review_score) AS reviewed_orders,
    ROUND(100.0 * COUNT(o.latest_review_score) / NULLIF(COUNT(*), 0), 2) AS review_coverage_pct,
    ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
    COUNT(*) FILTER (WHERE o.latest_review_score <= 2) AS unhappy_orders_1_2,
    ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2)
          / NULLIF(COUNT(o.latest_review_score), 0), 2) AS unhappy_rate_pct,
    ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score = 5)
          / NULLIF(COUNT(o.latest_review_score), 0), 2) AS score_5_pct
FROM dw.fact_orders o
JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
GROUP BY s.order_status
ORDER BY total_orders DESC, s.order_status ASC;


-- Q3.2a : Satisfaction impact of late delivery (On time / early vs. Late)
WITH base AS (
    SELECT
        CASE WHEN o.is_late = 1 THEN 'Late' ELSE 'On time or early' END AS delivery_status,
        o.is_late,
        COUNT(*) AS reviewed_orders,
        ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
        COUNT(*) FILTER (WHERE o.latest_review_score <= 2) AS unhappy_orders_1_2,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2) / NULLIF(COUNT(*), 0), 2) AS unhappy_rate_pct,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score = 1) / NULLIF(COUNT(*), 0), 2) AS score_1_pct,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score = 5) / NULLIF(COUNT(*), 0), 2) AS score_5_pct,
        ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
        ROUND(AVG(o.delay_days), 2) AS avg_delay_days
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    WHERE s.is_delivered = TRUE
      AND o.latest_review_score IS NOT NULL
      AND o.is_late IS NOT NULL
    GROUP BY 1, 2
)
SELECT
    delivery_status,
    reviewed_orders,
    ROUND(100.0 * reviewed_orders / NULLIF(SUM(reviewed_orders) OVER (), 0), 2) AS order_share_pct,
    avg_review_score,
    unhappy_orders_1_2,
    unhappy_rate_pct,
    ROUND(100.0 * unhappy_orders_1_2 / NULLIF(SUM(unhappy_orders_1_2) OVER (), 0), 2) AS share_of_all_unhappy_pct,
    score_1_pct,
    score_5_pct,
    avg_delivery_days,
    avg_delay_days
FROM base
ORDER BY is_late;


-- Q3.2b : Dose-response relationship between delivery delay bucket and review score
WITH buckets AS (
    SELECT
        CASE
            WHEN o.delay_days < -7 THEN 1
            WHEN o.delay_days BETWEEN -7 AND -1 THEN 2
            WHEN o.delay_days = 0 THEN 3
            WHEN o.delay_days BETWEEN 1 AND 3 THEN 4
            WHEN o.delay_days BETWEEN 4 AND 7 THEN 5
            WHEN o.delay_days BETWEEN 8 AND 14 THEN 6
            ELSE 7
        END AS sort_order,
        CASE
            WHEN o.delay_days < -7 THEN '> 7 days early'
            WHEN o.delay_days BETWEEN -7 AND -1 THEN '1-7 days early'
            WHEN o.delay_days = 0 THEN 'On time (0 days)'
            WHEN o.delay_days BETWEEN 1 AND 3 THEN '1-3 days late'
            WHEN o.delay_days BETWEEN 4 AND 7 THEN '4-7 days late'
            WHEN o.delay_days BETWEEN 8 AND 14 THEN '8-14 days late'
            ELSE '15+ days late'
        END AS delay_bucket,
        COUNT(*) AS reviewed_orders,
        ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
        COUNT(*) FILTER (WHERE o.latest_review_score <= 2) AS unhappy_orders_1_2,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2) / NULLIF(COUNT(*), 0), 2) AS unhappy_rate_pct,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score = 1) / NULLIF(COUNT(*), 0), 2) AS score_1_pct,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score = 5) / NULLIF(COUNT(*), 0), 2) AS score_5_pct
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    WHERE s.is_delivered = TRUE
      AND o.latest_review_score IS NOT NULL
      AND o.delay_days IS NOT NULL
    GROUP BY 1, 2
)
SELECT
    delay_bucket,
    reviewed_orders,
    ROUND(100.0 * reviewed_orders / NULLIF(SUM(reviewed_orders) OVER (), 0), 2) AS order_share_pct,
    avg_review_score,
    unhappy_orders_1_2,
    unhappy_rate_pct,
    score_1_pct,
    score_5_pct
FROM buckets
ORDER BY sort_order;


-- Q3.3 : Monthly satisfaction trend vs. late rate (delivered orders, complete months)
SELECT
    to_char(MIN(d.full_date), 'YYYY-MM') AS year_month,
    COUNT(*) AS delivered_orders,
    COUNT(o.latest_review_score) AS reviewed_orders,
    ROUND(100.0 * COUNT(o.latest_review_score) / NULLIF(COUNT(*), 0), 2) AS review_coverage_pct,
    ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
    ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2)
          / NULLIF(COUNT(o.latest_review_score), 0), 2) AS unhappy_rate_pct,
    ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score = 1)
          / NULLIF(COUNT(o.latest_review_score), 0), 2) AS score_1_pct,
    ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score = 5)
          / NULLIF(COUNT(o.latest_review_score), 0), 2) AS score_5_pct,
    ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct
FROM dw.fact_orders o
JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
JOIN dw.dim_date d ON d.date_key = o.purchase_date_key
WHERE s.is_delivered = TRUE
  AND d.full_date >= DATE '2017-01-01'
  AND d.full_date < DATE '2018-09-01'
GROUP BY d.year, d.month
ORDER BY d.year, d.month;


-- Q3.4a : Customer satisfaction by region (delivered reviewed orders)
SELECT
    l.region,
    COUNT(*) AS reviewed_orders,
    ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
    COUNT(*) FILTER (WHERE o.latest_review_score <= 2) AS unhappy_orders_1_2,
    ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2) / NULLIF(COUNT(*), 0), 2) AS unhappy_rate_pct,
    ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score = 1) / NULLIF(COUNT(*), 0), 2) AS score_1_pct,
    ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score = 5) / NULLIF(COUNT(*), 0), 2) AS score_5_pct,
    ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
    ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days
FROM dw.fact_orders o
JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
JOIN dw.dim_location l ON l.location_key = o.location_key
WHERE s.is_delivered = TRUE
  AND o.latest_review_score IS NOT NULL
GROUP BY l.region
ORDER BY avg_review_score ASC, unhappy_rate_pct DESC;


-- Q3.4b : Customer satisfaction by state (all 27 states; >=100-order states ranked first)
WITH state_sat AS (
    SELECT
        l.state,
        l.region,
        COUNT(*) AS reviewed_orders,
        (COUNT(*) >= 100) AS sample_100_plus,
        ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
        COUNT(*) FILTER (WHERE o.latest_review_score <= 2) AS unhappy_orders_1_2,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2) / NULLIF(COUNT(*), 0), 2) AS unhappy_rate_pct,
        ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
        ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    JOIN dw.dim_location l ON l.location_key = o.location_key
    WHERE s.is_delivered = TRUE
      AND o.latest_review_score IS NOT NULL
    GROUP BY l.state, l.region
)
SELECT
    state,
    region,
    sample_100_plus,
    reviewed_orders,
    avg_review_score,
    unhappy_orders_1_2,
    unhappy_rate_pct,
    late_rate_pct,
    avg_delivery_days
FROM state_sat
ORDER BY sample_100_plus DESC, avg_review_score ASC, reviewed_orders DESC;


-- Q3.5 : Lowest 10 and highest 10 product categories by satisfaction (min 100 reviewed orders)
WITH order_categories AS (
    SELECT DISTINCT
        oi.order_id,
        COALESCE(p.category_en, 'unknown') AS category_en
    FROM dw.fact_order_items oi
    JOIN dw.dim_product p ON p.product_key = oi.product_key
),
cat_sat AS (
    SELECT
        oc.category_en,
        COUNT(*) AS reviewed_orders,
        ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2) / NULLIF(COUNT(*), 0), 2) AS unhappy_rate_pct,
        ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
        ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days
    FROM order_categories oc
    JOIN dw.fact_orders o ON o.order_id = oc.order_id
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    WHERE s.is_delivered = TRUE
      AND o.latest_review_score IS NOT NULL
    GROUP BY oc.category_en
    HAVING COUNT(*) >= 100
),
ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (ORDER BY avg_review_score ASC, unhappy_rate_pct DESC, category_en ASC) AS worst_rank,
        ROW_NUMBER() OVER (ORDER BY avg_review_score DESC, unhappy_rate_pct ASC, category_en ASC) AS best_rank
    FROM cat_sat
)
SELECT
    CASE WHEN worst_rank <= 10 THEN 'Lowest 10' ELSE 'Highest 10' END AS group_label,
    CASE WHEN worst_rank <= 10 THEN worst_rank ELSE best_rank END AS group_rank,
    category_en,
    reviewed_orders,
    avg_review_score,
    unhappy_rate_pct,
    late_rate_pct,
    avg_delivery_days
FROM ranked
WHERE worst_rank <= 10
   OR best_rank <= 10
ORDER BY
    CASE WHEN worst_rank <= 10 THEN 1 ELSE 2 END,
    CASE WHEN worst_rank <= 10 THEN worst_rank ELSE best_rank END;


-- Q3.6 : Satisfaction by order complexity (single item vs. multi-item vs. multi-seller)
WITH order_complexity AS (
    SELECT
        oi.order_id,
        SUM(oi.item_count) AS nb_items,
        COUNT(DISTINCT oi.seller_key) AS nb_sellers,
        SUM(oi.price) AS total_price,
        SUM(oi.freight_value) AS total_freight
    FROM dw.fact_order_items oi
    GROUP BY oi.order_id
),
grouped AS (
    SELECT
        CASE
            WHEN oc.nb_sellers >= 2 THEN 3
            WHEN oc.nb_items >= 2 THEN 2
            ELSE 1
        END AS sort_order,
        CASE
            WHEN oc.nb_sellers >= 2 THEN 'Multi-seller (2+ sellers)'
            WHEN oc.nb_items >= 2 THEN 'Multi-item, single seller'
            ELSE 'Single item, single seller'
        END AS order_complexity,
        COUNT(*) AS reviewed_orders,
        ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2) / NULLIF(COUNT(*), 0), 2) AS unhappy_rate_pct,
        ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
        ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
        ROUND(100.0 * SUM(oc.total_freight) / NULLIF(SUM(oc.total_price), 0), 2) AS freight_to_price_pct
    FROM dw.fact_orders o
    JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
    JOIN order_complexity oc ON oc.order_id = o.order_id
    WHERE s.is_delivered = TRUE
      AND o.latest_review_score IS NOT NULL
    GROUP BY 1, 2
)
SELECT
    order_complexity,
    reviewed_orders,
    ROUND(100.0 * reviewed_orders / NULLIF(SUM(reviewed_orders) OVER (), 0), 2) AS order_share_pct,
    avg_review_score,
    unhappy_rate_pct,
    late_rate_pct,
    avg_delivery_days,
    freight_to_price_pct
FROM grouped
ORDER BY sort_order;


-- Q3.7 : Data-quality sensitivity check for pre-purchase reviews (uses staging.*)
-- Verifies whether excluding chronologically invalid latest reviews (docs/data_quality.md)
-- affects headline satisfaction KPIs.
WITH review_flags AS (
    SELECT
        r.order_id,
        r.review_score,
        (r.creation_ts < o.purchase_ts) AS is_before_purchase
    FROM staging.order_reviews r
    JOIN staging.orders o ON o.order_id = r.order_id
)
SELECT
    'All latest reviews (Gold dw.*)' AS scope,
    COUNT(*) AS reviewed_orders,
    COUNT(*) FILTER (WHERE is_before_purchase) AS pre_purchase_reviews,
    ROUND(AVG(review_score), 4) AS avg_review_score,
    ROUND(100.0 * COUNT(*) FILTER (WHERE review_score <= 2) / NULLIF(COUNT(*), 0), 4) AS unhappy_rate_pct
FROM review_flags
UNION ALL
SELECT
    'Chronologically valid only (creation_ts >= purchase_ts)' AS scope,
    COUNT(*) AS reviewed_orders,
    0 AS pre_purchase_reviews,
    ROUND(AVG(review_score), 4) AS avg_review_score,
    ROUND(100.0 * COUNT(*) FILTER (WHERE review_score <= 2) / NULLIF(COUNT(*), 0), 4) AS unhappy_rate_pct
FROM review_flags
WHERE NOT is_before_purchase;


-- =============================================================================
-- SECTION 4 : SELLERS (Delivered Revenue + Deduplicated (seller, order) Metrics)
-- =============================================================================

-- Q4.1a : Seller base overview and top-10% revenue concentration
WITH seller_rev AS (
    SELECT
        oi.seller_key,
        COUNT(DISTINCT oi.order_id) AS seller_order_pairs,
        SUM(oi.item_count) AS items_sold,
        SUM(oi.price) AS revenue_brl
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
    WHERE s.is_delivered = TRUE
    GROUP BY oi.seller_key
),
ranked AS (
    SELECT
        *,
        NTILE(10) OVER (ORDER BY revenue_brl DESC, seller_key ASC) AS rev_decile
    FROM seller_rev
)
SELECT
    (SELECT COUNT(*) FROM dw.dim_seller) AS registered_sellers,
    COUNT(*) AS active_sellers_delivered,
    (SELECT COUNT(*) FROM dw.dim_seller) - COUNT(*) AS sellers_without_delivered_orders,
    COUNT(*) FILTER (WHERE rev_decile = 1) AS top_10pct_seller_count,
    ROUND(100.0 * SUM(revenue_brl) FILTER (WHERE rev_decile = 1)
          / NULLIF(SUM(revenue_brl), 0), 2) AS top_10pct_revenue_share_pct,
    SUM(seller_order_pairs) AS total_seller_order_pairs,
    SUM(items_sold) AS total_items_sold,
    SUM(revenue_brl) AS total_revenue_brl,
    ROUND(AVG(revenue_brl), 2) AS avg_revenue_per_active_seller_brl,
    ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY revenue_brl))::numeric, 2) AS median_revenue_per_active_seller_brl,
    ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY revenue_brl))::numeric, 2) AS p90_revenue_per_active_seller_brl,
    MAX(revenue_brl) AS top_seller_revenue_brl
FROM ranked;


-- Q4.1b : Seller revenue concentration by disjoint rank buckets (Pareto)
WITH seller_rev AS (
    SELECT
        oi.seller_key,
        COUNT(DISTINCT oi.order_id) AS seller_order_pairs,
        SUM(oi.item_count) AS items_sold,
        SUM(oi.price) AS revenue_brl
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
    WHERE s.is_delivered = TRUE
    GROUP BY oi.seller_key
),
ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (ORDER BY revenue_brl DESC, seller_key ASC) AS rev_rank
    FROM seller_rev
),
buckets AS (
    SELECT
        CASE
            WHEN rev_rank <= 10 THEN 1
            WHEN rev_rank <= 50 THEN 2
            WHEN rev_rank <= 100 THEN 3
            WHEN rev_rank <= 500 THEN 4
            ELSE 5
        END AS sort_order,
        CASE
            WHEN rev_rank <= 10 THEN 'Rank 1-10'
            WHEN rev_rank <= 50 THEN 'Rank 11-50'
            WHEN rev_rank <= 100 THEN 'Rank 51-100'
            WHEN rev_rank <= 500 THEN 'Rank 101-500'
            ELSE 'Rank 501+'
        END AS seller_rank_bucket,
        COUNT(*) AS seller_count,
        SUM(seller_order_pairs) AS seller_order_pairs,
        SUM(items_sold) AS items_sold,
        SUM(revenue_brl) AS revenue_brl
    FROM ranked
    GROUP BY 1, 2
)
SELECT
    seller_rank_bucket,
    seller_count,
    ROUND(100.0 * seller_count / NULLIF(SUM(seller_count) OVER (), 0), 2) AS seller_share_pct,
    seller_order_pairs,
    items_sold,
    revenue_brl,
    ROUND(100.0 * revenue_brl / NULLIF(SUM(revenue_brl) OVER (), 0), 2) AS revenue_share_pct,
    ROUND(
        100.0 * SUM(revenue_brl) OVER (ORDER BY sort_order)
        / NULLIF(SUM(revenue_brl) OVER (), 0),
        2
    ) AS cumulative_revenue_share_pct,
    ROUND(revenue_brl / NULLIF(seller_count, 0), 2) AS avg_revenue_per_seller_brl
FROM buckets
ORDER BY sort_order;


-- Q4.2 : Top 20 sellers by delivered revenue with logistics & satisfaction scorecard
WITH seller_items AS (
    SELECT
        oi.seller_key,
        MIN(ls.region) AS seller_region,
        SUM(oi.item_count) AS items_sold,
        SUM(oi.price) AS revenue_brl,
        SUM(oi.freight_value) AS freight_brl,
        COUNT(DISTINCT COALESCE(p.category_en, 'unknown')) AS distinct_categories
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
    JOIN dw.dim_location ls ON ls.location_key = oi.seller_location_key
    JOIN dw.dim_product p ON p.product_key = oi.product_key
    WHERE s.is_delivered = TRUE
    GROUP BY oi.seller_key
),
seller_orders AS (
    SELECT DISTINCT
        oi.seller_key,
        oi.order_id
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
    WHERE s.is_delivered = TRUE
),
seller_kpis AS (
    SELECT
        so.seller_key,
        COUNT(*) AS delivered_orders,
        COUNT(o.is_late) AS valid_delivery_orders,
        ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
        COALESCE(SUM(o.is_late), 0) AS late_orders,
        ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
        COUNT(o.latest_review_score) AS reviewed_orders,
        ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2)
              / NULLIF(COUNT(o.latest_review_score), 0), 2) AS unhappy_rate_pct
    FROM seller_orders so
    JOIN dw.fact_orders o ON o.order_id = so.order_id
    GROUP BY so.seller_key
)
SELECT
    ROW_NUMBER() OVER (ORDER BY si.revenue_brl DESC, ds.seller_id ASC) AS rev_rank,
    ds.seller_id,
    ds.city AS seller_city,
    ds.state AS seller_state,
    si.seller_region,
    sk.delivered_orders,
    si.items_sold,
    si.distinct_categories,
    si.revenue_brl,
    ROUND(100.0 * si.revenue_brl / NULLIF(SUM(si.revenue_brl) OVER (), 0), 2) AS revenue_share_pct,
    si.freight_brl,
    sk.avg_delivery_days,
    sk.late_orders,
    sk.late_rate_pct,
    sk.reviewed_orders,
    sk.avg_review_score,
    sk.unhappy_rate_pct
FROM seller_items si
JOIN dw.dim_seller ds ON ds.seller_key = si.seller_key
JOIN seller_kpis sk ON sk.seller_key = si.seller_key
ORDER BY si.revenue_brl DESC, ds.seller_id ASC
LIMIT 20;


-- Q4.3 : Top 20 highest-risk active sellers (minimum volume thresholds in params CTE)
WITH params AS (
    SELECT
        30 AS min_delivered_orders,
        20 AS min_valid_deliveries,
        20 AS min_reviewed_orders
),
seller_items AS (
    SELECT
        oi.seller_key,
        MIN(ls.region) AS seller_region,
        SUM(oi.price) AS revenue_brl
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
    JOIN dw.dim_location ls ON ls.location_key = oi.seller_location_key
    WHERE s.is_delivered = TRUE
    GROUP BY oi.seller_key
),
seller_orders_all AS (
    SELECT DISTINCT
        oi.seller_key,
        oi.order_id,
        s.is_delivered,
        s.is_canceled
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
),
seller_cancel AS (
    SELECT
        seller_key,
        COUNT(*) AS all_status_orders,
        COUNT(*) FILTER (WHERE is_canceled) AS canceled_orders,
        ROUND(100.0 * COUNT(*) FILTER (WHERE is_canceled) / NULLIF(COUNT(*), 0), 2) AS cancel_rate_pct
    FROM seller_orders_all
    GROUP BY seller_key
),
seller_deliv_kpis AS (
    SELECT
        soa.seller_key,
        COUNT(*) AS delivered_orders,
        COUNT(o.is_late) AS valid_delivery_orders,
        ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
        ROUND(AVG(o.delay_days), 2) AS avg_delay_days,
        COALESCE(SUM(o.is_late), 0) AS late_orders,
        ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
        COUNT(o.latest_review_score) AS reviewed_orders,
        ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
        COUNT(*) FILTER (WHERE o.latest_review_score <= 2) AS unhappy_orders_1_2,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2)
              / NULLIF(COUNT(o.latest_review_score), 0), 2) AS unhappy_rate_pct
    FROM seller_orders_all soa
    JOIN dw.fact_orders o ON o.order_id = soa.order_id
    WHERE soa.is_delivered = TRUE
    GROUP BY soa.seller_key
)
SELECT
    ds.seller_id,
    ds.city AS seller_city,
    ds.state AS seller_state,
    si.seller_region,
    sk.delivered_orders,
    si.revenue_brl,
    sc.canceled_orders,
    sc.cancel_rate_pct,
    sk.avg_delivery_days,
    sk.avg_delay_days,
    sk.late_orders,
    sk.late_rate_pct,
    sk.reviewed_orders,
    sk.avg_review_score,
    sk.unhappy_orders_1_2,
    sk.unhappy_rate_pct
FROM seller_deliv_kpis sk
CROSS JOIN params prm
JOIN dw.dim_seller ds ON ds.seller_key = sk.seller_key
JOIN seller_items si ON si.seller_key = sk.seller_key
LEFT JOIN seller_cancel sc ON sc.seller_key = sk.seller_key
WHERE sk.delivered_orders >= prm.min_delivered_orders
  AND sk.valid_delivery_orders >= prm.min_valid_deliveries
  AND sk.reviewed_orders >= prm.min_reviewed_orders
ORDER BY sk.unhappy_rate_pct DESC, sk.late_rate_pct DESC, si.revenue_brl DESC
LIMIT 20;


-- Q4.4 : Supply (seller region) vs. demand (customer region) comparison (delivered orders)
WITH supply_items AS (
    SELECT
        ls.region,
        COUNT(DISTINCT oi.seller_key) AS active_sellers,
        SUM(oi.price) AS seller_revenue_brl
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
    JOIN dw.dim_location ls ON ls.location_key = oi.seller_location_key
    WHERE s.is_delivered = TRUE
    GROUP BY ls.region
),
supply_region_orders AS (
    SELECT DISTINCT
        ls.region,
        oi.order_id
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
    JOIN dw.dim_location ls ON ls.location_key = oi.seller_location_key
    WHERE s.is_delivered = TRUE
),
supply_kpis AS (
    SELECT
        sro.region,
        COUNT(*) AS region_order_pairs,
        ROUND(AVG(o.delivery_days), 2) AS avg_delivery_days,
        ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS late_rate_pct,
        ROUND(AVG(o.latest_review_score), 2) AS avg_review_score,
        ROUND(100.0 * COUNT(*) FILTER (WHERE o.latest_review_score <= 2)
              / NULLIF(COUNT(o.latest_review_score), 0), 2) AS unhappy_rate_pct
    FROM supply_region_orders sro
    JOIN dw.fact_orders o ON o.order_id = sro.order_id
    GROUP BY sro.region
),
demand_items AS (
    SELECT
        lc.region,
        SUM(oi.price) AS customer_revenue_brl
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
    JOIN dw.dim_location lc ON lc.location_key = oi.location_key
    WHERE s.is_delivered = TRUE
    GROUP BY lc.region
)
SELECT
    COALESCE(si.region, di.region) AS region,
    COALESCE(si.active_sellers, 0) AS active_sellers,
    ROUND(100.0 * COALESCE(si.active_sellers, 0)
          / NULLIF(SUM(COALESCE(si.active_sellers, 0)) OVER (), 0), 2) AS seller_share_pct,
    COALESCE(si.seller_revenue_brl, 0) AS seller_revenue_brl,
    ROUND(100.0 * COALESCE(si.seller_revenue_brl, 0)
          / NULLIF(SUM(COALESCE(si.seller_revenue_brl, 0)) OVER (), 0), 2) AS seller_revenue_share_pct,
    COALESCE(di.customer_revenue_brl, 0) AS customer_revenue_brl,
    ROUND(100.0 * COALESCE(di.customer_revenue_brl, 0)
          / NULLIF(SUM(COALESCE(di.customer_revenue_brl, 0)) OVER (), 0), 2) AS customer_revenue_share_pct,
    sk.region_order_pairs,
    sk.avg_delivery_days,
    sk.late_rate_pct,
    sk.avg_review_score,
    sk.unhappy_rate_pct
FROM supply_items si
FULL OUTER JOIN demand_items di ON di.region = si.region
LEFT JOIN supply_kpis sk ON sk.region = COALESCE(si.region, di.region)
ORDER BY COALESCE(si.seller_revenue_brl, 0) DESC;


-- Q4.5 : Seller health-tier matrix and revenue exposure (delivered orders)
-- Note: seller_order_pairs slightly exceeds distinct orders due to multi-seller orders;
--       revenue_brl sums exactly to total delivered item revenue.
WITH seller_items AS (
    SELECT
        oi.seller_key,
        SUM(oi.price) AS revenue_brl
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
    WHERE s.is_delivered = TRUE
    GROUP BY oi.seller_key
),
seller_orders AS (
    SELECT DISTINCT
        oi.seller_key,
        oi.order_id
    FROM dw.fact_order_items oi
    JOIN dw.dim_order_status s ON s.status_key = oi.order_status_key
    WHERE s.is_delivered = TRUE
),
seller_metrics AS (
    SELECT
        so.seller_key,
        COUNT(*) AS delivered_orders,
        COUNT(o.is_late) AS valid_delivery_orders,
        COALESCE(SUM(o.is_late), 0) AS late_orders,
        100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0) AS late_rate_pct,
        COUNT(o.latest_review_score) AS reviewed_orders,
        COALESCE(SUM(o.latest_review_score), 0) AS sum_review_score,
        AVG(o.latest_review_score) AS avg_review_score
    FROM seller_orders so
    JOIN dw.fact_orders o ON o.order_id = so.order_id
    GROUP BY so.seller_key
),
tiered AS (
    SELECT
        CASE
            WHEN sm.valid_delivery_orders < 10 OR sm.reviewed_orders < 10 THEN 4
            WHEN sm.late_rate_pct > 10 OR sm.avg_review_score < 3.8 THEN 3
            WHEN sm.late_rate_pct < 5 AND sm.avg_review_score >= 4.2 THEN 1
            ELSE 2
        END AS sort_order,
        CASE
            WHEN sm.valid_delivery_orders < 10 OR sm.reviewed_orders < 10
                THEN 'Low volume (< 10 valid/reviewed orders)'
            WHEN sm.late_rate_pct > 10 OR sm.avg_review_score < 3.8
                THEN 'At risk (late > 10% or score < 3.8)'
            WHEN sm.late_rate_pct < 5 AND sm.avg_review_score >= 4.2
                THEN 'Top performers (late < 5% and score >= 4.2)'
            ELSE 'Solid / Watch (other active sellers)'
        END AS seller_tier,
        sm.seller_key,
        sm.delivered_orders,
        sm.valid_delivery_orders,
        sm.late_orders,
        sm.reviewed_orders,
        sm.sum_review_score,
        si.revenue_brl
    FROM seller_metrics sm
    JOIN seller_items si ON si.seller_key = sm.seller_key
),
agg AS (
    SELECT
        sort_order,
        seller_tier,
        COUNT(*) AS seller_count,
        SUM(delivered_orders) AS seller_order_pairs,
        SUM(revenue_brl) AS revenue_brl,
        ROUND(100.0 * SUM(late_orders) / NULLIF(SUM(valid_delivery_orders), 0), 2) AS tier_weighted_late_rate_pct,
        ROUND(SUM(sum_review_score)::numeric / NULLIF(SUM(reviewed_orders), 0), 2) AS tier_weighted_avg_score
    FROM tiered
    GROUP BY sort_order, seller_tier
)
SELECT
    seller_tier,
    seller_count,
    ROUND(100.0 * seller_count / NULLIF(SUM(seller_count) OVER (), 0), 2) AS seller_share_pct,
    seller_order_pairs,
    revenue_brl,
    ROUND(100.0 * revenue_brl / NULLIF(SUM(revenue_brl) OVER (), 0), 2) AS revenue_share_pct,
    tier_weighted_late_rate_pct,
    tier_weighted_avg_score
FROM agg
ORDER BY sort_order;
