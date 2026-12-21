-- creation.sql : creates all tables and loads the CSV files into bronze.



DROP SCHEMA IF EXISTS bronze, silver, gold CASCADE;
CREATE SCHEMA bronze;
CREATE SCHEMA silver;
CREATE SCHEMA gold;

-- ============ BRONZE : raw text, same column order as the CSV files ============
CREATE TABLE bronze.orders (
    order_id text, customer_id text, order_status text,
    order_purchase_timestamp text, order_approved_at text,
    order_delivered_carrier_date text, order_delivered_customer_date text,
    order_estimated_delivery_date text);

CREATE TABLE bronze.order_items (
    order_id text, order_item_id text, product_id text, seller_id text,
    shipping_limit_date text, price text, freight_value text);

CREATE TABLE bronze.order_payments (
    order_id text, payment_sequential text, payment_type text,
    payment_installments text, payment_value text);

CREATE TABLE bronze.order_reviews (
    review_id text, order_id text, review_score text,
    review_comment_title text, review_comment_message text,
    review_creation_date text, review_answer_timestamp text);

CREATE TABLE bronze.customers (
    customer_id text, customer_unique_id text, customer_zip_code_prefix text,
    customer_city text, customer_state text);

CREATE TABLE bronze.sellers (
    seller_id text, seller_zip_code_prefix text, seller_city text, seller_state text);

CREATE TABLE bronze.products (
    product_id text, product_category_name text, product_name_lenght text,
    product_description_lenght text, product_photos_qty text, product_weight_g text,
    product_length_cm text, product_height_cm text, product_width_cm text);

CREATE TABLE bronze.category_translation (
    product_category_name text, product_category_name_english text);

-- ============ SILVER : typed and cleaned ============
CREATE TABLE silver.orders (
    order_id text PRIMARY KEY, customer_id text NOT NULL, order_status text NOT NULL,
    purchase_ts timestamp NOT NULL, approved_ts timestamp,
    delivered_carrier_ts timestamp, delivered_customer_ts timestamp,
    estimated_delivery_ts timestamp);

CREATE TABLE silver.order_items (
    order_id text, order_item_id int, product_id text NOT NULL, seller_id text NOT NULL,
    shipping_limit_ts timestamp, price numeric(10,2), freight_value numeric(10,2),
    PRIMARY KEY (order_id, order_item_id));

CREATE TABLE silver.order_payments (
    order_id text, payment_sequential int, payment_type text,
    payment_installments int, payment_value numeric(10,2),
    PRIMARY KEY (order_id, payment_sequential));

CREATE TABLE silver.order_reviews (
    review_id text, order_id text, review_score smallint,
    comment_title text, comment_message text,
    creation_ts timestamp, answer_ts timestamp,
    PRIMARY KEY (review_id, order_id));

CREATE TABLE silver.customers (
    customer_id text PRIMARY KEY, customer_unique_id text NOT NULL,
    zip_code_prefix text, city text, state char(2));

CREATE TABLE silver.sellers (
    seller_id text PRIMARY KEY, zip_code_prefix text, city text, state char(2));

CREATE TABLE silver.products (
    product_id text PRIMARY KEY, category_pt text, category_en text,
    weight_g int, length_cm int, height_cm int, width_cm int);

CREATE TABLE silver.rejects (
    source_table text, record_key text, reason text,
    record jsonb, rejected_at timestamp DEFAULT now());

-- ============ GOLD : dimensions ============
CREATE TABLE gold.dim_date (
    date_key int PRIMARY KEY, full_date date, year int, quarter int, month int,
    week int, day_of_week int, is_weekend boolean);

CREATE TABLE gold.dim_location (
    location_key serial PRIMARY KEY, zip_code_prefix text, city text,
    state char(2), region text,
    UNIQUE (zip_code_prefix, city, state));

CREATE TABLE gold.dim_customer (
    customer_key serial PRIMARY KEY, customer_unique_id text NOT NULL UNIQUE,
    city text, state char(2), zip_prefix text,
    first_order_date_key int REFERENCES gold.dim_date);

CREATE TABLE gold.dim_seller (
    seller_key serial PRIMARY KEY, seller_id text NOT NULL UNIQUE,
    city text, state char(2));

