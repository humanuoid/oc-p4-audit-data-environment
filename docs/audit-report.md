---
description: "Rapport d'audit concis de l'environnement de données SuperSmartMarket : constats, analyse, recommandations et plan d'action."
subtitle: "Rapport d'audit de la situation étudiée"
client: "SuperSmartMarket"
author: "Emmanuel M."
version: "PH3.2"
date: "Décembre 2026"
---

# Audit de l'environnement de données

## 1. Résumé exécutif

L'audit porte sur l'extraction du cube OLAP et les logs des 14 et 15 août
2024, étudiés dans le prototype local `poc_olap`. Il établit les faits
suivants :

- **Chiffre d'affaires estimé.** 41 377 ventes datées du 14 août, sans
  quantité ni montant : 284 243,88 € au prix catalogue, seconde valeur
  observée dans Power BI.
- **Intégration tardive.** 1 379 ventes insérées le 15 août avec la date
  d'achat du 14 août complètent 762 couples client-ticket déjà présents. Le
  chiffre d'affaires passe de 275 186,59 € à 284 243,88 € (+9 057,29 €),
  sans suppression ni modification de date.
- **Journalisation partielle.** Les logs couvrent toutes les ventes sur
  cinq champs, mais seulement une partie des autres tables ; ils ne
  conservent ni l'ancienne valeur ni l'heure.
- **Points à qualifier.** 419 numéros de ticket partagés, 16 groupes de
  produits répétés, 136 prix divergents, 2 tentatives de suppression
  invalides, 7 mises à jour de mot de passe et 1 auteur inconnu.

Les recommandations renforcent la validation des écritures, la traçabilité
des modifications et la détection des anomalies. Les décisions métier sur
les tickets, les produits répétés et la valorisation conditionnent les
dernières mesures.

## 2. Introduction

### 2.1 Contexte

Une erreur a été constatée sur le cube OLAP utilisé par l'équipe Data
Analyse. Le cube alimente les tableaux de bord Power BI, où le chiffre
d'affaires du 14 août 2024 a été observé successivement à 275 186,59 €
puis à 284 243,88 € : c'est le symptôme initial de l'audit. L'audit
vérifie l'architecture, les données et les logs avant de formuler des
recommandations.

### 2.2 Objectifs

L'audit vise à décrire les systèmes et les données, vérifier les volumes et
la cohérence entre extraction, modèle OLAP et logs, puis analyser la
variation du chiffre d'affaires observée dans Power BI.

### 2.3 Périmètre

Le périmètre couvre l'extraction à plat du cube OLAP, cinq feuilles pour
63 769 lignes, et les 207 489 lignes de logs des 14 et 15 août 2024. Les
données sont étudiées dans le prototype PostgreSQL `poc_olap`, organisé en
schémas `raw`, `olap` et `audit`. La base en production est hors périmètre.

### 2.4 Méthodologie

L'extraction et les logs sont importés sans transformation dans `raw`,
puis typés et modélisés dans `olap`. Les vues du schéma `audit` conservent
les états avant et après intégration tardive. Les contrôles sont réalisés
en lecture seule avec les scripts SQL listés en annexe. Chaque constat
distingue le **fait mesuré**, l'**hypothèse** et la **question** ouverte.

## 3. Description de l'entité auditée

### 3.1 Systèmes et architecture observés

D'après le schéma fourni, la base en live Microsoft SQL Server est la
source de tout le système. Elle alimente le cube OLAP Azure Analysis
Services, le site internet et l'ERP. Le cube alimente Power BI pour
l'équipe Data Analyse. Aucun entrepôt ni ETL n'est documenté entre la base
et le cube ; le sens des échanges avec le site et l'ERP n'est pas précisé.

### 3.2 Données et prototype

L'extraction contient cinq feuilles : Vente Détail (41 377 lignes),
Produits (18 040), Clients (2 297), Calendrier (1 999) et Employé (56).
Les logs sont chargés séparément dans `raw.logs`.

