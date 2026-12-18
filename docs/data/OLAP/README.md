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

## Références

- [Analyse de l'extraction](../RAW/README.md)
- [Dictionnaire des données](../RAW/Dictionnaire%20des%20données.xlsx)
- [Vérifications SQL](../RAW/verifications.sql)
