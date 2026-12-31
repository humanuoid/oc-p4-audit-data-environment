---
date: 2026-12-30
phase: "Phase 2 · Logs et intégration tardive"
description: "États SQL avant et après l'intégration tardive des 1 379 lignes du 15 août : rattachement aux tickets du 14 août et hypothèse de date d'achat."
---

# Intégration tardive des ventes du 15 août 2024

Cette analyse documente l'état avant l'intégration tardive, les contrôles qui rattachent les lignes au 14 août, et l'état après intégration. Les données brutes restent inchangées dans `raw`. Les 41 377 ventes sont conservées dans `olap.sales` à la date d'achat retenue du 14 août.

## Hypothèse d'attribution de la date d'achat

- L'audit retient la date portée par le couple client-ticket comme date d'achat : les 1 379 lignes insérées dans les logs le 15 août complètent des couples déjà présents le 14 août. Cette règle est une hypothèse cohérente, à confirmer avec le métier.
- Le couple client-numéro est la clé de travail pour le ticket : le numéro seul est associé à plusieurs clients (voir [l'analyse des tickets et des produits répétés](ticket-uniqueness.md)).
- Le contrôle porte sur le couple client-ticket, l'employé et le produit. Les lignes tardives complètent des couples existants sans ajouter de produit déjà présent dans le ticket.
- Dans cette hypothèse, la date d'achat reste le 14 août pour les 41 377 ventes. Les logs ne sont pas modifiés : ils portent la date d'insertion du 15 août pour 1 379 lignes, ce qui est la trace de l'intégration tardive.
- Le fichier source et `raw.vente_detail` conservent les 41 377 lignes au 14 août, avec les autres constats à qualifier par ailleurs.

## États SQL conservés

| Objet SQL | Rôle |
| --- | --- |
| `raw.vente_detail` et `raw.logs` | Données brutes d'origine, constats conservés |
| `audit.sales_before_late_integration` | État avant intégration, 39 998 ventes |
| `olap.sales` et `audit.sales_after_late_integration` | État après intégration, 41 377 ventes |
| `audit.late_integration_sales` | Lignes tardives et contrôles de rattachement au ticket |
| `audit.late_integration_impact` | Rapprochement ligne à ligne avant/après intégration |

Les vues sont créées par [late_integration_views.sql](../sql/audit/late_integration_views.sql). Le script [late_integration_analysis.sql](../sql/audit/late_integration_analysis.sql) rejoue l'analyse SQL. Les contrôles de ticket complémentaires sont dans [ticket_verifications.sql](../sql/audit/ticket_verifications.sql).

## État avant intégration

| Date d'achat | Nombre de ventes | Chiffre d'affaires |
| --- | ---: | ---: |
| 14 août 2024 | 39 998 | 275 186,59 € |
| 15 août 2024 | 0 | 0,00 € |
| Total | 39 998 | 275 186,59 € |

Cet état correspond aux ventes déjà présentes avant les insertions journalisées le 15 août.

## Preuves par le couple client-ticket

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

Les 1 379 lignes n'ajoutent aucun produit déjà présent dans leur couple client-ticket et ne présentent aucun doublon interne. Ce constat est compatible avec l'hypothèse de nouveaux produits rattachés à des tickets existants du 14 août. Les 56 employés concernés sont ceux des couples client-ticket existants, ce qui ne change pas la date d'achat retenue pour le ticket.

## Constats à qualifier avant et après intégration

- **Numéros de ticket associés à plusieurs clients** : avant intégration, 1 808 numéros distincts dont 419 associés à plusieurs clients, maximum 4 par numéro. Après intégration, mêmes 1 808 numéros et mêmes 419 numéros concernés. Les 1 379 lignes tardives comprennent 552 lignes rattachées à 235 numéros partagés, soit 297 couples client-ticket. L'intégration tardive complète des couples existants sans créer ni corriger ce constat.
- **Produits répétés dans un couple client-ticket** : 16 groupes et 32 lignes avant intégration, 16 groupes et 32 lignes après. Chaque groupe partage le même client, le même ticket, le même produit, le même employé et la même date, avec des identifiants de vente distincts. Sans colonne quantité, ces lignes peuvent représenter plusieurs unités ou des doublons : la qualification reste à faire.
- L'analyse complète figure dans [ticket-uniqueness.md](ticket-uniqueness.md).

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
- La variation du chiffre d'affaires du 14 août observée dans Power BI est compatible avec cette intégration tardive : 275 186,59 € avant l'intégration, 284 243,88 € après. Cette explication reste une hypothèse à confirmer avec l'exploitation.

## Lecture de l'écart

Les faits observés orientent vers une différence de moment d'intégration plutôt qu'à une erreur de date d'achat ou à un doublon : les lignes du 15 août complètent des couples client-ticket du 14 août et n'arrivent dans la base que le lendemain. Cette lecture reste une hypothèse à confirmer avec l'exploitation. Les données brutes conservent la trace de cet écart, et les vues d'audit permettent de comparer les deux états sans modifier les ventes.

## Rejouer l'analyse

```bash
make load-olap
make analyze-late-integration
```

`make load-olap` recrée `olap` depuis `raw` et crée les vues avant/après de l'intégration tardive. `make analyze-late-integration` recrée les vues et exécute les requêtes de [late_integration_analysis.sql](../sql/audit/late_integration_analysis.sql).

## Références

- [Vues avant/après intégration tardive](../sql/audit/late_integration_views.sql)
- [Analyse SQL de l'intégration tardive](../sql/audit/late_integration_analysis.sql)
- [Contrôles des tickets](../sql/audit/ticket_verifications.sql)
- [Analyse des tickets et des produits répétés](ticket-uniqueness.md)
- [Rapport de synthèse](../audit-report.md)
- [Analyse des logs](../data/logs/logs-analysis.md)
- [Résultats du chiffre d'affaires](../queries/revenue.md)
