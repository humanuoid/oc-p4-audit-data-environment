-- Vérifications croisées des logs avec les données du schéma olap.
-- Base : poc_olap.
-- Requêtes en lecture seule.
--
-- Granularité : INSERT et UPDATE décrivent un champ d'une ligne cible
-- (target_table, row_id, field_name) ; DELETE décrit la ligne entière
-- (target_table, row_id).
-- Pour chaque variable, la dernière action est choisie par log_date puis id.
-- Les user_id sont contrôlés dans olap_verifications.sql.
-- hash_mdp est contrôlé dans raw.employe car absent de olap.employees.

-- ============================================================
-- 1. CLÉS, GRANULARITÉ ET COUVERTURE
-- ============================================================

-- Explication : INSERT et UPDATE renseignent field_name et new_value ;
-- DELETE porte sur la ligne entière et laisse ces colonnes NULL.

-- 1. Granularité et volumes des logs par action et table
SELECT
    action,
    target_table,
    COUNT(*) AS lignes,
    COUNT(DISTINCT row_id) AS lignes_ciblees,
    COUNT(DISTINCT field_name) AS champs_distincts,
    COUNT(*) FILTER (WHERE field_name IS NULL) AS champs_nuls,
    COUNT(*) FILTER (WHERE new_value IS NULL) AS valeurs_nulles
FROM olap.logs
GROUP BY action, target_table
ORDER BY action, target_table;

-- 2. Unicité de la clé log (target_table, row_id, field_name)
SELECT
    COUNT(*) AS lignes,
    COUNT(DISTINCT (target_table, row_id, field_name)) AS cles_distinctes,
    CASE
        WHEN COUNT(*) = COUNT(DISTINCT (target_table, row_id, field_name)) THEN 'OK'
        ELSE 'ECHEC'
    END AS controle
FROM olap.logs;

-- 3. Couverture des tables olap par les lignes citées dans les logs
SELECT
    t.table_cible,
    t.lignes_table,
    (SELECT COUNT(DISTINCT row_id) FROM olap.logs AS l WHERE l.target_table = t.table_cible) AS lignes_journalisees
FROM (
    VALUES
        ('customers', (SELECT COUNT(*) FROM olap.customers)),
        ('employees', (SELECT COUNT(*) FROM olap.employees)),
        ('products', (SELECT COUNT(*) FROM olap.products)),
        ('sales', (SELECT COUNT(*) FROM olap.sales))
) AS t (table_cible, lignes_table)
ORDER BY t.table_cible;

-- ============================================================
-- 2. CLIENTS
-- ============================================================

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
    COUNT(*) FILTER (WHERE c.id IS NULL) AS clients_absents,
    COUNT(*) FILTER (WHERE c.registration_date = CAST(l.new_value AS DATE)) AS dates_conformes,
    COUNT(*) FILTER (
        WHERE c.id IS NOT NULL
          AND c.registration_date <> CAST(l.new_value AS DATE)
    ) AS dates_divergentes
FROM derniers_logs AS l
LEFT JOIN olap.customers AS c
    ON c.id = l.row_id;

-- ============================================================
-- 3. PRODUITS
-- ============================================================

-- 5. Synthèse des prix produits comparés aux logs
WITH derniers_logs AS (
    SELECT DISTINCT ON (row_id)
        row_id,
        new_value
    FROM olap.logs
    WHERE target_table = 'products'
      AND field_name = 'price'
    ORDER BY row_id, log_date DESC, id DESC
)
SELECT
    COUNT(*) AS lignes_logs,
    COUNT(*) FILTER (WHERE p.ean IS NULL) AS produits_absents,
    COUNT(*) FILTER (WHERE p.price = CAST(l.new_value AS NUMERIC)) AS prix_conformes,
    COUNT(*) FILTER (
        WHERE p.ean IS NOT NULL
          AND p.price <> CAST(l.new_value AS NUMERIC)
    ) AS prix_divergents,
    MIN(CAST(l.new_value AS NUMERIC)) FILTER (
        WHERE p.ean IS NOT NULL AND p.price <> CAST(l.new_value AS NUMERIC)
    ) AS prix_divergent_min,
    MAX(CAST(l.new_value AS NUMERIC)) FILTER (
        WHERE p.ean IS NOT NULL AND p.price <> CAST(l.new_value AS NUMERIC)
    ) AS prix_divergent_max
FROM derniers_logs AS l
LEFT JOIN olap.products AS p
    ON p.ean = l.row_id;

