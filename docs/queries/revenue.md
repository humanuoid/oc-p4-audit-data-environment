---
description: "Chiffre d'affaires du 14 août 2024 estimé à 284 243,88 € pour 41 377 ventes : total, top 10 des clients et répartition par employé."
---

# Chiffre d'affaires du 14 août 2024

Résultats des requêtes de
[revenue_queries.sql](../sql/queries/revenue_queries.sql), exécutées sur
le prototype `poc_olap` (schéma `olap`). Réponses aux trois
confirmations demandées dans la mission partie 1.

## Périmètre

- Ventes du 14 août 2024, la seule date d'achat de l'extraction.
- Le chiffre d'affaires est estimé comme la somme des prix catalogue
  des produits achetés : `sales` ne comporte ni quantité ni montant. La
  valeur vient donc de la table des produits, pas de la vente.
- Les 1 379 lignes intégrées tardivement le 15 août portent la date
  d'achat du 14 : elles sont incluses, conformément à
  [l'hypothèse retenue](../analysis/late-integration.md).
- Les employés sont identifiés par leur pseudonyme (`EMP-001` à
  `EMP-056`) ; les regroupements se font par client, employé ou date,
  jamais par numéro de ticket seul.

## 1. Chiffre d'affaires total

| Indicateur | Valeur |
| --- | ---: |
| Nombre de ventes | 41 377 |
| Chiffre d'affaires total | 284 243,88 € |

C'est la deuxième valeur observée dans Power BI qui est confirmée.
L'écart avec 275 186,59 € s'explique ensuite par
[l'intégration tardive](../analysis/late-integration.md).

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

## 3. Chiffre d'affaires par employé

Les 56 employés ont réalisé au moins une vente, du simple à presque le
triple : de 2 726,18 € à 7 818,82 €, soit une part individuelle entre
0,96 % et 2,75 % du total. Personne ne domine, personne ne manque à
l'appel.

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

Le détail des 56 se rejoue avec `make audit-sql`.
