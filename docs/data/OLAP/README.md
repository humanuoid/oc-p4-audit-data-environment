# Schéma relationnel OLAP

Schéma relationnel cible du schéma `olap`. Source Mermaid : [schema-relationnel.mmd](schema-relationnel.mmd).

![Schéma relationnel OLAP](schema-relationnel.svg)

## Choix

- Tables et colonnes en anglais, tables au pluriel, clés naturelles conservées.
- Toutes les colonnes sont `NOT NULL` ; `employees.pseudonym` est unique.
- Dates en type `DATE`, converties des numéros de série Excel. La table `raw.calendrier` n'est pas reprise dans `olap`.
- `employees` est pseudonymisée : `hash_mdp`, `employe`, `mail`, `prenom` et `nom` restent dans `raw.employe`. Le pseudonyme (`EMP-001` à `EMP-056`) est généré au chargement par ordre croissant de `id`.
- Les 41 377 lignes de `sales` référencent toutes un client, un employé et un produit existants.

## Création locale

Le script [create_tables.sql](create_tables.sql) crée les tables et leurs contraintes dans PostgreSQL. Depuis la racine du projet, l'exécuter avec `make create-olap` après `make import`.

Le script est rejouable : il recrée le schéma `olap` et supprime donc ses éventuelles données existantes. Le schéma `raw` n'est pas modifié.

## Chargement local

Le script [load_data.sql](load_data.sql) charge les tables créées depuis le schéma `raw`. Depuis la racine du projet, l'exécuter avec `make load-olap` après `make import`. La cible recrée d'abord le schéma `olap` avec `make create-olap`, puis lance le chargement dans une transaction.

Les dimensions sont chargées avant `sales` pour respecter les clés étrangères :

1. `customers` depuis `raw.clients` ;
2. `employees` depuis `raw.employe`, avec un pseudonyme de `EMP-001` à `EMP-056` attribué par ordre croissant de `id` ;
3. `products` depuis `raw.produits` ;
4. `sales` depuis `raw.vente_detail`.

Les trois dates sont converties avec `DATE '1899-12-30' + CAST(colonne_source AS INTEGER)`. Cette origine tient compte du faux 29 février 1900 introduit par Excel. La table `raw.calendrier` n'est pas reprise dans `olap`.

Volumes attendus après `make load-olap` :

| Table `olap` | Lignes |
| --- | ---: |
| `customers` | 2 297 |
| `employees` | 56 |
| `products` | 18 040 |
| `sales` | 41 377 |

Le chargement est rejouable par la cible Make, qui supprime les tables existantes avant de les recréer et de les charger. Une exécution directe du script sur des tables déjà remplies échouerait sur les clés primaires. En cas d'échec du chargement, ses insertions sont annulées, mais les données `olap` précédentes ont déjà été supprimées par la recréation des tables. Le schéma `raw` n'est pas modifié.

## Références

- [Analyse de l'extraction](../RAW/README.md)
- [Dictionnaire des données](../RAW/Dictionnaire%20des%20données.xlsx)
- [Vérifications SQL](../RAW/verifications.sql)
