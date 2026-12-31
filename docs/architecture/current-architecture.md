---
description: "Schéma fourni de l'existant : base SQL Server, cube OLAP, site internet et ERP, serveur de dataviz, sans entrepôt ni ETL documentés."
---

# Architecture de l'entreprise : état actuel

Schéma de l'architecture de l'entreprise tel que fourni dans la mission
partie 1 (PJ1). Il documente l'existant, sans proposition de correction.

Schéma généré depuis la source Mermaid [architecture.mmd](architecture.mmd).

![Schéma de l'architecture de l'entreprise : la base en live alimente le cube OLAP, le site internet et l'ERP ; le cube alimente Power BI](architecture.svg)

| Élément | Technologie | Rôle |
| --- | --- | --- |
| Base de données en live | Microsoft SQL Server | Source de tout le système : elle alimente le cube, le site internet et l'ERP. |
| Cube OLAP | Microsoft Azure Analysis Services | Alimenté par la base ; il alimente le serveur de dataviz. |
| Site internet et ERP | Non précisée | Alimentés par la base en live, d'après le sens des flèches. |
| Serveur de dataviz | Microsoft Power BI | Alimenté par le cube, utilisé par l'équipe Data Analyse pour la restitution. |

## Ce que le schéma ne précise pas

- Aucun entrepôt de données ni ETL entre la base et le cube : aucune
  étape de contrôle n'est documentée avant la restitution, et une donnée
  fausse peut atteindre les tableaux de bord.
- Le sens du flux entre la base et le site internet et l'ERP (écriture,
  lecture ou synchronisation) n'est pas précisé.
- Aucun flux n'est représenté entre le site internet et l'ERP et le cube.
