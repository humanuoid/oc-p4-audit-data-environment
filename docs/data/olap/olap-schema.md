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
- `logs` reprend `raw.logs` en une ligne par champ modifié, sans clé
  étrangère : `row_id` pointe vers plusieurs tables et certaines lignes
  supprimées n'existent plus dans `olap`. Les noms de tables et de
  champs sont alignés sur le modèle (`Ventes` devient `sales`,
  `CUSTUMER_ID` devient `customer_id`, etc.) ; `field_name` et
  `new_value` sont nullables pour les suppressions. Le détail des
  correspondances est dans [l'analyse des logs](../logs/logs-analysis.md).
- Le schéma `audit` conserve les états avant et après intégration
  tardive dans quatre vues créées par
  [late_integration_views.sql](../../sql/audit/late_integration_views.sql).

## Vérifications

Le chargement depuis `raw` est contrôlé ligne à ligne par
[olap_verifications.sql](../../sql/audit/olap_verifications.sql) :
mêmes volumes, aucune ligne absente dans un sens ou dans l'autre.
