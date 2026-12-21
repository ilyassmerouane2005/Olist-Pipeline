# Data Quality Report

## 1. Overview

This document presents the results of the data quality assessment performed on the Olist dataset before loading it into the data warehouse.

The objective is to identify missing values, duplicates, invalid values, inconsistent relationships, and date anomalies that could affect the accuracy of the analyses and dashboards.

The validation covers the following datasets:

- Customers
- Orders
- Order Items
- Order Payments
- Order Reviews
- Products
- Sellers
- Product Category Translation

Overall, the datasets are well structured, with most integrity checks passing successfully. However, a few anomalies require specific treatment during the ETL process.

## 2. Data Quality Results and Treatment Rules

### 2.1 Customers

| Quality Check | Problems Found | Treatment Rule |
|---|---:|---|
| Rows containing NULL values | 0 | No treatment required. |
| Duplicated rows | 0 | No treatment required. |
| Duplicated customer IDs | 0 | No treatment required. |
| Invalid ZIP codes (length ≠ 5) | 0 | No treatment required. |
| Invalid state codes | 0 | No treatment required. |
| Inconsistent city formatting | 0 | No treatment required. |
| Orders without a matching customer | 0 | Referential integrity is maintained. |

**Conclusion:** The customers dataset passed all quality checks. No cleaning operations are required.

### 2.2 Order Items

| Quality Check | Problems Found | Treatment Rule |
|---|---:|---|
| Rows containing NULL values | 0 | No treatment required. |
| Duplicated rows | 0 | No treatment required. |
| Duplicated (order_id, order_item_id) keys | 0 | No treatment required. |
| Non-positive prices (≤ 0) | 0 | No treatment required. |
| Negative freight values | 0 | No treatment required. |
| Shipping limit dates outside 2016–2018 | 4 | Kept; this date is not used in any indicator. |
| Unknown order IDs | 0 | No treatment required. |
| Unknown product IDs | 0 | No treatment required. |
| Unknown seller IDs | 0 | No treatment required. |
| Shipping limit date before purchase date | 0 | No treatment required. |

**Conclusion:** The order items dataset is consistent. Only four shipping limit dates fall outside the expected period. These records should be investigated rather than automatically deleted.

### 2.3 Order Payments

| Quality Check | Problems Found | Treatment Rule |
|---|---:|---|
| Rows containing NULL values | 0 | No treatment required. |
| Duplicated rows | 0 | No treatment required. |
| Duplicated (order_id, payment_sequential) keys | 0 | No treatment required. |
| Orders with several payments | 2,961 | Normal; sum payments per order before comparing with items. |
| Payment type = 'not_defined' | 3 | Retain as an unknown or undefined payment category. |
| Non-positive installments (≤ 0) | 2 | Set to empty in the warehouse. |
| Non-positive payment values (≤ 0) | 9 | Kept, so the payment total matches the source. |

Available payment types:

- boleto
- credit_card
- debit_card
- not_defined
- voucher

**Conclusion:** The payment dataset has a small number of unusual payment records. These should be handled carefully to avoid distorting revenue and payment analyses.

### 2.4 Items vs. Payments

This check compares the total value of order items with the corresponding payment amounts.

| Quality Check | Problems Found | Treatment Rule |
|---|---:|---|
| Matched orders with an amount difference greater than 0.01 | 303 (0.31%) | Keep both amounts; sales revenue is based on item prices. |
| Orders with items but no payment | 1 | Keep the order, but do not invent a payment record. |
| Orders with payment but no items | 775 (0.78%) | Kept in `fact_orders` and `fact_payments`; absent from `fact_order_items`. |

**Important:** Payment amounts and item amounts should not be mixed directly in the same fact table because this can create double counting.

Payments will remain in a separate table in the warehouse, as defined in the project design.

### 2.5 Order Reviews

