-- Vérifications croisées des logs avec les données du schéma olap.
-- Base : poc_olap.
-- Requêtes en lecture seule.
--
-- PH2 : les contrôles portent sur olap.logs avant l'enrichissement PH3.
-- Granularité : INSERT et UPDATE décrivent un champ d'une ligne cible
-- (target_table, row_id, field_name) ; DELETE décrit la ligne entière
-- (target_table, row_id).
-- Pour chaque variable, la dernière action est choisie par log_date puis id.
-- Les user_id sont contrôlés dans 03_verify_historical_logs.sql.
-- hash_mdp est contrôlé dans raw.employe car absent de olap.employees.
--
-- Plusieurs contrôles gardent le dernier log d'une cible avec DISTINCT ON :
-- l'ordre par date décroissante puis id décroissant garde la ligne la plus
-- récente.

-- 1. Granularité et volumes des logs par action et table
SELECT
    action,
    target_table,
    COUNT(*) AS lignes,
    COUNT(DISTINCT row_id) AS lignes_ciblees,
    COUNT(DISTINCT field_name) AS champs_distincts,
    COUNT(CASE WHEN field_name IS NULL THEN 1 END) AS champs_nuls,
    COUNT(CASE WHEN new_value IS NULL THEN 1 END) AS valeurs_nulles
FROM olap.logs
GROUP BY action, target_table
ORDER BY action, target_table;

-- 2. Unicité de la clé log (target_table, row_id, field_name)
WITH cles AS (
    SELECT DISTINCT target_table, row_id, field_name
    FROM olap.logs
)
SELECT
    (SELECT COUNT(*) FROM olap.logs) AS lignes,
    COUNT(*) AS cles_distinctes,
    CASE
        WHEN (SELECT COUNT(*) FROM olap.logs) = COUNT(*) THEN 'OK'
        ELSE 'ECHEC'
    END AS controle
FROM cles;

-- 3. Couverture des tables olap par les lignes citées dans les logs
SELECT
    tables_cibles.table_cible,
    tables_cibles.lignes_table,
    (
        SELECT COUNT(DISTINCT logs.row_id)
        FROM olap.logs AS logs
        WHERE logs.target_table = tables_cibles.table_cible
    ) AS lignes_journalisees
FROM (
    VALUES
        ('customers', (SELECT COUNT(*) FROM olap.customers)),
        ('employees', (SELECT COUNT(*) FROM olap.employees)),
        ('products', (SELECT COUNT(*) FROM olap.products)),
        ('sales', (SELECT COUNT(*) FROM olap.sales))
) AS tables_cibles (table_cible, lignes_table)
ORDER BY tables_cibles.table_cible;

-- 4. Dates d'inscription des clients comparées aux logs
WITH derniers_logs AS (
    SELECT DISTINCT ON (row_id)
        row_id,
        new_value
    FROM olap.logs
    WHERE target_table = 'customers'
      AND field_name = 'registration_date'
    ORDER BY row_id, log_date DESC, id DESC
)
SELECT
    COUNT(*) AS lignes_logs,
    COUNT(CASE WHEN customers.id IS NULL THEN 1 END) AS clients_absents,
    COUNT(
        CASE
            WHEN customers.registration_date = CAST(derniers_logs.new_value AS DATE)
            THEN 1
        END
    ) AS dates_conformes,
    COUNT(
        CASE
            WHEN customers.id IS NOT NULL
             AND customers.registration_date <> CAST(derniers_logs.new_value AS DATE)
            THEN 1
        END
    ) AS dates_divergentes
FROM derniers_logs
LEFT JOIN olap.customers AS customers
    ON customers.id = derniers_logs.row_id;

