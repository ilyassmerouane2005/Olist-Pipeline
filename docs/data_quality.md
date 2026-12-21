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
| Shipping limit dates outside 2016–2018 | 4 | Investigate the original dates and retain valid business records with documented exceptions. |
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
| Payment type = 'not_defined' | 3 | Retain as an unknown or undefined payment category. |
| Non-positive installments (≤ 0) | 2 | Investigate and exclude invalid installment values from relevant analyses. |
| Non-positive payment values (≤ 0) | 9 | Investigate these transactions and exclude invalid amounts from financial calculations when confirmed invalid. |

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
| Matched orders with an amount difference greater than 0.01 | 303 (0.31%) | Investigate differences and use payment records for payment-related indicators. |
| Orders with items but no payment | 1 | Keep the order, but do not invent a payment record. |
| Orders with payment but no items | 775 (0.78%) | Investigate order statuses and preserve payment information separately from item-level sales. |

**Important:** Payment amounts and item amounts should not be mixed directly in the same fact table because this can create double counting.

Payments will remain in a separate table in the warehouse, as defined in the project design.

### 2.5 Order Reviews

| Quality Check | Problems Found | Treatment Rule |
|---|---:|---|
| NULL values in required columns | 0 | No treatment required. |
| Duplicated rows | 0 | No treatment required. |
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
| Delivered orders missing delivery dates | 8 (0.01%) | Retain the orders but exclude them from actual delivery-time calculations. |
| Approval before purchase | 0 | No treatment required. |
| Carrier delivery before approval | 1,359 (1.37%) | Investigate timestamp inconsistencies; avoid assuming the dates can be corrected automatically. |
| Customer delivery before carrier delivery | 23 (0.02%) | Investigate and exclude invalid sequences from delivery-duration calculations. |
| Estimated delivery before purchase | 0 | No treatment required. |
| Order status = 'unavailable' | 609 (0.61%) | Retain the status and handle it separately in operational analyses. |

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
| Missing product categories | 610 (1.85%) | Replace missing categories with 'Unknown' or 'Uncategorized' in the warehouse. |
| Duplicated rows | 0 | No treatment required. |
| Duplicated product IDs | 0 | No treatment required. |
| Non-positive product weight | 4 (0.01%) | Investigate and treat invalid weights as missing for weight-based analyses. |
| Non-positive dimensions | 0 | No treatment required. |
| Invalid name, description length or photo quantity | 0 | No treatment required. |
| Categories missing English translation | 13 (0.04%) | Preserve the original category name and use a fallback label when translation is unavailable. |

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
| Cities containing digits or slashes | 16 (0.52%) | Investigate and preserve the original values unless a correction is confirmed. |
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
| Order Items | Shipping limit dates outside expected period | 4 | Investigate dates |
| Payments | Undefined payment types | 3 | Preserve as undefined |
| Payments | Invalid installments | 2 | Investigate |
| Payments | Non-positive payment amounts | 9 | Investigate and exclude invalid amounts from financial calculations |
| Items vs. Payments | Amount differences | 303 | Investigate discrepancies |
| Items vs. Payments | Orders without payments | 1 | Preserve order, no fabricated payment |
| Items vs. Payments | Payments without items | 775 | Preserve separately |
| Reviews | Reviews created before purchase | 74 | Exclude from chronology-dependent analyses |
| Orders | Delivered orders without delivery date | 8 | Exclude from delivery-time calculations |
| Orders | Carrier delivery before approval | 1,359 | Investigate timestamp inconsistencies |
| Orders | Customer delivery before carrier delivery | 23 | Exclude invalid sequences from duration calculations |
| Orders | Unavailable status | 609 | Preserve as a separate status |
| Products | Missing product categories | 610 | Replace with Unknown |
| Products | Non-positive weights | 4 | Treat as missing for weight analysis |
| Products | Missing English translations | 13 | Use fallback category names |
| Sellers | Unusual city values | 16 | Investigate original values |

## 4. Impact on the Data Warehouse

The quality assessment leads to the following implementation decisions:

1. **Sales analysis:** Use valid order item prices and freight values. Keep payment data separate to avoid double counting.
2. **Delivery analysis:** Calculate delivery durations only when the required timestamps are available and chronologically valid.
3. **Customer satisfaction:** Use valid review scores and retain only the latest review per order.
4. **Seller analysis:** Preserve seller records and investigate unusual city values without deleting valid sellers.
5. **Product analysis:** Preserve products with missing categories by assigning an 'Unknown' category.
6. **Data integrity:** Maintain the relationships between orders, customers, products and sellers.

These decisions ensure that the warehouse remains as complete as possible while preventing invalid records from distorting business indicators.

## 5. Final Assessment

The Olist dataset demonstrates good overall data quality. Most structural, uniqueness and referential integrity checks passed successfully.

The remaining issues are relatively limited and mainly concern:

- Inconsistent timestamps.
- Missing product categories.
- A small number of invalid payment values.
- Differences between order item totals and payment totals.
- Some unusual geographical values.

Rather than deleting every problematic record, the ETL process will apply targeted treatments depending on the type of issue and its impact on the business indicators.

**Final objective:** Build a reliable data warehouse that preserves useful business information while ensuring that sales, delivery, satisfaction and seller performance indicators are calculated correctly.