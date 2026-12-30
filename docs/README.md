# Documentation

Ce dossier regroupe la documentation du projet, organisée par sujet.

| Dossier | Contenu |
| --- | --- |
| `architecture/` | [Architecture existante de l'entreprise](architecture/README.md). |
| `data/raw/` | [Analyse de l'extraction à plat](data/raw/README.md) : contenu, dictionnaire des données et relations entre les tables. |
| `data/olap/` | [Schéma relationnel cible](data/olap/README.md) du schéma `olap`. |
| `data/logs/` | [Logs de la base de données](data/logs/README.md) : format, contenu, écarts et croisement avec les données. |
| `queries/` | [Résultats du chiffre d'affaires](queries/revenue.md) du 14 août 2024 : total, top 10 des clients et part par employé. |

## Structure des fichiers

```text
docs/
├── README.md
├── architecture/
│   ├── architecture.mmd
│   ├── architecture.png
│   ├── architecture.svg
│   └── README.md
├── data/
│   ├── raw/
│   │   ├── dictionnaire-donnees.xlsx
│   │   ├── relations.mmd
│   │   ├── relations.png
│   │   ├── relations.svg
│   │   └── README.md
│   ├── olap/
│   │   ├── README.md
│   │   ├── schema-relationnel.mmd
│   │   ├── schema-relationnel.png
│   │   └── schema-relationnel.svg
│   └── logs/
│       └── README.md
└── queries/
    └── revenue.md
```