| Quality Check | Problems Found | Treatment Rule |
|---|---:|---|
| NULL values in required columns | 0 | No treatment required. |
| Duplicated rows | 0 | No treatment required. |
| Orders with several reviews | 547 | Keep the most recently answered review. |
| Duplicated review IDs | 1,603 (1.62%) | Do not treat review_id alone as a unique key. |
| Duplicated (review_id, order_id) keys | 0 | No treatment required. |
| Invalid review scores (outside 1–5) | 0 | No treatment required. |
| Answer timestamp before creation date | 0 | No treatment required. |
| Unknown order IDs | 0 | No treatment required. |
| Reviews created before purchase date | 74 (0.07%) | Retain for traceability but investigate and exclude from analyses where chronological validity is required. |

**Important:** A review ID can appear more than once, but the combination of review_id and order_id is unique.

For the warehouse, the project will keep only the latest review per order, according to the design decisions.

### 2.6 Orders

| Quality Check | Problems Found | Treatment Rule |
|---|---:|---|
| NULL values in required columns | 0 | No treatment required. |
| Duplicated rows | 0 | No treatment required. |
| Duplicated order IDs | 0 | No treatment required. |
| Duplicated customer IDs | 0 | No treatment required. |
| Purchase dates outside 2016–2018 | 0 | No treatment required. |
| Delivered orders missing delivery dates | 8 (0.01%) | Keep the order; delivery measures stay empty. |
| Approval before purchase | 0 | No treatment required. |
| Carrier delivery before approval | 1,359 (1.37%) | Kept unchanged; no indicator uses this interval. |
| Customer delivery before carrier delivery | 23 (0.02%) | Delivery days, delay and late flag are left empty. |
| Estimated delivery before purchase | 0 | No treatment required. |
| Order status = 'unavailable' | 609 (0.61%) | Retain the status and handle it separately in operational analyses. |

Missing delivery dates across all statuses (2,965 orders):

| Order status | Orders | Treatment Rule |
|---|---:|---|
| shipped | 1,107 | Keep; delivery date stays empty. |
| canceled | 619 | Keep; delivery date stays empty. |
| unavailable | 609 | Keep; delivery date stays empty. |
| invoiced | 314 | Keep; delivery date stays empty. |
| processing | 301 | Keep; delivery date stays empty. |
| delivered | 8 | Keep; excluded from delivery indicators. |
| created | 5 | Keep; delivery date stays empty. |
| approved | 2 | Keep; delivery date stays empty. |

Available order statuses:

- approved
- canceled
- created
- delivered
- invoiced
- processing
- shipped
- unavailable

**Conclusion:** Most order records are valid. The main concern is the presence of inconsistent delivery timestamps. These records must be handled carefully when calculating delivery performance.

### 2.7 Products

| Quality Check | Problems Found | Treatment Rule |
|---|---:|---|
| Rows containing NULL values | 611 (1.85%) | Investigate missing attributes and preserve the products. |
| Missing product categories | 610 (1.85%) | Category set to `unknown`. |
| Duplicated rows | 0 | No treatment required. |
| Duplicated product IDs | 0 | No treatment required. |
| Non-positive product weight | 4 (0.01%) | Weight set to empty. |
| Non-positive dimensions | 0 | No treatment required. |
| Invalid name, description length or photo quantity | 0 | No treatment required. |
| Categories missing English translation | 13 (0.04%) | Keep the Portuguese category name. |

**Conclusion:** The products dataset contains some missing category information and four invalid weight values. These issues should be handled without unnecessarily removing product records.

### 2.8 Sellers

| Quality Check | Problems Found | Treatment Rule |
|---|---:|---|
| Rows containing NULL values | 0 | No treatment required. |
| Duplicated rows | 0 | No treatment required. |
| Duplicated seller IDs | 0 | No treatment required. |
| Invalid ZIP codes (length ≠ 5) | 0 | No treatment required. |
| Invalid state codes | 0 | No treatment required. |
| Inconsistent city formatting | 0 | No treatment required. |
| Cities containing digits or slashes | 16 (0.52%) | Kept; only spaces and capitals are normalised. |
| Sellers without order items | 0 | No treatment required. |

