-- Création du schéma raw du prototype local PostgreSQL.
--
-- Le schéma raw est recréé à chaque exécution : ses tables et ses données
-- existantes sont supprimées. Le schéma olap n'est pas modifié.
--
-- Les colonnes reprennent les en-têtes des classeurs tels quels. Toutes sont
-- de type text, sans contrainte, comme dans une zone d'atterrissage brute.

BEGIN;

DROP SCHEMA IF EXISTS raw CASCADE;
CREATE SCHEMA raw;

-- Ventes : feuille Vente Détail de l'extraction OLAP.
CREATE TABLE raw.vente_detail (
    "ID_BDD" text,
    "CUSTOMER_ID" text,
    "id_employe" text,
    "EAN" text,
    "Date achat" text,
    "ID ticket" text
);

-- Produits : feuille Produits de l'extraction OLAP.
CREATE TABLE raw.produits (
    "EAN" text,
    "categorie" text,
    "Rayon" text,
    "Libelle_produit" text,
    "prix" text
);

-- Clients : feuille Clients de l'extraction OLAP.
CREATE TABLE raw.clients (
    "CUSTUMER_ID" text,
    "date_inscription" text
);

-- Calendrier : feuille Calendrier de l'extraction OLAP.
CREATE TABLE raw.calendrier (
    "date" text,
    "annee" text,
    "mois" text,
    "Jour" text,
    "mois_nom" text,
    "annee_mois" text,
    "jour_semaine" text,
    "trimestre" text
);

-- Employés : feuille Employé de l'extraction OLAP, avec les données nominatives.
CREATE TABLE raw.employe (
    "id_employe" text,
    "employe" text,
    "prenom" text,
    "nom" text,
    "date_debut" text,
    "hash_mdp" text,
    "mail" text
);

-- Logs : feuille Logs du classeur de la mission 2.
CREATE TABLE raw.logs (
    "id_user" text,
    "date" text,
    "action" text,
    "table_insert" text,
    "id_ligne" text,
    "champs" text,
    "detail" text
);

COMMIT;
