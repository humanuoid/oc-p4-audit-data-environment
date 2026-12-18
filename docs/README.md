# POC OLAP : approche et organisation

Ce document décrit la démarche et les choix du POC local mis en place pour auditer la base OLAP de SuperSmartMarket (projet P4).

Les instructions techniques pour initialiser le projet, lancer l'import et vérifier les données se trouvent dans le [README](../README.md).

## Objectif

Disposer d'une base PostgreSQL locale, reproductible, contenant :

- une couche brute fidèle au fichier fourni par l'entreprise ;
- une couche modélisée, prête pour les requêtes SQL de vérification du chiffre d'affaires et, plus tard, l'analyse des logs et les mesures correctives.

## Organisation des données

Une seule base PostgreSQL : `poc_olap`.

Elle contient deux schémas :

| Schéma | Rôle | Contenu |
| --- | --- | --- |
| `raw` | Zone d'atterrissage | 5 tables texte issues directement des feuilles du classeur, sans contrainte ni transformation |
| `olap` | Modèle cible | 4 tables : les dimensions `customers`, `employees`, `products` et la table de faits `sales`, décrites dans [docs/data/OLAP/README.md](data/OLAP/README.md) |

Le script [data/OLAP/create_tables.sql](data/OLAP/create_tables.sql), exécuté par `make create-olap`, recrée le schéma `olap` et crée les quatre tables avec leurs contraintes. Le script [data/OLAP/load_data.sql](data/OLAP/load_data.sql), exécuté par `make load-olap`, charge ensuite ces tables depuis `raw`.

## Organisation de la documentation

| Dossier | Contenu |
| --- | --- |
| `architecture/` | Architecture existante de l'entreprise. |
| `data/RAW/` | Analyse de l'extraction à plat : contenu, dictionnaire des données, relations entre les tables et requêtes de vérification. |
| `data/OLAP/` | Schéma relationnel cible du schéma `olap` et son chargement depuis `raw`. |

## Source des données

Le fichier source est la PJ2 de la mission 1 : `Extraction à plat de la base de données OLAP`.

- URL : `https://s3.eu-west-1.amazonaws.com/course.oc-static.com/projects/922_Data+Engineer/922_P4/Copie+de+Extraction+cube+OLAP+-+14+aout+2024.xlsx`
- Nom local canonique : `Resources/Extraction cube OLAP - 2024.08.14.xlsx`
- Le fichier n'est pas versionné : `Resources/*.xlsx` est dans `.gitignore`.
- S'il est déjà présent dans `Resources/`, il est réutilisé. Sinon, le script le télécharge avec `requests` et un timeout, puis l'enregistre sous son nom local canonique.

Le classeur contient 5 feuilles, qui correspondent à 5 tables brutes :

| Feuille | Table `raw` | Colonnes | Lignes |
| --- | --- | --- | --- |
| `Vente Détail` | `raw.vente_detail` | 6 | 41 377 |
| `Produits` | `raw.produits` | 5 | 18 040 |
| `Clients` | `raw.clients` | 2 | 2 297 |
| `Calendrier` | `raw.calendrier` | 8 | 1 999 |
| `Employé` | `raw.employe` | 7 | 56 |

## Choix pour l'import brut

- **Une table par feuille**, nommée en minuscules sans accent.
- **Colonnes d'origine conservées telles quelles**, y compris les majuscules, espaces et l'orthographe `CUSTUMER_ID`. En SQL, les noms qui contiennent des majuscules ou des espaces doivent être mis entre guillemets, par exemple `SELECT "Date achat" FROM raw.vente_detail;`.
- **Toutes les colonnes sont de type `text`** : aucune conversion de date ou de nombre n'est faite dans `raw`. Les entiers sont écrits sans décimale inutile et les dates restent des numéros de série Excel (`45518` pour le 14/08/2024). Les conversions seront faites explicitement dans `olap`.
- **Colonnes et lignes vides ignorées** : les colonnes sans en-tête et les lignes entièrement vides ne sont pas importées. Les cellules vides deviennent `NULL`.
- **Aucune contrainte** dans `raw` : pas de clé primaire, pas de clé étrangère, pas de typage métier.

## Reproductibilité

Le script `scripts/import_raw.py`, exposé par la cible `make import`, est le point d'entrée unique. À chaque exécution, il :

1. récupère le classeur source : s'il est déjà présent dans `Resources/`, il est réutilisé ; sinon il est téléchargé ;
2. lit les 5 feuilles en conservant les valeurs brutes ;
3. crée la base `poc_olap` si elle n'existe pas ;
4. recrée entièrement le schéma `raw` et charge les 5 tables dans une transaction ;
5. vérifie le nombre de lignes chargées par rapport au nombre de lignes lues ;
6. laisse le schéma `olap` intact.

En cas d'erreur pendant l'import, la transaction est annulée et l'état précédent de `raw` est conservé. Une deuxième exécution produit donc le même résultat, sans doublon.

La cible `make create-olap` exécute ensuite [data/OLAP/create_tables.sql](data/OLAP/create_tables.sql). Elle recrée le schéma `olap` et ses quatre tables dans une transaction, sans modifier `raw`. Toute donnée déjà présente dans `olap` est supprimée.

La cible `make load-olap` dépend de `make create-olap` : elle recrée les quatre tables vides, puis exécute [data/OLAP/load_data.sql](data/OLAP/load_data.sql) dans une transaction pour les charger depuis `raw`. Elle est rejouable et produit le même résultat, sans doublon. Le schéma `raw` n'est pas modifié. Si le chargement échoue, ses insertions sont annulées, mais les données `olap` précédentes ont déjà été supprimées par la recréation des tables.

## Structure des fichiers

```text
.
├── .env.example
├── .gitignore
├── Makefile
├── README.md
├── compose.yml
├── docs/
│   ├── README.md
│   ├── architecture/
│   │   ├── architecture.mmd
│   │   ├── architecture.png
│   │   ├── architecture.svg
│   │   └── README.md
│   └── data/
│       ├── RAW/
│       │   ├── Dictionnaire des données.xlsx
│       │   ├── relations.mmd
│       │   ├── relations.png
│       │   ├── relations.svg
│       │   ├── README.md
│       │   └── verifications.sql
│       └── OLAP/
│           ├── create_tables.sql
│           ├── load_data.sql
│           ├── README.md
│           ├── schema-relationnel.mmd
│           ├── schema-relationnel.png
│           └── schema-relationnel.svg
├── pyproject.toml
├── uv.lock
├── scripts/
│   └── import_raw.py
└── Resources/
    ├── Extraction cube OLAP - 2024.08.14.xlsx   (téléchargé, ignoré par git)
    └── ...
```

## Étapes suivantes

1. Répondre aux questions d'Hugo avec des requêtes SQL : chiffre d'affaires du 14 août, top 10 des clients, part du chiffre d'affaires par employé.
2. Intégrer `Logs.xlsx` et analyser les modifications de la base.
3. Ajouter les mesures correctives dans le prototype : clés étrangères, contraintes, triggers, procédures stockées.
