# P4 - Auditer un environnement de données

Prototype local d'audit d'une base OLAP : import des données brutes, modélisation dans un schéma `olap` et requêtes d'audit.

## Fonctionnement

Le projet utilise PostgreSQL via Docker, avec la base `poc_olap` organisée en trois schémas :

| Schéma | Rôle | Contenu |
| --- | --- | --- |
| `raw` | Zone d'atterrissage | 6 tables texte issues des classeurs, sans contrainte ni transformation |
| `olap` | Modèle cible | `customers`, `employees`, `products`, `sales` et `logs` enrichie pour les opérations correctives |
| `audit` | Analyse et mesures correctives | Vues avant/après et vue unique d'alertes |

Le pipeline est découpé en trois phases numérotées, rejouables dans l'ordre :

- **PH1, analyse et modèle** : `00_reset_audit_schema.sql` nettoie les objets `audit` d'un état précédent ; `01_create_raw_tables.sql` recrée `raw` ; `02_create_olap_tables.sql` crée le modèle de base ; `03_load_olap_data.sql` charge clients, employés, produits et ventes ; `04_verify_raw_data.sql` et `05_verify_olap_data.sql` contrôlent les données ; `06_query_revenue.sql` rejoue les requêtes de chiffre d'affaires ;
- **PH2, logs et audit** : `sql/ph2/01_load_historical_logs.sql` charge les logs historiques ; `02_create_late_integration_views.sql` crée les vues avant/après ; `03_verify_historical_logs.sql`, `04_verify_log_anomalies.sql`, `05_verify_tickets.sql` et `06_analyze_late_integration.sql` contrôlent et analysent l'état historique ;
- **PH3, mesures correctives** : `sql/ph3/01_alter_tables.sql` est le seul fichier qui modifie les tables `olap.products` et `olap.logs` ; `02_create_audit_views.sql` adapte les vues et crée la vue des alertes ; `03_create_triggers.sql` met en place le contexte et les triggers ; `04_update_product_price.sql`, `05_insert_sale.sql` et `06_delete_employee.sql` contiennent les procédures métier ; `07_analyze_alerts.sql` restitue la vue unique des alertes en lecture seule ; `08_demo_operations.sql` joue des scénarios de démonstration valides et invalides.

Les données brutes et leurs constats restent conservés dans `raw`. La documentation détaillée est centralisée dans un wiki local servi par `make docs` sur http://localhost:8000/ : rapport d'audit, analyses organisées selon les phases de la mission et requêtes métier. Elle est écrite dans les fichiers Markdown de `docs/`. Les choix de mise en œuvre et les limites des mesures correctives sont décrits dans [le wiki](docs/analysis/corrective-measures.md).

Les scripts SQL privilégient une lecture directe : une requête par question, des étapes courtes nommées avec `WITH` et des conversions avec `CAST`. En PH3, la lecture du contexte de transaction et la journalisation d'un rejet sont regroupées dans des procédures techniques du schéma `audit` ; les triggers et les procédures métier restent les points d'entrée des écritures critiques.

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

`make import` crée `.env` si besoin, installe les dépendances, démarre PostgreSQL et pgAdmin, télécharge les classeurs, recrée `raw` et charge ses 6 tables. `make load-olap` reconstruit ensuite tout le prototype jusqu'à la PH3.

Pour tester les phases séparément, chaque cible de chargement reconstruit l'état demandé depuis `raw` :

```bash
make load-ph1 && make check-ph1   # état PH1 : données métier, sans logs ni mesures correctives
make load-ph2 && make check-ph2   # état PH2 : logs historiques et vues d'audit
make load-ph3                      # état PH3 : tables modifiées et mesures correctives appliquées
make analyze-ph3                  # lecture seule des alertes
make demo-ph3                     # scénarios de démonstration valides et invalides
```

`make load-ph2` et `make load-ph3` recréent d'abord les phases précédentes. `make load-olap` enchaîne toute la chaîne jusqu'à la PH3. Les commentaires juste au-dessus de chaque requête servent de titre dans DataGrip.

Attention : `load-ph1`, `load-ph2`, `load-ph3` et `load-olap` suppriment les données existantes de `olap` pour repartir de `raw`. `make reset-audit` reconstruit les objets `audit` et réapplique la PH3 sur un état déjà chargé, sans supprimer les lignes de `olap.logs`.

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
make create-olap  # PH1 : recrée le schéma olap de base et ses 5 tables
make load-ph1     # PH1 : recrée olap et charge les données métier
make check-ph1    # PH1 : contrôles raw, OLAP de base et chiffre d'affaires
make load-ph2     # PH2 : reconstruit PH1, charge les logs et crée les vues d'audit
make check-ph2    # PH2 : contrôles des logs, tickets et intégration tardive
make load-ph3     # PH3 : reconstruit PH2 et applique les mesures correctives
make analyze-ph3  # PH3 : lecture seule de la vue unique des alertes
make demo-ph3     # PH3 : joue les scénarios de démonstration valides et invalides
make load-olap    # reconstruit tout le prototype jusqu'à la PH3
make reset-audit  # reconstruit les objets audit et réapplique la PH3 sans supprimer olap.logs
make docs         # sert le wiki de documentation sur http://localhost:8000/
make docs-build   # génère le wiki statique dans site/ (ouvrable hors ligne)
make report-pdf   # exporte le rapport d'audit dans deliverables/Monin_Emmanuel_1_rapport-audit_122026.pdf
```

## Configuration

La configuration locale est dans `.env`, créé depuis `.env.example`. Les variables `DB_*` paramètrent la connexion PostgreSQL, `SOURCE_URL` et `LOGS_URL` les URL de téléchargement des classeurs. Les classeurs sont enregistrés dans `resources/` et ne sont pas versionnés.

## Structure

| Chemin | Rôle |
| --- | --- |
| `sql/ph1/` | PH1 : création raw et OLAP, chargement métier, contrôles et revenus |
| `sql/ph2/` | PH2 : chargement des logs, vues et analyses de l'intégration tardive |
| `sql/ph3/` | PH3 : modifications des tables, vues, triggers, procédures et alertes |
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