-- 5. Synthèse des prix produits comparés aux logs
WITH derniers_logs AS (
    SELECT DISTINCT ON (row_id)
        row_id,
        CAST(new_value AS NUMERIC) AS prix_journalise
    FROM olap.logs
    WHERE target_table = 'products'
      AND field_name = 'price'
    ORDER BY row_id, log_date DESC, id DESC
)
SELECT
    COUNT(*) AS lignes_logs,
    COUNT(CASE WHEN products.ean IS NULL THEN 1 END) AS produits_absents,
    COUNT(
        CASE
            WHEN products.price = derniers_logs.prix_journalise THEN 1
        END
    ) AS prix_conformes,
    COUNT(
        CASE
            WHEN products.ean IS NOT NULL
             AND products.price <> derniers_logs.prix_journalise
            THEN 1
        END
    ) AS prix_divergents,
    MIN(
        CASE
            WHEN products.ean IS NOT NULL
             AND products.price <> derniers_logs.prix_journalise
            THEN derniers_logs.prix_journalise
        END
    ) AS prix_divergent_min,
    MAX(
        CASE
            WHEN products.ean IS NOT NULL
             AND products.price <> derniers_logs.prix_journalise
            THEN derniers_logs.prix_journalise
        END
    ) AS prix_divergent_max
FROM derniers_logs
LEFT JOIN olap.products AS products
    ON products.ean = derniers_logs.row_id;

-- 6. Détail des prix produits divergents entre logs et snapshot olap
WITH derniers_logs AS (
    SELECT DISTINCT ON (row_id)
        id,
        log_date,
        user_id,
        row_id,
        new_value,
        CAST(new_value AS NUMERIC) AS prix_journalise
    FROM olap.logs
    WHERE target_table = 'products'
      AND field_name = 'price'
    ORDER BY row_id, log_date DESC, id DESC
)
SELECT
    derniers_logs.id AS log_id,
    derniers_logs.log_date,
    derniers_logs.user_id,
    derniers_logs.row_id AS ean,
    products.name,
    products.department,
    products.price AS prix_reel,
    derniers_logs.new_value AS prix_log
FROM derniers_logs
LEFT JOIN olap.products AS products
    ON products.ean = derniers_logs.row_id
WHERE products.ean IS NULL
   OR products.price <> derniers_logs.prix_journalise
ORDER BY derniers_logs.id;

-- 7. Conformité des ventes aux logs sur les cinq champs
WITH derniers_logs AS (
    SELECT DISTINCT ON (row_id, field_name)
        row_id,
        field_name,
        new_value
    FROM olap.logs
    WHERE target_table = 'sales'
      AND action = 'INSERT'
    ORDER BY row_id, field_name, log_date DESC, id DESC
),
ventes_logs AS (
    SELECT
        row_id,
        MAX(CASE WHEN field_name = 'customer_id' THEN new_value END) AS customer_id,
        MAX(CASE WHEN field_name = 'employee_id' THEN new_value END) AS employee_id,
        MAX(CASE WHEN field_name = 'ean' THEN new_value END) AS ean,
        MAX(CASE WHEN field_name = 'purchase_date' THEN new_value END) AS purchase_date,
        MAX(CASE WHEN field_name = 'ticket_number' THEN new_value END) AS ticket_number
    FROM derniers_logs
    GROUP BY row_id
)
SELECT
    COUNT(*) AS ventes_logs,
    COUNT(CASE WHEN sales.id IS NULL THEN 1 END) AS ventes_absentes,
    COUNT(
        CASE
            WHEN sales.id IS NOT NULL
             AND sales.customer_id = ventes_logs.customer_id
             AND sales.employee_id = ventes_logs.employee_id
             AND sales.ean = ventes_logs.ean
             AND sales.purchase_date = CAST(ventes_logs.purchase_date AS DATE)
             AND sales.ticket_number = ventes_logs.ticket_number
            THEN 1
        END
    ) AS ventes_conformes
FROM ventes_logs
LEFT JOIN olap.sales AS sales
    ON sales.id = ventes_logs.row_id;

-- Explication : les logs reproduisent les numéros de ticket de la source.
-- Un numéro peut être associé à plusieurs clients ; ce constat ne dit pas
-- s'il s'agit d'erreurs de numérotation ou de tickets distincts.