Dans `olap`, `sales` relie un client, un employé, un produit, une date
d'achat et un numéro de ticket. Elle ne porte ni quantité ni montant, et
aucune table ticket n'est fournie. Les dates Excel sont converties en dates
SQL et les employés sont pseudonymisés de `EMP-001` à `EMP-056`. Les
données brutes et les logs restent inchangés dans `raw`.

### 3.3 Processus de journalisation

Une ligne de log décrit le changement d'un champ pour une ligne cible, ou
la suppression d'une ligne. Une insertion de vente produit cinq lignes,
une par champ journalisé. Le journal conserve l'auteur, la date,
l'action, la table, la ligne, le champ et la nouvelle valeur. Seule la nouvelle valeur est journalisée, la date ne
comporte pas d'heure et la couverture des tables est partielle.

## 4. Constats de l'audit

- **C1. Intégration tardive de 1 379 ventes.** 39 998 ventes sont insérées
  le 14 août et 1 379 le 15 août avec la date d'achat du 14. Elles
  complètent 762 couples client-ticket déjà présents, avec le même employé,
  sans produit déjà présent ni doublon. Le chiffre d'affaires passe de
  275 186,59 € à 284 243,88 € (+9 057,29 €), sans suppression ni
  modification de date. La variation observée dans Power BI est compatible
  avec cette intégration, à confirmer avec l'exploitation.
- **C2. Valorisation incomplète des ventes.** Les 41 377 ventes ne portent
  ni quantité ni montant. Le chiffre d'affaires est estimé par la somme des
  prix catalogue des produits : 284 243,88 €. Cette valeur correspond à la
  seconde valeur observée dans Power BI ; elle reflète le prix catalogue de
  `olap.products`, pas le prix payé.
- **C3. Numéros de ticket partagés.** 1 808 numéros distincts couvrent
  2 297 couples client-ticket. 419 numéros sont associés à plusieurs
  clients (4 au maximum) et concernent 16 181 ventes (39,11 %) ; 413 de ces
  numéros concernent aussi plusieurs employés. Le constat est présent avant
  et après l'intégration tardive, dans les logs comme dans l'extraction. Le
  couple client-ticket est retenu comme clé de travail.
- **C4. Produits répétés dans un même couple client-ticket.** 16 groupes
  client-ticket-produit portent 32 lignes (2 au maximum par groupe), avec le
  même employé et la même date, mais des identifiants de vente distincts.
  Le constat est présent avant et après l'intégration tardive. Sans colonne
  quantité, ces lignes peuvent représenter plusieurs unités ou des doublons.
