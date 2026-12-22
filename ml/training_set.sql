WITH items_agg AS (
    SELECT
        oi.order_id,
        SUM(oi.price) AS total_price,
        SUM(oi.freight_value) AS total_freight,
        COUNT(*) AS nb_items,
        COUNT(DISTINCT oi.seller_key) AS nb_sellers,
        MAX(CASE WHEN lc.state = ls.state THEN 1 ELSE 0 END) AS same_state,
        (ARRAY_AGG(COALESCE(p.category_en, 'unknown') ORDER BY oi.price DESC))[1] AS main_category
    FROM dw.fact_order_items oi
    LEFT JOIN dw.dim_product p ON p.product_key = oi.product_key
    LEFT JOIN dw.dim_location lc ON lc.location_key = oi.location_key
    LEFT JOIN dw.dim_location ls ON ls.location_key = oi.seller_location_key
    GROUP BY oi.order_id
),
payments_agg AS (
    SELECT
        order_id,
        (ARRAY_AGG(payment_type ORDER BY payment_value DESC NULLS LAST))[1] AS main_payment_type,
        MAX(installments) AS max_installments
    FROM dw.fact_payments
    GROUP BY order_id
)
SELECT
    o.order_id,
    d_pur.full_date AS purchase_date,
    o.delivery_days,
    o.delay_days,
    o.is_late,
    i.total_price,
    i.total_freight,
    i.nb_items,
    i.nb_sellers,
    i.same_state,
    i.main_category,
    pay.main_payment_type,
    pay.max_installments,
    CASE WHEN o.latest_review_score <= 2 THEN 1 ELSE 0 END AS mecontent
FROM dw.fact_orders o
JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
JOIN dw.dim_date d_pur ON d_pur.date_key = o.purchase_date_key
LEFT JOIN items_agg i ON i.order_id = o.order_id
LEFT JOIN payments_agg pay ON pay.order_id = o.order_id
WHERE s.is_delivered = TRUE
  AND o.latest_review_score IS NOT NULL
ORDER BY d_pur.full_date ASC, o.order_id ASC;