---
date: 2026-12-31
phase: "Synthèse"
description: "Rapport de synthèse de l'audit : chronologie de l'enquête, faits mesurés, hypothèses et questions à confirmer avec le métier."
---

# Rapport de synthèse de l'audit

Ce document relie les analyses conduites en phase 1 et en phase 2. Il distingue les faits mesurés, les hypothèses proposées et les questions à confirmer avec le métier. Les requêtes de référence sont dans `sql/audit/` et `sql/queries/`.

## Chronologie de l'enquête

### Phase 1 : existant, périmètre et requêtes métier

1. **Architecture existante** : la base en live Microsoft SQL Server alimente le cube OLAP, le site internet et l'ERP. Le cube alimente Power BI. Le schéma fourni ne documente ni entrepôt ni ETL entre la base et le cube. Voir [current-architecture.md](architecture/current-architecture.md).
2. **Extraction à plat** : cinq feuilles, 63 769 lignes, sans logs. Les données brutes restent dans `raw`, sans contrainte ni transformation. Voir [raw-data.md](data/raw/raw-data.md) et [dictionnaire-donnees.xlsx](data/raw/dictionnaire-donnees.xlsx).
3. **Prototype OLAP** : `olap.customers`, `olap.employees`, `olap.products`, `olap.sales` et `olap.logs`. Les 41 377 ventes et les 207 489 logs sont repris sans écart de volume ni de valeur par rapport à `raw`. Voir [olap-schema.md](data/olap/olap-schema.md).
4. **Chiffre d'affaires du 14 août** : 41 377 ventes, 284 243,88 € si l'on valorise chaque ligne au prix catalogue du produit de `olap.products`. Cette estimation ne remplace pas un prix payé, car `olap.sales` ne contient ni quantité ni montant. Voir [revenue.md](queries/revenue.md).

### Phase 2 : logs et intégration tardive

1. **Contenu des logs** : 207 489 lignes, dont 206 905 insertions, 582 mises à jour et 2 suppressions. Les 41 377 ventes sont couvertes à 100 % sur leurs cinq champs.
2. **Chronologie observée** : 39 998 ventes sont insérées le 14 août dans les logs, 1 379 le 15 août. Ces dernières portent la date d'achat du 14 août et complètent 762 couples client-ticket déjà présents, répartis sur 700 numéros de ticket.
3. **Hypothèse retenue pour la date d'achat** : l'audit retient la date portée par le couple client-ticket comme date d'achat. Les lignes insérées le 15 août restent donc datées du 14 août. Cette règle est cohérente avec le rattachement aux couples existants ; elle reste à confirmer avec le métier.
4. **Rapprochement avant/après** : 39 998 ventes pour 275 186,59 € avant, 41 377 ventes pour 284 243,88 € après. L'écart est de 1 379 ventes et 9 057,29 €, sans suppression ni modification de date. Voir [late-integration.md](analysis/late-integration.md).

## Constats à qualifier

Les constats ci-dessous sont mesurés dans les données. Leur qualification comme erreur, règle de gestion ou simple particularité demande une décision métier.

| Constat observé | Mesure | Hypothèse ou question |
| --- | --- | --- |
| Un même numéro de ticket est associé à plusieurs clients | 1 808 numéros distincts, 2 297 couples client-ticket, 419 numéros associés à plusieurs clients, maximum 4 clients, 413 également associés à plusieurs employés. 16 181 lignes concernées, soit 39,11 %. Présent avant et après intégration tardive. | Le numéro doit-il être unique globalement, ou peut-il être réutilisé entre clients ? En l'absence de table ticket, le couple client-ticket est retenu comme clé de travail. Voir [ticket-uniqueness.md](analysis/ticket-uniqueness.md). |
| Un même couple client-ticket-produit apparaît sur plusieurs lignes | 16 groupes, 32 lignes, 2 lignes par groupe maximum. Même employé et même date dans chaque groupe, identifiants de vente distincts. Présent avant et après intégration tardive. | Ces lignes peuvent représenter plusieurs unités du même produit, puisque `sales` n'a pas de colonne quantité, ou des doublons à corriger. La qualification reste à faire. |
| Des prix de produits divergent entre les logs et `olap.products` | 575 mises à jour de prix dans les logs, 439 conformes, 136 divergentes entre 45 292 et 45 639. | Ces valeurs ressemblent à des numéros de série de dates Excel. L'hypothèse est une erreur de journalisation ou de conversion à confirmer ; la valeur de référence pour un audit de prix reste aussi à définir. |
| Deux suppressions d'employés visent des identifiants invalides | 2 `row_id` de 33 caractères au lieu de 32, absents de `olap.employees`. Les 56 employés sont toujours présents. | S'agit-il d'une erreur de saisie, d'identifiants d'un autre système ou de suppressions jamais appliquées ? Voir [logs-analysis.md](data/logs/logs-analysis.md). |
| Sept mises à jour de mot de passe sont journalistées | 7 hashs valides et différents du snapshot `raw.employe`. | Le champ n'est pas porté dans `olap.employees`. Faut-il appliquer ces mises à jour au référentiel brut ou documenter un autre canal de mise à jour ? |
| Un auteur de logs est absent de `olap.employees` | `08c8b678f8e6f0caz05880ef4ebba10az`, 33 caractères, présent sur 207 469 lignes. | Identifiant mal formé, compte de service ou compte supprimé ? Aucun `DELETE` ne cible cet identifiant. |

## Questions ouvertes

- Le numéro de ticket doit-il être unique pour l'entreprise, ou uniquement associé à un seul client ?
- Sans table ticket dans l'extraction, quelle définition métier du ticket physique retient-on ?
- Les 16 groupes client-ticket-produit répétés sont-ils des quantités multiples ou des doublons ?
- Les 1 379 ventes insérées le 15 août sont-elles des ventes du 14 août régularisées le lendemain, ou des ventes du 15 août mal datées ?
- Les 136 prix divergents des logs doivent-ils être appliqués, corrigés ou ignorés ?
- Le chiffre d'affaires doit-il être calculé au prix catalogue ou au prix payé, et convient-il de conserver le prix au moment de la vente ?
- Les mises à jour de mot de passe et les tentatives de suppression d'employés doivent-elles être reprises dans le prototype ou seulement documentées ?

## Limites et précautions de lecture

- L'audit mesure des associations dans les données disponibles ; il ne remplace pas une validation du système de caisse ou de l'ERP.
- Les logs ne couvrent pas toute la base : l'analyse porte sur les événements journalisés.
- `log_date` ne contient pas d'heure ; l'ordre de chargement `id` sert d'arbitrage.
- La pseudonymisation des employés conserve le lien de rapprochement interne sans exposer les noms dans `olap`.

## Rejeu des contrôles

Les scripts sont en lecture seule et peuvent être rejoués sur la base chargée avec `make audit-sql`. Voir [l'accueil de cette documentation](index.md) pour les commandes de chargement et de présentation.

## Références

- [Documentation](documentation.md)
- [Données brutes](data/raw/raw-data.md)
- [Schéma OLAP](data/olap/olap-schema.md)
- [Analyse des logs](data/logs/logs-analysis.md)
- [Intégration tardive](analysis/late-integration.md)
- [Tickets et produits répétés](analysis/ticket-uniqueness.md)
- [Chiffre d'affaires](queries/revenue.md)
