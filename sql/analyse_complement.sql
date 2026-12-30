-- C1. CA par État et catégorie avec sous-totaux
SELECT CASE WHEN GROUPING(l.state) = 1 THEN 'TOUS' ELSE l.state END AS etat,
       CASE WHEN GROUPING(p.category_en) = 1 THEN 'TOUTES' ELSE p.category_en END AS categorie,
       SUM(i.price) AS ca
FROM dw.fact_order_items i
JOIN dw.dim_order_status s ON s.status_key = i.order_status_key
JOIN dw.dim_location l ON l.location_key = i.location_key
JOIN dw.dim_product p ON p.product_key = i.product_key
WHERE s.is_delivered
GROUP BY ROLLUP (l.state, p.category_en)
ORDER BY l.state NULLS LAST, ca DESC;

-- C2. Les 5 États les plus mal servis (au moins 100 commandes mesurables)
SELECT l.state,
       COUNT(o.is_late) AS commandes,
       ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS taux_retard,
       ROUND(AVG(o.delivery_days), 2) AS delai_moyen
FROM dw.fact_orders o
JOIN dw.dim_order_status s ON s.status_key = o.order_status_key
JOIN dw.dim_location l ON l.location_key = o.location_key
WHERE s.is_delivered
GROUP BY l.state
HAVING COUNT(o.is_late) >= 100
ORDER BY taux_retard DESC, delai_moyen DESC
LIMIT 5;

-- C3. Note moyenne par tranche de retard
SELECT CASE WHEN delay_days <= 0 THEN '0'
            WHEN delay_days <= 3 THEN '1-3'
            WHEN delay_days <= 7 THEN '4-7'
            ELSE 'plus de 7' END AS jours_retard,
       COUNT(latest_review_score) AS avis,
       ROUND(AVG(latest_review_score), 2) AS note_moyenne
FROM dw.fact_orders
WHERE delay_days IS NOT NULL
GROUP BY 1
ORDER BY MIN(delay_days);

-- C4. Classement des vendeurs par CA dans chaque État du vendeur
SELECT ds.state, ds.seller_id, SUM(i.price) AS ca,
       RANK() OVER (PARTITION BY ds.state ORDER BY SUM(i.price) DESC) AS rang
FROM dw.fact_order_items i
JOIN dw.dim_order_status s ON s.status_key = i.order_status_key
JOIN dw.dim_seller ds ON ds.seller_key = i.seller_key
WHERE s.is_delivered
GROUP BY ds.state, ds.seller_id
ORDER BY ds.state, rang;

-- C5. Vendeurs avec au moins 20 commandes et une note moyenne < 3
WITH vc AS (
    SELECT DISTINCT i.seller_key, i.order_id
    FROM dw.fact_order_items i
    JOIN dw.dim_order_status s ON s.status_key = i.order_status_key
    WHERE s.is_delivered)
SELECT ds.seller_id, COUNT(*) AS commandes,
       ROUND(AVG(o.latest_review_score), 2) AS note_moyenne,
       ROUND(100.0 * SUM(o.is_late) / NULLIF(COUNT(o.is_late), 0), 2) AS taux_retard
FROM vc
JOIN dw.fact_orders o ON o.order_id = vc.order_id
JOIN dw.dim_seller ds ON ds.seller_key = vc.seller_key
GROUP BY ds.seller_id
HAVING COUNT(*) >= 20 AND AVG(o.latest_review_score) < 3
ORDER BY note_moyenne;
