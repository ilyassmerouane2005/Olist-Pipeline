# Olist BI — Pilotage d'une place de marché e-commerce

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-316192?style=flat&logo=postgresql&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.x-3776AB?style=flat&logo=python&logoColor=white)
![Scikit-Learn](https://img.shields.io/badge/Scikit--Learn-F7931E?style=flat&logo=scikit-learn&logoColor=white)
![Power BI](https://img.shields.io/badge/Power%20BI-F2C811?style=flat&logo=powerbi&logoColor=black)

Projet décisionnel complet (*end-to-end*) basé sur les données de la place de marché brésilienne **Olist**. Il couvre la conception d'un entrepôt de données sous **PostgreSQL**, l'alimentation via un pipeline **ETL SQL**, des analyses métier, la prédiction du mécontentement client par **Machine Learning** et la restitution interactive sous **Power BI**.

---

## Architecture du pipeline

```text
CSV Kaggle (data/raw)
        │
        ▼
PostgreSQL (olist_dw) ──► Modélisation DW & ETL (sql/) ──► Contrôles qualité & Analyses SQL
        │
        ▼
Machine Learning (ml/) ──► Entraînement & Scoring ──► Écriture dans dw.score_mecontentement
        │
        ▼
Power BI (dashbord/olist.pbix) ──► Tableaux de bord décisionnels & suivi du risque client
```

---

## Structure du projet

```text
Olist-Pipeline/
├── dashbord/
│   ├── screenshots/
│   │   ├── clients_a_risque.png  # Capture : suivi des clients à risque
│   │   ├── direction.png         # Capture : vue direction
│   │   └── operations.png        # Capture : vue opérations
│   └── olist.pbix                # Tableau de bord interactif Power BI
├── data/
│   ├── README.md                 # Instructions de téléchargement du jeu de données
│   └── raw/                      # Fichiers CSV bruts (à créer localement, ignoré par Git)
├── docs/
│   ├── schema/                   # Schémas de la base / entrepôt de données
│   ├── data_quality.md           # Documentation sur la qualité des données
│   ├── interpretations.md        # Interprétations des résultats et analyses
│   └── justification.md          # Justification des choix méthodologiques
├── ml/
│   ├── mecontentement.ipynb      # Exploration (EDA), entraînement et évaluation des modèles
│   ├── score.py                  # Calcul des scores de risque et écriture dans PostgreSQL
│   └── training_set.sql          # Requête SQL du jeu d'entraînement
├── report/
│   └── Rapport_BI_Olist.pdf      # Rapport final du projet
├── sql/
│   ├── analyse.sql               # Requêtes analytiques principales (KPI métier)
│   ├── analyse_complement.sql    # Analyses complémentaires approfondies
│   ├── creation.sql              # Création du schéma et des tables de l'entrepôt
│   ├── etl.sql                   # Chargement, nettoyage et transformation des données
│   └── quality_checks.sql        # Contrôles d'intégrité et de qualité des données
├── .gitignore                    # Fichiers exclus du suivi Git
├── README.md                     # Documentation principale du projet
└── design.md                     # Conception du projet et de l'entrepôt de données
```

---

## Prérequis

* **PostgreSQL** (avec les outils en ligne de commande `psql` et `createdb`)
* **Python 3** et `pip`
* **Power BI Desktop**

---

## Mise en place des données

1. Télécharger le jeu de données **Brazilian E-Commerce Public Dataset by Olist** sur Kaggle (voir [`data/README.md`](data/README.md)).
2. Placer l'ensemble des fichiers `.csv` dans le répertoire `data/raw/`.

---

## Guide d'exécution

Toutes les commandes ci-dessous doivent être exécutées **depuis la racine du projet**.

### 1. Construction de l'entrepôt de données et analyses SQL

```bash
# Création de la base de données
createdb -U postgres olist_dw

# Création du schéma et alimentation ETL
psql -U postgres -d olist_dw -v ON_ERROR_STOP=1 -f sql/creation.sql
psql -U postgres -d olist_dw -v ON_ERROR_STOP=1 -f sql/etl.sql

# Contrôles qualité et requêtes d'analyse
psql -U postgres -d olist_dw -f sql/quality_checks.sql
psql -U postgres -d olist_dw -f sql/analyse.sql
psql -U postgres -d olist_dw -f sql/analyse_complement.sql
```

### 2. Configuration et exécution du pipeline Machine Learning

Installer les dépendances Python (l'utilisation d'un environnement virtuel est recommandée) :

```bash
python -m venv .venv
# Windows : .venv\Scripts\activate
# macOS/Linux : source .venv/bin/activate

pip install pandas numpy scikit-learn sqlalchemy psycopg2-binary matplotlib seaborn jupyter
```

Configurer la chaîne de connexion `DB_URL` (en adaptant le mot de passe PostgreSQL) dans `ml/mecontentement.ipynb` et `ml/score.py`, puis exécuter :

```bash
# Exploration, entraînement et évaluation des modèles
jupyter notebook ml/mecontentement.ipynb

# Génération et insertion des scores dans dw.score_mecontentement
python ml/score.py
```

*(La requête de préparation des données d'entraînement est disponible dans [`ml/training_set.sql`](ml/training_set.sql).)*

Vérification rapide de l'alimentation en base :

```bash
psql -U postgres -d olist_dw -c "SELECT COUNT(*), ROUND(AVG(probability), 4) FROM dw.score_mecontentement;"
```

### 3. Visualisation sous Power BI

1. Ouvrir le fichier [`dashbord/olist.pbix`](dashbord/olist.pbix) avec **Power BI Desktop**.
2. Cliquer sur **Actualiser** après l'exécution de `ml/score.py` pour charger les données et les scores de mécontentement à jour.

---

## Aperçu du tableau de bord

### Direction
![Tableau de bord — Direction](dashbord/screenshots/direction.png)

### Opérations
![Tableau de bord — Opérations](dashbord/screenshots/operations.png)

### Clients à risque
![Tableau de bord — Clients à risque](dashbord/screenshots/clients_a_risque.png)

---

## Synthèse du modèle prédictif

* **Volume traité :** 95 832 commandes (87,19 % de clients satisfaits / **12,81 %** de clients mécontents).
* **Validation temporelle (80 % / 20 %) :**
  * Entraînement : `2016-09-15` → `2018-05-27` (76 665 lignes)
  * Test : `2018-05-27` → `2018-08-29` (19 167 lignes : 17 314 satisfaits, 1 853 mécontents)
  * Gestion du déséquilibre de classes via `class_weight="balanced"`.
* **Performances sur le jeu de test (classe `mécontent`) :**

| Modèle | Accuracy | Precision | Recall | F1-score | TP / FN / FP / TN |
| :--- | :---: | :---: | :---: | :---: | :---: |
| Decision Tree (`max_depth=5`) | 0.85 | 0.30 | **0.38** | 0.34 | 712 / 1 141 / 1 671 / 15 643 |
| Random Forest (`200` arbres, `max_depth=12`) | **0.86** | **0.32** | 0.37 | 0.34 | 684 / 1 169 / 1 444 / 15 870 |

* **Principaux facteurs explicatifs (Random Forest) :**
  * `delay_days` (jours de retard) : **30,38 %**
  * `is_late` (commande en retard) : **24,05 %**
  * `delivery_days` (durée totale de livraison) : **19,16 %**
  * `nb_items` (nombre d'articles) : **8,54 %**
  * `total_freight` (frais de livraison) : **6,05 %**
* **Sortie opérationnelle :** table `dw.score_mecontentement` contenant **95 832** scores (moyenne brute des probabilités : `0.4032`, relevée par l'usage de `class_weight="balanced"` ; à exploiter comme score de classement du risque ou à calibrer si un taux de probabilité réel est requis).

---

## Documentation & Rapport

* **Conception :** [`design.md`](design.md)
* **Schémas :** [`docs/schema/`](docs/schema/)
* **Qualité des données :** [`docs/data_quality.md`](docs/data_quality.md)
* **Interprétations :** [`docs/interpretations.md`](docs/interpretations.md)
* **Justifications :** [`docs/justification.md`](docs/justification.md)
* **Rapport complet (PDF) :** [`report/Rapport_BI_Olist.pdf`](report/Rapport_BI_Olist.pdf)

---

## Auteurs

| Auteur | Affiliation |
| :--- | :--- |
| **Merouane Ilyass** | ENSA Tétouan |
| **Louragli Mohamed Ali** | ENSA Tétouan |
| **Ibnsalah Dirar** | ENSA Tétouan |
| **Ouazzaba El Mehdi** | ENSA Tétouan |.
