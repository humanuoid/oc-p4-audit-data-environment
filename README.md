# P4 - Auditer un environnement de données

Prototype local d'audit d'une base OLAP : import des données brutes, modélisation dans un schéma `olap` et requêtes d'audit.

## Fonctionnement

Le projet utilise PostgreSQL via Docker, avec la base `poc_olap` organisée en trois schémas :

| Schéma | Rôle | Contenu |
| --- | --- | --- |
| `raw` | Zone d'atterrissage | 6 tables texte issues des classeurs, sans contrainte ni transformation |
| `olap` | Modèle cible | `customers`, `employees`, `products`, `sales` et `logs` |
| `audit` | Analyse de l'intégration tardive | Vues avant/après intégration et rapprochement des ventes |

Le pipeline sépare la structure et les données :

- `sql/raw/create_tables.sql` recrée le schéma `raw` et ses 6 tables ;
- `src/ingestion/download_sources.py` télécharge les classeurs absents ;
- `src/ingestion/import_raw.py` charge les classeurs dans `raw` ;
- `sql/olap/create_tables.sql` et `sql/olap/load_data.sql` créent et chargent le schéma `olap` depuis `raw` ;
- `sql/audit/late_integration_views.sql` crée les vues avant/après intégration tardive dans `audit` et `sql/audit/late_integration_analysis.sql` rejoue l'analyse.

Les données brutes et leurs constats restent conservés dans `raw`. La documentation détaillée est centralisée dans un wiki local servi par `make docs` sur http://localhost:8000/ : rapport d'audit, analyses organisées selon les phases de la mission et requêtes métier. Elle est écrite dans les fichiers Markdown de `docs/`.

## Prérequis

- Docker avec Docker Compose
- `uv`
- `make`
- Node.js et npm pour le support de présentation et les diagrammes
- Google Chrome ou Chromium pour l'export PDF du rapport
- Un accès réseau pour télécharger les classeurs s'ils ne sont pas déjà dans `resources/`

## Démarrage rapide

```bash
make import
make load-olap
```

`make import` crée `.env` si besoin, installe les dépendances, démarre PostgreSQL et pgAdmin, télécharge les classeurs, recrée `raw` et charge ses 6 tables. `make load-olap` recrée ensuite `olap`, charge ses 5 tables depuis `raw` et recrée les vues avant/après de l'intégration tardive dans `audit`.

Après ces deux chargements, `make audit-sql` rejoue les contrôles de `raw`, `olap`, des tickets, des logs, de l'intégration tardive et du chiffre d'affaires. Les commentaires juste au-dessus de chaque requête servent de titre dans DataGrip.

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
make load-olap    # recrée olap, charge raw et crée les vues avant/après intégration tardive
make analyze-late-integration  # rejoue l'analyse SQL avant/après de l'intégration tardive
make audit-sql    # rejoue tous les contrôles SQL en lecture seule sur une base chargée
make docs         # sert le wiki de documentation sur http://localhost:8000/
make docs-build   # génère le wiki statique dans site/ (ouvrable hors ligne)
make report-pdf   # exporte le rapport d'audit dans deliverables/Monin_Emmanuel_1_rapport-audit_122026.pdf
```

## Configuration

La configuration locale est dans `.env`, créé depuis `.env.example`. Les variables `DB_*` paramètrent la connexion PostgreSQL, `SOURCE_URL` et `LOGS_URL` les URL de téléchargement des classeurs. Les classeurs sont enregistrés dans `resources/` et ne sont pas versionnés.

## Structure

| Chemin | Rôle |
| --- | --- |
| `sql/raw/` | Création des tables brutes |
| `sql/olap/` | Création et chargement du modèle olap |
| `sql/audit/` | Vérifications SQL, contrôles de présence, tickets et analyse avant/après de l'intégration tardive |
| `sql/queries/` | Requêtes métier |
| `src/ingestion/` | Téléchargement des sources et import dans `raw` |
| `src/report/` | Export PDF du rapport d'audit depuis `docs/audit-report.md` |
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

## Export du rapport d'audit en PDF

Le rapport source est la page [`docs/audit-report.md`](docs/audit-report.md) du wiki,
classée dans la phase 3. La commande `make report-pdf` génère
`deliverables/Monin_Emmanuel_1_rapport-audit_122026.pdf` avec une page de garde, un
sommaire, les neuf sections du modèle et une pagination. Elle utilise Python
Markdown pour produire le HTML et Google Chrome en mode headless pour l'impression
PDF. Définir `CHROME_BIN` si Chrome ou Chromium n'est pas au chemin habituel.
