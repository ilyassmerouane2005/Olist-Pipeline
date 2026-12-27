from pathlib import Path
import numpy as np
import pandas as pd
from sqlalchemy import create_engine, text
from sklearn.compose import ColumnTransformer
from sklearn.impute import SimpleImputer
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder
from sklearn.ensemble import RandomForestClassifier

DB_URL = "postgresql+psycopg2://postgres:password@localhost:5432/olist_dw"
engine = create_engine(DB_URL)

sql_path = Path(__file__).parent / "training_set.sql"
df = pd.read_sql(sql_path.read_text(encoding="utf-8"), engine)

num_cols = [
    "delivery_days", "delay_days", "is_late",
    "total_price", "total_freight", "nb_items",
    "nb_sellers", "same_state", "max_installments"
]
cat_cols = ["main_category", "main_payment_type"]
feature_cols = num_cols + cat_cols

split_idx = int(len(df) * 0.80)
train_df = df.iloc[:split_idx]
test_df = df.iloc[split_idx:]

preprocessor = ColumnTransformer([
    ("num", SimpleImputer(strategy="median"), num_cols),
    ("cat", Pipeline([
        ("imputer", SimpleImputer(strategy="constant", fill_value="unknown")),
        ("ohe", OneHotEncoder(handle_unknown="ignore"))
    ]), cat_cols)
])

rf_pipe = Pipeline([
    ("prep", preprocessor),
    ("model", RandomForestClassifier(
        n_estimators=200, max_depth=12, min_samples_leaf=5,
        class_weight="balanced", random_state=42, n_jobs=-1
    ))
])
rf_pipe.fit(train_df[feature_cols], train_df["mecontent"])

proba_all = rf_pipe.predict_proba(test_df[feature_cols])[:, 1]
pred_all = (proba_all >= 0.5).astype(int)

scores_df = pd.DataFrame({
    "order_id": test_df["order_id"],
    "probability": np.round(proba_all, 4),
    "predicted_class": pred_all,
    "calculated_at": pd.Timestamp.now()
})

with engine.begin() as conn:
    conn.execute(text("TRUNCATE TABLE dw.score_mecontentement;"))

scores_df.to_sql(
    name="score_mecontentement",
    con=engine,
    schema="dw",
    if_exists="append",
    index=False,
    method="multi",
    chunksize=2000
)

print(f"{len(scores_df)} scores écrits dans dw.score_mecontentement.")