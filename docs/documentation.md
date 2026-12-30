# Documentation

Ce dossier regroupe la documentation du projet, organisée par sujet.

| Dossier | Contenu |
| --- | --- |
| `architecture/` | [Architecture existante de l'entreprise](architecture/current-architecture.md). |
| `data/raw/` | [Analyse de l'extraction à plat](data/raw/raw-data.md) : contenu, dictionnaire des données et relations entre les tables. |
| `data/olap/` | [Schéma relationnel cible](data/olap/olap-schema.md) du schéma `olap`. |
| `data/logs/` | [Logs de la base de données](data/logs/logs-analysis.md) : format, contenu, écarts et croisement avec les données. |
| `analysis/` | [Analyse de l'intégration tardive](analysis/late-integration.md) du 15 août 2024 : preuves par le ticket, états avant/après et impact. |
| `queries/` | [Résultats du chiffre d'affaires](queries/revenue.md) du 14 août 2024 : total, top 10 des clients et part par employé. |

## Structure des fichiers

```text
docs/
├── documentation.md
├── architecture/
│   ├── architecture.mmd
│   ├── architecture.png
│   ├── architecture.svg
│   └── current-architecture.md
├── data/
│   ├── raw/
│   │   ├── dictionnaire-donnees.xlsx
│   │   ├── relations.mmd
│   │   ├── relations.png
│   │   ├── relations.svg
│   │   └── raw-data.md
│   ├── olap/
│   │   ├── olap-schema.md
│   │   ├── schema-relationnel.mmd
│   │   ├── schema-relationnel.png
│   │   └── schema-relationnel.svg
│   └── logs/
│       └── logs-analysis.md
├── analysis/
│   └── late-integration.md
└── queries/
    └── revenue.md
```
