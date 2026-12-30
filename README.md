# Olist BI : piloter une place de marché

Entrepôt PostgreSQL, analyses SQL, tableau de bord Power BI et prédiction du mécontentement.

## Prérequis
PostgreSQL (avec `psql`), Python 3, Power BI Desktop.

## Données
Télécharger le jeu Kaggle et placer les CSV dans `data/raw/` (voir `data/README.md`).

## Exécution (depuis la racine du projet)
```
createdb -U postgres olist_dw
psql -U postgres -d olist_dw -v ON_ERROR_STOP=1 -f sql/creation.sql
psql -U postgres -d olist_dw -v ON_ERROR_STOP=1 -f sql/etl.sql
psql -U postgres -d olist_dw -f sql/quality_checks.sql
psql -U postgres -d olist_dw -f sql/analyse.sql
psql -U postgres -d olist_dw -f sql/analyse_complement.sql
```

## Modèle
```
pip install pandas numpy scikit-learn sqlalchemy psycopg2-binary matplotlib seaborn jupyter
jupyter notebook ml/mecontentement.ipynb
python ml/score.py
```
La connexion est définie par `DB_URL` dans `ml/score.py` et dans le notebook : adapter le mot de passe.

## Tableau de bord
Ouvrir `dashbord/olist.pbix`, puis actualiser après l'exécution de `score.py`.