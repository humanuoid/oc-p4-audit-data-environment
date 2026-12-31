---
description: "Accueil du wiki de l'audit P4 : mission, fil de lecture par phase et commandes du projet."
---

# Audit d'un environnement de données

Prototype local d'audit d'une base OLAP : import des données brutes,
modélisation dans un schéma `olap` et requêtes d'audit, sur une base
PostgreSQL `poc_olap` organisée en trois schémas : `raw` (données brutes
à plat), `olap` (modèle cible et journal enrichi) et `audit` (vues d'analyse
et vue unique d'alertes).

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
   - [Mesures correctives du prototype](analysis/corrective-measures.md) :
     validation, transactions, triggers, journal, vérifications et alertes.

## Commandes du projet

```bash
make import      # télécharge les sources, recrée raw et charge ses 6 tables
make load-ph1    # PH1 : modèle et données métier
make check-ph1   # PH1 : contrôles et chiffre d'affaires
make load-ph2    # PH2 : logs historiques et audit
make check-ph2   # PH2 : contrôles des logs et intégration tardive
make load-ph3    # PH3 : mesures correctives
make analyze-ph3 # PH3 : lecture seule des alertes
make demo-ph3    # PH3 : scénarios de démonstration valides et invalides
make load-olap   # enchaîne PH1, PH2 et PH3
make docs        # sert ce wiki sur http://localhost:8000/
make report-pdf  # génère le rapport d'audit en PDF dans deliverables/
make slides      # sert le support de présentation reveal.js
```

La liste complète des cibles est affichée par `make help`. Chaque cible
`load-ph1`, `load-ph2` ou `load-ph3` reconstruit l'état de la phase demandée
depuis `raw`.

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
