-- Vérifications SQL de l'extraction brute.
-- Base : poc_olap, schéma raw.
-- Requêtes en lecture seule qui justifient les chiffres de
-- docs/data/raw/raw-data.md et du classeur dictionnaire-donnees.xlsx.
-- Les chiffres propres aux logs sont justifiés par olap_verifications.sql
-- et logs_verifications.sql.

-- ============================================================
-- 1. STRUCTURE ET VOLUMÉTRIE
-- ============================================================

-- Nombre de colonnes par table
SELECT
    table_name,
    COUNT(*) AS colonnes
FROM information_schema.columns
WHERE table_schema = 'raw'
GROUP BY table_name
ORDER BY table_name;

-- Liste des colonnes de chaque table
SELECT
    table_name,
    ordinal_position,
    column_name
FROM information_schema.columns
WHERE table_schema = 'raw'
ORDER BY table_name, ordinal_position;

-- Nombre de lignes par table de l'extraction (hors logs) et total
WITH volumes AS (
    SELECT 'vente_detail' AS table_name, COUNT(*) AS lignes
    FROM raw.vente_detail
    UNION ALL
    SELECT 'produits', COUNT(*)
    FROM raw.produits
    UNION ALL
    SELECT 'clients', COUNT(*)
    FROM raw.clients
    UNION ALL
    SELECT 'calendrier', COUNT(*)
    FROM raw.calendrier
    UNION ALL
    SELECT 'employe', COUNT(*)
    FROM raw.employe
)
SELECT
    table_name,
    lignes,
    SUM(lignes) OVER () AS total_lignes
FROM volumes
ORDER BY table_name;

-- ============================================================
-- 2. CALENDRIER
-- ============================================================

-- Explication : Excel compte les jours depuis le 1900-01-01, mais considère
-- à tort 1900 comme une année bissextile et insère un faux 29 février 1900.
-- Pour les dates postérieures au 28 février 1900, l'origine de conversion
-- est donc le 1899-12-30.

-- Étendue, continuité et unicité des dates du calendrier
SELECT
    COUNT(*) AS lignes,
    COUNT(DISTINCT "date") AS dates_distinctes,
    DATE '1899-12-30' + MIN("date"::int) AS premier_jour,
    DATE '1899-12-30' + MAX("date"::int) AS dernier_jour,
    MAX("date"::int) - MIN("date"::int) + 1 AS plage_attendue
FROM raw.calendrier;

-- Conversion des numéros de série cités dans la documentation
SELECT
    DATE '1899-12-30' + 43831 AS exemple_43831,
    DATE '1899-12-30' + 45518 AS exemple_45518;

-- Bornes, cohérence des attributs de date, noms de mois et trimestres
WITH calendrier AS (
    SELECT
        *,
        DATE '1899-12-30' + "date"::int AS jour
    FROM raw.calendrier
)
SELECT
    MIN("annee"::int) AS annee_min,
    MAX("annee"::int) AS annee_max,
    MIN("mois"::int) AS mois_min,
    MAX("mois"::int) AS mois_max,
    MIN("Jour"::int) AS jour_min,
    MAX("Jour"::int) AS jour_max,
    MIN("jour_semaine"::int) AS jour_semaine_min,
    MAX("jour_semaine"::int) AS jour_semaine_max,
    COUNT(*) FILTER (WHERE "annee"::int <> EXTRACT(YEAR FROM jour)) AS annee_incoherente,
    COUNT(*) FILTER (WHERE "mois"::int <> EXTRACT(MONTH FROM jour)) AS mois_incoherent,
    COUNT(*) FILTER (WHERE "Jour"::int <> EXTRACT(DAY FROM jour)) AS jour_incoherent,
    COUNT(*) FILTER (
        WHERE "jour_semaine"::int <> EXTRACT(DOW FROM jour)::int + 1
    ) AS jour_semaine_incoherent,
    COUNT(*) FILTER (WHERE "mois_nom" <> LOWER("mois_nom")) AS mois_nom_non_minuscule,
    COUNT(*) FILTER (
        WHERE DATE '1899-12-30' + "annee_mois"::int <> DATE_TRUNC('month', jour)::date
    ) AS annee_mois_incoherent,
    COUNT(*) FILTER (
        WHERE "trimestre" <> 'Q' || EXTRACT(QUARTER FROM jour)::int::text
    ) AS trimestre_incoherent,
    COUNT(DISTINCT "annee_mois") AS annee_mois_distincts,
    COUNT(DISTINCT "trimestre") AS trimestres_distincts,
    MIN(LENGTH("mois_nom")) AS mois_nom_longueur_min,
    MAX(LENGTH("mois_nom")) AS mois_nom_longueur_max,
    MIN(LENGTH("trimestre")) AS trimestre_longueur_min,
    MAX(LENGTH("trimestre")) AS trimestre_longueur_max
