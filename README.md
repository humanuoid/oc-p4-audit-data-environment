# P4 - Auditer un environnement de données

Audit d’une architecture de données existante, analyse des logs et recommandations pour améliorer la résilience des bases de données.

## Missions

1. Auditer l’architecture et les données de l’entreprise.
2. Analyser les logs de la base de données.
3. Faire des recommandations pour l’entreprise.

## Livrables

- Un support de présentation au format PPT.
- Un rapport d'audit au format PDF.

## POC OLAP

Le prototype local utilise PostgreSQL via Docker, avec la base `poc_olap` organisée en deux schémas : `raw` pour l'import brut du classeur Excel et `olap` pour le modèle relationnel cible.

L'approche, les choix d'import et l'organisation du POC sont décrits dans [docs/README.md](docs/README.md).

### Prérequis

- Docker avec Docker Compose
- `uv` pour l'environnement Python
- `make`
- Un accès réseau pour télécharger le classeur, uniquement s'il n'est pas déjà présent dans `Resources/`

### Démarrage rapide

Depuis la racine du projet :

```bash
make import
make load-olap
```

Ces commandes :

1. créent `.env` à partir de `.env.example` s'il est absent ;
2. installent les dépendances Python avec `uv sync` ;
3. démarrent PostgreSQL et pgAdmin avec `docker compose up -d --wait` ;
4. téléchargent le classeur s'il est absent, le lisent et importent les 5 feuilles dans le schéma `raw` ;
5. créent la base `poc_olap` si elle n'existe pas et vérifient les volumes chargés ;
6. recréent le schéma `olap`, créent ses 4 tables avec leurs contraintes et chargent leurs données depuis `raw`.

L'import est rejouable : le schéma `raw` est recréé dans une transaction et le schéma `olap` reste intact.

Le chargement du schéma `olap` est également rejouable. Attention : `make load-olap` supprime les tables et les données existantes dans `olap`, les recrée, puis les recharge depuis `raw`. Une exécution produit donc toujours le même résultat, sans doublon. Le schéma `raw` n'est pas modifié. La cible `make create-olap` reste disponible pour créer uniquement les 4 tables vides.

### Cibles Make

```bash
make help         # liste les cibles disponibles
make env          # crée .env depuis .env.example s'il est absent
make install      # installe les dépendances Python avec uv sync
make up           # démarre PostgreSQL et pgAdmin et attend qu'ils soient prêts
make import       # enchaîne env, install, up puis l'import dans raw
make create-olap  # recrée le schéma olap et crée ses 4 tables
make load-olap    # recrée le schéma olap et charge ses 4 tables depuis raw
```

### Configuration

La configuration locale se trouve dans `.env`, non versionné. Il est créé depuis `.env.example` par `make env` ou `make import`.

| Variable | Valeur par défaut | Rôle |
| --- | --- | --- |
| `DB_HOST` | `localhost` | Hôte PostgreSQL |
| `DB_PORT` | `5432` | Port PostgreSQL |
| `DB_USER` | `postgres` | Utilisateur PostgreSQL |
| `DB_PASSWORD` | `postgres` | Mot de passe PostgreSQL |
| `DB_NAME` | `poc_olap` | Base de données cible |
| `SOURCE_URL` | URL de la PJ2 dans `.env.example` | URL de téléchargement du classeur, utilisée seulement s'il est absent localement |

Le classeur est enregistré sous `Resources/Extraction cube OLAP - 2024.08.14.xlsx`. Ce fichier n'est pas versionné (`Resources/*.xlsx` est dans `.gitignore`).

### Services locaux

- PostgreSQL : `127.0.0.1:5432`, base `poc_olap`
- pgAdmin : `http://localhost:5050`

Les identifiants par défaut sont définis dans `compose.yml` et `.env.example`.

### Vérifier le prototype

Volumes attendus après l'import : 41 377 lignes pour `raw.vente_detail`, 18 040 pour `raw.produits`, 2 297 pour `raw.clients`, 1 999 pour `raw.calendrier` et 56 pour `raw.employe`.

Volumes attendus après `make load-olap` : 2 297 lignes pour `olap.customers`, 56 pour `olap.employees`, 18 040 pour `olap.products` et 41 377 pour `olap.sales`.

```sql
-- Tables du schéma raw
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'raw'
ORDER BY table_name;

-- Tables du schéma olap
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'olap'
ORDER BY table_name;

-- Volumes chargés dans raw
SELECT COUNT(*) AS lignes FROM raw.vente_detail;
SELECT COUNT(*) AS lignes FROM raw.produits;
SELECT COUNT(*) AS lignes FROM raw.clients;
SELECT COUNT(*) AS lignes FROM raw.calendrier;
SELECT COUNT(*) AS lignes FROM raw.employe;

-- Volumes chargés dans olap
SELECT COUNT(*) AS lignes FROM olap.customers;
SELECT COUNT(*) AS lignes FROM olap.employees;
SELECT COUNT(*) AS lignes FROM olap.products;
SELECT COUNT(*) AS lignes FROM olap.sales;

-- Exemple de lecture d'une colonne dont le nom contient un espace
SELECT "Date achat", "EAN"
FROM raw.vente_detail
LIMIT 5;
```

## Diagrammes Mermaid

Les schémas sont écrits en Mermaid dans `docs/architecture/` et `docs/data/`, puis rendus avec la CLI Mermaid installée via npm.

Prérequis : Node.js et npm.

```bash
npm install                     # installe la CLI Mermaid
npm run diagram                 # génère tous les diagrammes
npm run diagram:architecture    # schéma de l'architecture de l'entreprise
npm run diagram:raw             # relations entre les tables de l'extraction
npm run diagram:olap            # schéma relationnel du schéma olap
```

- Architecture : source `docs/architecture/architecture.mmd`, sorties `architecture.svg` et `architecture.png`, documentation `docs/architecture/README.md`.
- RAW : source `docs/data/RAW/relations.mmd`, sorties `relations.svg` et `relations.png`, documentation `docs/data/RAW/README.md`.
- OLAP : source `docs/data/OLAP/schema-relationnel.mmd`, sorties `schema-relationnel.svg` et `schema-relationnel.png`, documentation `docs/data/OLAP/README.md`.
