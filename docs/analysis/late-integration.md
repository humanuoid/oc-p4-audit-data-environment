# Intégration tardive des ventes du 15 août 2024

Cette analyse documente l'état avant l'intégration tardive, les contrôles qui rattachent les lignes au 14 août, et l'état après intégration. Les données brutes restent inchangées dans `raw`. Les 41 377 ventes sont conservées dans `olap.sales` à la date d'achat du 14 août.

## Règle d'attribution de la date d'achat

- La date d'achat fiable est celle du ticket : les 1 379 lignes insérées dans les logs le 15 août appartiennent à des tickets déjà présents le 14 août.
- Le contrôle porte sur le couple client-ticket, l'employé et le produit. Les lignes tardives complètent des tickets existants sans dupliquer de produit déjà présent.
- La date d'achat reste donc le 14 août pour les 41 377 ventes. Les logs ne sont pas modifiés : ils portent la date d'insertion du 15 août pour 1 379 lignes, ce qui est la trace de l'intégration tardive.
- Le fichier source et `raw.vente_detail` conservent les 41 377 lignes au 14 août, avec les autres anomalies constatées par ailleurs.

## États SQL conservés

| Objet SQL | Rôle |
| --- | --- |
| `raw.vente_detail` et `raw.logs` | Données brutes d'origine, anomalies conservées |
| `audit.sales_before_late_integration` | État avant intégration, 39 998 ventes |
| `olap.sales` et `audit.sales_after_late_integration` | État après intégration, 41 377 ventes |
| `audit.late_integration_sales` | Lignes tardives et contrôles de rattachement au ticket |
| `audit.late_integration_impact` | Rapprochement ligne à ligne avant/après intégration |

Les vues sont créées par [late_integration_views.sql](../../sql/audit/late_integration_views.sql). Le script [late_integration_analysis.sql](../../sql/audit/late_integration_analysis.sql) rejoue l'analyse SQL. Les contrôles de ticket complémentaires sont dans [ticket_verifications.sql](../../sql/audit/ticket_verifications.sql).

## État avant intégration

| Date d'achat | Nombre de ventes | Chiffre d'affaires |
| --- | ---: | ---: |
| 14 août 2024 | 39 998 | 275 186,59 € |
| 15 août 2024 | 0 | 0,00 € |
| Total | 39 998 | 275 186,59 € |

Cet état correspond aux ventes déjà présentes avant les insertions journalisées le 15 août.

## Preuves par le ticket

| Contrôle sur les 1 379 lignes tardives | Résultat |
| --- | ---: |
| Lignes concernées | 1 379 |
| Lignes rattachées à un couple client-ticket déjà présent le 14 août | 1 379 |
| Lignes avec le même employé que le ticket existant | 1 379 |
| Produits déjà présents dans le même ticket | 0 |
| Produits déjà achetés par le même client le 14 août | 0 |
| Doublons internes parmi les lignes tardives | 0 |
| Couples client-ticket concernés | 762 |
| Numéros de ticket concernés | 700 |
| Employés concernés | 56 |

Les 1 379 lignes ne sont pas des doublons : ce sont de nouveaux produits rattachés à des tickets existants du 14 août. Les 56 employés concernés sont ceux des tickets existants, ce qui ne change pas la date d'achat portée par le ticket.

## État après intégration

| Date d'achat | Nombre de ventes | Chiffre d'affaires |
| --- | ---: | ---: |
| 14 août 2024 | 41 377 | 284 243,88 € |
| 15 août 2024 | 0 | 0,00 € |
| Total | 41 377 | 284 243,88 € |

## Impact de l'intégration tardive

| Indicateur | Avant intégration | Après intégration | Écart |
| --- | ---: | ---: | ---: |
| Ventes | 39 998 | 41 377 | +1 379 |
| Chiffre d'affaires | 275 186,59 € | 284 243,88 € | +9 057,29 € |
| Lignes supprimées | 0 | 0 | 0 |
| Dates d'achat modifiées | 0 | 0 | 0 |
| Autres champs modifiés | 0 | 0 | 0 |

- Les 1 379 lignes ajoutées représentent 9 057,29 € de chiffre d'affaires supplémentaire.
- Toutes restent datées du 14 août ; aucune vente n'est créée au 15 août et aucune vente n'est supprimée.
- Les 41 377 ventes sont conformes aux logs sur leurs cinq champs.
- La variation du chiffre d'affaires du 14 août observée dans Power BI s'explique par cette intégration tardive : 275 186,59 € avant l'intégration, 284 243,88 € après.

## Lecture de l'anomalie

L'anomalie n'est pas une erreur de date d'achat ni un doublon. C'est une différence de moment d'intégration : les lignes du 15 août complètent des tickets du 14 août et n'arrivent dans la base que le lendemain. Les données brutes conservent la trace de cette anomalie, et les vues d'audit permettent de comparer les deux états sans modifier les ventes.

## Rejouer l'analyse

```bash
make load-olap
make analyze-late-integration
```

`make load-olap` recrée `olap` depuis `raw` et crée les vues avant/après de l'intégration tardive. `make analyze-late-integration` recrée les vues et exécute les requêtes de [late_integration_analysis.sql](../../sql/audit/late_integration_analysis.sql).

## Références

- [Vues avant/après intégration tardive](../../sql/audit/late_integration_views.sql)
- [Analyse SQL de l'intégration tardive](../../sql/audit/late_integration_analysis.sql)
- [Contrôles des tickets](../../sql/audit/ticket_verifications.sql)
- [Analyse des logs](../data/logs/logs-analysis.md)
- [Résultats du chiffre d'affaires](../queries/revenue.md)
