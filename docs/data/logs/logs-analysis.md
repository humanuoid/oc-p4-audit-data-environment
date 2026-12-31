---
description: "Logs de la base de données : format, contenu, écarts et croisement avec les données, dont la trace de l'intégration tardive."
---

# Logs de la base de données

Format et contenu des logs du classeur `Logs.xlsx` (mission partie 2),
importés dans `raw.logs` puis chargés dans `olap.logs`. Les chiffres cités
sont justifiés par
[logs_verifications.sql](../../sql/audit/logs_verifications.sql),
[olap_verifications.sql](../../sql/audit/olap_verifications.sql) et
[ticket_verifications.sql](../../sql/audit/ticket_verifications.sql).

## Source et intégration

- Classeur source : `Logs.xlsx`, enregistré sous
  `resources/extraction-logs-2024.08.14.xlsx`.
- 207 489 lignes, 7 colonnes texte dans `raw.logs`, 8 dans `olap.logs`
  (l'identifiant `id` est généré au chargement) ; le contrôle de
  chargement ne relève aucun écart.
- Dates converties avec l'origine 1899-12-30 : `log_date` couvre les
  14 et 15 août 2024, et les dates journalisées de `purchase_date` et
  `registration_date` sont au format texte `AAAA-MM-JJ`.
- 19 auteurs distincts et 41 981 lignes cibles (`row_id`) distinctes.
  Les logs sont conservés tels quels : ils portent la trace de
  l'insertion du 15 août.

## Format

| Colonne `olap.logs` | Type | Rôle |
| --- | --- | --- |
| `id` | `BIGINT` généré | Identifiant de la ligne de log |
| `user_id` | `VARCHAR NOT NULL` | Auteur de l'événement |
| `log_date` | `DATE NOT NULL` | Date de l'événement |
| `action` | `VARCHAR NOT NULL` | `INSERT`, `UPDATE` ou `DELETE` |
| `target_table` | `VARCHAR NOT NULL` | Table concernée |
| `row_id` | `VARCHAR NOT NULL` | Ligne concernée |
| `field_name` | `VARCHAR` | Champ modifié, `NULL` pour une suppression |
| `new_value` | `VARCHAR` | Nouvelle valeur, `NULL` pour une suppression |

Une ligne représente le changement d'un champ pour une ligne cible, ou
sa suppression : une vente insérée produit cinq lignes, une par champ.
Seule la nouvelle valeur est journalisée, jamais l'ancienne. Chaque clé
(table, ligne, champ) est unique : 207 489 lignes pour 207 489 clés.
Aucune clé étrangère n'est définie : `row_id` pointe vers plusieurs
tables.

Les noms issus du fichier source sont alignés sur le modèle `olap` :
`Ventes` devient `sales`, `Client` devient `customers`, `CUSTUMER_ID`
devient `customer_id`, `Date` devient `purchase_date`, etc. `hash_mdp`
reste inchangé car la colonne n'existe pas dans `olap.employees`.

## Contenu

| `action` | `target_table` | Détail | Lignes |
| --- | --- | --- | ---: |
| `INSERT` | `customers` | 20 dates d'inscription | 20 |
| `INSERT` | `sales` | 41 377 ventes, 5 champs chacune | 206 885 |
| `UPDATE` | `products` | 575 prix | 575 |
| `UPDATE` | `employees` | 7 mots de passe | 7 |
| `DELETE` | `employees` | 2 identifiants invalides | 2 |

Les ventes sont la seule table couverte à 100 % par les logs (0,87 % des
clients, 16,07 % des employés, 3,19 % des produits) : l'audit porte sur
les événements journalisés, pas sur l'intégrité complète de la base.

## Écarts constatés

- Un auteur sur 19 est absent de `olap.employees` :
  `08c8b678f8e6f0caz05880ef4ebba10az`, 33 caractères avec un `z`,
  présent sur 207 469 lignes. Aucun `DELETE` ne le concerne : c'est
  l'auteur des événements, pas leur cible.
- Les 2 `DELETE` visent des `row_id` de 33 caractères, alors que les
  `id` de `olap.employees` en font 32 : les 56 employés sont toujours
  présents.

## Croisement avec les données

Méthode : pour chaque clé (table, ligne, champ), la dernière valeur
journalisée est comparée à la table cible par `LEFT JOIN`, pour conserver
les événements orphelins ; les dates de `new_value` sont comparées en
`DATE`, les prix en `NUMERIC`. Les requêtes sont dans
[logs_verifications.sql](../../sql/audit/logs_verifications.sql).

| Table / champ | Logs | Résultat |
| --- | ---: | --- |
| `customers.registration_date` | 20 | 20 dates conformes, 0 divergence, 0 client absent |
| `products.price` | 575 | 439 prix conformes, 136 divergents, 0 produit absent |
| `sales` (5 champs) | 41 377 | 41 377 ventes complètes et conformes aux logs |
| `sales` (tickets) | 41 377 | reproduisent les numéros partagés et les produits répétés, à qualifier dans [l'analyse des tickets](../../analysis/ticket-uniqueness.md) |
| `employees.hash_mdp` | 7 | 7 cibles existantes (`EMP-001`, `EMP-002`, `EMP-009`, `EMP-012`, `EMP-032`, `EMP-034`, `EMP-053`), 7 hashs valides et divergents du snapshot `raw.employe` |
| `employees` en `DELETE` | 2 | 2 identifiants invalides, cibles absentes |

### Constats à qualifier

- **136 prix divergents** : les valeurs journalisées vont de 45 292 à
  45 639 et ressemblent à des numéros de série de dates Excel ; erreur
  de journalisation ou de conversion à confirmer, et valeur de
  référence pour un audit de prix à définir.
- **7 mises à jour de mot de passe** : le champ n'est pas porté dans
  `olap.employees` ; application au référentiel brut ou autre canal de
  mise à jour à documenter.

### Intégration tardive des ventes du 15 août

- 6 895 lignes de logs de ventes le 15 août, soit 1 379 ventes ; les
  39 998 autres ventes sont insérées le 14 août.
- Les 1 379 lignes tardives complètent 762 couples client-ticket déjà
  présents le 14, répartis sur 700 numéros, avec le même employé, sans
  produit déjà présent ni doublon interne. Elles sont conformes aux
  logs sur leurs cinq champs : leur particularité est la date
  d'insertion, pas une différence de valeur.
- Avant intégration, le 14 août compte 39 998 ventes pour 275 186,59 € ;
  après, 41 377 pour 284 243,88 €. L'analyse complète, les états et
  l'hypothèse de date d'achat sont dans
  [late-integration.md](../../analysis/late-integration.md).

## Limites

- Les logs ne couvrent pas l'ensemble des tables : l'audit vérifie les
  événements journalisés, pas l'intégrité complète de la base.
- `log_date` ne contient pas d'heure ; l'ordre de chargement `id` sert
  d'arbitrage.
- `raw.employe` est un snapshot antérieur aux mises à jour de mot de
  passe : la divergence des 7 hashs peut s'expliquer par ce décalage.
