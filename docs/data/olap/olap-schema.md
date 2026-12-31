---
description: "Schéma relationnel du prototype olap : tables, clés, pseudonymisation des employés et conversion des dates."
---

# Schéma relationnel OLAP

Schéma relationnel du prototype, construit depuis `raw` pour interroger
l'extraction sans la modifier. Généré depuis la source Mermaid
[schema-relationnel.mmd](schema-relationnel.mmd).

![Schéma relationnel du prototype olap : les ventes au centre, reliées aux clients, employés et produits ; les logs conservés séparément](schema-relationnel.svg)

## Choix de modélisation

- Tables et colonnes en anglais, au pluriel, clés naturelles conservées ;
  colonnes du modèle de vente `NOT NULL`, `employees.pseudonym` unique.
  La contrainte `products_price_nonnegative` interdit un prix négatif et
  `products_price_finite` refuse `NaN` et l'infini. Le prix nul reste
  autorisé ; aucune borne haute métier n'est présumée.
- Les écritures critiques passent par les procédures correctives. Leurs
  triggers et leur journal propre sont décrits dans
  [les mesures correctives](../../analysis/corrective-measures.md).
- Dates converties en `DATE` depuis les numéros de série Excel ;
  `raw.calendrier` n'est pas repris, il ne servait qu'à la conversion.
- `employees` est pseudonymisé (`EMP-001` à `EMP-056`, par ordre
  croissant de `id`) : les colonnes nominatives et `hash_mdp` restent
  dans `raw.employe`.
- Les 41 377 ventes référencent toutes un client, un employé et un
  produit existants, à la seule date d'achat du 14 août. La conservation
  de toutes les ventes à cette date, y compris les 1 379 lignes
  intégrées tardivement, est une décision d'audit motivée par
  [l'analyse de l'intégration tardive](../../analysis/late-integration.md).
- `ticket_number` est associé à plusieurs clients : le couple
  (client, numéro) est la clé de travail, l'unicité globale restant à
  confirmer. Voir
  [l'analyse des tickets](../../analysis/ticket-uniqueness.md).
- `logs` reprend `raw.logs` en une ligne par champ modifié. Certaines
  lignes ciblées par une suppression n'existent plus dans `olap`. Les noms
  de tables et de champs sont alignés sur le modèle (`Ventes` devient `sales`,
  `CUSTUMER_ID` devient `customer_id`, etc.) ; `field_name` et
  `new_value` sont nullables pour les suppressions. Le détail des
  correspondances est dans [l'analyse des logs](../logs/logs-analysis.md).
  Ces 207 489 lignes historiques restent au statut `OBSERVED`. Les nouvelles
  opérations correctives sont ajoutées dans la même table `olap.logs`, avec
  les statuts `APPLIED` ou `REJECTED`, l'ancienne valeur, l'heure, le motif,
  l'origine déclarée et un `operation_id` commun aux champs d'une même
  opération. Voir [les mesures correctives](../../analysis/corrective-measures.md).
- Le schéma `audit` conserve les états avant et après intégration
  tardive dans quatre vues créées par
  [02_create_late_integration_views.sql](../../sql/ph2/02_create_late_integration_views.sql).
  Les mesures PH3 adaptent ces vues pour qu'elles restent limitées aux lignes
  historiques `OBSERVED`, et définissent la vue unique d'alerte dans
  [01_apply_corrective_measures.sql](../../sql/ph3/01_apply_corrective_measures.sql).
  Il ne contient aucune table : le journal reste dans `olap.logs`.
  `make reset-audit` recrée les objets du schéma `audit` sans modifier
  `olap.logs` ; seules les cibles de reconstruction `load-ph1` à `load-ph3`
  et `load-olap` repartent des lignes historiques.

## Vérifications

Le chargement des tables métier depuis `raw` est contrôlé ligne à ligne par
[05_verify_olap_data.sql](../../sql/ph1/05_verify_olap_data.sql) :
mêmes volumes, aucune ligne absente dans un sens ou dans l'autre. Les logs
historiques sont contrôlés par
[03_verify_historical_logs.sql](../../sql/ph2/03_verify_historical_logs.sql).
