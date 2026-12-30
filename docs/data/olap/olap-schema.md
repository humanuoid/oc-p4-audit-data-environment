# Schéma relationnel OLAP

Schéma relationnel cible du schéma `olap`. Source Mermaid : [schema-relationnel.mmd](schema-relationnel.mmd).

![Schéma relationnel OLAP](schema-relationnel.svg)

## Choix

- Tables et colonnes en anglais, tables au pluriel, clés naturelles conservées.
- Toutes les colonnes sont `NOT NULL` ; `employees.pseudonym` est unique.
- Dates en type `DATE`, converties des numéros de série Excel. La table `raw.calendrier` n'est pas reprise dans `olap`.
- `employees` est pseudonymisée : `hash_mdp`, `employe`, `mail`, `prenom` et `nom` restent dans `raw.employe`. Le pseudonyme (`EMP-001` à `EMP-056`) est attribué par ordre croissant de `id`.
- Les 41 377 lignes de `sales` référencent toutes un client, un employé et un produit existants. Elles sont toutes conservées à la date d'achat du 14 août.
- Les 1 379 lignes insérées tardivement le 15 août appartiennent à des tickets déjà présents le 14 août : elles restent datées du 14 août. Le chiffre d'affaires du 14 août est donc 284 243,88 € pour 41 377 ventes.
- Le schéma `audit` conserve les états avant et après intégration tardive dans `audit.sales_before_late_integration`, `audit.sales_after_late_integration`, `audit.late_integration_sales` et `audit.late_integration_impact`. L'analyse détaillée figure dans [late-integration.md](../../analysis/late-integration.md).
- `logs` reprend le classeur `Logs.xlsx` chargé depuis `raw.logs`, en une ligne par champ modifié : `id` généré en clé primaire, `user_id`, `log_date` en `DATE`, `action`, `target_table`, `row_id`, `field_name` et `new_value`. `field_name` et `new_value` sont nullables pour les suppressions. `new_value` reste en texte, mais les dates de `purchase_date` et `registration_date` sont converties en dates lisibles `AAAA-MM-JJ`. Aucune clé étrangère : `row_id` pointe vers plusieurs tables et certaines lignes supprimées n'existent plus dans `olap`. Les logs ne sont pas modifiés et conservent la date d'insertion du 15 août.
- Les valeurs de `target_table` et `field_name` sont alignées sur le modèle `olap` : `Ventes` devient `sales`, `Produits` devient `products`, `Client` devient `customers`, `Employé` devient `employees`, et les champs `CUSTUMER_ID`, `id_employe`, `EAN`, `Date`, `ID ticket`, `prix`, `date_inscription` deviennent `customer_id`, `employee_id`, `ean`, `purchase_date`, `ticket_number`, `price`, `registration_date`. `hash_mdp` reste inchangé car la colonne n'existe pas dans `olap.employees`, les données nominatives restant dans `raw.employe`.

## Références

- [Analyse de l'extraction](../raw/raw-data.md)
- [Dictionnaire des données](../raw/dictionnaire-donnees.xlsx)
- [Analyse des logs](../logs/logs-analysis.md)
- [Analyse de l'intégration tardive](../../analysis/late-integration.md)
- [Vues avant/après intégration tardive](../../../sql/audit/late_integration_views.sql)
- [Analyse SQL de l'intégration tardive](../../../sql/audit/late_integration_analysis.sql)
- [Contrôles des tickets](../../../sql/audit/ticket_verifications.sql)
- [Vérifications SQL de l'extraction](../../../sql/audit/raw_verifications.sql)
- [Contrôle de présence des données dans olap](../../../sql/audit/olap_verifications.sql)
