---
date: 2026-12-29
phase: "Phase 2 · Logs et intégration tardive"
description: "Logs de la base de données : format, contenu, écarts et croisement avec les données, dont la trace de l'insertion tardive du 15 août."
---

# Logs de la base de données

Ce document décrit le format et le contenu des logs du classeur `Logs.xlsx` (mission 2), importés dans `raw.logs` puis chargés dans `olap.logs`. Les chiffres cités sont justifiés par [olap_verifications.sql](../../sql/audit/olap_verifications.sql), [logs_verifications.sql](../../sql/audit/logs_verifications.sql), [ticket_verifications.sql](../../sql/audit/ticket_verifications.sql) et [late_integration_analysis.sql](../../sql/audit/late_integration_analysis.sql).

## Source et intégration

- Classeur source : `Logs.xlsx`, feuille `Logs`, enregistré sous `resources/extraction-logs-2024.08.14.xlsx`.
- `raw.logs` : 207 489 lignes, 7 colonnes texte.
- `olap.logs` : 207 489 lignes, 8 colonnes.
- Le contrôle de `raw.logs` vers `olap.logs` ne relève aucun écart : mêmes volumes, aucune ligne absente dans un sens ou dans l'autre.
- Dates converties depuis les numéros de série Excel avec l'origine `1899-12-30` : `log_date` du 2024-08-14 au 2024-08-15, et `new_value` des champs `purchase_date` et `registration_date` au format texte `AAAA-MM-JJ`.
- 19 `user_id` distincts et 41 981 `row_id` distincts.
- Les logs sont conservés tels quels : ils portent la date d'achat du 14 août pour toutes les ventes et la date d'insertion du 15 août pour 1 379 lignes intégrées tardivement.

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
| `new_value` | `VARCHAR` | Nouvelle valeur du champ, `NULL` pour une suppression ; dates en `AAAA-MM-JJ` pour `purchase_date` et `registration_date` |

Une ligne représente un événement : le changement d'un champ pour une ligne cible, ou sa suppression. Une insertion de vente produit ainsi cinq lignes, une par champ (`customer_id`, `employee_id`, `ean`, `purchase_date`, `ticket_number`). Seule la nouvelle valeur est présente dans `new_value` : l'ancienne valeur n'est pas fournie. Pour une suppression, `field_name` et `new_value` sont `NULL`.

Aucune clé étrangère n'est définie sur `olap.logs` : `row_id` pointe vers plusieurs tables et les identifiants de suppression ne correspondent pas toujours à une ligne présente dans `olap`.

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

Les valeurs de `detail` pour `Date` et `date_inscription` sont converties des numéros de série Excel vers le format texte `AAAA-MM-JJ` dans `new_value`.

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

## Croisement avec les données

Les événements de `olap.logs` sont croisés avec les tables cibles. Les requêtes sont dans [logs_verifications.sql](../../sql/audit/logs_verifications.sql).

### Méthode

- Périmètre : seuls les événements présents dans les logs sont contrôlés. L'absence de log pour une ligne n'est pas un écart en soi, les logs ne couvrant qu'une partie des tables.
- Pour `INSERT` et `UPDATE`, une variable est identifiée par `(target_table, row_id, field_name)`. Pour `DELETE`, l'événement porte sur la ligne entière `(target_table, row_id)`, avec `field_name` et `new_value` à `NULL`.
- Chaque clé `(target_table, row_id, field_name)` est unique : 207 489 lignes pour 207 489 clés distinctes. Pour chaque table, la dernière valeur de chaque variable est sélectionnée avec `DISTINCT ON`, puis comparée à la table cible.
- Les jointures partent des logs en `LEFT JOIN` vers la table cible pour conserver les événements orphelins. Pour les ventes, les cinq champs d'une même vente sont regroupés par `row_id` avant la comparaison à `olap.sales`.
- Les dates de `new_value` sont déjà au format texte `AAAA-MM-JJ` et sont comparées avec `CAST(new_value AS DATE)`. Les prix restent en texte et sont comparés en `NUMERIC`.
- `hash_mdp` n'existe pas dans `olap.employees` : les mises à jour correspondantes sont contrôlées dans `raw.employe`.

