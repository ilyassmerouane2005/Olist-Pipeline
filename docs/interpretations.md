# Business Analysis Interpretations

## Methodology & Scope

All indicators below are computed directly from the PostgreSQL data warehouse (`sql/analyse.sql`) using consistent definitions shared with Power BI and the ML pipeline:

- **Revenue:** Sum of item prices (`dw.fact_order_items.price`), excluding freight (reported separately).
- **Commercial scope:** Delivered orders (`is_delivered = TRUE`) across Sections 1–4, matching `ml/training_set.sql`; Section 0 and Q3.1 include all statuses for Bronze-to-Gold reconciliation.
- **Monthly trends:** Complete calendar months only (January 2017 to August 2018).
- **Late delivery:** `is_late = 1` (excluding the 31 delivered orders with missing or chronologically invalid delivery dates).
- **Unhappy customer:** `latest_review_score <= 2`.

---

## 0. Executive Overview & Reconciliation

### Q0.1 — Global KPI Snapshot (All Orders vs. Delivered Orders)
All-order totals reconcile exactly with `docs/data_quality.md` at 99,441 orders, 112,650 items, 13,591,643.70 BRL in item revenue, 2,251,909.54 BRL in freight, and 16,008,872.12 BRL in payments. Delivered orders represent 96,478 orders (93,358 unique customers) generating 13,221,498.11 BRL in revenue, with an average item basket of 137.04 BRL, a 6.77% late-delivery rate, and a 4.16 average review score (12.81% unhappy).

### Q0.2 — Order Status Breakdown
Delivered orders account for 97.02% of order volume and 97.28% of item revenue, while the remaining 2,963 non-delivered orders (2.98%) are split mainly across `shipped` (1,107), `canceled` (625), `unavailable` (609), `invoiced` (314), and `processing` (301). Although non-delivered orders represent a small revenue share, they drive extreme customer dissatisfaction—ranging from 69.57% unhappy on `shipped` orders to 84.87% on `unavailable` and 92.88% on `processing` orders (versus 12.81% on delivered orders).

---

## 1. Sales Analysis

### Q1.1 — Monthly Sales Trend (Jan 2017 – Aug 2018)
Monthly delivered revenue scaled rapidly from 111,798.36 BRL (750 orders) in January 2017 to a Black Friday peak of 987,765.37 BRL (7,289 orders, +52.37% MoM) in November 2017. Throughout 2018, revenue stabilized on a high plateau between 826,437.13 BRL and 977,544.69 BRL per month, while average basket value (124–149 BRL) and items per order (1.11–1.22) remained highly stable.

### Q1.2 — Quarterly Revenue & YoY Growth
Year-over-year growth was exceptional during the platform's expansion phase, with 2018-Q1 reaching 2,704,438.38 BRL (+283.49% YoY) and 2018-Q2 reaching 2,807,156.64 BRL (+124.23% YoY). Even with only two recorded months, 2018-Q3 (1,706,530.10 BRL) had already surpassed the entire 2017-Q3 quarter (1,643,703.89 BRL).

### Q1.3 — Top Product Categories
Revenue is moderately concentrated across the 74 categories: the top 10 categories generate 62.43% of delivered revenue and the top 15 generate 76.34%, led by `health_beauty` (1,233,131.72 BRL; 9.33%), `watches_gifts` (1,166,176.98 BRL; 8.82%), and `bed_bath_table` (1,023,434.76 BRL; 7.74%, highest order volume at 9,272). Freight burden varies sharply by product type—from 8.42% of item price in `watches_gifts` to 25.01% in `office_furniture` and 23.65% in `furniture_decor`—while uncategorized (`unknown`) products rank 21st at 170,726.63 BRL (1.29%).

### Q1.4 — Sales by Region & State
Demand is heavily concentrated in the Southeast (65.41% of revenue; 68.62% of orders) and South (14.39%), with São Paulo alone generating 38.33% of revenue (5,067,633.16 BRL) and the top three states (SP, RJ, MG) accounting for 63.38%. Customers in remote regions place larger baskets to offset steep shipping costs: North (182.11 BRL basket; 41.35 BRL avg freight, 22.71% of price) and Northeast (165.53 BRL; 35.99 BRL freight, 21.74%) contrast sharply with Southeast (130.64 BRL; 19.84 BRL freight, 15.18%).

