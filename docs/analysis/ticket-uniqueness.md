---
description: "Analyse des numéros de ticket partagés entre plusieurs clients et des produits répétés, avec les contrôles SQL correspondants."
---

# Numéros de ticket partagés et lignes de vente

Deux constats liés à la granularité du ticket, relevés dès l'extraction
et stables dans tous les états observés. Ils sont justifiés par
[ticket_verifications.sql](../sql/audit/ticket_verifications.sql).

## 1. Numéros de ticket associés à plusieurs clients

| Indicateur | Valeur |
| --- | ---: |
| Numéros de ticket distincts | 1 808 |
| Couples (client, numéro) distincts | 2 297 |
| Numéros associés à plusieurs clients | 419 |
| Maximum de clients pour un même numéro | 4 |
| Numéros partagés concernant aussi plusieurs employés | 413 |
| Lignes de vente rattachées à un numéro partagé | 16 181 (39,11 %) |

| Clients par numéro | Numéros | Lignes de vente |
| ---: | ---: | ---: |
| 1 | 1 389 | 25 196 |
| 2 | 360 | 12 949 |
| 3 | 48 | 2 494 |
| 4 | 11 | 738 |

Chaque client de l'extraction est rattaché à un seul numéro de ticket :
c'est le numéro qui est réutilisé entre clients, pas l'inverse.

Le couple (client, numéro) est retenu comme clé de travail pour
l'audit : le numéro seul ne doit servir ni à regrouper ni à joindre des
ventes tant que sa portée n'est pas confirmée. L'unicité globale du
numéro est une hypothèse de règle métier, pas un fait établi : si elle
doit tenir, les 419 numéros partagés constituent un écart à corriger à
la source ; si le numéro peut être réutilisé entre clients, le couple
devient l'identifiant du ticket. Sans table ticket dans l'extraction,
la question reste ouverte.

## 2. Produits répétés dans un même couple client-ticket

16 groupes (client, ticket, produit) portent 32 lignes, 2 maximum par
groupe, avec le même employé et la même date, et des identifiants de
vente distincts.

Sans colonne quantité dans `sales`, ces lignes peuvent représenter
plusieurs unités du même produit ou des doublons à corriger : la
qualification est métier, avant toute suppression ou agrégation.

## 3. Présence dans les états successifs

| État | Numéros | Couples | Numéros partagés | Maximum |
| --- | ---: | ---: | ---: | ---: |
| Extraction brute `raw.vente_detail` | 1 808 | 2 297 | 419 | 4 |
| Modèle `olap.sales` | 1 808 | 2 297 | 419 | 4 |
| Avant intégration tardive | 1 808 | 2 297 | 419 | 4 |
| Après intégration tardive | 1 808 | 2 297 | 419 | 4 |
| Ventes reconstituées depuis les logs | 1 808 | 2 297 | 419 | 4 |

Le constat est présent dès l'extraction, repris tel quel dans le
modèle, reproduit par les logs et inchangé par l'intégration tardive.

## 4. Lien avec l'intégration tardive

Les 1 379 lignes tardives rejoignent 762 couples existants sur 700
numéros, dont 235 numéros partagés (552 lignes, 297 couples) :
l'intégration complète des couples existants sans créer ni corriger le
constat. Les deux sujets sont distincts : l'intégration tardive
explique l'écart de chiffre d'affaires, les numéros partagés et les
produits répétés existent avant et après elle. Voir
[l'analyse de l'intégration tardive](late-integration.md).

## 5. Conséquences pour les analyses

Les requêtes de chiffre d'affaires regroupent par client, employé ou
date, jamais par numéro de ticket seul : les résultats ne sont pas
affectés. Une analyse qui joindrait sur le numéro seul mélangerait
plusieurs clients. Les questions à trancher sont reprises dans
[le rapport de synthèse](../audit-report.md).
