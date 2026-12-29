# P4 - Auditer un environnement de données

Prototype local d'audit d'une base OLAP : import des données brutes, modélisation dans un schéma `olap` et requêtes d'audit.

## Fonctionnement

Le projet utilise PostgreSQL via Docker, avec la base `poc_olap` organisée en deux schémas :

| Schéma | Rôle | Contenu |
| --- | --- | --- |
| `raw` | Zone d'atterrissage | 6 tables texte issues des classeurs, sans contrainte ni transformation |
| `olap` | Modèle cible | `customers`, `employees`, `products`, `sales` et `logs` (table d'audit créée, pas encore chargée) |

Le pipeline sépare la structure et les données :

- `sql/raw/create_tables.sql` recrée le schéma `raw` et ses 6 tables ;
- `src/ingestion/download_sources.py` télécharge les classeurs absents ;
- `src/ingestion/import_raw.py` charge les classeurs dans `raw` ;
- `sql/olap/create_tables.sql` et `sql/olap/load_data.sql` créent et chargent le schéma `olap` depuis `raw`.

La documentation détaillée se trouve dans [docs/README.md](docs/README.md), avec notamment les [données brutes](docs/data/raw/README.md), le [schéma olap](docs/data/olap/README.md) et les [résultats du chiffre d'affaires](docs/queries/revenue.md).

## Prérequis

- Docker avec Docker Compose
- `uv`
- `make`
- Node.js et npm pour le support de présentation et les diagrammes
- Un accès réseau pour télécharger les classeurs s'ils ne sont pas déjà dans `resources/`

## Démarrage rapide

```bash
make import
make load-olap
```

`make import` crée `.env` si besoin, installe les dépendances, démarre PostgreSQL et pgAdmin, télécharge les classeurs, recrée `raw` et charge ses 6 tables. `make load-olap` recrée ensuite `olap` et charge ses 4 tables métier depuis `raw`.

Attention : ces commandes suppriment les données existantes des schémas qu'elles recréent.

Services locaux :

- PostgreSQL : `127.0.0.1:5432`, base `poc_olap`
- pgAdmin : `http://localhost:5050`

## Commandes utiles

```bash
make help         # liste les cibles disponibles
make download     # télécharge les classeurs source s'ils sont absents
make create-raw   # recrée le schéma raw et ses 6 tables
make import-raw   # recrée raw et charge les classeurs
make import       # enchaîne download, create-raw et import-raw
make create-olap  # recrée le schéma olap et ses 5 tables
make load-olap    # recrée olap et charge ses 4 tables métier
```

## Configuration

La configuration locale est dans `.env`, créé depuis `.env.example`. Les variables `DB_*` paramètrent la connexion PostgreSQL, `SOURCE_URL` et `LOGS_URL` les URL de téléchargement des classeurs. Les classeurs sont enregistrés dans `resources/` et ne sont pas versionnés.

## Structure

| Chemin | Rôle |
| --- | --- |
| `sql/raw/` | Création des tables brutes |
| `sql/olap/` | Création et chargement du modèle olap |
| `sql/audit/` | Vérifications SQL et contrôles de présence des données |
| `sql/queries/` | Requêtes métier |
| `src/ingestion/` | Téléchargement des sources et import dans `raw` |
| `docs/` | Analyses, schémas et résultats |
| `resources/` | Classeurs et fichiers fournis |
| `presentation/` | Support de présentation reveal.js |
| `deliverables/` | Livrables finaux, non versionnés |

## Support de présentation et diagrammes

```bash
npm install
make slides-vendor  # prépare reveal.js et les polices
make slides         # sert le support sur http://localhost:4173/
make slides-pdf     # ouvre le support pour l'export PDF
npm run diagram     # régénère les schémas Mermaid
```
