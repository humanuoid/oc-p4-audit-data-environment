-- PH2 : contrôle du chargement et du contenu des logs historiques.
--
-- Ce script s'exécute sur l'état PH2, avant les mesures correctives PH3.
-- Il compare raw.logs à olap.logs et décrit les événements historiques.
-- Requêtes en lecture seule.

-- 1. Comparaison ligne à ligne de raw.logs vers olap.logs
WITH logs_attendus AS (
    SELECT
        "id_user" AS user_id,
        DATE '1899-12-30' + CAST("date" AS INTEGER) AS log_date,
        "action" AS action,
        CASE "table_insert"
            WHEN 'Ventes' THEN 'sales'
            WHEN 'Produits' THEN 'products'
            WHEN 'Client' THEN 'customers'
            WHEN 'Employé' THEN 'employees'
        END AS target_table,
        "id_ligne" AS row_id,
        CASE "champs"
            WHEN 'CUSTUMER_ID' THEN 'customer_id'
            WHEN 'id_employe' THEN 'employee_id'
            WHEN 'EAN' THEN 'ean'
            WHEN 'Date' THEN 'purchase_date'
            WHEN 'ID ticket' THEN 'ticket_number'
            WHEN 'prix' THEN 'price'
            WHEN 'date_inscription' THEN 'registration_date'
            ELSE "champs"
        END AS field_name,
        CASE
            WHEN "champs" IN ('Date', 'date_inscription')
            THEN TO_CHAR(
                DATE '1899-12-30' + CAST("detail" AS INTEGER),
                'YYYY-MM-DD'
            )
            ELSE "detail"
        END AS new_value
    FROM raw.logs
),
logs_charges AS (
    SELECT
        user_id,
        log_date,
        action,
        target_table,
        row_id,
        field_name,
        new_value
    FROM olap.logs
),
logs_absents AS (
    SELECT
        user_id,
        log_date,
        action,
        target_table,
        row_id,
        field_name,
        new_value
    FROM logs_attendus
    EXCEPT ALL
    SELECT
        user_id,
        log_date,
        action,
        target_table,
        row_id,
        field_name,
        new_value
    FROM logs_charges
),
logs_en_trop AS (
    SELECT
        user_id,
        log_date,
        action,
        target_table,
        row_id,
        field_name,
        new_value
    FROM logs_charges
    EXCEPT ALL
    SELECT
        user_id,
        log_date,
        action,
        target_table,
        row_id,
        field_name,
        new_value
    FROM logs_attendus
)
SELECT
    (SELECT COUNT(*) FROM logs_attendus) AS lignes_raw,
    (SELECT COUNT(*) FROM logs_charges) AS lignes_olap,
    (SELECT COUNT(*) FROM logs_absents) AS lignes_raw_absentes_olap,
    (SELECT COUNT(*) FROM logs_en_trop) AS lignes_olap_en_trop,
    CASE
        WHEN (SELECT COUNT(*) FROM logs_attendus) = (SELECT COUNT(*) FROM logs_charges)
         AND (SELECT COUNT(*) FROM logs_absents) = 0
         AND (SELECT COUNT(*) FROM logs_en_trop) = 0
        THEN 'OK'
        ELSE 'ECHEC'
    END AS controle;

-- 2. Auteurs des logs absents de olap.employees
WITH utilisateurs_absents AS (
    SELECT
        logs.user_id,
        COUNT(*) AS lignes
    FROM olap.logs AS logs
    LEFT JOIN olap.employees AS employees
        ON employees.id = logs.user_id
    WHERE employees.id IS NULL
    GROUP BY logs.user_id
)
SELECT
    (SELECT COUNT(*) FROM olap.logs) AS lignes_logs,
    (SELECT COUNT(DISTINCT user_id) FROM olap.logs) AS utilisateurs_distincts,
    (SELECT COUNT(*) FROM utilisateurs_absents) AS utilisateurs_absents,
    COALESCE(SUM(lignes), 0) AS lignes_utilisateur_absent,
    CASE
        WHEN (SELECT COUNT(*) FROM utilisateurs_absents) = 0 THEN 'OK'
        ELSE 'ECHEC'
    END AS controle
FROM utilisateurs_absents;

-- 3. Détail des auteurs absents et éventuelle cible d'un DELETE
WITH employes_supprimes AS (
    SELECT DISTINCT row_id
    FROM olap.logs
    WHERE target_table = 'employees'
      AND action = 'DELETE'
)
SELECT
    logs.user_id,
    LENGTH(logs.user_id) AS longueur,
    COUNT(*) AS lignes,
    (supprimes.row_id IS NOT NULL) AS cible_d_un_delete
FROM olap.logs AS logs
LEFT JOIN olap.employees AS employees
    ON employees.id = logs.user_id
LEFT JOIN employes_supprimes AS supprimes
    ON supprimes.row_id = logs.user_id
WHERE employees.id IS NULL
GROUP BY logs.user_id, LENGTH(logs.user_id), supprimes.row_id
ORDER BY lignes DESC;

-- 4. Structure et types des colonnes de olap.logs à l'état PH2
SELECT
    column_name,
    data_type,
    is_nullable
FROM information_schema.columns
WHERE table_schema = 'olap'
  AND table_name = 'logs'
ORDER BY ordinal_position;

-- 5. Volumétrie, auteurs, cibles et dates des logs historiques
SELECT
    COUNT(*) AS lignes,
    COUNT(DISTINCT user_id) AS utilisateurs_distincts,
    COUNT(DISTINCT row_id) AS lignes_ciblees_distinctes,
    MIN(log_date) AS date_min,
    MAX(log_date) AS date_max
FROM olap.logs;

-- 6. Répartition des logs par action
SELECT
    action,
    COUNT(*) AS lignes
FROM olap.logs
GROUP BY action
ORDER BY action;

-- 7. Répartition des logs par action, table cible et champ
SELECT
    action,
    target_table,
    field_name,
    COUNT(*) AS lignes
FROM olap.logs
GROUP BY action, target_table, field_name
ORDER BY action, target_table, field_name;
