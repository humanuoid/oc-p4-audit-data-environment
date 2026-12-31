---
description: "Accueil du wiki de l'audit P4 : mission, fil de lecture par phase et commandes du projet."
---

# Audit d'un environnement de données

Prototype local d'audit d'une base OLAP : import des données brutes,
modélisation dans un schéma `olap` et requêtes d'audit, sur une base
PostgreSQL `poc_olap` organisée en trois schémas : `raw` (données brutes
à plat), `olap` (modèle cible) et `audit` (vues avant/après intégration
tardive).

## Fil de lecture

La documentation suit les phases de la mission, dans l'ordre de
l'enquête :

1. **PH1 : Auditer l'architecture et les données**
   - [Architecture de l'entreprise](architecture/current-architecture.md)
   - [Extraction à plat](data/raw/raw-data.md)
   - [Schéma relationnel OLAP](data/olap/olap-schema.md)
   - [Chiffre d'affaires du 14 août](queries/revenue.md)
2. **PH2 : Analyser les logs**
   - [Logs de la base](data/logs/logs-analysis.md)
   - [Intégration tardive du 15 août](analysis/late-integration.md)
   - [Tickets et produits répétés](analysis/ticket-uniqueness.md)
3. **PH3 : Faire des recommandations**
   - [Rapport d'audit](audit-report.md) : le rapport complet et concis,
     constats, recommandations et plan d'action.

## Commandes du projet

```bash
make import      # télécharge les sources, recrée raw et charge ses 6 tables
make load-olap   # recrée olap, charge ses tables et crée les vues d'audit
make audit-sql   # rejoue tous les contrôles SQL en lecture seule
make docs        # sert ce wiki sur http://localhost:8000/
make report-pdf  # génère le rapport d'audit en PDF dans deliverables/
make slides      # sert le support de présentation reveal.js
```

La liste complète des cibles est affichée par `make help`. Attention : les
cibles de chargement suppriment les données existantes des schémas qu'elles
recréent.

## À propos de ce wiki

- Les fichiers Markdown de `docs/` sont la source de vérité : ce site
  n'est qu'une couche de lecture, servie par `make docs` et générée hors
  ligne par `make docs-build` dans `site/`.
- Les schémas sont générés en SVG depuis les sources Mermaid
  (`npm run diagram`) et intégrés aux pages ; les sources `.mmd` sont
  conservées à côté.
- Les liens vers les scripts SQL pointent vers une copie générée dans
  `docs/sql/` (ignorée par git, recréée par `make docs`) ; les sources
  restent dans `sql/`.
