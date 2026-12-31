---
description: "Contenu de l'extraction à plat : cinq feuilles, 63 769 lignes, relations entre les tables et constats de base."
---

# Données de l'extraction à plat

Contenu et organisation des données de l'extraction à plat de la base OLAP
(PJ2 de la mission partie 1), observés sans transformation : les classeurs
sont importés tels quels dans le schéma `raw`.

Le détail colonne par colonne et les règles associées figurent dans le
classeur [dictionnaire-donnees.xlsx](dictionnaire-donnees.xlsx). Les
observations sont justifiées par
[04_verify_raw_data.sql](../../sql/ph1/04_verify_raw_data.sql) et
[05_verify_tickets.sql](../../sql/ph2/05_verify_tickets.sql).

Schéma des relations généré depuis la source Mermaid
[relations.mmd](relations.mmd).

![Relations dans l'extraction : les ventes rejoignent clients, employés, produits et calendrier par leurs clés](relations.svg)

## Vue d'ensemble

| Feuille | Table `raw` | Lignes | Colonnes |
| --- | --- | ---: | ---: |
| `Vente Détail` | `raw.vente_detail` | 41 377 | 6 |
| `Produits` | `raw.produits` | 18 040 | 5 |
| `Clients` | `raw.clients` | 2 297 | 2 |
| `Calendrier` | `raw.calendrier` | 1 999 | 8 |
| `Employé` | `raw.employe` | 56 | 7 |

Total : 63 769 lignes.

## Constats par feuille

### Calendrier

- 1 999 jours consécutifs, du 2020-01-01 au 2025-06-21, sans trou.
- Les dates des autres feuilles sont des numéros de série Excel et
  correspondent toutes à une ligne du calendrier. La conversion utilise
  l'origine 1899-12-30 : Excel compte les jours depuis le 1er janvier
  1900 mais insère un faux 29 février 1900, corrigé par cette origine.
  Ainsi `43831` est le 2020-01-01 et `45518` le 2024-08-14. Voir
  [03_load_olap_data.sql](../../sql/ph1/03_load_olap_data.sql).

### Clients

- 2 297 identifiants distincts au format `CUST-` suivi de 12 caractères
  alphanumériques ; aucune donnée nominative.

### Employé

- 56 lignes avec prénom, nom, adresse email et login : les seules
  données nominatives de l'extraction.
- `id_employe` et `hash_mdp` : 32 caractères hexadécimaux.

### Produits

- 18 040 EAN distincts, de 9 à 13 caractères (13 pour 16 234 produits) ;
  aucun zéro initial conservé.

### Vente Détail

- 41 377 lignes, 41 377 `ID_BDD` distincts ; chaque ligne relie un
  client, un employé, un produit, une date d'achat et un numéro de
  ticket.
- Ni colonne quantité ni colonne montant : la valeur d'une vente ne vient
  pas de la vente elle-même.
- Une seule date d'achat dans l'extraction : le 2024-08-14.
- Deux constats de granularité sont relevés dès cette extraction, sans
  table ticket pour les trancher : des numéros de ticket associés à
  plusieurs clients, et des produits répétés dans un même couple
  client-ticket. Ils sont analysés dans
  [l'analyse des tickets](../../analysis/ticket-uniqueness.md), qui
  montre qu'ils existent à l'identique avant et après intégration
  tardive.

## Relations entre les tables

Les colonnes de rapprochement (`date_inscription`, `date_debut` et
`Date achat` vers `calendrier.date` ; `CUSTOMER_ID`, `id_employe` et
`EAN` vers les tables référencées) ne portent aucune valeur absente.
La colonne `vente_detail.ID ticket` n'a pas de table correspondante et
son numéro est associé à plusieurs clients : voir
[l'analyse des tickets](../../analysis/ticket-uniqueness.md).
