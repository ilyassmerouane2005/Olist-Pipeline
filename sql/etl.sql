-- etl.sql : bronze -> silver -> gold.
BEGIN;

TRUNCATE silver.orders, silver.order_items, silver.order_payments, silver.order_reviews,
         silver.customers, silver.sellers, silver.products, silver.rejects,
         gold.score_mecontentement, gold.fact_order_items, gold.fact_payments,
         gold.fact_orders, gold.dim_date, gold.dim_location, gold.dim_customer,
         gold.dim_seller, gold.dim_product, gold.dim_order_status
RESTART IDENTITY;

-- ==================== BRONZE -> SILVER ====================
INSERT INTO silver.customers
SELECT customer_id, customer_unique_id, lpad(customer_zip_code_prefix, 5, '0'),
       lower(trim(customer_city)), upper(trim(customer_state))
FROM bronze.customers;

INSERT INTO silver.sellers
SELECT seller_id, lpad(seller_zip_code_prefix, 5, '0'),
       lower(trim(seller_city)), upper(trim(seller_state))
FROM bronze.sellers;

-- Translate categories; missing -> 'unknown'; no translation -> Portuguese name
INSERT INTO silver.products
SELECT p.product_id,
       COALESCE(NULLIF(p.product_category_name, ''), 'unknown'),
       COALESCE(t.product_category_name_english,
                NULLIF(p.product_category_name, ''), 'unknown'),
       NULLIF(NULLIF(p.product_weight_g, '')::numeric, 0),
       NULLIF(p.product_length_cm, '')::numeric,
       NULLIF(p.product_height_cm, '')::numeric,
       NULLIF(p.product_width_cm, '')::numeric
FROM bronze.products p
LEFT JOIN bronze.category_translation t USING (product_category_name);

-- Orders: empty dates become NULL
INSERT INTO silver.rejects (source_table, record_key, reason, record)
SELECT 'orders', o.order_id, 'unknown customer or no purchase date', to_jsonb(o)
FROM bronze.orders o
WHERE NULLIF(o.order_purchase_timestamp, '') IS NULL
   OR NOT EXISTS (SELECT 1 FROM silver.customers c WHERE c.customer_id = o.customer_id);

INSERT INTO silver.orders
SELECT o.order_id, o.customer_id, o.order_status,
       o.order_purchase_timestamp::timestamp,
       NULLIF(o.order_approved_at, '')::timestamp,
       NULLIF(o.order_delivered_carrier_date, '')::timestamp,
       NULLIF(o.order_delivered_customer_date, '')::timestamp,
       NULLIF(o.order_estimated_delivery_date, '')::timestamp
FROM bronze.orders o
WHERE NULLIF(o.order_purchase_timestamp, '') IS NOT NULL
  AND EXISTS (SELECT 1 FROM silver.customers c WHERE c.customer_id = o.customer_id);

-- Order items: invalid rows go to rejects
CREATE TEMP TABLE items_checked ON COMMIT DROP AS
SELECT i.*,
  CASE
    WHEN NOT EXISTS (SELECT 1 FROM silver.orders o WHERE o.order_id = i.order_id)
      THEN 'unknown order'
    WHEN NOT EXISTS (SELECT 1 FROM silver.products p WHERE p.product_id = i.product_id)
      THEN 'unknown product'
    WHEN NOT EXISTS (SELECT 1 FROM silver.sellers s WHERE s.seller_id = i.seller_id)
      THEN 'unknown seller'
    WHEN COALESCE(i.price, '') !~ '^[0-9]+(\.[0-9]+)?$' THEN 'invalid price'
    WHEN COALESCE(i.freight_value, '') !~ '^[0-9]+(\.[0-9]+)?$' THEN 'invalid freight'
  END AS reason
FROM bronze.order_items i;

INSERT INTO silver.rejects (source_table, record_key, reason, record)
SELECT 'order_items', concat_ws('/', order_id, order_item_id), reason,
       to_jsonb(x) - 'reason'
FROM items_checked x WHERE reason IS NOT NULL;