**Conclusion:** The sellers dataset passed almost all quality checks. Sixteen city values contain digits or slashes and require investigation.

### 2.9 Product Category Translation

| Quality Check | Problems Found | Treatment Rule |
|---|---:|---|
| Rows containing NULL values | 0 | No treatment required. |
| Duplicated rows | 0 | No treatment required. |
| Duplicated Portuguese category names | 0 | No treatment required. |
| Duplicated English category names | 0 | No treatment required. |
| Inconsistent formatting | 0 | No treatment required. |
| Unused categories | 0 | No treatment required. |

**Conclusion:** The translation dataset passed all quality checks. No cleaning operations are required.

## 3. Main Issues Identified

The following table summarizes the most important issues that need attention during ETL.

| Dataset | Issue | Count | Planned Treatment |
|---|---|---:|---|
| Order Items | Shipping limit dates outside expected period | 4 | Keep; not used in indicators |
| Payments | Undefined payment types | 3 | Preserve as undefined |
| Payments | Invalid installments | 2 | Set to empty |
| Payments | Non-positive payment amounts | 9 | Keep, so totals match the source |
| Items vs. Payments | Amount differences | 303 | Keep both amounts |
| Items vs. Payments | Orders without payments | 1 | Preserve order, no fabricated payment |
| Items vs. Payments | Payments without items | 775 | Preserve separately |
| Reviews | Orders with several reviews | 547 | Keep the latest answered review |
| Reviews | Reviews created before purchase | 74 | Exclude from chronology-dependent analyses |
| Orders | Missing delivery date (all statuses) | 2,965 | Keep the order; date stays empty |
| Orders | Delivered orders without delivery date | 8 | Exclude from delivery-time calculations |
| Orders | Carrier delivery before approval | 1,359 | Keep unchanged |
| Orders | Customer delivery before carrier delivery | 23 | Leave delivery measures empty |
| Orders | Unavailable status | 609 | Preserve as a separate status |
| Products | Missing product categories | 610 | Replace with Unknown |
| Products | Non-positive weights | 4 | Treat as missing for weight analysis |
| Products | Missing English translations | 13 | Keep Portuguese name |
| Sellers | Unusual city values | 16 | Keep; normalise spaces and capitals |

## 4. Impact on the Data Warehouse

The quality assessment leads to the following implementation decisions:

1. **Sales analysis:** Use valid order item prices and freight values. Keep payment data separate to avoid double counting.
2. **Delivery analysis:** Calculate delivery durations only when the required timestamps are available and chronologically valid.
3. **Customer satisfaction:** Use valid review scores and retain only the latest review per order.
4. **Seller analysis:** Preserve seller records and investigate unusual city values without deleting valid sellers.
5. **Product analysis:** Preserve products with missing categories by assigning an 'Unknown' category.
6. **Data integrity:** Maintain the relationships between orders, customers, products and sellers.

These decisions ensure that the warehouse remains as complete as possible while preventing invalid records from distorting business indicators.

## 5. Reconciliation (Bronze vs. Gold)

| Check | Bronze | Gold | Status |
|---|---:|---:|---|
| Orders | 99,441 | 99,441 | OK |
| Order items | 112,650 | 112,650 | OK |
| Payments | 103,886 | 103,886 | OK |
| Total price (BRL) | 13,591,643.70 | 13,591,643.70 | OK |
| Total freight (BRL) | 2,251,909.54 | 2,251,909.54 | OK |
| Total payments (BRL) | 16,008,872.12 | 16,008,872.12 | OK |

No rows were rejected, and no orphan records were found. Totals include canceled and unavailable orders.

To reproduce on an empty database, run `creation.sql`, then `etl.sql`, then `quality_checks.sql`.