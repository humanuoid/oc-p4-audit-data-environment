---
description: Organisation du dossier docs, conventions d'écriture et fonctionnement du wiki MkDocs.
---

# Documentation

Ce dossier regroupe la documentation du projet, organisée par sujet. Elle se
lit comme un wiki : `make docs` la sert sur http://localhost:8000/ avec
recherche plein texte et navigation, et `make docs-build` génère un site
statique ouvrable hors ligne dans `site/`.

Les fichiers Markdown restent la source de vérité : le site n'est qu'une
couche de lecture, sans numérotation ni duplication.

## Organisation

| Dossier | Contenu |
| --- | --- |
| Racine | [Accueil](index.md), [rapport de synthèse](audit-report.md) et [journal de l'enquête](journal.md) (généré). |
| `architecture/` | [Architecture existante de l'entreprise](architecture/current-architecture.md). |
| `data/raw/` | [Analyse de l'extraction à plat](data/raw/raw-data.md) : contenu, dictionnaire des données et relations entre les tables. |
| `data/olap/` | [Schéma relationnel cible](data/olap/olap-schema.md) du schéma `olap`. |
| `data/logs/` | [Logs de la base de données](data/logs/logs-analysis.md) : format, contenu, écarts et croisement avec les données. |
| `analysis/` | [Analyse de l'intégration tardive](analysis/late-integration.md) du 15 août 2024 et [analyse des tickets et des produits répétés](analysis/ticket-uniqueness.md). |
| `queries/` | [Résultats du chiffre d'affaires](queries/revenue.md) du 14 août 2024 : total, top 10 des clients et part par employé. |

## Conventions d'écriture

- Chaque fichier d'analyse porte trois métadonnées dans son en-tête YAML :
  `date` (étape de l'enquête), `phase` et `description`. Un fichier daté
  apparaît automatiquement dans le [journal](journal.md) ; une page sans
  `date` (accueil, cette page) en est exclue.
- Les schémas sont écrits en Mermaid et rendus directement dans les pages ;
  les sources `.mmd` sont conservées à côté.
- Les liens vers les scripts SQL pointent vers une copie générée dans
  `docs/sql/` (ignorée par git, recréée par `make docs`) ; les sources
  restent dans `sql/`.
- `docs/journal.md` et `docs/sql/` sont produits par
  `src/docs/generate_wiki_extras.py` : ne pas les éditer à la main.

## Structure des fichiers

```text
docs/
├── index.md
├── documentation.md
├── audit-report.md
├── journal.md (généré)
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
│   ├── late-integration.md
│   └── ticket-uniqueness.md
└── queries/
    └── revenue.md
```