INSERT INTO silver.order_items
SELECT order_id, order_item_id::int, product_id, seller_id,
       NULLIF(shipping_limit_date, '')::timestamp, price::numeric, freight_value::numeric
FROM items_checked WHERE reason IS NULL;

-- Payments: installments <= 0 become NULL
INSERT INTO silver.rejects (source_table, record_key, reason, record)
SELECT 'order_payments', concat_ws('/', p.order_id, p.payment_sequential),
       'unknown order', to_jsonb(p)
FROM bronze.order_payments p
WHERE NOT EXISTS (SELECT 1 FROM silver.orders o WHERE o.order_id = p.order_id);

INSERT INTO silver.order_payments
SELECT p.order_id, p.payment_sequential::int, p.payment_type,
       CASE WHEN p.payment_installments::int > 0 THEN p.payment_installments::int END,
       p.payment_value::numeric
FROM bronze.order_payments p
WHERE EXISTS (SELECT 1 FROM silver.orders o WHERE o.order_id = p.order_id);

-- Reviews: only the latest answered review of each order
INSERT INTO silver.order_reviews
SELECT DISTINCT ON (r.order_id)
       r.review_id, r.order_id, r.review_score::smallint,
       r.review_comment_title, r.review_comment_message,
       r.review_creation_date::timestamp, r.review_answer_timestamp::timestamp
FROM bronze.order_reviews r
WHERE EXISTS (SELECT 1 FROM silver.orders o WHERE o.order_id = r.order_id)
ORDER BY r.order_id, r.review_answer_timestamp::timestamp DESC,
         r.review_creation_date::timestamp DESC, r.review_id;

-- ==================== SILVER -> GOLD : DIMENSIONS ====================
INSERT INTO gold.dim_date
SELECT to_char(d, 'YYYYMMDD')::int, d::date, EXTRACT(year FROM d),
       EXTRACT(quarter FROM d), EXTRACT(month FROM d), EXTRACT(week FROM d),
       EXTRACT(isodow FROM d), EXTRACT(isodow FROM d) IN (6, 7)
FROM generate_series(timestamp '2016-01-01', timestamp '2020-12-31', interval '1 day') d;

INSERT INTO gold.dim_location (zip_code_prefix, city, state, region)
SELECT zip_code_prefix, city, state,
  CASE WHEN state IN ('AC','AP','AM','PA','RO','RR','TO') THEN 'North'
       WHEN state IN ('AL','BA','CE','MA','PB','PE','PI','RN','SE') THEN 'Northeast'
       WHEN state IN ('DF','GO','MT','MS') THEN 'Central-West'
       WHEN state IN ('ES','MG','RJ','SP') THEN 'Southeast'
       WHEN state IN ('PR','RS','SC') THEN 'South' END
FROM (SELECT zip_code_prefix, city, state FROM silver.customers
      UNION
      SELECT zip_code_prefix, city, state FROM silver.sellers) l;

-- One row per real person, with the address of the most recent order
INSERT INTO gold.dim_customer (customer_unique_id, city, state, zip_prefix,
                               first_order_date_key)
SELECT DISTINCT ON (c.customer_unique_id)
       c.customer_unique_id, c.city, c.state, c.zip_code_prefix,
       to_char(MIN(o.purchase_ts) OVER (PARTITION BY c.customer_unique_id),
               'YYYYMMDD')::int
FROM silver.customers c
LEFT JOIN silver.orders o USING (customer_id)
ORDER BY c.customer_unique_id, o.purchase_ts DESC NULLS LAST, c.customer_id;

INSERT INTO gold.dim_seller (seller_id, city, state)
SELECT seller_id, city, state FROM silver.sellers;

INSERT INTO gold.dim_product (product_id, category_en, weight_g, length_cm,
                              height_cm, width_cm)
SELECT product_id, category_en, weight_g, length_cm, height_cm, width_cm
FROM silver.products;

INSERT INTO gold.dim_order_status (order_status, is_delivered, is_canceled,
                                   is_completed_flag)
