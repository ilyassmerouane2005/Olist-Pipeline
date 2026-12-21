# Dataset Installation

## 1. Dataset Source

This project uses the **Brazilian E-Commerce Public Dataset by Olist**.

The dataset is publicly available on Kaggle:

**Download:** https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce

The dataset contains anonymized information about Brazilian e-commerce orders, customers, sellers, products, payments, and reviews.

## 2. Installation

1. Open the Kaggle dataset link above.
2. Download the dataset files.
3. Extract the downloaded archive.
4. Copy the CSV files into the `data/raw/` directory of this project.

## 3. Expected Structure

After installation, the directory should contain the following files:

```text
data/
├── README.md
└── raw/
    ├── olist_orders_dataset.csv
    ├── olist_order_items_dataset.csv
    ├── olist_order_payments_dataset.csv
    ├── olist_order_reviews_dataset.csv
    ├── olist_customers_dataset.csv
    ├── olist_sellers_dataset.csv
    ├── olist_products_dataset.csv
    └── product_category_name_translation.csv
```
---
**Dataset:** Brazilian E-Commerce Public Dataset by Olist  
**Source:** Kaggle  
**Project:** Olist Business Intelligence