### Couverture

| Table cible | Lignes dans `olap` | Lignes citées par un log | Part |
| --- | ---: | ---: | ---: |
| `customers` | 2 297 | 20 | 0,87 % |
| `employees` | 56 | 9 | 16,07 % |
| `products` | 18 040 | 575 | 3,19 % |
| `sales` | 41 377 | 41 377 | 100,00 % |

Les 9 lignes employés citées comprennent 7 mises à jour de mot de passe et 2 suppressions.

### Utilisateurs

Ce contrôle figure dans `olap_verifications.sql` et n'est pas dupliqué dans `logs_verifications.sql`.

- 19 `user_id` distincts, dont 18 existent dans `olap.employees` et 1 est absent.
- Le `user_id` absent est `08c8b678f8e6f0caz05880ef4ebba10az` : 33 caractères, format hexadécimal invalide, présent sur 207 469 lignes.
- Ce `user_id` n'est la cible d'aucun `DELETE` d'employé : il n'a pas été supprimé entre temps.
- Cet utilisateur est l'auteur des événements, pas leur cible. Les contrôles par table restent donc possibles sur les `row_id`.
- Les 18 utilisateurs présents sont rapprochés de leur pseudonyme `EMP-xxx`, sans exposer de donnée nominative.

### Résultats par table

| Table / champ | Logs | Résultat |
| --- | ---: | --- |
| `customers.registration_date` | 20 | 20 dates conformes, 0 divergence, 0 client absent |
| `products.price` | 575 | 439 prix conformes, 136 divergents, 0 produit absent |
| `sales` (5 champs) | 41 377 ventes | 41 377 ventes complètes et conformes aux logs sur les 5 champs |
| `sales` (tickets et produits) | 41 377 ventes | 1 808 numéros distincts, 2 297 couples client-ticket, 419 numéros associés à plusieurs clients ; 16 groupes client-ticket-produit répétés, à qualifier |
| `employees.hash_mdp` | 7 | 7 cibles existantes, 7 hash valides, 7 divergents du snapshot `raw.employe` |
| `employees` en `DELETE` | 2 | 2 suppressions avec identifiant invalide |

### Constats à qualifier et points à préserver

- **136 prix divergents, à qualifier** : les 136 valeurs journalisées sont comprises entre 45 292 et 45 639, proches de numéros de série de dates Excel, alors que les prix unitaires de `olap.products` sont courants. Les 136 produits concernés sont distincts. L'hypothèse privilégiée est une confusion avec des dates Excel dans les logs ; la cause et la valeur de référence restent à confirmer.
- **2 suppressions d'employés avec identifiant invalide** : les `row_id` des deux `DELETE` font 33 caractères au lieu de 32 et ne correspondent à aucun employé dans `olap.employees`. Les 56 employés sont toujours présents. L'hypothèse d'une erreur d'identifiant ou d'une suppression jamais appliquée reste à confirmer.
- **7 mises à jour de mot de passe** : les cibles existent dans `olap` et dans `raw` (`EMP-001`, `EMP-002`, `EMP-009`, `EMP-012`, `EMP-032`, `EMP-034`, `EMP-053`), les nouveaux hashs sont valides et diffèrent tous du snapshot `raw.employe`. Le champ n'étant pas porté dans `olap.employees`, ces mises à jour restent en attente d'application dans `raw.employe.hash_mdp` ou d'une règle de traitement à définir.
- Aucune divergence relevée sur `customers.registration_date`.
- **419 numéros de ticket associés à plusieurs clients, à qualifier** : les logs de ventes reproduisent les 1 808 numéros distincts, les 2 297 couples client-ticket et les 419 numéros associés à plusieurs clients (maximum 4 clients, 413 numéros également associés à plusieurs employés). Les `INSERT` enregistrent déjà ce constat et aucun `UPDATE` de vente ne le modifie. L'unicité globale du numéro est une hypothèse de règle métier ; voir [l'analyse des tickets et des produits répétés](../../analysis/ticket-uniqueness.md).
- **16 groupes client-ticket-produit répétés, à qualifier** : 32 lignes portent un même couple client-ticket-produit avec des identifiants de vente distincts, le même employé et la même date. Présent avant et après intégration tardive, ce constat peut correspondre à plusieurs unités d'un même produit, faute de colonne quantité, ou à des doublons. Les lignes tardives n'ajoutent aucun produit déjà présent dans le ticket.
- Les 1 379 ventes insérées le 15 août sont complètes et conformes aux logs sur leurs cinq champs. Leur particularité est la date d'insertion, pas une différence de valeur.

