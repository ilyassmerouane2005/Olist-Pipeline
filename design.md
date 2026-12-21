# Olist BI Project: How We Will Work
## Goal
Answer four questions for management: **sales, delivery, satisfaction, sellers**.
Then predict which customers will be unhappy.

## The big picture
CSV files → raw data → cleaned data → warehouse → dashboard and AI model

## Main choices
- **One row = one item in an order**, so we can analyse products and sellers.
- **Around the sales table:** date, customer, seller, product, location, order status.
- **Payments** are kept in their own table, so amounts are not counted twice.
- **One rating per order:** the latest one.
- **Delay and rating** are counted once per order, not once per item.

## Steps

| Step | What we do | What we deliver |
|---|---|---|
| 1. Design | Explore the data, list indicators, draw the star schema | Schema and half-page justification |
| 2. Build | Load the files, fix data problems, fill the warehouse, check totals | Creation and ETL scripts, quality table |
| 3. Analyse | Answer each question, write two sentences on each result | Analysis script |
| 4. Dashboard | Page for management, page for operations | Power BI file and screenshots |
| 5. AI challenge | Train two models, save the scores, add an "at risk" page | Notebook and scoring script |
| 6. Present | Report, slides, three recommendations with figures | Report (8 pages max) and slides |

## Who does what

| Member | Responsibility |
|---|---|
| 1 | Database and data loading |
| 2 | Analysis and interpretation |
| 3 | Dashboard and slides |
| 4 | AI model |

## Repository structure

    olist-bi/
    ├── README.md                    how to install and run the project
    ├── design.md                    the plan
    ├── .gitignore                  
    ├── .env.example                 model for database settings, without real passwords
    ├── requirements.txt             Python libraries needed
    │
    ├── data/
    │   ├── README.md                where to download the data
    │   └── raw/                     the CSV files
    │       ├── olist_orders_dataset.csv
    │       ├── olist_order_items_dataset.csv
    │       ├── olist_order_payments_dataset.csv
    │       ├── olist_order_reviews_dataset.csv
    │       ├── olist_customers_dataset.csv
    │       ├── olist_sellers_dataset.csv
    │       ├── olist_products_dataset.csv
    │       └── product_category_name_translation.csv
    │
    ├── sql/                         
    │   ├── creation.sql             creates the database structure
    │   ├── etl.sql                  loads, cleans and fills the warehouse
    │   ├── analyse.sql              answers the four questions
    │   └── quality_checks.sql       counts data problems and checks totals
    │
    ├── docs/
    │   ├── schema/
    │   │   ├── star_schema.drawio   editable schema
    │   │   └── star_schema.png      image for the report
    │   ├── justification.md         why we chose this design
    │   ├── data_quality.md          problem, count, treatment rule
    │   ├── interpretations.md       two sentences per result
    │   └── meeting_notes.md         decisions and next tasks
    │
    ├── dashboard/
    │   ├── olist.pbix               Power BI file
    │   └── screenshots/
    │       ├── direction.png        management page
    │       ├── operations.png       operations page
    │       └── clients_a_risque.png at-risk customers page
    │
    ├── ml/
    │   ├── training_set.sql         builds the learning table from the warehouse
    │   ├── mecontentement.ipynb     exploration, models and evaluation
    │   ├── score.py                 writes predictions into the warehouse
    │   └── models/                  saved models (not in git)
    │
    └── report/
        ├── rapport.pdf              final report, 8 pages max
        └── soutenance.pptx          presentation slides


## Watch out for
- A customer has a new ID for each order: use the unique ID.
- Some orders have no delivery date, and some products have no category.
- The AI model must only use information known at delivery.