### Q1.5 — Payment Mix & Credit Card Installments
Credit cards dominate delivered payment value at 78.46% (12,101,094.88 BRL across 74,304 orders, averaging 3.50 installments), followed by `boleto` (17.96%), `voucher` (2.22%), and `debit_card` (1.35%). Installment financing is essential for higher-ticket conversion: 66.80% of credit-card transactions use 2+ installments (80.44% of card value), with the 7–10x bracket alone capturing 31.35% of card value at an average ticket of 330.87 BRL versus 95.60 BRL for 1x payments.

### Q1.6 — Customer Retention
Customer acquisition drives almost all revenue: 97.00% of delivered customers (90,557 of 93,358 unique buyers) placed only a single order, generating 94.49% of delivered revenue (12,493,089.36 BRL). Only 3.00% of customers (2,801) returned for a second or subsequent purchase, yet loyal buyers with 3+ orders generate 426.03 BRL per customer—more than triple the 137.96 BRL value of one-time buyers.

### Q1.7 — Day-of-Week Purchasing Pattern
Purchasing is strongly weekday-oriented, with Monday through Friday generating 77.00% of orders (74,288) and 77.24% of revenue (10,211,800.45 BRL), peaking on Monday (16.27% of orders) and dipping on Saturday (10.94%). Average basket size barely changes between weekdays (137.46 BRL) and weekends (135.63 BRL).

---

## 2. Delivery Performance

### Q2.1 — Overall Delivery KPIs & Delay Distribution
Across 96,447 valid delivered orders, average delivery time is 12.50 days (median 10.0, P90 23.0, P95 29.0) and 93.23% arrive on time or early because Olist builds wide safety buffers into its estimates (73.91% arrive more than 7 days early, averaging -11.87 days vs. estimate). However, the 6.77% late tail (6,534 orders) is severe—averaging 10.62 days past the promised date—and includes 1,384 orders (1.43%) arriving 15+ days late after an average 54.57 days in transit.

### Q2.2 — Monthly Delivery Trend
Late-delivery rates hovered around 2.8%–4.6% through most of 2017 before surging during Black Friday (November 2017: 12.40%, 904 late orders) and an acute logistics bottleneck in February–March 2018 (14.13% and 18.96%, totaling 2,254 late orders in two months). Average transit times later improved dramatically to 7.66 days by August 2018 (with a record low 1.16% late rate in June 2018), though tighter delivery estimates pushed the August late rate back to 6.19%.

### Q2.3 — Delivery by Region & State
The Northeast suffers the highest regional late rate at 12.72% (19.95 days avg; 1,150 late orders), while the North experiences the longest average transit (22.54 days) but a lower late rate (8.57%) thanks to wider estimated buffers (-15.61 days avg delay). Among states with at least 100 orders, Alagoas (21.41% late) and Maranhão (17.43%) have the worst rates, whereas Rio de Janeiro (`RJ`) stands out as the largest operational bottleneck in the Southeast at 12.11% late and 1,495 late orders (22.9% of all late orders nationwide).

### Q2.4 — Shipping Routes & State Corridors
Cross-state orders represent 63.91% of deliveries (61,641) and perform substantially worse than same-state orders, taking nearly twice as long (15.11 vs. 7.89 days) with almost double the late rate (8.06% vs. 4.52%) and 75% higher freight (26.88 vs. 15.35 BRL). At the corridor level, `SP -> RJ` alone accounts for 1,152 late orders (14.07% late rate; 17.6% of all late deliveries nationwide), while `SP -> MA` (19.07%), `SP -> CE` (13.71%), and `SP -> BA` (12.84%) highlight major Northeast shipping pain points.

### Q2.5 & Q2.6 — Delivery by Product Category & Weight Class
Among categories with at least 100 orders, `audio` (11.78% late), `home_confort` (9.49%), and `fashion_underwear_beach` (9.40%) record the highest late rates, while bulky `office_furniture` (average weight 11.3 kg) has the longest delivery time at 20.61 days (8.06% late). Across the warehouse, parcel weight correlates directly with cost and delay: very heavy orders (>10 kg, 5.46% of orders) average 64.29 BRL freight, 14.83 days transit, and an 8.87% late rate versus 16.11 BRL, 11.90 days, and 6.53% for light parcels (<= 500 g).

---

## 3. Customer Satisfaction

### Q3.1 — Review Coverage, Score Distribution & Order Status
Review response coverage is exceptionally high at 99.23% across all orders (98,673 of 99,441) and 99.33% on delivered orders, with a polarized distribution where 57.77% of reviewed orders receive 5 stars and 11.52% receive 1 star. Non-delivered statuses drag down the overall platform rating (4.09 overall vs. 4.16 delivered), as customers left in `processing` (92.88% unhappy), `unavailable` (84.87%), `invoiced` (82.85%), or `canceled` (76.86%) almost universally leave 1-star ratings.

