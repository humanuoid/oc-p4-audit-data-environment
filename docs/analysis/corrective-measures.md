---
description: "Mesures correctives du prototype : validation, procédures, triggers, journal enrichi dans olap.logs et vue unique d'alertes."
---

# Mesures correctives du prototype

Le prototype applique les mesures R1 à R5 du
[rapport d'audit](../audit-report.md) sur la base locale `poc_olap`. Les
mesures R6 à R8 restent conditionnées aux décisions métier. `raw` et les
207 489 lignes historiques de `olap.logs` ne sont pas modifiées dans leur
contenu d'origine.

## Mesures retenues

| Réf. | Mise en œuvre dans le prototype | Limite volontaire |
| --- | --- | --- |
| R1 | Contraintes `products_price_nonnegative` et `products_price_finite`, types SQL, clés primaires et étrangères existantes, validations avant écriture dans les procédures, dont l'identifiant de suppression d'employé. | Aucune borne haute de prix n'est présumée. Un prix très élevé n'est pas refusé sans règle métier validée. |
| R2 | Vue unique `audit.alerts`, interrogeable en lecture seule, avec une structure identique pour tous les types d'alerte. | Pas de notification externe ni d'ordonnanceur dans le prototype. |
| R3 | `olap.logs` enregistre les tentatives avec le statut `APPLIED` ou `REJECTED`, le motif, l'origine déclarée et le motif du rejet. Les triggers écrivent les changements réellement appliqués. | Seules les tentatives passant par les procédures sont tracées. |
| R4 | Colonnes `declared_origin` et `reason` dans `olap.logs`. Une origine absente devient explicitement `UNKNOWN`. | L'origine est seulement déclarée par l'appelant. Les sources ne démontrent pas le canal ou le système d'intégration des ventes. |
| R5 | Colonnes `old_value` et `new_value` dans `olap.logs`. Une mise à jour de prix produit une ligne ; une vente insérée produit cinq lignes. | Les mises à jour et suppressions de ventes ne sont pas prises en charge. |

Les mesures R6, R7 et R8 ne sont pas imposées : aucun travail sur l'unicité
globale du ticket, les produits répétés ou la valorisation n'est effectué.

Toutes les modifications des tables `olap.products` et `olap.logs` sont
regroupées dans l'unique fichier
[01_alter_tables.sql](../sql/ph3/01_alter_tables.sql).
Les autres fichiers PH3 créent les vues, les triggers et les procédures sans
modifier les tables. Les scripts PH1 et PH2 décrivent et chargent l'état de
base avant ces mesures.

## Journal unique dans olap.logs

`olap.logs` reste la table de log du prototype, enrichie pour les écritures
correctives. Les lignes historiques gardent leur contenu et reçoivent
`status = 'OBSERVED'`. Elles n'ont ni heure (`logged_at`), ni ancienne valeur
(`old_value`), ni opération corrective (`operation_id`).

Les nouvelles écritures utilisent :

- `APPLIED` : le changement a été effectué et sa trace est validée dans la
  même transaction ;
- `REJECTED` : la tentative a été refusée sans modification de la cible ;
  `rejection_code` et `rejection_reason` donnent le motif.

Une opération appliquée est identifiée par un `operation_id`. Une vente
insérée produit cinq lignes `APPLIED` qui partagent cet identifiant, l'auteur,
le motif, l'origine déclarée et l'horodatage. Une mise à jour de prix produit
une seule ligne avec `old_value` et `new_value`. Une suppression d'employé
passe par `audit.delete_employee` et produit une ligne `DELETE` appliquée ou
rejetée. Un rejet produit une ligne `REJECTED`, sans changement métier.

Les colonnes ajoutées à `olap.logs` sont `operation_id`, `logged_at`,
`old_value`, `status`, `declared_origin`, `reason`, `rejection_code` et
`rejection_reason`. `new_value` reste la nouvelle valeur texte. Le schéma
`audit` ne contient aucune table : il regroupe les vues, les fonctions de
trigger et les procédures.

Les triggers refusent les écritures directes sur `olap.products` et
`olap.sales` lorsqu'aucune procédure ne fournit le contexte de l'opération.
Les contraintes PostgreSQL restent le dernier filet : une clé étrangère
invalide ou un prix négatif sont refusés par la base.

Les gestes techniques communs sont regroupés dans quatre procédures du schéma
`audit` : `read_operation_context`, `set_operation_context`,
`clear_operation_context` et `log_rejection`. Elles lisent, posent ou effacent
le contexte local de la transaction et centralisent l'écriture d'une ligne
`REJECTED`. Elles ne valident ni n'annulent la transaction et ne portent
aucune règle métier.

### Propriétés ACID

- Les procédures ne contiennent ni `COMMIT` ni `ROLLBACK` : l'appelant garde
  la maîtrise de la transaction.
- Un rejet métier ajoute une ligne `REJECTED` sans modifier la table cible.
  Si l'appelant valide, le rejet reste visible ; s'il annule, il disparaît.
- Une erreur pendant l'écriture annule la sous-transaction métier, puis la
  procédure ajoute le rejet avec le code PostgreSQL et le message.
- Les lignes de log d'une opération appliquée sont validées ou annulées avec
  la donnée métier.
- Le verrouillage `FOR UPDATE` du produit sérialise deux mises à jour
  concurrentes du même prix.

### Ce que le journal permet de vérifier

Le journal constate ce qui a été demandé, accepté ou refusé : une vente
appliquée existe avec ses cinq champs, un rejet ne laisse aucun changement
dans la cible et une mise à jour de prix conserve l'ancienne et la nouvelle
valeur. La vue `audit.alerts` signale les opérations rejetées.

Le journal permet de vérifier la donnée cible sans reconstituer les ventes et
sans prouver le rafraîchissement du cube OLAP ou de Power BI.

## Alertes

`audit.alerts` est une vue, pas une table de stockage. Toutes les règles
sont regroupées dans cette vue unique : chaque ligne possède les mêmes
colonnes `alert_type`, `source`, `observed_on`, `target_table`, `target_id`,
`detail` et `operation_id`. Les alertes ne modifient aucune donnée et ne
décident pas qu'une vente est erronée.

Après un chargement complet, l'état historique donne :

| Alerte | Volume | Source |
| --- | ---: | --- |
| `PRICE_DIVERGENCE` | 136 produits | Dernier prix journalisé différent du prix actuel |
| `INVALID_IDENTIFIER` | 2 événements | Deux suppressions d'employés portant un identifiant de 33 caractères au lieu de 32 |
| `UNKNOWN_AUTHOR` | 1 auteur, 207 469 événements | Auteur historique absent du référentiel |
| `LATE_INTEGRATION` | 1 379 ventes | Date d'intégration postérieure d'un jour à la date d'achat |

Une cible absente après un `DELETE` n'est pas une anomalie en soi : c'est
cohérent avec une suppression réussie. La vue ne signale donc pas l'absence
en elle-même. Les deux événements historiques sont classés
`INVALID_IDENTIFIER` parce que leur identifiant fait 33 caractères au lieu
des 32 attendus, alors que les 56 employés sont toujours présents. Une
tentative de suppression avec l'un de ces identifiants est refusée par
`audit.delete_employee` avec le code `EMPLOYEE_ID_INVALID`.

Les opérations correctives ajoutent la famille `REJECTED_OPERATION` lorsqu'une
procédure refuse une tentative. Aucune alerte de cette famille n'existe sur
une base fraîchement reconstruite sans opération corrective. Les familles
sans cas dans l'échantillon, comme une suppression encore applicable ou une
cible absente après une opération appliquée, ne sont pas conservées. Les intégrations
tardives nouvelles sont détectées à partir de l'horodatage de l'opération et
de la date d'achat, sans seuil métier présumé. Un écart n'est pas une
preuve de doublon ou de fraude.

Les anciens logs n'ont pas d'heure : l'écart historique est mesuré en jours.
Une vente du même jour qu'un achat n'est pas signalée par cette règle, faute
de pouvoir comparer une heure d'achat inexistante.

### Suggestion métier non mise en œuvre

Une piste à soumettre au métier serait de signaler une mise à jour de prix
lorsque le nouveau prix s'écarte fortement du prix initial. Les valeurs
anciennes et nouvelles sont déjà conservées par le journal, mais le seuil,
le mode de comparaison et la conduite à tenir restent à valider. Cette
suggestion n'est pas codée dans le prototype : elle n'ajoute ni alerte
`PRICE_LARGE_VARIATION` ni borne haute de prix.

## Exploitation

Les scripts SQL sont rangés par phase et numérotés dans leur ordre de lecture.

**PH1, analyse et modèle**

- [00_reset_audit_schema.sql](../sql/ph1/00_reset_audit_schema.sql) :
  nettoyage des objets `audit` avant un nouvel état PH1 ;
- [01_create_raw_tables.sql](../sql/ph1/01_create_raw_tables.sql) : schéma
  brut et tables d'atterrissage ;
- [02_create_olap_tables.sql](../sql/ph1/02_create_olap_tables.sql) : modèle
  `olap` de base, avant les mesures correctives ;
- [03_load_olap_data.sql](../sql/ph1/03_load_olap_data.sql) : chargement des
  quatre tables métier ;
- [04_verify_raw_data.sql](../sql/ph1/04_verify_raw_data.sql) et
  [05_verify_olap_data.sql](../sql/ph1/05_verify_olap_data.sql) : contrôles ;
- [06_query_revenue.sql](../sql/ph1/06_query_revenue.sql) : chiffre
  d'affaires.

**PH2, logs et audit**

- [01_load_historical_logs.sql](../sql/ph2/01_load_historical_logs.sql) :
  chargement des 207 489 logs historiques ;
- [02_create_late_integration_views.sql](../sql/ph2/02_create_late_integration_views.sql) :
  vues avant/après de l'intégration tardive ;
- [03_verify_historical_logs.sql](../sql/ph2/03_verify_historical_logs.sql),
  [04_verify_log_anomalies.sql](../sql/ph2/04_verify_log_anomalies.sql),
  [05_verify_tickets.sql](../sql/ph2/05_verify_tickets.sql) et
  [06_analyze_late_integration.sql](../sql/ph2/06_analyze_late_integration.sql) :
  contrôles et analyse.

**PH3, mesures correctives**

- [01_alter_tables.sql](../sql/ph3/01_alter_tables.sql) : seul fichier qui
  modifie `olap.products` et `olap.logs` ; contraintes et colonnes correctives ;
- [02_create_audit_views.sql](../sql/ph3/02_create_audit_views.sql) : vues
  d'audit historiques et vue unique des alertes ;
- [03_create_triggers.sql](../sql/ph3/03_create_triggers.sql) : contexte de
  journalisation, triggers et capture des changements ;
- [04_update_product_price.sql](../sql/ph3/04_update_product_price.sql),
  [05_insert_sale.sql](../sql/ph3/05_insert_sale.sql) et
  [06_delete_employee.sql](../sql/ph3/06_delete_employee.sql) : procédures
  d'écriture avec validation et journalisation ;
- [07_analyze_alerts.sql](../sql/ph3/07_analyze_alerts.sql) : analyse
  systématique en lecture seule ;
- [08_demo_operations.sql](../sql/ph3/08_demo_operations.sql) : scénarios
  de démonstration valides et invalides, à jouer sur une base PH3 fraîche.

Commandes principales :

```bash
make load-ph1 && make check-ph1   # état PH1
make load-ph2 && make check-ph2   # état PH2
make load-ph3                     # état PH3
make analyze-ph3                  # alertes en lecture seule
make demo-ph3                     # scénarios de démonstration
make load-olap                    # enchaîne PH1, PH2 et PH3
```

`make load-ph1`, `make load-ph2` et `make load-ph3` reconstruisent chacun
l'état de leur phase depuis `raw`. `make load-olap` reconstruit tout le
prototype et repart donc des 207 489 lignes historiques. `make reset-audit`
rejoue `00_reset_audit_schema.sql` puis les six fichiers d'application PH3
sans supprimer les lignes déjà journalisées dans `olap.logs`.

## Limites du prototype

- Les procédures couvrent la mise à jour d'un prix, l'insertion d'une vente
  et la suppression d'un employé.
- Le blocage des écritures directes est une mesure technique du prototype,
  pas un modèle complet de privilèges PostgreSQL. Le prototype reste
  exploité avec le rôle `postgres`.
- Une violation directe d'une contrainte produit une erreur PostgreSQL sans
  ligne dans `olap.logs`. Seules les tentatives passant par les procédures
  sont journalisées.
- La vue d'alerte ne déclenche aucun envoi externe. Sa consultation
  systématique reste manuelle ou planifiée hors du prototype.
- Le raccordement des applications, le traitement des données historiques et
  les décisions R6 à R8 restent hors de cette mise en œuvre.