-- 8. Empreinte des numéros de ticket dans les logs de ventes
WITH derniers_logs AS (
    SELECT DISTINCT ON (row_id, field_name)
        row_id,
        field_name,
        new_value
    FROM olap.logs
    WHERE target_table = 'sales'
      AND action = 'INSERT'
      AND field_name IN ('customer_id', 'ticket_number')
    ORDER BY row_id, field_name, log_date DESC, id DESC
),
ventes_logs AS (
    SELECT
        row_id,
        MAX(CASE WHEN field_name = 'customer_id' THEN new_value END) AS customer_id,
        MAX(CASE WHEN field_name = 'ticket_number' THEN new_value END) AS ticket_number
    FROM derniers_logs
    GROUP BY row_id
),
tickets AS (
    SELECT
        ticket_number,
        COUNT(DISTINCT customer_id) AS clients
    FROM ventes_logs
    GROUP BY ticket_number
)
SELECT
    (SELECT COUNT(*) FROM ventes_logs) AS ventes_logs,
    COUNT(*) AS numeros_ticket_distincts,
    COUNT(CASE WHEN tickets.clients > 1 THEN 1 END) AS numeros_plusieurs_clients,
    MAX(tickets.clients) AS maximum_clients_par_numero,
    (
        SELECT COUNT(*)
        FROM (
            SELECT DISTINCT customer_id, ticket_number
            FROM ventes_logs
        ) AS couples_client_ticket
    ) AS couples_client_ticket_distincts
FROM tickets;

-- Explication : hash_mdp est absent de olap.employees. Les hashs journalisés
-- sont comparés au snapshot de raw.employe.

-- 9. Mises à jour de mot de passe des employés
SELECT
    logs.id AS log_id,
    logs.log_date,
    logs.user_id,
    employees.pseudonym,
    logs.new_value AS hash_log,
    (
        LENGTH(logs.new_value) = 32
        AND TRANSLATE(logs.new_value, '0123456789abcdef', '') = ''
    ) AS hash_format_valide,
    (logs.new_value = raw_employe."hash_mdp") AS identique_au_raw
FROM olap.logs AS logs
LEFT JOIN olap.employees AS employees
    ON employees.id = logs.row_id
LEFT JOIN raw.employe AS raw_employe
    ON raw_employe."id_employe" = logs.row_id
WHERE logs.target_table = 'employees'
  AND logs.field_name = 'hash_mdp'
ORDER BY logs.id;

-- Explication : une suppression est signalée si la cible est encore présente
-- dans olap.employees, ou si son identifiant n'a pas le format attendu d'un
-- id employé (32 caractères hexadécimaux minuscules).

-- 10. Suppressions d'employés invalides ou cibles encore présentes
WITH derniers_evenements AS (
    SELECT DISTINCT ON (row_id)
        id,
        log_date,
        user_id,
        action,
        row_id
    FROM olap.logs
    WHERE target_table = 'employees'
    ORDER BY row_id, log_date DESC, id DESC
)
SELECT
    derniers_evenements.id AS log_id,
    derniers_evenements.log_date,
    derniers_evenements.user_id,
    derniers_evenements.row_id,
    LENGTH(derniers_evenements.row_id) AS longueur_row_id,
    employees.pseudonym,
    CASE
        WHEN employees.id IS NOT NULL THEN 'suppression cible encore présente'
        ELSE 'suppression cible invalide'
    END AS constat
FROM derniers_evenements
LEFT JOIN olap.employees AS employees
    ON employees.id = derniers_evenements.row_id
WHERE derniers_evenements.action = 'DELETE'
  AND (
      employees.id IS NOT NULL
      OR LENGTH(derniers_evenements.row_id) <> 32
      OR TRANSLATE(derniers_evenements.row_id, '0123456789abcdef', '') <> ''
  )
ORDER BY derniers_evenements.id;
