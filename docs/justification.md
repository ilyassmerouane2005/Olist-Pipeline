# Justification of the Warehouse Schema

## Business process and grain
We model the **sale and delivery of ordered products** on the Olist marketplace.

> **Grain of the sales fact table:** one row in `fact_order_items` for each item of an order.

One row per order would be simpler, but an order can contain several products and sellers, so we could not analyse sales by category or seller. One row per item keeps this detail and the exact price and freight.

Delay and rating belong to the whole order. Repeating them on every item would give more weight to large orders, so they are stored in `fact_orders` (one row per order). Payments have their own grain (one row per payment) and are stored in `fact_payments` to avoid double counting.

## Schema choice
The model is a **constellation of star schemas**: three fact tables sharing dimensions (date, customer, seller, product, location, order status). Dimensions use surrogate keys. Each fact table is linked directly to the dimensions it needs, and `order_id` connects the facts. Amounts from two fact tables are summed per order before being compared.

## One date dimension, several roles
`dim_date` is used for the purchase date, delivery date and estimated date, through three separate keys. In Power BI, the purchase date relationship is active and the others are activated when needed.

## Measures

| Measure | Type | Aggregation |
|---|---|---|
| price, freight_value, item_count | Additive | Sum |
| payment_value | Additive | Sum |
| is_late | Additive at order grain | Sum, to count late orders |
| delivery_days, delay_days, review_score | Non-additive | Average per order |
| installments | Non-additive | Average or maximum |
| Average basket, late rate, revenue share | Non-additive | Ratio of two sums |

The model has no semi-additive measure, because it contains no stock or balance values.

## Predictions
The AI results are stored in a separate table, `score_mecontentement` (order, probability, predicted class, calculation date), so that each calculation can be kept.