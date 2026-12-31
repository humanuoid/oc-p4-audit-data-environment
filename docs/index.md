# Audit d'un environnement de données — wiki de documentation

Bienvenue sur le wiki du projet **P4** : un prototype local d'audit d'une base
OLAP, construit autour d'une base PostgreSQL `poc_olap` organisée en trois
schémas — `raw` (données brutes à plat), `olap` (modèle cible) et `audit`
(vues avant/après intégration tardive).

Ce wiki centralise toute la documentation de l'enquête : analyses, constats,
schémas, requêtes et résultats. Les fichiers Markdown de `docs/` restent la
source de vérité ; ce site n'est qu'une couche de lecture.

## Par où commencer

- [Rapport de synthèse](audit-report.md) : la vue d'ensemble de l'audit —
  chronologie, faits mesurés, hypothèses et questions ouvertes.
- [Journal de l'enquête](journal.md) : la chronologie des documents,
  générée automatiquement à partir des métadonnées de chaque fichier.
- [Architecture de l'entreprise](architecture/current-architecture.md) :
  l'existant documenté dans la mission.
- [Extraction à plat](data/raw/raw-data.md), [schéma OLAP](data/olap/olap-schema.md)
  et [logs de la base](data/logs/logs-analysis.md) : les données et leurs constats.
- [Analyses](analysis/late-integration.md) : intégration tardive du 15 août et
  [tickets partagés](analysis/ticket-uniqueness.md).
- [Chiffre d'affaires du 14 août](queries/revenue.md) : les requêtes métier
  et leurs résultats.

## Commandes du projet

```bash
make import      # télécharge les sources, recrée raw et charge ses 6 tables
make load-olap   # recrée olap, charge ses tables et crée les vues d'audit
make audit-sql   # rejoue tous les contrôles SQL en lecture seule
make docs        # sert ce wiki sur http://localhost:8000/
make docs-build  # génère le wiki statique dans site/ (ouvrable hors ligne)
make slides      # sert le support de présentation reveal.js
```

La liste complète des cibles est affichée par `make help`. Attention : les
cibles de chargement suppriment les données existantes des schémas qu'elles
recréent.

## Comment fonctionne ce wiki

- La documentation est écrite dans les fichiers Markdown de `docs/`,
  organisés par sujet — pas de numérotation.
- Chaque fichier porte trois métadonnées discrètes en en-tête : `date`
  (dans l'enquête), `phase` et `description`. Elles alimentent la recherche
  et le [journal](journal.md) ; un nouveau fichier daté y apparaît
  automatiquement.
- Les schémas sont écrits en [Mermaid](architecture/current-architecture.md)
  et rendus directement dans les pages.
- Les liens vers les scripts SQL (`sql/`) pointent vers une copie générée
  dans `docs/sql/` ; les sources restent dans `sql/`.

Le détail est dans [à propos de cette documentation](documentation.md).