-- 6. Détail des prix produits divergents entre logs et snapshot olap
WITH derniers_logs AS (
    SELECT DISTINCT ON (row_id)
        row_id,
        new_value,
        id,
        log_date,
        user_id
    FROM olap.logs
    WHERE target_table = 'products'
      AND field_name = 'price'
    ORDER BY row_id, log_date DESC, id DESC
)
SELECT
    l.id AS log_id,
    l.log_date,
    l.user_id,
    l.row_id AS ean,
    p.name,
    p.department,
    p.price AS prix_reel,
    l.new_value AS prix_log
FROM derniers_logs AS l
LEFT JOIN olap.products AS p
    ON p.ean = l.row_id
WHERE p.ean IS NULL
   OR p.price <> CAST(l.new_value AS NUMERIC)
ORDER BY l.id;

-- ============================================================
-- 4. VENTES
-- ============================================================

-- 7. Conformité des ventes aux logs sur les cinq champs
WITH derniers_champs AS (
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
        MAX(new_value) FILTER (WHERE field_name = 'customer_id') AS customer_id,
        MAX(new_value) FILTER (WHERE field_name = 'employee_id') AS employee_id,
        MAX(new_value) FILTER (WHERE field_name = 'ean') AS ean,
        MAX(new_value) FILTER (WHERE field_name = 'purchase_date') AS purchase_date,
        MAX(new_value) FILTER (WHERE field_name = 'ticket_number') AS ticket_number
    FROM derniers_champs
    GROUP BY row_id
)
SELECT
    COUNT(*) AS ventes_logs,
    COUNT(*) FILTER (WHERE s.id IS NULL) AS ventes_absentes,
    COUNT(*) FILTER (
        WHERE s.id IS NOT NULL
          AND s.customer_id = v.customer_id
          AND s.employee_id = v.employee_id
          AND s.ean = v.ean
          AND s.purchase_date = CAST(v.purchase_date AS DATE)
          AND s.ticket_number = v.ticket_number
    ) AS ventes_conformes
FROM ventes_logs AS v
LEFT JOIN olap.sales AS s
    ON s.id = v.row_id;

-- Explication : les logs reproduisent les numéros de ticket de la source.
-- Un numéro peut être associé à plusieurs clients ; ce constat ne dit pas
-- s'il s'agit d'erreurs de numérotation ou de tickets distincts.

-- 8. Empreinte des numéros de ticket dans les logs de ventes
WITH derniers_champs AS (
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
        MAX(new_value) FILTER (WHERE field_name = 'customer_id') AS customer_id,
        MAX(new_value) FILTER (WHERE field_name = 'ticket_number') AS ticket_number
    FROM derniers_champs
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
    COUNT(*) FILTER (WHERE clients > 1) AS numeros_plusieurs_clients,
    MAX(clients) AS maximum_clients_par_numero,
    (
        SELECT COUNT(DISTINCT (customer_id, ticket_number))
        FROM ventes_logs
    ) AS couples_client_ticket_distincts
FROM tickets;

-- ============================================================
-- 5. EMPLOYÉS
-- ============================================================

-- Explication : hash_mdp est absent de olap.employees. Les hashs journalisés
-- sont comparés au snapshot de raw.employe.

-- 9. Mises à jour de mot de passe des employés
SELECT
    l.id AS log_id,
    l.log_date,
    l.user_id,
    e.pseudonym,
    l.new_value AS hash_log,
    (l.new_value ~ '^[0-9a-f]{32}$') AS hash_format_valide,
    (l.new_value = r."hash_mdp") AS identique_au_raw
FROM olap.logs AS l
LEFT JOIN olap.employees AS e
    ON e.id = l.row_id
LEFT JOIN raw.employe AS r
    ON r."id_employe" = l.row_id
WHERE l.target_table = 'employees'
  AND l.field_name = 'hash_mdp'
ORDER BY l.id;

-- Explication : une suppression est signalée si la cible est encore présente
-- dans olap.employees, ou si son identifiant n'a pas le format attendu d'un
-- id employé (32 caractères hexadécimaux).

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
    l.id AS log_id,
    l.log_date,
    l.user_id,
    l.row_id,
    LENGTH(l.row_id) AS longueur_row_id,
    e.pseudonym,
    CASE
        WHEN e.id IS NOT NULL THEN 'suppression cible encore présente'
        ELSE 'suppression cible invalide'
    END AS constat
FROM derniers_evenements AS l
LEFT JOIN olap.employees AS e
    ON e.id = l.row_id
WHERE l.action = 'DELETE'
  AND (
      e.id IS NOT NULL
      OR l.row_id !~ '^[0-9a-f]{32}$'
  )
ORDER BY l.id;
