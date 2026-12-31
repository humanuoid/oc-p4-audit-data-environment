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

-- Explication : INSERT et UPDATE renseignent field_name et new_value ;
-- DELETE porte sur la ligne entière et laisse ces colonnes NULL.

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
WITH log_keys AS (
    SELECT DISTINCT target_table, row_id, field_name
    FROM olap.logs
)
SELECT
    (SELECT COUNT(*) FROM olap.logs) AS lignes,
    (SELECT COUNT(*) FROM log_keys) AS cles_distinctes,
    CASE
        WHEN (SELECT COUNT(*) FROM olap.logs) = (SELECT COUNT(*) FROM log_keys)
        THEN 'OK'
        ELSE 'ECHEC'
    END AS controle;

-- 3. Couverture des tables olap par les lignes citées dans les logs
WITH lignes_journalisees AS (
    SELECT
        target_table,
        COUNT(DISTINCT row_id) AS lignes_journalisees
    FROM olap.logs
    GROUP BY target_table
),
tables_cibles AS (
    SELECT table_cible, lignes_table
    FROM (
        VALUES
            ('customers', (SELECT COUNT(*) FROM olap.customers)),
            ('employees', (SELECT COUNT(*) FROM olap.employees)),
            ('products', (SELECT COUNT(*) FROM olap.products)),
            ('sales', (SELECT COUNT(*) FROM olap.sales))
    ) AS tables(table_cible, lignes_table)
)
SELECT
    tables.table_cible,
    tables.lignes_table,
    COALESCE(
        lignes_journalisees.lignes_journalisees,
        0
    ) AS lignes_journalisees
FROM tables_cibles AS tables
LEFT JOIN lignes_journalisees
    ON lignes_journalisees.target_table = tables.table_cible
ORDER BY tables.table_cible;

-- 4. Dates d'inscription des clients comparées aux logs
WITH customer_logs AS (
    SELECT
        id,
        row_id,
        log_date,
        new_value
    FROM olap.logs
    WHERE target_table = 'customers'
      AND field_name = 'registration_date'
),
latest_customer_dates AS (
    SELECT
        row_id,
        MAX(log_date) AS latest_log_date
    FROM customer_logs
    GROUP BY row_id
),
latest_customer_log_ids AS (
    SELECT
        customer_logs.row_id,
        MAX(customer_logs.id) AS latest_log_id
    FROM customer_logs
    JOIN latest_customer_dates AS dates
        ON dates.row_id = customer_logs.row_id
       AND dates.latest_log_date = customer_logs.log_date
    GROUP BY customer_logs.row_id
),
latest_customer_logs AS (
    SELECT
        customer_logs.row_id,
        customer_logs.new_value
    FROM latest_customer_log_ids AS latest_ids
    JOIN customer_logs
        ON customer_logs.id = latest_ids.latest_log_id
)
SELECT
    COUNT(*) AS lignes_logs,
    COUNT(CASE WHEN customers.id IS NULL THEN 1 END) AS clients_absents,
    COUNT(
        CASE
            WHEN customers.registration_date
                 = CAST(latest_customer_logs.new_value AS DATE)
            THEN 1
        END
    ) AS dates_conformes,
    COUNT(
        CASE
            WHEN customers.id IS NOT NULL
             AND customers.registration_date
                 <> CAST(latest_customer_logs.new_value AS DATE)
            THEN 1
        END
    ) AS dates_divergentes
FROM latest_customer_logs
LEFT JOIN olap.customers AS customers
    ON customers.id = latest_customer_logs.row_id;

-- 5. Synthèse des prix produits comparés aux logs
WITH price_logs AS (
    SELECT
        id,
        row_id,
        log_date,
        new_value,
        CAST(new_value AS NUMERIC) AS logged_price
    FROM olap.logs
    WHERE target_table = 'products'
      AND field_name = 'price'
),
latest_price_dates AS (
    SELECT
        row_id,
        MAX(log_date) AS latest_log_date
    FROM price_logs
    GROUP BY row_id
),
latest_price_log_ids AS (
    SELECT
        price_logs.row_id,
        MAX(price_logs.id) AS latest_log_id
    FROM price_logs
    JOIN latest_price_dates AS dates
        ON dates.row_id = price_logs.row_id
       AND dates.latest_log_date = price_logs.log_date
    GROUP BY price_logs.row_id
),
latest_price_logs AS (
    SELECT
        price_logs.id,
        price_logs.row_id,
        price_logs.new_value,
        price_logs.logged_price
    FROM latest_price_log_ids AS latest_ids
    JOIN price_logs
        ON price_logs.id = latest_ids.latest_log_id
)
SELECT
    COUNT(*) AS lignes_logs,
    COUNT(CASE WHEN products.ean IS NULL THEN 1 END) AS produits_absents,
    COUNT(
        CASE
            WHEN products.price = latest_price_logs.logged_price
            THEN 1
        END
    ) AS prix_conformes,
    COUNT(
        CASE
            WHEN products.ean IS NOT NULL
             AND products.price <> latest_price_logs.logged_price
            THEN 1
        END
    ) AS prix_divergents,
    MIN(
        CASE
            WHEN products.ean IS NOT NULL
             AND products.price <> latest_price_logs.logged_price
            THEN latest_price_logs.logged_price
        END
    ) AS prix_divergent_min,
    MAX(
        CASE
            WHEN products.ean IS NOT NULL
             AND products.price <> latest_price_logs.logged_price
            THEN latest_price_logs.logged_price
        END
    ) AS prix_divergent_max
