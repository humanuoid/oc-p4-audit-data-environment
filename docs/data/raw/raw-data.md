---
date: 2026-12-17
phase: "Phase 1 · Existant, périmètre et requêtes métier"
description: "Contenu de l'extraction à plat : cinq feuilles, 63 769 lignes, dictionnaire des données, relations entre les tables et constats à qualifier."
---

# Données de l'extraction à plat

Ce document décrit le contenu et l'organisation des données de l'extraction à plat de la base OLAP (PJ2 de la mission 1). Il présente les observations faites sur les données existantes, sans proposition de correction ni de modélisation.

Le détail colonne par colonne et les règles associées figurent dans le classeur [dictionnaire-donnees.xlsx](dictionnaire-donnees.xlsx).

Les observations sur l'extraction brute sont justifiées par [raw_verifications.sql](../../sql/audit/raw_verifications.sql) et [ticket_verifications.sql](../../sql/audit/ticket_verifications.sql). Les chiffres du dictionnaire propres aux logs sont justifiés par [olap_verifications.sql](../../sql/audit/olap_verifications.sql) et [logs_verifications.sql](../../sql/audit/logs_verifications.sql).

Schéma Mermaid, source : [relations.mmd](relations.mmd).

```mermaid
erDiagram
    calendrier ||--o{ clients : "date_inscription"
    calendrier ||--o{ employe : "date_debut"
    calendrier ||--o{ vente_detail : "Date achat"
    clients ||--o{ vente_detail : "CUSTOMER_ID"
    employe ||--o{ vente_detail : "id_employe"
    produits ||--o{ vente_detail : "EAN"
```

## Vue d'ensemble

L'extraction est un classeur Excel dont les feuilles ont été importées dans le schéma `raw` de la base `poc_olap` sous forme de tables texte.

| Feuille | Table `raw` | Lignes | Colonnes |
| --- | --- | ---: | ---: |
| `Vente Détail` | `raw.vente_detail` | 41 377 | 6 |
| `Produits` | `raw.produits` | 18 040 | 5 |
| `Clients` | `raw.clients` | 2 297 | 2 |
| `Calendrier` | `raw.calendrier` | 1 999 | 8 |
| `Employé` | `raw.employe` | 56 | 7 |

Total : 63 769 lignes.

## Calendrier

- 1 999 lignes couvrant 1 999 jours consécutifs, du 2020-01-01 au 2025-06-21, sans trou.
- 8 colonnes.
- Les dates des tables `clients`, `employe` et `vente_detail` sont exprimées comme des numéros de série Excel et correspondent toutes à une ligne de `calendrier`.

### Conversion des dates Excel

Les dates de l'extraction sont stockées comme numéros de série Excel. Excel compte les jours depuis le 1er janvier 1900, mais considère à tort 1900 comme une année bissextile et insère un faux 29 février 1900. Pour les dates postérieures au 28 février 1900, l'origine de conversion est donc le 1899-12-30.

La conversion SQL utilisée est définie dans [load_data.sql](../../sql/olap/load_data.sql) et vérifiée dans [raw_verifications.sql](../../sql/audit/raw_verifications.sql). Les exemples de conversion cités dans le dictionnaire sont : `43831` correspond au 2020-01-01 et `45518` au 2024-08-14. Toutes les dates de cette extraction sont postérieures à février 1900.

## Clients

- 2 297 lignes, 2 colonnes.
- Aucune donnée nominative : la table ne contient ni nom, ni prénom, ni adresse, ni adresse email.
- 2 297 identifiants distincts, tous au format `CUST-` suivi de 12 caractères alphanumériques, soit 17 caractères au total.

## Employé

- 56 lignes, 7 colonnes.
- Données nominatives présentes : prénom, nom, adresse email et login.
- 56 `id_employe` distincts, 56 logins distincts et 56 adresses email distinctes.
- `id_employe` et `hash_mdp` sont tous deux composés de 32 caractères hexadécimaux.

## Produits

- 18 040 lignes, 5 colonnes.
- 18 040 EAN distincts.
- Longueurs des EAN : 13 caractères pour 16 234 produits, 12 pour 1 614, 11 pour 163, 10 pour 27 et 9 pour 2.
- Aucun EAN ne commence par `0` : les zéros initiaux sont absents.

## Vente Détail

- 41 377 lignes, 6 colonnes.
- 41 377 `ID_BDD` distincts.
- 1 808 numéros de ticket distincts, mais 2 297 couples (client, numéro de ticket) distincts : 419 numéros sont associés à plusieurs clients, jusqu'à 4 clients pour un même numéro. Pour l'audit, le couple (client, numéro de ticket) est retenu comme clé de travail ; l'absence de table ticket ne permet pas de confirmer qu'il s'agit d'un ticket physique unique.
- 413 des 419 numéros partagés concernent aussi plusieurs employés ; 16 181 lignes de vente, soit 39,11 % des lignes de vente, sont rattachées à un numéro partagé. Voir [l'analyse des numéros de ticket partagés et des produits répétés](../../analysis/ticket-uniqueness.md).
- 16 groupes (client, ticket, produit) portent 32 lignes distinctes avec le même employé et la même date. Sans colonne quantité, ces lignes peuvent représenter plusieurs unités ou des doublons : le constat est à qualifier.
- Chaque ligne porte un identifiant unique `ID_BDD` et associe un client, un employé, un produit, une date d'achat et un ticket.
- La table ne contient ni colonne de quantité ni colonne de montant.
- Sans colonne de quantité, un achat en plusieurs exemplaires se traduit par plusieurs lignes : 16 couples (client, ticket) répètent un même produit, soit 32 lignes (contrôle 6 de [ticket_verifications.sql](../../sql/audit/ticket_verifications.sql)). Ce n'est pas un doublon mais la représentation de la quantité.
- Une seule date d'achat est présente dans l'extraction : `45518`, soit le 2024-08-14.
- Le fichier source attribue cette date aux 41 377 ventes. Les logs montrent que 1 379 lignes ont été insérées tardivement le 15 août : elles complètent des couples client-ticket déjà présents le 14 août. L'audit retient donc le 14 août comme date d'achat, hypothèse à confirmer. Voir [l'analyse de l'intégration tardive](../../analysis/late-integration.md).

## Relations entre les tables

Le schéma en tête de document représente les relations entre les cinq tables de l'extraction. Les colonnes de rapprochement sont :

- `clients.date_inscription` vers `calendrier.date` ;
- `employe.date_debut` vers `calendrier.date` ;
- `vente_detail.Date achat` vers `calendrier.date` ;
- `vente_detail.CUSTOMER_ID` vers `clients.CUSTUMER_ID` ;
- `vente_detail.id_employe` vers `employe.id_employe` ;
- `vente_detail.EAN` vers `produits.EAN`.

Toutes les valeurs de ces colonnes existent dans les tables référencées : aucune valeur absente n'a été relevée. La colonne `vente_detail.ID ticket` ne dispose pas de table correspondante dans l'extraction et son numéro est associé à plusieurs clients.