FROM calendrier;

-- ============================================================
-- 3. CLIENTS
-- ============================================================

-- Identifiants clients : unicité, longueur et format
SELECT
    COUNT(*) AS clients,
    COUNT(DISTINCT "CUSTUMER_ID") AS ids_distincts,
    MIN(LENGTH("CUSTUMER_ID")) AS longueur_min,
    MAX(LENGTH("CUSTUMER_ID")) AS longueur_max,
    COUNT(*) FILTER (WHERE "CUSTUMER_ID" ~ '^CUST-[A-Z0-9]{12}$') AS ids_format_cust
FROM raw.clients;

-- ============================================================
-- 4. EMPLOYÉ
-- ============================================================

-- Identifiants, logins, emails, formats et longueurs
SELECT
    COUNT(*) AS employes,
    COUNT(DISTINCT "id_employe") AS ids_distincts,
    COUNT(DISTINCT "employe") AS logins_distincts,
    COUNT(DISTINCT "mail") AS mails_distincts,
    MIN(LENGTH("employe")) AS login_longueur_min,
    MAX(LENGTH("employe")) AS login_longueur_max,
    MAX(LENGTH("prenom")) AS prenom_longueur_max,
    MAX(LENGTH("nom")) AS nom_longueur_max,
    MIN(LENGTH("mail")) AS mail_longueur_min,
    MAX(LENGTH("mail")) AS mail_longueur_max,
    COUNT(*) FILTER (WHERE "id_employe" ~ '^[0-9a-f]{32}$') AS ids_32_hex,
    COUNT(*) FILTER (WHERE "hash_mdp" ~ '^[0-9a-f]{32}$') AS hash_32_hex,
    COUNT(*) FILTER (WHERE "mail" ~ '^[^@]+@supersmartmarket\.fr$') AS mails_domaine
FROM raw.employe;

-- Présence d'accents dans les logins, prénoms et noms
SELECT
    COUNT(*) FILTER (
        WHERE "employe" ~ '[éèêëàâäîïôöùûüçÉÈÊËÀÂÄÎÏÔÖÙÛÜÇ]'
    ) AS logins_avec_accent,
    COUNT(*) FILTER (
        WHERE "prenom" ~ '[éèêëàâäîïôöùûüçÉÈÊËÀÂÄÎÏÔÖÙÛÜÇ]'
    ) AS prenoms_avec_accent,
    COUNT(*) FILTER (
        WHERE "nom" ~ '[éèêëàâäîïôöùûüçÉÈÊËÀÂÄÎÏÔÖÙÛÜÇ]'
    ) AS noms_avec_accent
FROM raw.employe;

-- ============================================================
-- 5. PRODUITS
-- ============================================================

-- EAN : unicité, longueurs, zéros initiaux et longueurs des libellés
SELECT
    COUNT(*) AS produits,
    COUNT(DISTINCT "EAN") AS eans_distincts,
    MIN(LENGTH("EAN")) AS ean_longueur_min,
    MAX(LENGTH("EAN")) AS ean_longueur_max,
    COUNT(*) FILTER (WHERE "EAN" !~ '^[0-9]+$') AS eans_non_numeriques,
    COUNT(*) FILTER (WHERE LEFT("EAN", 1) = '0') AS eans_zero_initial,
    MAX(LENGTH("categorie")) AS categorie_longueur_max,
    MAX(LENGTH("Rayon")) AS rayon_longueur_max,
    MAX(LENGTH("Libelle_produit")) AS libelle_longueur_max
FROM raw.produits;

-- Répartition des EAN par longueur
SELECT
    LENGTH("EAN") AS longueur,
    COUNT(*) AS produits
FROM raw.produits
GROUP BY LENGTH("EAN")
ORDER BY longueur;

-- Format des prix
SELECT
    COUNT(*) FILTER (WHERE "prix" !~ '^[0-9]+(\.[0-9]+)?$') AS prix_non_numeriques
FROM raw.produits;

-- ============================================================
-- 6. VENTE DÉTAIL : VOLUMES ET IDENTIFIANTS
-- ============================================================