- **C5. Journalisation partielle et sans historique complet.** Les logs
  couvrent 100 % des ventes sur leurs cinq champs (client, employé,
  produit, date d'achat et numéro de ticket), mais seulement une partie
  des autres tables : 20 dates d'inscription clients, 575 prix et
  9 événements employés. Ils ne conservent que la nouvelle valeur, sans
  heure, et l'état antérieur d'un champ modifié n'est pas reconstituable.
  Les 207 489 lignes correspondent à 207 489 clés distinctes (table, ligne,
  champ). Le prototype enrichit `olap.logs` pour les nouvelles opérations
  correctives : statut, heure, motif, origine déclarée et ancienne valeur.
  Les lignes historiques restent au statut `OBSERVED`. Ces traces ne
  permettent pas de reconstituer ou rejouer les ventes.
- **C6. Anomalies ciblées dans les logs.** 136 prix divergent sur
  575 mises à jour, avec des valeurs de 45 292 à 45 639 proches de numéros
  de série de dates Excel. Deux tentatives de suppression visent des
  identifiants de 33 caractères absents du référentiel ; les 56 employés
  sont toujours présents. Sept mises à jour de mot de passe diffèrent du
  snapshot brut et le champ n'existe pas dans `olap.employees`. Enfin, un
  auteur sur 19 est absent du référentiel ; son identifiant de 33 caractères
  signe 207 469 lignes sur 207 489.

## 5. Analyse des résultats

### 5.1 Écarts observés et éléments établis

Les volumes et les valeurs des ventes sont conservés entre l'extraction,
le modèle OLAP et les logs. Les 1 379 ventes tardives expliquent l'écart de chiffre
d'affaires de façon cohérente. Les constats C3 et C4 préexistent à cette
intégration et ne sont pas créés par elle. Les résultats de chiffre
d'affaires ne sont pas affectés par les tickets partagés : les regroupements
portent sur le client, l'employé ou la date, jamais sur le numéro seul. Les
anomalies C6 sont localisées et ne modifient pas la couverture des ventes.

### 5.2 Hypothèse de date d'achat

L'audit retient la date portée par le couple client-ticket comme date
d'achat. Les 1 379 lignes insérées le 15 août s'intègrent à des tickets
existants du 14 août, avec le même employé, sans produit déjà présent ni
doublon. Cette hypothèse est cohérente avec les contrôles et avec
l'indication de magasins fermés le 15 août. L'alternative serait celle de
ventes du 15 août mal datées ; le choix reste à confirmer avec
l'exploitation. Dans l'hypothèse retenue, le chiffre d'affaires du 14 août
est de 275 186,59 € avant intégration tardive et de 284 243,88 € après.

### 5.3 Causes possibles et zones d'incertitude

| Sujet | Élément établi | Cause ou qualification possible |
| --- | --- | --- |
| Intégration tardive | 1 379 ventes insérées le 15 août avec la date du 14 ; aucun motif ni canal dans les logs | Régularisation du 14 ou ventes du 15 mal datées |
| Valorisation | Ventes sans quantité ni montant ; calcul au prix catalogue | Prix catalogue ou prix payé : convention métier à trancher |
| Tickets | 419 numéros partagés ; aucune table ticket | Numéro réutilisé entre clients ou écart d'unicité |
| Produits répétés | 16 groupes, 32 lignes, aucune colonne quantité | Plusieurs unités ou doublons |
| Prix divergents | 136 valeurs entre 45 292 et 45 639, proches de dates Excel | Erreur de journalisation ou de conversion ; valeur de référence non établie |
| Employés | 2 tentatives de suppression invalides, 7 mots de passe modifiés, 1 auteur inconnu | Erreur de saisie, autre système, autre canal ou compte de service |

### 5.4 Limites de lecture

- Les logs ne couvrent pas toute la base et ne remplacent pas une
  validation du système de caisse ou de l'ERP.
- Seule la nouvelle valeur d'un champ est conservée ; la date ne comporte
  pas d'heure et l'ordre de chargement sert d'arbitrage pour une même
  journée.
- Le chiffre d'affaires est estimé avec le prix catalogue de l'état extrait
  de `olap.products`, et non avec un prix payé ni un historique par
  transaction.
- Les employés sont pseudonymisés : le lien interne est conservé sans
  exposer les noms dans le modèle OLAP.
- Le numéro de ticket seul ne doit pas servir à regrouper ou joindre des
  ventes : il mélangerait plusieurs clients.

### 5.5 Questions à trancher avec le métier

- Le numéro de ticket doit-il être unique pour l'entreprise ou seulement
  associé à un seul client ?
- Les 16 groupes client-ticket-produit répétés sont-ils des unités
  multiples ou des doublons ?
- Les 1 379 ventes insérées le 15 août sont-elles des ventes du 14 août
  régularisées le lendemain ou des ventes du 15 août mal datées ?
- Les 136 prix divergents doivent-ils être appliqués, corrigés ou ignorés ?
  Le chiffre d'affaires doit-il être calculé au prix catalogue ou au prix
  payé ?
- Quel statut donner aux mises à jour de mot de passe et aux tentatives de
  suppression d'employés ? Quelle est l'origine de l'auteur inconnu ?

## 6. Recommandations

Les recommandations reprennent les constats C1 à C6 et sont classées par
priorité.

| Réf. | Constat | Mesure | Priorité |
| --- | --- | --- | --- |
| R1 | C6 | Contrôler les prix non négatifs et les valeurs finies (`CHECK`), valider les types et les formats avant l'écriture ; rejeter les valeurs invalides. | Haute |
| R2 | C6 | Alerter sur les prix divergents ou hors plage validée, identifiants invalides et auteurs inconnus ; compléter par des contrôles périodiques des logs. | Moyenne |
| R3 | C1, C5 | Journaliser les tentatives, rejets et applications effectives, avec statut et motif. | Haute |
| R4 | C1, C5 | Tracer l'origine déclarée de l'opération lorsqu'elle est connue, conserver explicitement une origine inconnue sinon, et enregistrer le motif de l'opération. | Moyenne |
| R5 | C5, C6 | Enregistrer l'ancienne valeur avant chaque mise à jour. | Haute |
| R6 | C3 | Après décision métier : imposer l'unicité du numéro de ticket ou retenir le couple client-ticket comme identifiant. | Conditionnée |
| R7 | C4 | Après décision métier : porter une quantité ou interdire les doublons. | Conditionnée |
| R8 | C2 | Après décision métier : documenter le prix catalogue ou enregistrer quantité, prix unitaire et montant payé. | Conditionnée |

Les mesures R1, R3, R4 et R5 convergent vers un même dispositif : les
écritures critiques passent par des procédures stockées transactionnelles
(ACID), avec des triggers de capture. Une écriture est appliquée avec sa
trace complète ou rejetée sans modification partielle. Chaque mesure est
testée sur le prototype `poc_olap` avant transposition. Les mesures R6 à R8
attendent les décisions de la section 5.5.

Le prototype met en œuvre R1 à R5. La contrainte technique refuse les prix
négatifs et non finis, sans borne haute métier présumée. La table `olap.logs`
est enrichie pour distinguer les lignes historiques `OBSERVED` des
tentatives correctives `APPLIED` ou `REJECTED`. Elle conserve l'horodatage,
l'ancienne et la nouvelle valeur capturées, le motif, l'origine déclarée et
le motif d'un éventuel rejet. L'origine est enregistrée comme déclarée par
l'appelant, ou `UNKNOWN` si elle n'est pas connue : les sources ne
démontrent pas l'origine des intégrations tardives. La vue d'alerte
`audit.alerts` constate les anomalies sans corriger les données et sans
prétendre reconstituer les ventes à partir des logs.

Une suggestion à soumettre au métier consiste à signaler une mise à jour
dont le nouveau prix s'écarte fortement du prix initial. Le journal
conserve déjà l'ancienne et la nouvelle valeur, mais le seuil et le mode de
comparaison restent à définir. Cette piste n'est pas appliquée dans le
prototype.

## 7. Plan d'action

| Étape | Contenu | Recommandations | Responsable | Délai indicatif |
| --- | --- | --- | --- | --- |
| Préalable métier | Valider la plage de prix, les tickets, les produits répétés, la valorisation et le sort des prix divergents. | R1, R6, R7, R8 | Métier et exploitation | Avant ou en parallèle de la phase 1 |
| Phase 1 : mesures immédiates | Validation des prix et identifiants, journal des tentatives et de leur résultat, ancienne valeur. Procédures stockées et transactions. Test sur le prototype. | R1, R3, R5 | Data Engineer ou DBA, avec l'équipe Data | 5 à 10 jours ouvrés |
| Phase 2 : automatisation et supervision | Alertes, contrôles périodiques, origine déclarée et motif de l'opération. Triggers, procédures et raccordement des applications. | R2, R4 | DBA et équipe Data, avec les équipes applicatives | 10 à 20 jours ouvrés |
| Phase 3 : structuration et pérennisation | Contraintes ou champs issus des décisions métier, traitement des données existantes, documentation, formation et revue régulière des alertes. | R6, R7, R8 | Métier, DBA et équipe Data | 20 à 40 jours ouvrés après les décisions métier |

Les délais sont des ordres de grandeur en jours ouvrés, à ajuster selon les
arbitrages et les moyens. Le suivi compare les anomalies avant et après
mise en œuvre à partir des journaux enrichis et des alertes. Aucun coût
n'est chiffré à ce stade.

## 8. Conclusion

L'audit établit un écart de chiffre d'affaires de 9 057,29 € lié à
l'intégration tardive de 1 379 ventes, dans un contexte de journalisation
partielle et de règles de gestion encore à confirmer. Les priorités sont la
validation des écritures et la traçabilité complète des modifications. Les
mesures conditionnées attendent les décisions métier sur les tickets, les
produits répétés et la valorisation. Les prochaines étapes sont leur test
sur le prototype, la mesure de leurs impacts et leur présentation aux
équipes.

## 9. Annexes

### Annexe A. Sources et documents

- Extraction du cube OLAP : [architecture](architecture/current-architecture.md),
  [données brutes](data/raw/raw-data.md),
  [schéma OLAP](data/olap/olap-schema.md).
- Logs et analyses : [logs de la base](data/logs/logs-analysis.md),
  [intégration tardive](analysis/late-integration.md),
  [tickets et produits répétés](analysis/ticket-uniqueness.md),
  [chiffre d'affaires](queries/revenue.md).
- Mesures correctives du prototype : [description et limites](analysis/corrective-measures.md).

### Annexe B. Contrôles et scripts SQL

- PH1, analyse : [04_verify_raw_data.sql](sql/ph1/04_verify_raw_data.sql),
  [05_verify_olap_data.sql](sql/ph1/05_verify_olap_data.sql),
  [06_query_revenue.sql](sql/ph1/06_query_revenue.sql).
- PH2, logs et audit : [03_verify_historical_logs.sql](sql/ph2/03_verify_historical_logs.sql),
  [04_verify_log_anomalies.sql](sql/ph2/04_verify_log_anomalies.sql),
  [05_verify_tickets.sql](sql/ph2/05_verify_tickets.sql),
  [06_analyze_late_integration.sql](sql/ph2/06_analyze_late_integration.sql).
- PH3, mesures correctives :
  [01_alter_tables.sql](sql/ph3/01_alter_tables.sql),
  [02_create_audit_views.sql](sql/ph3/02_create_audit_views.sql),
  [03_create_triggers.sql](sql/ph3/03_create_triggers.sql),
  [04_update_product_price.sql](sql/ph3/04_update_product_price.sql),
  [05_insert_sale.sql](sql/ph3/05_insert_sale.sql),
  [06_delete_employee.sql](sql/ph3/06_delete_employee.sql),
  [07_analyze_alerts.sql](sql/ph3/07_analyze_alerts.sql),
  [08_demo_operations.sql](sql/ph3/08_demo_operations.sql).

### Annexe C. Glossaire

| Terme | Définition |
| --- | --- |
| OLAP | Modèle de données multidimensionnel destiné à l'analyse et à la restitution. |
| ETL | Extraction, transformation et chargement des données. |
| Log | Événement journalisé décrivant une modification de données. |
| ACID | Propriétés d'une transaction : atomicité, cohérence, isolation, durabilité. |
| Trigger | Déclencheur exécuté automatiquement par la base sur un événement. |
| Procédure stockée | Programme exécuté dans la base pour centraliser une opération. |

### Annexe D. Références

- Mission OpenClassrooms, parties 1 à 3.
- Modèle `resources/template-rapport-audit.docx`.
- Classeurs source `resources/extraction-cube-olap-2024-08-14.xlsx` et
  `resources/extraction-logs-2024.08.14.xlsx`.
- Documentation et scripts du dépôt.
