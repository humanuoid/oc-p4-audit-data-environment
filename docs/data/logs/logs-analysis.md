---
description: "Logs de la base de données : format, contenu, écarts et croisement avec les données, dont la trace de l'intégration tardive."
---

# Logs de la base de données

Format et contenu des logs du classeur `Logs.xlsx` (mission partie 2),
importés dans `raw.logs` puis chargés dans `olap.logs`. Les chiffres cités
sont justifiés par
[03_verify_historical_logs.sql](../../sql/ph2/03_verify_historical_logs.sql),
[04_verify_log_anomalies.sql](../../sql/ph2/04_verify_log_anomalies.sql),
[05_verify_olap_data.sql](../../sql/ph1/05_verify_olap_data.sql) et
[05_verify_tickets.sql](../../sql/ph2/05_verify_tickets.sql).

## Source et intégration

- Classeur source : `Logs.xlsx`, enregistré sous
  `resources/extraction-logs-2024.08.14.xlsx`.
- 207 489 lignes, 7 colonnes texte dans `raw.logs`. `olap.logs` reprend les
  colonnes historiques et ajoute les colonnes correctives ; les
  207 489 lignes historiques restent au statut `OBSERVED`. Le contrôle de
  chargement ne relève aucun écart sur ces lignes.
- Dates converties avec l'origine 1899-12-30 : `log_date` couvre les
  14 et 15 août 2024, et les dates journalisées de `purchase_date` et
  `registration_date` sont au format texte `AAAA-MM-JJ`.
- 19 auteurs distincts et 41 981 lignes cibles (`row_id`) distinctes.
  Les lignes historiques portent la trace de l'insertion du 15 août.

## Format

| Colonne `olap.logs` | Type | Rôle |
| --- | --- | --- |
| `id` | `BIGINT` généré | Identifiant de la ligne de log |
| `operation_id` | `UUID` nullable | Regroupe les lignes `APPLIED` d'une même opération |
| `logged_at` | `TIMESTAMPTZ` nullable | Heure de l'opération corrective |
| `user_id` | `VARCHAR NOT NULL` | Auteur de l'événement |
| `log_date` | `DATE NOT NULL` | Date de l'événement |
| `action` | `VARCHAR NOT NULL` | `INSERT`, `UPDATE` ou `DELETE` |
| `target_table` | `VARCHAR NOT NULL` | Table concernée |
| `row_id` | `VARCHAR NOT NULL` | Ligne concernée |
| `field_name` | `VARCHAR` | Champ modifié, `NULL` pour une suppression ou un rejet |
| `old_value` | `TEXT` nullable | Ancienne valeur capturée pour une opération corrective |
| `new_value` | `VARCHAR` | Nouvelle valeur, `NULL` pour une suppression ou un rejet |
| `status` | `VARCHAR NOT NULL` | `OBSERVED` historique, `APPLIED` ou `REJECTED` |
| `declared_origin` | `VARCHAR NOT NULL` | Origine déclarée, `UNKNOWN` si inconnue |
| `reason` | `TEXT` nullable | Motif fourni pour une opération corrective |
| `rejection_code` | `VARCHAR` nullable | Code court d'un rejet |
| `rejection_reason` | `TEXT` nullable | Message d'un rejet |

Une ligne représente le changement d'un champ pour une ligne cible, sa
suppression ou le résultat d'une tentative. Une vente insérée produit cinq
lignes, une par champ journalisé : client, employé, produit, date d'achat et
numéro de ticket.

Les lignes historiques `OBSERVED` ne contiennent que la nouvelle valeur,
jamais l'ancienne, et n'ont ni heure ni `operation_id`. Chaque clé (table,
ligne, champ) y est unique : 207 489 lignes pour 207 489 clés. Les nouvelles
opérations `APPLIED` ou `REJECTED` sont regroupées par `operation_id` et
peuvent concerner plusieurs fois le même champ au fil du temps.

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

Méthode : pour les lignes historiques `status = 'OBSERVED'`, pour chaque clé
(table, ligne, champ), la dernière valeur journalisée est comparée à la
table cible par `LEFT JOIN`, pour conserver les événements orphelins ; les
dates de `new_value` sont comparées en `DATE`, les prix en `NUMERIC`. Les
requêtes sont dans [04_verify_log_anomalies.sql](../../sql/ph2/04_verify_log_anomalies.sql).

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

- Les lignes historiques ne couvrent pas l'ensemble des tables : l'audit
  vérifie les événements journalisés, pas l'intégrité complète de la base.
- Pour les lignes historiques, `log_date` ne contient pas d'heure ;
  l'ordre de chargement `id` sert d'arbitrage. Les nouvelles opérations
  disposent de `logged_at`, mais leur couverture reste limitée aux
  procédures correctives.
- `raw.employe` est un snapshot antérieur aux mises à jour de mot de
  passe : la divergence des 7 hashs peut s'expliquer par ce décalage.
- Les lignes `APPLIED` et `REJECTED` ne font pas partie des 207 489 logs
  historiques. Le journal est décrit dans
  [les mesures correctives](../../analysis/corrective-measures.md).
