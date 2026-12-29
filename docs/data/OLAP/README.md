# Schéma relationnel OLAP

Schéma relationnel cible du schéma `olap`. Source Mermaid : [schema-relationnel.mmd](schema-relationnel.mmd).

![Schéma relationnel OLAP](schema-relationnel.svg)

## Choix

- Tables et colonnes en anglais, tables au pluriel, clés naturelles conservées.
- Toutes les colonnes sont `NOT NULL` ; `employees.pseudonym` est unique.
- Dates en type `DATE`, converties des numéros de série Excel. La table `raw.calendrier` n'est pas reprise dans `olap`.
- `employees` est pseudonymisée : `hash_mdp`, `employe`, `mail`, `prenom` et `nom` restent dans `raw.employe`. Le pseudonyme (`EMP-001` à `EMP-056`) est attribué par ordre croissant de `id`.
- Les 41 377 lignes de `sales` référencent toutes un client, un employé et un produit existants.
- `logs` reprend le classeur `Logs.xlsx` chargé depuis `raw.logs`, en une ligne par champ modifié : `id` généré en clé primaire, `user_id`, `log_date` en `DATE`, `action`, `target_table`, `row_id`, `field_name` et `new_value`. `field_name` et `new_value` sont nullables pour les suppressions. Aucune clé étrangère : `row_id` pointe vers plusieurs tables et certaines lignes supprimées n'existent plus dans `olap`.

## Références

- [Analyse de l'extraction](../raw/README.md)
- [Dictionnaire des données](../raw/dictionnaire-donnees.xlsx)
- [Vérifications SQL de l'extraction](../../../sql/audit/raw_verifications.sql)
- [Contrôle de présence des données dans olap](../../../sql/audit/olap_verifications.sql)
