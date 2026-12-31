---
description: "États SQL avant et après l'intégration tardive des 1 379 lignes du 15 août : rattachement aux tickets du 14 août et hypothèse de date d'achat."
---

# Intégration tardive des ventes du 15 août 2024

L'analyse des logs montre que 1 379 ventes sont insérées le 15 août alors
qu'elles portent la date d'achat du 14. Cette page documente l'hypothèse
retenue, les états avant et après intégration, et les preuves de
rattachement. Les données brutes restent inchangées dans `raw` et les
logs ne sont pas modifiés.

## Hypothèse d'attribution de la date d'achat

- L'audit retient la date portée par le couple client-ticket comme date
  d'achat : les lignes insérées le 15 août complètent des couples déjà
  présents le 14, avec le même employé et sans produit déjà présent
  dans le ticket.
- Dans cette hypothèse, la date d'achat reste le 14 août pour les
  41 377 ventes ; les logs conservent la date d'insertion du 15 août
  pour 1 379 lignes, qui est la trace de l'intégration tardive.
- L'alternative serait des ventes du 15 août mal datées, alors que le
  mail de la mission précise que les magasins étaient fermés ce
  jour-là. L'hypothèse retenue est cohérente avec les contrôles
  ci-dessous, à confirmer avec le métier.

## États SQL conservés

| Objet SQL | Rôle |
| --- | --- |
| `raw.vente_detail` et `raw.logs` | Données brutes d'origine, constats conservés |
| `audit.sales_before_late_integration` | État avant intégration, 39 998 ventes |
| `olap.sales` | Toutes les ventes, y compris les opérations correctives appliquées |
| `audit.sales_after_late_integration` | État historique après intégration, 41 377 ventes de l'extraction |
| `audit.late_integration_sales` | Lignes tardives et contrôles de rattachement |
| `audit.late_integration_impact` | Rapprochement ligne à ligne avant/après |

Les vues sont créées par
[02_create_late_integration_views.sql](../sql/ph2/02_create_late_integration_views.sql)
et l'analyse se rejoue avec
[06_analyze_late_integration.sql](../sql/ph2/06_analyze_late_integration.sql).

## État avant intégration

| Date d'achat | Ventes | Chiffre d'affaires |
| --- | ---: | ---: |
| 14 août 2024 | 39 998 | 275 186,59 € |
| 15 août 2024 | 0 | 0,00 € |

## Preuves par le couple client-ticket

| Contrôle sur les 1 379 lignes tardives | Résultat |
| --- | ---: |
| Rattachées à un couple client-ticket déjà présent le 14 août | 1 379 |
| Même employé que le ticket existant | 1 379 |
| Produits déjà présents dans le ticket | 0 |
| Produits déjà achetés par le client le 14 août | 0 |
| Doublons internes | 0 |
| Couples client-ticket concernés | 762 |
| Numéros de ticket concernés | 700 |
| Employés concernés | 56 |

Ces lignes n'ajoutent aucun produit déjà présent dans leur couple
client-ticket : elles sont compatibles avec des produits supplémentaires
rattachés à des tickets existants du 14 août.

## État après intégration

| Date d'achat | Ventes | Chiffre d'affaires |
| --- | ---: | ---: |
| 14 août 2024 | 41 377 | 284 243,88 € |
| 15 août 2024 | 0 | 0,00 € |

## Impact de l'intégration tardive

| Indicateur | Avant | Après | Écart |
| --- | ---: | ---: | ---: |
| Ventes | 39 998 | 41 377 | +1 379 |
| Chiffre d'affaires | 275 186,59 € | 284 243,88 € | +9 057,29 € |
| Lignes supprimées | 0 | 0 | 0 |
| Dates d'achat modifiées | 0 | 0 | 0 |
| Autres champs modifiés | 0 | 0 | 0 |

La variation du chiffre d'affaires du 14 août observée dans Power BI
(275 186,59 € puis 284 243,88 €) est compatible avec cette intégration
tardive. L'explication reste une hypothèse à confirmer avec
l'exploitation.

Les constats de granularité (numéros partagés, produits répétés)
existent avant et après intégration, sans être créés ni corrigés par
elle : voir [l'analyse des tickets](ticket-uniqueness.md).

## Rejouer l'analyse

```bash
make load-ph2
make check-ph2
```
