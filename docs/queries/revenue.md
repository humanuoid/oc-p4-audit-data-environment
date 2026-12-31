---
date: 2026-12-18
phase: "Phase 1 · Existant, périmètre et requêtes métier"
description: "Chiffre d'affaires du 14 août 2024 estimé à 284 243,88 € pour 41 377 ventes : total, top 10 des clients et répartition par employé."
---

# Chiffre d'affaires du 14 août 2024

Résultats des requêtes SQL de [revenue_queries.sql](../sql/queries/revenue_queries.sql), exécutées sur le prototype local `poc_olap` (schéma `olap`).

## Périmètre

- Les ventes sont filtrées sur le 14 août 2024 (`purchase_date = DATE '2024-08-14'`).
- Les 1 379 lignes intégrées tardivement le 15 août complètent des couples client-ticket déjà présents le 14 août : l'audit retient le 14 août comme date d'achat, hypothèse à confirmer, et les inclut dans les résultats.
- L'extraction ne contenant qu'une seule date d'achat, ce filtre donne les mêmes résultats que l'ensemble de l'échantillon.
- Le chiffre d'affaires est estimé comme la somme du prix catalogue des produits achetés, car la table `sales` ne comporte ni quantité ni montant.
- Les employés sont identifiés par leur pseudonyme (`EMP-001` à `EMP-056`).
- Un numéro de ticket peut être associé à plusieurs clients : les requêtes regroupent par client, employé ou date, jamais par numéro de ticket seul. Voir [l'analyse des tickets et des produits répétés](../analysis/ticket-uniqueness.md).

## 1. Chiffre d'affaires total

| Indicateur | Valeur |
| --- | ---: |
| Nombre de ventes | 41 377 |
| Chiffre d'affaires total | 284 243,88 € |

## 2. Top 10 des clients

| Rang | Client | Chiffre d'affaires |
| ---: | --- | ---: |
| 1 | `CUST-JNSOZSFORR88` | 846,86 € |
| 2 | `CUST-GM6VBAYAB8SF` | 666,86 € |
| 3 | `CUST-L2ST2JHI7K9O` | 644,18 € |
| 4 | `CUST-WU7ZKQJE4L17` | 608,93 € |
| 5 | `CUST-9WM83101QDTI` | 582,03 € |
| 6 | `CUST-ZMAOVX8XYGJY` | 576,39 € |
| 7 | `CUST-3K66CV0OHH7Q` | 571,44 € |
| 8 | `CUST-CG23SXJDRNYR` | 531,09 € |
| 9 | `CUST-D8IOFHVUFX3Y` | 477,35 € |
| 10 | `CUST-IHN1HQRI7PYJ` | 463,73 € |

Le 11e client réalise 429,45 € : il n'y a pas d'égalité à la 10e place.

## 3. Onzième client

La requête 3 complète le top 10 pour vérifier l'absence d'égalité à la 10e place.

| Rang | Client | Chiffre d'affaires |
| ---: | --- | ---: |
| 11 | `CUST-PYPWVAFWQZRX` | 429,45 € |

## 4. Chiffre d'affaires par employé

Les 56 employés ont réalisé au moins une vente.

| Rang | Employé | Chiffre d'affaires | Part |
| ---: | --- | ---: | ---: |
| 1 | `EMP-052` | 7 818,82 € | 2,75 % |
| 2 | `EMP-048` | 7 736,16 € | 2,72 % |
| 3 | `EMP-027` | 6 995,14 € | 2,46 % |
| 4 | `EMP-020` | 6 616,46 € | 2,33 % |
| 5 | `EMP-034` | 6 483,84 € | 2,28 % |
| 6 | `EMP-007` | 6 361,22 € | 2,24 % |
| 7 | `EMP-016` | 6 133,34 € | 2,16 % |
| 8 | `EMP-005` | 6 112,37 € | 2,15 % |
| 9 | `EMP-046` | 6 111,18 € | 2,15 % |
| 10 | `EMP-043` | 6 094,62 € | 2,14 % |
| 11 | `EMP-014` | 5 989,84 € | 2,11 % |
| 12 | `EMP-008` | 5 936,36 € | 2,09 % |
| 13 | `EMP-053` | 5 909,73 € | 2,08 % |
| 14 | `EMP-018` | 5 827,75 € | 2,05 % |
| 15 | `EMP-015` | 5 734,83 € | 2,02 % |
| 16 | `EMP-042` | 5 705,28 € | 2,01 % |
| 17 | `EMP-036` | 5 567,78 € | 1,96 % |
| 18 | `EMP-009` | 5 557,84 € | 1,96 % |
| 19 | `EMP-040` | 5 513,15 € | 1,94 % |
| 20 | `EMP-030` | 5 490,30 € | 1,93 % |
| 21 | `EMP-021` | 5 490,26 € | 1,93 % |
| 22 | `EMP-006` | 5 450,27 € | 1,92 % |
| 23 | `EMP-055` | 5 363,58 € | 1,89 % |
| 24 | `EMP-013` | 5 345,16 € | 1,88 % |
| 25 | `EMP-044` | 5 315,51 € | 1,87 % |
| 26 | `EMP-047` | 5 220,68 € | 1,84 % |
| 27 | `EMP-049` | 5 187,41 € | 1,82 % |
| 28 | `EMP-026` | 5 187,01 € | 1,82 % |
| 29 | `EMP-032` | 5 146,52 € | 1,81 % |
| 30 | `EMP-037` | 5 128,45 € | 1,80 % |
| 31 | `EMP-050` | 5 013,37 € | 1,76 % |
| 32 | `EMP-022` | 4 941,48 € | 1,74 % |
| 33 | `EMP-011` | 4 775,66 € | 1,68 % |
| 34 | `EMP-017` | 4 658,91 € | 1,64 % |
| 35 | `EMP-056` | 4 638,77 € | 1,63 % |
| 36 | `EMP-004` | 4 621,61 € | 1,63 % |
| 37 | `EMP-010` | 4 613,51 € | 1,62 % |
| 38 | `EMP-002` | 4 597,93 € | 1,62 % |
| 39 | `EMP-045` | 4 577,33 € | 1,61 % |
| 40 | `EMP-039` | 4 512,28 € | 1,59 % |
| 41 | `EMP-054` | 4 426,20 € | 1,56 % |
| 42 | `EMP-001` | 4 410,01 € | 1,55 % |
| 43 | `EMP-019` | 4 395,59 € | 1,55 % |
| 44 | `EMP-025` | 4 333,48 € | 1,52 % |
| 45 | `EMP-012` | 4 232,00 € | 1,49 % |
| 46 | `EMP-041` | 4 223,81 € | 1,49 % |
| 47 | `EMP-029` | 4 150,37 € | 1,46 % |
| 48 | `EMP-035` | 3 902,65 € | 1,37 % |
| 49 | `EMP-023` | 3 852,21 € | 1,36 % |
| 50 | `EMP-028` | 3 851,00 € | 1,35 % |
| 51 | `EMP-024` | 3 728,54 € | 1,31 % |
| 52 | `EMP-003` | 3 558,79 € | 1,25 % |
| 53 | `EMP-051` | 3 170,83 € | 1,12 % |
| 54 | `EMP-031` | 3 001,75 € | 1,06 % |
| 55 | `EMP-033` | 2 798,76 € | 0,98 % |
| 56 | `EMP-038` | 2 726,18 € | 0,96 % |

## 5. Répartition par date d'achat

| Date d'achat | Nombre de ventes | Chiffre d'affaires |
| --- | ---: | ---: |
| 2024-08-14 | 41 377 | 284 243,88 € |

## Références

- [Requêtes SQL](../sql/queries/revenue_queries.sql)
- [Analyse de l'intégration tardive](../analysis/late-integration.md)
- [Vues avant/après intégration tardive](../sql/audit/late_integration_views.sql)
- [Analyse SQL de l'intégration tardive](../sql/audit/late_integration_analysis.sql)
- [Analyse des logs](../data/logs/logs-analysis.md)
- [Analyse des tickets et des produits répétés](../analysis/ticket-uniqueness.md)
- [Rapport de synthèse](../audit-report.md)
- [Schéma OLAP](../data/olap/olap-schema.md)
