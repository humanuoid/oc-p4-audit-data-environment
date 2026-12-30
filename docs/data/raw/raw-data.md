# Données de l'extraction à plat

Ce document décrit le contenu et l'organisation des données de l'extraction à plat de la base OLAP (PJ2 de la mission 1). Il présente les observations faites sur les données existantes, sans proposition de correction ni de modélisation.

Le détail colonne par colonne et les règles associées figurent dans le classeur [dictionnaire-donnees.xlsx](dictionnaire-donnees.xlsx).

Toutes les valeurs chiffrées citées dans ce document et dans le dictionnaire sont justifiées par les requêtes de [raw_verifications.sql](../../../sql/audit/raw_verifications.sql).

Schéma Mermaid : [relations.mmd](relations.mmd) (source) et [relations.svg](relations.svg) (version rendue).

![Relations entre les tables de l'extraction](relations.svg)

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

La conversion SQL utilisée est définie dans [load_data.sql](../../../sql/olap/load_data.sql) et vérifiée dans [raw_verifications.sql](../../../sql/audit/raw_verifications.sql). Les exemples de conversion cités dans le dictionnaire sont : `43831` correspond au 2020-01-01 et `45518` au 2024-08-14. Toutes les dates de cette extraction sont postérieures à février 1900.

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
- 1 808 numéros de ticket distincts, mais 2 297 couples (client, numéro de ticket) distincts : un même numéro peut concerner plusieurs clients.
- Chaque ligne porte un identifiant unique `ID_BDD` et associe un client, un employé, un produit, une date d'achat et un ticket.
- La table ne contient ni colonne de quantité ni colonne de montant.
- Une seule date d'achat est présente dans l'extraction : `45518`, soit le 2024-08-14.
- Le fichier source attribue cette date aux 41 377 ventes. Les logs montrent que 1 379 lignes ont été insérées tardivement le 15 août : elles appartiennent à des tickets déjà présents le 14 août et restent donc datées du 14 août. Voir [l'analyse de l'intégration tardive](../../analysis/late-integration.md).

## Relations entre les tables

Le schéma en tête de document représente les relations entre les cinq tables de l'extraction. Les colonnes de rapprochement sont :

- `clients.date_inscription` vers `calendrier.date` ;
- `employe.date_debut` vers `calendrier.date` ;
- `vente_detail.Date achat` vers `calendrier.date` ;
- `vente_detail.CUSTOMER_ID` vers `clients.CUSTUMER_ID` ;
- `vente_detail.id_employe` vers `employe.id_employe` ;
- `vente_detail.EAN` vers `produits.EAN`.

Toutes les valeurs de ces colonnes existent dans les tables référencées : aucune valeur absente n'a été relevée. La colonne `vente_detail.ID ticket` ne dispose pas de table correspondante dans l'extraction.
