---
date: 2026-12-31
phase: "Phase 2 · Logs et intégration tardive"
description: "Analyse des numéros de ticket partagés entre plusieurs clients et des produits répétés, avec les contrôles SQL correspondants."
---

# Numéros de ticket partagés et lignes de vente

Cette analyse rassemble deux constats liés à la granularité du ticket dans l'extraction : l'unicité du numéro de ticket et la répétition d'un produit dans un même couple client-ticket. Elle s'appuie sur [raw_verifications.sql](../sql/audit/raw_verifications.sql), [ticket_verifications.sql](../sql/audit/ticket_verifications.sql), [logs_verifications.sql](../sql/audit/logs_verifications.sql) et [late_integration_analysis.sql](../sql/audit/late_integration_analysis.sql).

## 1. Numéros de ticket associés à plusieurs clients

### Fait observé

Le numéro de ticket n'est pas unique entre clients dans les données disponibles :

| Indicateur | Valeur |
| --- | ---: |
| Lignes de vente | 41 377 |
| Numéros de ticket distincts | 1 808 |
| Couples (client, numéro de ticket) distincts | 2 297 |
| Numéros concernant plusieurs clients | 419 |
| Maximum de clients pour un même numéro | 4 |
| Numéros partagés concernant aussi plusieurs employés | 413 |
| Lignes de vente rattachées à un numéro partagé | 16 181 |
| Part des lignes rattachées à un numéro partagé | 39,11 % |

| Clients par numéro | Numéros | Lignes de vente |
| ---: | ---: | ---: |
| 1 | 1 389 | 25 196 |
| 2 | 360 | 12 949 |
| 3 | 48 | 2 494 |
| 4 | 11 | 738 |
| Total | 1 808 | 41 377 |

Parmi les 419 numéros partagés, 360 concernent 2 clients, 48 en concernent 3 et 11 en concernent 4. Six numéros partagés entre 2 clients concernent un seul employé ; les 413 autres concernent plusieurs employés. Chaque client de l'extraction est rattaché à un seul numéro de ticket : 2 297 clients, aucun avec plusieurs numéros.

### Hypothèse de travail et question métier

Le couple `(customer_id, ticket_number)` est retenu comme clé de travail pour l'audit. Le numéro seul ne doit pas servir à regrouper ou à joindre des ventes tant que sa portée n'est pas confirmée.

L'unicité globale du numéro est une hypothèse de règle métier, pas un fait établi :

- si l'entreprise attend qu'un numéro identifie un ticket unique, les 419 numéros associés à plusieurs clients constituent un écart à corriger à la source ;
- si le numéro peut être réutilisé entre clients, le couple client-numéro devient l'identifiant du ticket et le contrôle d'unicité doit porter sur ce couple.

L'absence de table ticket dans l'extraction ne permet pas de trancher. Le contrôle 3 de [ticket_verifications.sql](../sql/audit/ticket_verifications.sql) signale ce constat avec le statut `A_QUALIFIER`.

## 2. Produits répétés dans un même couple client-ticket

### Fait observé

| Indicateur | Valeur |
| --- | ---: |
| Groupes (client, ticket, produit) avec plusieurs lignes | 16 |
| Lignes concernées | 32 |
| Nombre maximum de lignes par groupe | 2 |

Dans chaque groupe, les lignes partagent le même client, le même ticket, le même produit, le même employé et la même date, mais portent des identifiants de vente distincts. Le constat existe avant et après l'intégration tardive : 16 groupes et 32 lignes dans les deux états.

### Hypothèse de travail et question métier

Le modèle ne comporte pas de colonne quantité. Ces lignes peuvent donc représenter :

- plusieurs unités du même produit achetées sur le même ticket ;
- des lignes réellement dupliquées à corriger.

Le contrôle 6 de [ticket_verifications.sql](../sql/audit/ticket_verifications.sql) signale ce constat avec le statut `A_QUALIFIER`. Une qualification métier est nécessaire avant toute suppression ou agrégation.

## 3. Présence dans les états successifs

| État | Numéros distincts | Couples client-ticket | Numéros partagés | Maximum de clients |
| --- | ---: | ---: | ---: | ---: |
| Extraction brute `raw.vente_detail` | 1 808 | 2 297 | 419 | 4 |
| Modèle `olap.sales` | 1 808 | 2 297 | 419 | 4 |
| Avant intégration tardive | 1 808 | 2 297 | 419 | 4 |
| Après intégration tardive | 1 808 | 2 297 | 419 | 4 |
| Ventes reconstituées depuis les logs | 1 808 | 2 297 | 419 | 4 |

Le constat est présent dès l'extraction brute et repris tel quel dans `olap.sales`. Les logs de ventes contiennent 41 377 ventes insérées, chacune avec cinq champs dont le numéro de ticket : ils reproduisent les mêmes 1 808 numéros, 2 297 couples et 419 numéros partagés. Aucun `UPDATE` de vente ne modifie le numéro de ticket.

## 4. Lien avec l'intégration tardive

L'intégration tardive ajoute 1 379 lignes à 762 couples client-ticket déjà présents, répartis sur 700 numéros de ticket. Elle ne crée ni ne corrige les constats précédents :

- 419 numéros associés à plusieurs clients avant intégration, 419 après ;
- 16 groupes client-ticket-produit répétés avant intégration, 16 après ;
- 552 lignes tardives portent sur un numéro partagé ;
- ces 552 lignes concernent 235 numéros partagés et 297 couples client-ticket.

Les deux sujets sont distincts : l'intégration tardive explique l'écart de chiffre d'affaires entre l'état avant et l'état après ; les numéros partagés et les produits répétés existaient déjà avant elle et restent inchangés après elle.

## 5. Conséquences pour les analyses

Les résultats de chiffre d'affaires ne sont pas affectés par une agrégation sur le numéro de ticket : les requêtes regroupent les ventes par client, employé ou date, jamais par `ticket_number` seul. Une analyse qui regrouperait ou joindrait sur `ticket_number` seul mélangerait en revanche plusieurs clients.

L'absence de table ticket et de colonne quantité limite l'interprétation. Les questions à trancher sont reprises dans [le rapport de synthèse](../audit-report.md).

## Références

- [Rapport de synthèse](../audit-report.md)
- [Analyse de l'extraction à plat](../data/raw/raw-data.md)
- [Schéma relationnel OLAP](../data/olap/olap-schema.md)
- [Analyse des logs](../data/logs/logs-analysis.md)
- [Analyse de l'intégration tardive](late-integration.md)
- [Vérifications de l'extraction](../sql/audit/raw_verifications.sql)
- [Contrôles des tickets](../sql/audit/ticket_verifications.sql)
- [Vérifications croisées des logs](../sql/audit/logs_verifications.sql)
- [Analyse SQL de l'intégration tardive](../sql/audit/late_integration_analysis.sql)