### Q3.2 — Impact of Delivery Delays (Dose-Response)
Late delivery is the strongest single driver of customer dissatisfaction: late delivered orders average 2.27 stars with a 62.42% unhappy rate (53.77% give 1 star), compared to 4.29 stars and 9.26% unhappy when delivered on time or early. Although late deliveries represent only 6.66% of reviewed orders (6,381), they generate 32.49% of all unhappy delivered orders (3,983 of 12,261), with unhappiness escalating sharply from 12.42% at 0 days delay to 32.13% at 1–3 days late, 67.68% at 4–7 days late, and 80.15% at 8–14 days late.

### Q3.3 — Monthly Satisfaction vs. Late Rate
Monthly dissatisfaction mirrors the late-delivery curve almost one-to-one, rising from 9.39%–11.24% in mid-2017 to 16.57% during Black Friday (November 2017) and peaking at 21.17% in March 2018 (average score 3.81; 18.96% late). Once logistics recovered in Q2–Q3 2018, satisfaction rebounded to 4.31–4.32 stars with unhappy rates falling below 10% (9.54% in August 2018).

### Q3.4 — Satisfaction by Region & State
Regional satisfaction tracks delivery reliability closely, with Northeast (3.97 avg; 16.75% unhappy) and North (4.03; 15.18%) trailing South (4.19; 11.82%) and Southeast (4.18; 12.38%). Among states with at least 100 reviewed orders, Maranhão (3.83; 19.94% unhappy) and Alagoas (3.85; 21.32%) post the lowest scores, while `RJ` represents the largest concentration of unhappy customers outside SP at 2,238 unhappy orders (18.33% unhappy vs. SP's 10.69%).

### Q3.5 — Best & Worst Product Categories
Satisfaction lags most in `office_furniture` (3.64 avg; 21.95% unhappy; 20.55 days transit), `fashion_male_clothing` (3.82; 22.86% unhappy despite only 3.81% late, indicating product or sizing issues), and `audio` (3.84; 21.74% unhappy), while high-volume `bed_bath_table` (9,177 reviewed orders; 16.03% unhappy) contributes the largest absolute number of dissatisfied buyers among bottom-10 categories. By contrast, `books_general_interest` (4.53; 6.30% unhappy), `food_drink` (4.44; 4.07%), and `books_technical` (4.43) achieve the highest customer ratings.

### Q3.6 — Order Complexity (Multi-Item & Multi-Seller Friction)
Single-item, single-seller orders (90.06% of reviewed orders) achieve 4.21 stars (11.27% unhappy), whereas multi-item single-seller orders (8.63%) drop to 3.75 stars (23.62% unhappy). Multi-seller orders (1.32%; 1,261 orders) plunge to 2.86 stars and 47.18% unhappy despite having only a 0.97% late rate, revealing major customer frustration around split deliveries, missing items, or cumulative freight costs (22.09% of price vs. 15.70%).

### Q3.7 — Sensitivity Check on Pre-Purchase Reviews
Excluding the 71 latest reviews timestamped before the purchase date (`creation_ts < purchase_ts`) shifts the global average review score by just +0.0014 (from 4.0864 to 4.0878) and the unhappy rate by -0.0371 percentage points (from 14.6889% to 14.6518%). Retaining them in Gold `dw.fact_orders` for full Bronze-to-Gold traceability therefore has no material impact on any management KPI.

---

## 4. Seller Performance

### Q4.1 — Seller Base & Revenue Concentration (Pareto)
Out of 3,095 registered sellers, 2,970 completed at least one delivered order (125 had none), with an extremely skewed distribution where median seller revenue is 846.18 BRL versus a mean of 4,451.68 BRL and a top seller at 226,987.93 BRL. The top 10% of active sellers (297 sellers) generate 67.11% of delivered revenue and the top 500 sellers (16.84%) generate 78.64%, while the remaining 2,470 long-tail sellers (83.16%) share only 21.36%.

### Q4.2 — Top 20 Revenue Sellers
Nineteen of the top 20 sellers are located in the Southeast (15 in SP, 3 in RJ, 1 in MG) alongside the #2 seller in Lauro de Freitas, BA (`53243585...`, 217,940.44 BRL, 3.45% late, 4.19 stars). Several flagship sellers exhibit serious operational risk—notably #5 (`7c67e144...`, 186,570.05 BRL, 22.31 days avg transit, 3.50 stars, 25.44% unhappy), #3 (`4a3ca931...`, 196,882.12 BRL, 9.71% late, 18.48% unhappy), and #1 (`4869f7a5...`, 226,987.93 BRL, 10.50% late).

### Q4.3 — Highest-Risk Active Sellers
Among active sellers with at least 30 delivered orders, dissatisfaction reaches 30.61%–59.81%, led by `1ca7077d...` (SP: 59.81% unhappy, 2.39 stars, 16.67% late) and `2eb70248...` (SP: 47.28% unhappy, 2.79 stars, 38,990.72 BRL revenue). Risk separates cleanly into two root causes: severe dispatch/carrier delays (e.g., `ad781527...` at 31.58% late; `54965bbe...` at 30.14% late) and product or listing quality defects despite reliable shipping (e.g., `710e3548...` at 30.77% unhappy with only 3.82% late).

### Q4.4 — Regional Supply vs. Demand Imbalance
Marketplace supply is far more centralized than customer demand: Southeast hosts 73.74% of active sellers (2,190) and 78.32% of seller revenue against 65.41% of customer demand. Conversely, Northeast generates 11.32% of demand with just 1.82% of sellers (54), Central-West generates 6.41% of demand with 2.63% of sellers (78), and North generates 2.47% of demand with only 4 active sellers (0.13%), structurally forcing long-haul cross-state shipments.

### Q4.5 — Seller Health-Tier Matrix
Only 389 active sellers (13.10%) qualify as Top Performers (late < 5% and score >= 4.2), generating 20.66% of revenue (2,731,093.32 BRL) at a 2.66% late rate and 4.38 average score. Meanwhile, 327 At-Risk sellers (11.01%) expose 19.93% of marketplace revenue (2,635,476.21 BRL) with a 12.15% late rate and 3.85 average score, while 1,735 low-volume sellers (< 10 valid/reviewed orders) account for 58.42% of active accounts but only 9.23% of revenue.

---

## 5. Strategic Recommendations (Quantified)

1. **Prioritize the `SP -> RJ` corridor, Northeast logistics, and peak-season buffers to cut late-driven dissatisfaction.**
   Late deliveries represent just 6.66% of reviewed deliveries (6,381 orders) yet generate 32.49% of all unhappy delivered orders (3,983), with unhappiness jumping from 9.26% on-time to 62.42% when late (and 67.68%–80.15% after 4+ days). Focusing carrier redundancy, dispatch monitoring, and realistic peak-period delivery estimates (Nov 2017 hit 12.40% late; Feb–Mar 2018 hit 14.13%–18.96%) on `RJ` (1,495 late orders; `SP -> RJ` alone = 1,152) and the Northeast (1,150 late orders) directly addresses 2,645 late orders—40.5% of all late deliveries nationwide.

2. **Enforce a tiered Seller SLA & Quality Remediation Program on the 327 At-Risk sellers.**
   At-Risk sellers represent only 11.01% of active accounts yet put 2,635,476.21 BRL (19.93% of marketplace revenue) at risk with a 12.15% late rate and 3.85 average score, including top-5 revenue accounts like `7c67e144...` (186.6k BRL; 25.44% unhappy) and `4a3ca931...` (196.9k BRL; 18.48% unhappy). Separating logistics offenders (e.g., >15% late) from product-quality offenders (high unhappiness with <5% late, such as `710e3548...` or `fashion_male_clothing`) allows targeted coaching, dispatch-cutoff penalties, or catalog audits before revenue or brand trust erodes.

3. **Decentralize seller onboarding into the Northeast/North and fix multi-seller & retention friction.**
   Recruiting local sellers in the Northeast (11.32% of demand vs. 1.82% of sellers) and North/Central-West reduces reliance on cross-state shipping (63.91% of orders; 8.06% late and 26.88 BRL freight vs. 4.52% late and 15.35 BRL same-state), as already proven by the #2 seller operating out of Bahia (3.45% late; 4.19 stars). In parallel, redesigning multi-seller checkout/tracking (1,261 multi-seller orders suffer 47.18% unhappiness despite only 0.97% lateness) and launching post-delivery retention offers can lift the 3.00% repeat-buyer rate toward higher lifetime value (426.03 BRL for 3+ order buyers vs. 137.96 BRL for one-time buyers).
