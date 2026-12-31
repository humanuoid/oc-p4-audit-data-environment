---
description: "Rapport de synthèse de l'audit : fil de l'enquête par phase, faits mesurés, hypothèses et questions à confirmer avec le métier."
---

# Rapport de synthèse de l'audit

Ce document relie les analyses des deux phases de la mission. Il distingue
les faits mesurés, les hypothèses proposées et les questions à confirmer
avec le métier. Les requêtes de référence sont dans `sql/audit/` et
`sql/queries/`.

## Le fil de l'enquête

### PH1 : Auditer l'architecture et les données

1. **Architecture existante** : la base en live Microsoft SQL Server
   alimente le cube OLAP, le site internet et l'ERP ; le cube alimente
   Power BI. Le schéma fourni ne documente ni entrepôt ni ETL entre la
   base et le cube. Voir [current-architecture.md](architecture/current-architecture.md).
2. **Extraction à plat** : cinq feuilles, 63 769 lignes. Les données
   brutes restent dans `raw`, sans contrainte ni transformation. Voir
   [raw-data.md](data/raw/raw-data.md) et le classeur
   [dictionnaire-donnees.xlsx](data/raw/dictionnaire-donnees.xlsx).
3. **Prototype OLAP** : `olap.customers`, `olap.employees`,
   `olap.products`, `olap.sales` et `olap.logs`. Les 41 377 ventes et les
   207 489 logs sont repris sans écart de volume ni de valeur par rapport
   à `raw`. Voir [olap-schema.md](data/olap/olap-schema.md).
4. **Chiffre d'affaires du 14 août** : 41 377 ventes, 284 243,88 € en
   valorisant chaque ligne au prix catalogue de `olap.products`. C'est la
   deuxième valeur observée dans Power BI qui est confirmée : la vente ne
   porte ni quantité ni montant. Voir [revenue.md](queries/revenue.md).

### PH2 : Analyser les logs

1. **Contenu des logs** : 207 489 lignes, dont 206 905 insertions, 582
   mises à jour et 2 suppressions. Les 41 377 ventes sont couvertes à
   100 % sur leurs cinq champs.
2. **Chronologie observée** : 39 998 ventes sont insérées le 14 août dans
   les logs, 1 379 le 15 août. Ces dernières portent la date d'achat du
   14 août et complètent 762 couples client-ticket déjà présents.
3. **Hypothèse retenue pour la date d'achat** : l'audit retient la date
   portée par le couple client-ticket comme date d'achat. Les lignes
   insérées le 15 août restent donc datées du 14, hypothèse cohérente avec
   les contrôles de rattachement, à confirmer avec le métier.
4. **Rapprochement avant/après** : 39 998 ventes pour 275 186,59 € avant,
   41 377 ventes pour 284 243,88 € après. L'écart est de 1 379 ventes et
   9 057,29 €, sans suppression ni modification de date. Voir
   [late-integration.md](analysis/late-integration.md).

## Constats à qualifier

Les constats ci-dessous sont mesurés dans les données. Leur qualification
comme erreur, règle de gestion ou simple particularité demande une
décision métier.

| Constat observé | Mesure | Hypothèse ou question |
| --- | --- | --- |
| Un même numéro de ticket est associé à plusieurs clients | 419 numéros sur 1 808, jusqu'à 4 clients, 16 181 lignes de vente (39,11 %). Présent avant et après intégration tardive. | En l'absence de table ticket, le couple client-ticket est retenu comme clé de travail ; l'unicité globale du numéro reste à trancher. Voir [ticket-uniqueness.md](analysis/ticket-uniqueness.md). |
| Un même couple client-ticket-produit apparaît sur plusieurs lignes | 16 groupes, 32 lignes, 2 maximum, même employé et même date. | Plusieurs unités du même produit (pas de colonne quantité) ou doublons à corriger. |
| Des prix de produits divergent entre les logs et `olap.products` | 136 valeurs sur 575 mises à jour, entre 45 292 et 45 639. | Ressemblent à des numéros de série de dates Excel : erreur de journalisation ou de conversion à confirmer. |
| Deux suppressions d'employés visent des identifiants invalides | 2 `row_id` de 33 caractères, absents de `olap.employees`. Les 56 employés sont toujours présents. | Erreur de saisie, identifiants d'un autre système ou suppressions jamais appliquées. |
| Sept mises à jour de mot de passe sont journalisées | 7 hashs valides, tous différents du snapshot `raw.employe`. | Le champ n'est pas porté dans `olap.employees` : application au référentiel brut ou autre canal à documenter. |
| Un auteur de logs est absent de `olap.employees` | 1 auteur sur 19, identifiant de 33 caractères, présent sur 207 469 lignes. | Identifiant mal formé, compte de service ou compte supprimé. |

## Questions ouvertes

- Le numéro de ticket doit-il être unique pour l'entreprise, ou seulement
  associé à un seul client ?
- Les 16 groupes client-ticket-produit répétés sont-ils des quantités
  multiples ou des doublons ?
- Les 1 379 ventes insérées le 15 août sont-elles des ventes du 14 août
  régularisées le lendemain, ou des ventes du 15 août mal datées ?
- Les 136 prix divergents des logs doivent-ils être appliqués, corrigés
  ou ignorés ?
- Le chiffre d'affaires doit-il être calculé au prix catalogue ou au prix
  payé ?
- Les mises à jour de mot de passe et les tentatives de suppression
  d'employés doivent-elles être reprises dans le prototype ou seulement
  documentées ?

Les pistes de correction envisagées à partir de ces constats sont
rassemblées dans [pistes d'amélioration](improvement-ideas.md).

## Limites et précautions de lecture

- L'audit mesure des associations dans les données disponibles ; il ne
  remplace pas une validation du système de caisse ou de l'ERP.
- Les logs ne couvrent pas toute la base : l'analyse porte sur les
  événements journalisés.
- `log_date` ne contient pas d'heure ; l'ordre de chargement `id` sert
  d'arbitrage.
- La pseudonymisation des employés conserve le lien de rapprochement
  interne sans exposer les noms dans `olap`.

## Rejeu des contrôles

Les scripts sont en lecture seule et se rejouent sur la base chargée avec
`make audit-sql` ; les commandes de chargement sont sur
[l'accueil](index.md).
