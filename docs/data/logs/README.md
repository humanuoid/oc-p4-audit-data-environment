# Logs de la base de données

Ce document décrit le format et le contenu des logs du classeur `Logs.xlsx` (mission 2), importés dans `raw.logs` puis chargés dans `olap.logs`. Les chiffres cités sont justifiés par [olap_verifications.sql](../../../sql/audit/olap_verifications.sql).

## Source et intégration

- Classeur source : `Logs.xlsx`, feuille `Logs`, enregistré sous `resources/extraction-logs-2024.08.14.xlsx`.
- `raw.logs` : 207 489 lignes, 7 colonnes texte.
- `olap.logs` : 207 489 lignes, 8 colonnes.
- Le contrôle de `raw.logs` vers `olap.logs` ne relève aucun écart : mêmes volumes, aucune ligne absente dans un sens ou dans l'autre.
- Dates converties depuis les numéros de série Excel avec l'origine `1899-12-30`, du 2024-08-14 au 2024-08-15.
- 19 `user_id` distincts et 41 981 `row_id` distincts.

## Format des logs

| Colonne `olap.logs` | Type | Rôle |
| --- | --- | --- |
| `id` | `BIGINT` généré | Identifiant de la ligne de log |
| `user_id` | `VARCHAR NOT NULL` | Utilisateur à l'origine de l'événement |
| `log_date` | `DATE NOT NULL` | Date de l'événement |
| `action` | `VARCHAR NOT NULL` | Action effectuée : `INSERT`, `UPDATE` ou `DELETE` |
| `target_table` | `VARCHAR NOT NULL` | Table concernée |
| `row_id` | `VARCHAR NOT NULL` | Identifiant de la ligne concernée |
| `field_name` | `VARCHAR` | Champ modifié, `NULL` pour une suppression |
| `new_value` | `VARCHAR` | Nouvelle valeur du champ, `NULL` pour une suppression |

Une ligne représente un événement : le changement d'un champ pour une ligne cible, ou sa suppression. Une insertion de vente produit ainsi cinq lignes, une par champ (`customer_id`, `employee_id`, `ean`, `purchase_date`, `ticket_number`). Seule la nouvelle valeur est présente dans `new_value` : l'ancienne valeur n'est pas fournie. Pour une suppression, `field_name` et `new_value` sont `NULL`.

Aucune clé étrangère n'est définie sur `olap.logs` : `row_id` pointe vers plusieurs tables et certaines lignes supprimées n'existent plus dans `olap`.

### Correspondance `raw.logs` vers `olap.logs`

| Colonne `raw.logs` | Colonne `olap.logs` |
| --- | --- |
| `id_user` | `user_id` |
| `date` | `log_date` |
| `action` | `action` |
| `table_insert` | `target_table` |
| `id_ligne` | `row_id` |
| `champs` | `field_name` |
| `detail` | `new_value` |

Les valeurs de `table_insert` sont traduites vers les noms de tables du modèle `olap` :

| `raw.logs.table_insert` | `olap.logs.target_table` |
| --- | --- |
| `Ventes` | `sales` |
| `Produits` | `products` |
| `Client` | `customers` |
| `Employé` | `employees` |

Les valeurs de `champs` sont alignées sur les noms de colonnes du modèle `olap` :

| `raw.logs.champs` | `olap.logs.field_name` |
| --- | --- |
| `CUSTUMER_ID` | `customer_id` |
| `id_employe` | `employee_id` |
| `EAN` | `ean` |
| `Date` | `purchase_date` |
| `ID ticket` | `ticket_number` |
| `prix` | `price` |
| `date_inscription` | `registration_date` |

`hash_mdp` reste inchangé : la colonne n'existe pas dans `olap.employees`, les données nominatives restant dans `raw.employe`.

## Contenu

| `action` | `target_table` | `field_name` | Lignes |
| --- | --- | --- | ---: |
| `INSERT` | `customers` | `registration_date` | 20 |
| `INSERT` | `sales` | `customer_id` | 41 377 |
| `INSERT` | `sales` | `ean` | 41 377 |
| `INSERT` | `sales` | `employee_id` | 41 377 |
| `INSERT` | `sales` | `purchase_date` | 41 377 |
| `INSERT` | `sales` | `ticket_number` | 41 377 |
| `UPDATE` | `employees` | `hash_mdp` | 7 |
| `UPDATE` | `products` | `price` | 575 |
| `DELETE` | `employees` | `NULL` | 2 |

- 206 905 insertions : 20 clients (date d'inscription) et 41 377 ventes avec cinq champs chacune.
- 582 mises à jour : 575 prix de produits et 7 `hash_mdp` d'employés.
- 2 suppressions d'employés, avec `field_name` et `new_value` à `NULL`, sur les `row_id` `c3d4e5f6789a0b1c2def3456789abcde1` et `f6e7d8c9b0a1e2d3f456789abc1234567`.

## Écarts constatés

- Le contrôle des utilisateurs ne trouve pas de correspondance dans `olap.employees.id` pour 1 des 19 `user_id` : `08c8b678f8e6f0caz05880ef4ebba10az`. Cet identifiant fait 33 caractères et contient un `z`, et concerne 207 469 lignes. Les 18 autres `user_id` (20 lignes) existent dans `olap.employees`. Le contrôle renvoie `ECHEC`.
- Les `row_id` des 2 suppressions d'employés font 33 caractères, alors que les `id` de `olap.employees` en font 32.

## Références

- [Analyse de l'extraction à plat](../raw/README.md)
- [Schéma relationnel OLAP](../OLAP/README.md)
- [Vérifications SQL de olap](../../../sql/audit/olap_verifications.sql)