SELECT DISTINCT order_status, order_status = 'delivered',
       order_status = 'canceled', order_status = 'delivered'
FROM silver.orders;

-- ==================== SILVER -> GOLD : FACTS ====================
-- fact_orders first, because the two other facts reference it.
-- Delivery measures: delivered orders only; NULL if delivery is before carrier pickup.
INSERT INTO gold.fact_orders
SELECT o.order_id, dc.customer_key, l.location_key, s.status_key,
       to_char(o.purchase_ts, 'YYYYMMDD')::int,
       to_char(o.delivered_customer_ts, 'YYYYMMDD')::int,
       to_char(o.estimated_delivery_ts, 'YYYYMMDD')::int,
       v.delivered - o.purchase_ts::date,
       v.delivered - o.estimated_delivery_ts::date,
       (v.delivered > o.estimated_delivery_ts::date)::int,
       r.review_score
FROM silver.orders o
CROSS JOIN LATERAL (SELECT CASE
    WHEN o.order_status = 'delivered'
     AND (o.delivered_carrier_ts IS NULL
          OR o.delivered_customer_ts >= o.delivered_carrier_ts)
    THEN o.delivered_customer_ts::date END AS delivered) v
JOIN silver.customers c ON c.customer_id = o.customer_id
JOIN gold.dim_customer dc ON dc.customer_unique_id = c.customer_unique_id
JOIN gold.dim_location l ON l.zip_code_prefix = c.zip_code_prefix
                        AND l.city = c.city AND l.state = c.state
JOIN gold.dim_order_status s ON s.order_status = o.order_status
LEFT JOIN silver.order_reviews r ON r.order_id = o.order_id;

INSERT INTO gold.fact_order_items
SELECT i.order_id, i.order_item_id, f.purchase_date_key, f.customer_key,
       ds.seller_key, dp.product_key, f.location_key, l.location_key,
       f.order_status_key, i.price, i.freight_value, 1
FROM silver.order_items i
JOIN gold.fact_orders f ON f.order_id = i.order_id
JOIN gold.dim_product dp ON dp.product_id = i.product_id
JOIN silver.sellers s ON s.seller_id = i.seller_id
JOIN gold.dim_seller ds ON ds.seller_id = i.seller_id
JOIN gold.dim_location l ON l.zip_code_prefix = s.zip_code_prefix
                        AND l.city = s.city AND l.state = s.state;

INSERT INTO gold.fact_payments
SELECT order_id, payment_sequential, payment_type, payment_installments, payment_value
FROM silver.order_payments;

-- ML scores: gold.score_mecontentement stays empty until the scoring script runs.
COMMIT;

-- ==================== PROOF ====================
SELECT 'order_items rows (read = loaded + rejected)' AS check_name,
       (SELECT COUNT(*) FROM bronze.order_items)::numeric AS source_value,
       (SELECT COUNT(*) FROM gold.fact_order_items)
     + (SELECT COUNT(*) FROM silver.rejects WHERE source_table = 'order_items') AS dw_value
UNION ALL
SELECT 'revenue (sum of prices)',
       (SELECT SUM(price::numeric) FROM bronze.order_items),
       (SELECT SUM(price) FROM gold.fact_order_items)
UNION ALL
SELECT 'orders rows',
       (SELECT COUNT(*) FROM bronze.orders),
       (SELECT COUNT(*) FROM gold.fact_orders)
     + (SELECT COUNT(*) FROM silver.rejects WHERE source_table = 'orders')
UNION ALL
SELECT 'payment rows',
       (SELECT COUNT(*) FROM bronze.order_payments),
       (SELECT COUNT(*) FROM gold.fact_payments)
     + (SELECT COUNT(*) FROM silver.rejects WHERE source_table = 'order_payments')
UNION ALL
SELECT 'revenue of rejected lines (0 expected)', 0,
       (SELECT COALESCE(SUM((record->>'price')::numeric), 0) FROM silver.rejects
        WHERE source_table = 'order_items'
          AND record->>'price' ~ '^[0-9]+(\.[0-9]+)?$');