-- Volumes, identifiants et longueurs de l'extraction brute
SELECT
    COUNT(*) AS lignes,
    COUNT(DISTINCT "ID_BDD") AS ids_distincts,
    MIN(LENGTH("ID_BDD")) AS id_longueur_min,
    MAX(LENGTH("ID_BDD")) AS id_longueur_max,
    MIN(LENGTH("CUSTOMER_ID")) AS customer_id_longueur_min,
    MAX(LENGTH("CUSTOMER_ID")) AS customer_id_longueur_max,
    MIN(LENGTH("id_employe")) AS id_employe_longueur_min,
    MAX(LENGTH("id_employe")) AS id_employe_longueur_max,
    MIN(LENGTH("EAN")) AS ean_longueur_min,
    MAX(LENGTH("EAN")) AS ean_longueur_max
FROM raw.vente_detail;

-- ============================================================
-- 7. VENTES : TICKETS ET DATES
-- ============================================================

-- Explication : un même numéro de ticket est associé à plusieurs clients.
-- Le numéro seul ne suffit pas à identifier un ticket ; le couple
-- (CUSTOMER_ID, ID ticket) est retenu comme clé de travail pour l'audit.

-- Numéros de ticket, couples client-ticket et dates d'achat
SELECT
    COUNT(DISTINCT "ID ticket") AS numeros_ticket_distincts,
    COUNT(DISTINCT ("CUSTOMER_ID", "ID ticket")) AS couples_client_ticket_distincts,
    MIN(LENGTH("ID ticket")) AS ticket_longueur_min,
    MAX(LENGTH("ID ticket")) AS ticket_longueur_max,
    COUNT(*) FILTER (WHERE "ID ticket" ~ '^t_[0-9]+$') AS tickets_format_t,
    COUNT(DISTINCT "Date achat") AS dates_distinctes,
    MIN(DATE '1899-12-30' + "Date achat"::int) AS date_min,
    MAX(DATE '1899-12-30' + "Date achat"::int) AS date_max
FROM raw.vente_detail;

-- Numéros de ticket associés à plusieurs clients dans l'extraction brute
WITH tickets AS (
    SELECT
        "ID ticket" AS ticket_number,
        COUNT(DISTINCT "CUSTOMER_ID") AS clients,
        COUNT(DISTINCT "id_employe") AS employes,
        COUNT(*) AS lignes
    FROM raw.vente_detail
    GROUP BY "ID ticket"
)
SELECT
    COUNT(*) AS numeros_ticket_distincts,
    COUNT(*) FILTER (WHERE clients > 1) AS numeros_plusieurs_clients,
    MAX(clients) AS maximum_clients_par_numero,
    COUNT(*) FILTER (WHERE clients > 1 AND employes > 1)
        AS numeros_partages_plusieurs_employes,
    COALESCE(SUM(lignes) FILTER (WHERE clients > 1), 0)
        AS lignes_sur_numero_partage,
    (
        SELECT COUNT(DISTINCT ("CUSTOMER_ID", "ID ticket"))
        FROM raw.vente_detail
    ) AS couples_client_ticket_distincts
FROM tickets;

-- ============================================================
-- 8. RELATIONS ENTRE LES TABLES
-- ============================================================

-- Nombre de valeurs absentes dans les tables référencées
SELECT
    (
        SELECT COUNT(*)
        FROM raw.clients AS client
        LEFT JOIN raw.calendrier AS jour
            ON client."date_inscription" = jour."date"
        WHERE jour."date" IS NULL
    ) AS clients_date_absente,
    (
        SELECT COUNT(*)
        FROM raw.employe AS employe
        LEFT JOIN raw.calendrier AS jour
            ON employe."date_debut" = jour."date"
        WHERE jour."date" IS NULL
    ) AS employes_date_absente,
    (
        SELECT COUNT(*)
        FROM raw.vente_detail AS vente
        LEFT JOIN raw.calendrier AS jour
            ON vente."Date achat" = jour."date"
        WHERE jour."date" IS NULL
    ) AS ventes_date_absente,
    (
        SELECT COUNT(*)
        FROM raw.vente_detail AS vente
        LEFT JOIN raw.clients AS client
            ON vente."CUSTOMER_ID" = client."CUSTUMER_ID"
        WHERE client."CUSTUMER_ID" IS NULL
    ) AS ventes_client_absent,
    (
        SELECT COUNT(*)
        FROM raw.vente_detail AS vente
        LEFT JOIN raw.employe AS employe
            ON vente."id_employe" = employe."id_employe"
        WHERE employe."id_employe" IS NULL
    ) AS ventes_employe_absent,
    (
        SELECT COUNT(*)
        FROM raw.vente_detail AS vente
        LEFT JOIN raw.produits AS produit
            ON vente."EAN" = produit."EAN"
        WHERE produit."EAN" IS NULL
    ) AS ventes_produit_absent;