FROM latest_price_logs
LEFT JOIN olap.products AS products
    ON products.ean = latest_price_logs.row_id;

-- 6. Détail des prix produits divergents entre logs et snapshot olap
WITH price_logs AS (
    SELECT
        id,
        row_id,
        log_date,
        user_id,
        new_value,
        CAST(new_value AS NUMERIC) AS logged_price
    FROM olap.logs
    WHERE target_table = 'products'
      AND field_name = 'price'
),
latest_price_dates AS (
    SELECT
        row_id,
        MAX(log_date) AS latest_log_date
    FROM price_logs
    GROUP BY row_id
),
latest_price_log_ids AS (
    SELECT
        price_logs.row_id,
        MAX(price_logs.id) AS latest_log_id
    FROM price_logs
    JOIN latest_price_dates AS dates
        ON dates.row_id = price_logs.row_id
       AND dates.latest_log_date = price_logs.log_date
    GROUP BY price_logs.row_id
),
latest_price_logs AS (
    SELECT
        price_logs.id,
        price_logs.row_id,
        price_logs.log_date,
        price_logs.user_id,
        price_logs.new_value,
        price_logs.logged_price
    FROM latest_price_log_ids AS latest_ids
    JOIN price_logs
        ON price_logs.id = latest_ids.latest_log_id
)
SELECT
    latest_price_logs.id AS log_id,
    latest_price_logs.log_date,
    latest_price_logs.user_id,
    latest_price_logs.row_id AS ean,
    products.name,
    products.department,
    products.price AS prix_reel,
    latest_price_logs.new_value AS prix_log
FROM latest_price_logs
LEFT JOIN olap.products AS products
    ON products.ean = latest_price_logs.row_id
WHERE products.ean IS NULL
   OR products.price <> latest_price_logs.logged_price
ORDER BY latest_price_logs.id;

-- 7. Conformité des ventes aux logs sur les cinq champs
WITH sale_logs AS (
    SELECT
        id,
        row_id,
        field_name,
        log_date,
        new_value
    FROM olap.logs
    WHERE target_table = 'sales'
      AND action = 'INSERT'
),
latest_sale_dates AS (
    SELECT
        row_id,
        field_name,
        MAX(log_date) AS latest_log_date
    FROM sale_logs
    GROUP BY row_id, field_name
),
latest_sale_log_ids AS (
    SELECT
        sale_logs.row_id,
        sale_logs.field_name,
        MAX(sale_logs.id) AS latest_log_id
    FROM sale_logs
    JOIN latest_sale_dates AS dates
        ON dates.row_id = sale_logs.row_id
       AND dates.field_name = sale_logs.field_name
       AND dates.latest_log_date = sale_logs.log_date
    GROUP BY sale_logs.row_id, sale_logs.field_name
),
latest_sale_logs AS (
    SELECT
        sale_logs.id,
        sale_logs.row_id,
        sale_logs.field_name,
        sale_logs.new_value
    FROM latest_sale_log_ids AS latest_ids
    JOIN sale_logs
        ON sale_logs.id = latest_ids.latest_log_id
),
sales_from_logs AS (
    SELECT
        row_id,
        MAX(
            CASE WHEN field_name = 'customer_id' THEN new_value END
        ) AS customer_id,
        MAX(
            CASE WHEN field_name = 'employee_id' THEN new_value END
        ) AS employee_id,
        MAX(
            CASE WHEN field_name = 'ean' THEN new_value END
        ) AS ean,
        MAX(
            CASE WHEN field_name = 'purchase_date' THEN new_value END
        ) AS purchase_date,
        MAX(
            CASE WHEN field_name = 'ticket_number' THEN new_value END
        ) AS ticket_number
    FROM latest_sale_logs
    GROUP BY row_id
)
SELECT
    COUNT(*) AS ventes_logs,
    COUNT(CASE WHEN sales.id IS NULL THEN 1 END) AS ventes_absentes,
    COUNT(
        CASE
            WHEN sales.id IS NOT NULL
             AND sales.customer_id = sales_from_logs.customer_id
             AND sales.employee_id = sales_from_logs.employee_id
             AND sales.ean = sales_from_logs.ean
             AND sales.purchase_date
                 = CAST(sales_from_logs.purchase_date AS DATE)
             AND sales.ticket_number = sales_from_logs.ticket_number
            THEN 1
        END
    ) AS ventes_conformes
FROM sales_from_logs
LEFT JOIN olap.sales AS sales
    ON sales.id = sales_from_logs.row_id;

