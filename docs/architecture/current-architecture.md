---
date: 2026-12-17
phase: "Phase 1 · Existant, périmètre et requêtes métier"
description: "Schéma fourni de l'existant : base SQL Server, cube OLAP, site internet et ERP, serveur de Dataviz — sans entrepôt ni ETL documentés."
---

# Architecture de l'entreprise : état actuel

Ce document décrit le schéma de l'architecture de l'entreprise tel qu'il a été fourni dans la mission 1 (PJ1). Il documente uniquement l'existant, sans proposition de correction.

Schéma refait avec Mermaid, source : [architecture.mmd](architecture.mmd).

```mermaid
flowchart LR
    bdd[("Base de données en live<br/>(Microsoft SQLServer)")]
    cube["Cube OLAP<br/>(Microsoft Azure Analysis Services)"]
    site["Site internet et ERP<br/>de l'entreprise"]
    dataviz["Serveur de Dataviz<br/>(Microsoft PowerBI)"]

    bdd --> cube
    bdd --> site
    cube --> dataviz
```

## Les éléments du schéma

| Élément | Technologie | Rôle dans le schéma |
| --- | --- | --- |
| Base de données en live | Microsoft SQL Server | Base de données en live. Elle alimente le cube OLAP, le site internet et l'ERP. |
| Cube OLAP | Microsoft Azure Analysis Services | Cube OLAP alimenté par la base de données en live. Il alimente le serveur de Dataviz. |
| Site internet et ERP de l'entreprise | Non précisée | Site internet et ERP de l'entreprise, alimentés par la base de données en live d'après le sens de la flèche. |
| Serveur de Dataviz | Microsoft PowerBI | Serveur de Dataviz alimenté par le cube OLAP, utilisé par l'équipe Data Analyse pour la restitution. |

## Les flux représentés

1. Base de données en live vers le Cube OLAP.
2. Base de données en live vers le Site internet et l'ERP.
3. Cube OLAP vers le Serveur de Dataviz.

## Lecture du schéma

La base de données en live (Microsoft SQL Server) constitue la source de données. Elle alimente à la fois le cube OLAP et le site internet et l'ERP de l'entreprise. Le cube OLAP alimente ensuite le serveur de Dataviz (Microsoft PowerBI), utilisé par l'équipe Data Analyse pour la restitution.

## Ce que le schéma ne précise pas

- Aucun entrepôt de données ni aucun ETL ne sont représentés entre la base de données en live et le cube OLAP.
- Le sens détaillé du flux entre la base de données en live et le site internet et l'ERP (écriture, lecture ou synchronisation) n'est pas précisé.
- Aucun flux n'est représenté entre le site internet et l'ERP et le cube OLAP.