### Intégration tardive des ventes du 15 août

- Les logs de ventes du 15 août contiennent 6 895 lignes, soit 1 379 ventes avec cinq champs chacune. Les autres ventes, au nombre de 39 998, sont insérées le 14 août.
- Les 1 379 lignes tardives appartiennent à 762 couples client-ticket déjà présents le 14 août, répartis sur 700 numéros de ticket et 56 employés. Elles n'ajoutent aucun produit déjà présent dans le ticket et ne présentent aucun doublon interne.
- Parmi ces 700 numéros, 235 sont des numéros associés à plusieurs clients : ils portent 552 lignes tardives et 297 couples client-ticket. Le nombre total de numéros associés à plusieurs clients reste 419 avant et après intégration ; l'intégration tardive ne crée ni ne corrige ce constat, détaillé dans [l'analyse des tickets et des produits répétés](../../analysis/ticket-uniqueness.md).
- L'audit retient la date d'achat portée par le couple client-ticket : ces lignes restent donc datées du 14 août. Les logs conservent la trace de l'intégration du lendemain. Voir [le rapport de synthèse](../../audit-report.md).
- Les vues d'audit conservent les états avant et après intégration. L'analyse complète figure dans [late-integration.md](../../analysis/late-integration.md).
- Avant l'intégration, le 14 août compte 39 998 ventes pour 275 186,59 €. Après intégration, il compte 41 377 ventes pour 284 243,88 €. L'écart est de 1 379 ventes et 9 057,29 €.
- Les logs restent inchangés. Les 41 377 ventes sont conformes aux logs sur leurs cinq champs ; les analyses de tickets sont dans [ticket_verifications.sql](../../sql/audit/ticket_verifications.sql).

### Limites

- Les logs ne couvrent pas l'ensemble des tables : l'audit vérifie les événements journalisés, pas l'intégrité complète de la base.
- `log_date` ne contient pas d'heure ; l'ordre de chargement `id` sert d'arbitrage. L'unicité actuelle des clés rend cet arbitrage sans effet.
- `raw.employe` est un snapshot antérieur aux mises à jour de mot de passe : la divergence des 7 hashs peut s'expliquer par ce décalage et ne remet pas en cause le modèle `olap`.
- La date d'achat est portée par la vente et le ticket ; les logs apportent la date d'insertion dans la base.

## Références

- [Analyse de l'extraction à plat](../raw/raw-data.md)
- [Schéma relationnel OLAP](../olap/olap-schema.md)
- [Analyse de l'intégration tardive](../../analysis/late-integration.md)
- [Analyse des tickets et des produits répétés](../../analysis/ticket-uniqueness.md)
- [Rapport de synthèse](../../audit-report.md)
- [Vues avant/après intégration tardive](../../sql/audit/late_integration_views.sql)
- [Analyse SQL de l'intégration tardive](../../sql/audit/late_integration_analysis.sql)
- [Contrôles des tickets](../../sql/audit/ticket_verifications.sql)
- [Vérifications SQL de olap](../../sql/audit/olap_verifications.sql)
- [Vérifications croisées des logs](../../sql/audit/logs_verifications.sql)