CREATE TABLE gold.dim_product (
    product_key serial PRIMARY KEY, product_id text NOT NULL UNIQUE,
    category_en text, weight_g int, length_cm int, height_cm int, width_cm int);

CREATE TABLE gold.dim_order_status (
    status_key serial PRIMARY KEY, order_status text NOT NULL UNIQUE,
    is_delivered boolean, is_canceled boolean, is_completed_flag boolean);

-- ============ GOLD : facts ============
CREATE TABLE gold.fact_orders (
    order_id text PRIMARY KEY,
    customer_key int NOT NULL REFERENCES gold.dim_customer,
    location_key int NOT NULL REFERENCES gold.dim_location,
    order_status_key int NOT NULL REFERENCES gold.dim_order_status,
    purchase_date_key int NOT NULL REFERENCES gold.dim_date,
    delivered_date_key int REFERENCES gold.dim_date,
    est_date_key int REFERENCES gold.dim_date,
    delivery_days int,
    delay_days int,
    is_late smallint,
    latest_review_score smallint CHECK (latest_review_score BETWEEN 1 AND 5));

CREATE TABLE gold.fact_order_items (
    order_id text NOT NULL REFERENCES gold.fact_orders,
    order_item_id int NOT NULL,
    purchase_date_key int NOT NULL REFERENCES gold.dim_date,
    customer_key int NOT NULL REFERENCES gold.dim_customer,
    seller_key int NOT NULL REFERENCES gold.dim_seller,
    product_key int NOT NULL REFERENCES gold.dim_product,
    location_key int NOT NULL REFERENCES gold.dim_location,
    seller_location_key int NOT NULL REFERENCES gold.dim_location,
    order_status_key int NOT NULL REFERENCES gold.dim_order_status,
    price numeric(10,2) NOT NULL,
    freight_value numeric(10,2) NOT NULL,
    item_count smallint NOT NULL DEFAULT 1,
    PRIMARY KEY (order_id, order_item_id));

CREATE TABLE gold.fact_payments (
    order_id text NOT NULL REFERENCES gold.fact_orders,
    payment_sequential int NOT NULL,
    payment_type text,
    installments int,
    payment_value numeric(10,2),
    PRIMARY KEY (order_id, payment_sequential));

CREATE TABLE gold.score_mecontentement (
    order_id text REFERENCES gold.fact_orders,
    probability numeric(5,4),
    predicted_class smallint,
    calculated_at timestamp DEFAULT now(),
    PRIMARY KEY (order_id, calculated_at));

-- ============ LOAD CSV FILES INTO BRONZE ============
COPY bronze.orders FROM 'C:/Olist-Pipeline/data/raw/olist_orders_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY bronze.order_items FROM 'C:/Olist-Pipeline/data/raw/olist_order_items_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY bronze.order_payments FROM 'C:/Olist-Pipeline/data/raw/olist_order_payments_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY bronze.order_reviews FROM 'C:/Olist-Pipeline/data/raw/olist_order_reviews_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY bronze.customers FROM 'C:/Olist-Pipeline/data/raw/olist_customers_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY bronze.sellers FROM 'C:/Olist-Pipeline/data/raw/olist_sellers_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY bronze.products FROM 'C:/Olist-Pipeline/data/raw/olist_products_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY bronze.category_translation FROM 'C:/Olist-Pipeline/data/raw/product_category_name_translation.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');

-- ============ CHECK ============
SELECT 'orders' AS table_name, COUNT(*) AS row_count FROM bronze.orders
UNION ALL SELECT 'order_items', COUNT(*) FROM bronze.order_items
UNION ALL SELECT 'order_payments', COUNT(*) FROM bronze.order_payments
UNION ALL SELECT 'order_reviews', COUNT(*) FROM bronze.order_reviews
UNION ALL SELECT 'customers', COUNT(*) FROM bronze.customers
UNION ALL SELECT 'sellers', COUNT(*) FROM bronze.sellers
UNION ALL SELECT 'products', COUNT(*) FROM bronze.products
UNION ALL SELECT 'category_translation', COUNT(*) FROM bronze.category_translation;