-- quality_checks.sql : run after creation.sql and etl.sql. Returns one table.
-- Anomalies have status INFO (counts to document). Reconciliations are OK or FAIL.
WITH anomalies (check_name, value) AS (
    -- Missing delivery dates, by status
    SELECT 'missing delivery date, status = ' || order_status, COUNT(*)::numeric
    FROM bronze.orders
    WHERE NULLIF(order_delivered_customer_date, '') IS NULL
    GROUP BY order_status
    UNION ALL
    SELECT 'products without category', COUNT(*)
    FROM bronze.products WHERE NULLIF(product_category_name, '') IS NULL
    UNION ALL
    SELECT 'products with untranslated category', COUNT(*)
    FROM bronze.products p
    WHERE NULLIF(p.product_category_name, '') IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM bronze.category_translation t
                      WHERE t.product_category_name = p.product_category_name)
    UNION ALL
    SELECT 'orders with several payments', COUNT(*)
    FROM (SELECT order_id FROM bronze.order_payments
          GROUP BY order_id HAVING COUNT(*) > 1) x
    UNION ALL
    SELECT 'orders with several reviews', COUNT(*)
    FROM (SELECT order_id FROM bronze.order_reviews
          GROUP BY order_id HAVING COUNT(*) > 1) x
    UNION ALL
    SELECT 'orphan items: unknown order', COUNT(*) FROM bronze.order_items i
    WHERE NOT EXISTS (SELECT 1 FROM bronze.orders o WHERE o.order_id = i.order_id)
    UNION ALL
    SELECT 'orphan items: unknown product', COUNT(*) FROM bronze.order_items i
    WHERE NOT EXISTS (SELECT 1 FROM bronze.products p WHERE p.product_id = i.product_id)
    UNION ALL
    SELECT 'orphan items: unknown seller', COUNT(*) FROM bronze.order_items i
    WHERE NOT EXISTS (SELECT 1 FROM bronze.sellers s WHERE s.seller_id = i.seller_id)
    UNION ALL
    SELECT 'orphan payments: unknown order', COUNT(*) FROM bronze.order_payments p
    WHERE NOT EXISTS (SELECT 1 FROM bronze.orders o WHERE o.order_id = p.order_id)
    UNION ALL
    SELECT 'orphan reviews: unknown order', COUNT(*) FROM bronze.order_reviews r
    WHERE NOT EXISTS (SELECT 1 FROM bronze.orders o WHERE o.order_id = r.order_id)
    UNION ALL
    SELECT 'orphan orders: unknown customer', COUNT(*) FROM bronze.orders o
    WHERE NOT EXISTS (SELECT 1 FROM bronze.customers c WHERE c.customer_id = o.customer_id)
    UNION ALL
    SELECT 'orders without items', COUNT(*) FROM bronze.orders o
    WHERE NOT EXISTS (SELECT 1 FROM bronze.order_items i WHERE i.order_id = o.order_id)
    UNION ALL
    SELECT 'orders without payment', COUNT(*) FROM bronze.orders o
    WHERE NOT EXISTS (SELECT 1 FROM bronze.order_payments p WHERE p.order_id = o.order_id)
    UNION ALL
    SELECT 'orders where paid <> price + freight', COUNT(*)
    FROM (SELECT order_id, SUM(price + freight_value) AS due
          FROM gold.fact_order_items GROUP BY order_id) i
    JOIN (SELECT order_id, SUM(payment_value) AS paid
          FROM gold.fact_payments GROUP BY order_id) p USING (order_id)
    WHERE ABS(paid - due) > 0.01
),
rej AS (
    SELECT source_table, COUNT(*) AS n,
           SUM(CASE WHEN record->>'price' ~ '^[0-9]+(\.[0-9]+)?$'
                    THEN (record->>'price')::numeric ELSE 0 END) AS price,
           SUM(CASE WHEN record->>'freight_value' ~ '^[0-9]+(\.[0-9]+)?$'
                    THEN (record->>'freight_value')::numeric ELSE 0 END) AS freight,
           SUM(CASE WHEN record->>'payment_value' ~ '^[0-9]+(\.[0-9]+)?$'
                    THEN (record->>'payment_value')::numeric ELSE 0 END) AS paid
    FROM silver.rejects GROUP BY source_table
),
-- expected = bronze minus rejected lines ; actual = gold
reconciliation (check_name, expected, actual) AS (
    SELECT 'order count',
           (SELECT COUNT(*) FROM bronze.orders)
           - COALESCE((SELECT n FROM rej WHERE source_table = 'orders'), 0),
           (SELECT COUNT(*) FROM gold.fact_orders)::numeric
    UNION ALL
    SELECT 'item count',
           (SELECT COUNT(*) FROM bronze.order_items)
           - COALESCE((SELECT n FROM rej WHERE source_table = 'order_items'), 0),
           (SELECT COUNT(*) FROM gold.fact_order_items)
    UNION ALL
    SELECT 'total price',
           (SELECT SUM(NULLIF(price, '')::numeric) FROM bronze.order_items)
           - COALESCE((SELECT price FROM rej WHERE source_table = 'order_items'), 0),
           (SELECT SUM(price) FROM gold.fact_order_items)
    UNION ALL
    SELECT 'total freight',
           (SELECT SUM(NULLIF(freight_value, '')::numeric) FROM bronze.order_items)
           - COALESCE((SELECT freight FROM rej WHERE source_table = 'order_items'), 0),
           (SELECT SUM(freight_value) FROM gold.fact_order_items)
    UNION ALL
    SELECT 'payment count',
           (SELECT COUNT(*) FROM bronze.order_payments)
           - COALESCE((SELECT n FROM rej WHERE source_table = 'order_payments'), 0),
           (SELECT COUNT(*) FROM gold.fact_payments)
    UNION ALL
    SELECT 'payment total',
           (SELECT SUM(NULLIF(payment_value, '')::numeric) FROM bronze.order_payments)
           - COALESCE((SELECT paid FROM rej WHERE source_table = 'order_payments'), 0),
           (SELECT SUM(payment_value) FROM gold.fact_payments)
)
SELECT '1. anomaly' AS section, check_name, value AS expected_or_count,
       NULL::numeric AS gold_value, 'INFO' AS status
FROM anomalies
UNION ALL
SELECT '2. reconciliation', check_name, expected, actual,
       CASE WHEN expected IS NOT DISTINCT FROM actual THEN 'OK' ELSE 'FAIL' END
FROM reconciliation
UNION ALL
SELECT '3. rejected rows', source_table, n, NULL, 'INFO' FROM rej
ORDER BY section, check_name;