-- Explication : les logs reproduisent les numéros de ticket de la source.
-- Un numéro peut être associé à plusieurs clients ; ce constat ne dit pas
-- s'il s'agit d'erreurs de numérotation ou de tickets distincts.

-- 8. Empreinte des numéros de ticket dans les logs de ventes
WITH sale_ticket_logs AS (
    SELECT
        id,
        row_id,
        field_name,
        log_date,
        new_value
    FROM olap.logs
    WHERE target_table = 'sales'
      AND action = 'INSERT'
      AND field_name IN ('customer_id', 'ticket_number')
),
latest_ticket_dates AS (
    SELECT
        row_id,
        field_name,
        MAX(log_date) AS latest_log_date
    FROM sale_ticket_logs
    GROUP BY row_id, field_name
),
latest_ticket_log_ids AS (
    SELECT
        sale_ticket_logs.row_id,
        sale_ticket_logs.field_name,
        MAX(sale_ticket_logs.id) AS latest_log_id
    FROM sale_ticket_logs
    JOIN latest_ticket_dates AS dates
        ON dates.row_id = sale_ticket_logs.row_id
       AND dates.field_name = sale_ticket_logs.field_name
       AND dates.latest_log_date = sale_ticket_logs.log_date
    GROUP BY sale_ticket_logs.row_id, sale_ticket_logs.field_name
),
latest_ticket_logs AS (
    SELECT
        sale_ticket_logs.id,
        sale_ticket_logs.row_id,
        sale_ticket_logs.field_name,
        sale_ticket_logs.new_value
    FROM latest_ticket_log_ids AS latest_ids
    JOIN sale_ticket_logs
        ON sale_ticket_logs.id = latest_ids.latest_log_id
),
sales_from_logs AS (
    SELECT
        row_id,
        MAX(
            CASE WHEN field_name = 'customer_id' THEN new_value END
        ) AS customer_id,
        MAX(
            CASE WHEN field_name = 'ticket_number' THEN new_value END
        ) AS ticket_number
    FROM latest_ticket_logs
    GROUP BY row_id
),
tickets AS (
    SELECT
        ticket_number,
        COUNT(DISTINCT customer_id) AS clients
    FROM sales_from_logs
    GROUP BY ticket_number
),
couples_client_ticket AS (
    SELECT DISTINCT customer_id, ticket_number
    FROM sales_from_logs
)
SELECT
    (SELECT COUNT(*) FROM sales_from_logs) AS ventes_logs,
    COUNT(*) AS numeros_ticket_distincts,
    COUNT(CASE WHEN tickets.clients > 1 THEN 1 END)
        AS numeros_plusieurs_clients,
    MAX(tickets.clients) AS maximum_clients_par_numero,
    (SELECT COUNT(*) FROM couples_client_ticket)
        AS couples_client_ticket_distincts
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
-- TRANSLATE retire les caractères hexadécimaux autorisés ; s'il reste un
-- caractère, l'identifiant est invalide.

-- 10. Suppressions d'employés invalides ou cibles encore présentes
WITH employee_logs AS (
    SELECT
        id,
        log_date,
        user_id,
        action,
        row_id
    FROM olap.logs
    WHERE target_table = 'employees'
),
latest_employee_dates AS (
    SELECT
        row_id,
        MAX(log_date) AS latest_log_date
    FROM employee_logs
    GROUP BY row_id
),
latest_employee_log_ids AS (
    SELECT
        employee_logs.row_id,
        MAX(employee_logs.id) AS latest_log_id
    FROM employee_logs
    JOIN latest_employee_dates AS dates
        ON dates.row_id = employee_logs.row_id
       AND dates.latest_log_date = employee_logs.log_date
    GROUP BY employee_logs.row_id
),
latest_employee_events AS (
    SELECT
        employee_logs.id,
        employee_logs.log_date,
        employee_logs.user_id,
        employee_logs.action,
        employee_logs.row_id
    FROM latest_employee_log_ids AS latest_ids
    JOIN employee_logs
        ON employee_logs.id = latest_ids.latest_log_id
)
SELECT
    latest_employee_events.id AS log_id,
    latest_employee_events.log_date,
    latest_employee_events.user_id,
    latest_employee_events.row_id,
    LENGTH(latest_employee_events.row_id) AS longueur_row_id,
    employees.pseudonym,
    CASE
        WHEN employees.id IS NOT NULL THEN 'suppression cible encore présente'
        ELSE 'suppression cible invalide'
    END AS constat
FROM latest_employee_events
LEFT JOIN olap.employees AS employees
    ON employees.id = latest_employee_events.row_id
WHERE latest_employee_events.action = 'DELETE'
  AND (
      employees.id IS NOT NULL
      OR LENGTH(latest_employee_events.row_id) <> 32
      OR TRANSLATE(
             latest_employee_events.row_id,
             '0123456789abcdef',
             ''
         ) <> ''
  )
ORDER BY latest_employee_events.id;
