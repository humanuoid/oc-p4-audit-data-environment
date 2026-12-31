-- PH3 : vues d'audit historiques et vue unique des alertes.
-- Les vues ne modifient aucune donnée.

CREATE SCHEMA IF NOT EXISTS audit;

-- PH3 adapte les vues d'audit créées en PH2 pour qu'elles restent
-- limitées aux lignes historiques OBSERVED.
-- État après intégration : ventes de l'extraction historique uniquement.
-- Une nouvelle vente APPLIED ne doit pas modifier cet état d'audit.
CREATE OR REPLACE VIEW audit.sales_after_late_integration AS
SELECT
    sales.id,
    sales.customer_id,
    sales.employee_id,
    sales.ean,
    sales.purchase_date,
    sales.ticket_number
FROM olap.sales AS sales
WHERE EXISTS (
    SELECT 1
    FROM olap.logs AS logs
    WHERE logs.status = 'OBSERVED'
      AND logs.target_table = 'sales'
      AND logs.action = 'INSERT'
      AND logs.row_id = sales.id
);

-- État avant intégration : ventes historiques déjà présentes avant les
-- insertions du 15 août, soit les 39 998 lignes insérées le 14 août.
CREATE OR REPLACE VIEW audit.sales_before_late_integration AS
SELECT
    sales.id,
    sales.customer_id,
    sales.employee_id,
    sales.ean,
    sales.purchase_date,
    sales.ticket_number
FROM olap.sales AS sales
WHERE EXISTS (
    SELECT 1
    FROM olap.logs AS logs
    WHERE logs.status = 'OBSERVED'
      AND logs.target_table = 'sales'
      AND logs.action = 'INSERT'
      AND logs.row_id = sales.id
)
  AND NOT EXISTS (
    SELECT 1
    FROM olap.logs AS logs
    WHERE logs.status = 'OBSERVED'
      AND logs.target_table = 'sales'
      AND logs.action = 'INSERT'
      AND logs.log_date = DATE '2024-08-15'
      AND logs.row_id = sales.id
);

-- Lignes ajoutées par l'intégration tardive, avec les contrôles de ticket.
CREATE OR REPLACE VIEW audit.late_integration_sales AS
WITH late_ids AS (
    SELECT DISTINCT row_id
    FROM olap.logs
    WHERE status = 'OBSERVED'
      AND target_table = 'sales'
      AND action = 'INSERT'
      AND log_date = DATE '2024-08-15'
)
SELECT
    sales.id,
    sales.customer_id,
    sales.employee_id,
    sales.ean,
    sales.purchase_date,
    sales.ticket_number,
    EXISTS (
        SELECT 1
        FROM audit.sales_before_late_integration AS before_sales
        WHERE before_sales.customer_id = sales.customer_id
          AND before_sales.ticket_number = sales.ticket_number
    ) AS ticket_present_before,
    EXISTS (
        SELECT 1
        FROM audit.sales_before_late_integration AS before_sales
        WHERE before_sales.customer_id = sales.customer_id
          AND before_sales.ticket_number = sales.ticket_number
          AND before_sales.employee_id = sales.employee_id
    ) AS same_employee_as_ticket,
    EXISTS (
        SELECT 1
        FROM audit.sales_before_late_integration AS before_sales
        WHERE before_sales.customer_id = sales.customer_id
          AND before_sales.ticket_number = sales.ticket_number
          AND before_sales.ean = sales.ean
    ) AS product_already_present_in_ticket,
    EXISTS (
        SELECT 1
        FROM audit.sales_before_late_integration AS before_sales
        WHERE before_sales.customer_id = sales.customer_id
          AND before_sales.ean = sales.ean
    ) AS product_already_bought_by_customer
FROM olap.sales AS sales
WHERE sales.id IN (SELECT row_id FROM late_ids);

-- Rapprochement ligne à ligne avant/après intégration tardive.
CREATE OR REPLACE VIEW audit.late_integration_impact AS
SELECT
    COALESCE(before_sales.id, after_sales.id) AS id,
    (before_sales.id IS NOT NULL) AS present_before,
    (after_sales.id IS NOT NULL) AS present_after,
    COALESCE(before_sales.ean, after_sales.ean) AS ean,
    (before_sales.id IS NULL AND after_sales.id IS NOT NULL) AS integrated_late,
    (before_sales.id IS NOT NULL AND after_sales.id IS NULL) AS removed,
    (
        before_sales.id IS NOT NULL
        AND after_sales.id IS NOT NULL
        AND before_sales.purchase_date IS DISTINCT FROM after_sales.purchase_date
    ) AS purchase_date_changed,
    (
        before_sales.id IS NOT NULL
        AND after_sales.id IS NOT NULL
        AND (
            before_sales.customer_id IS DISTINCT FROM after_sales.customer_id
            OR before_sales.employee_id IS DISTINCT FROM after_sales.employee_id
            OR before_sales.ean IS DISTINCT FROM after_sales.ean
            OR before_sales.ticket_number IS DISTINCT FROM after_sales.ticket_number
        )
    ) AS other_fields_changed
FROM audit.sales_before_late_integration AS before_sales
FULL OUTER JOIN audit.sales_after_late_integration AS after_sales
    ON after_sales.id = before_sales.id;

-- Vue unique des points à qualifier, historiques et correctifs.
-- Les lignes historiques sont celles qui gardent status = 'OBSERVED'.
-- La vue ne modifie aucune donnée. La forte variation d'un prix reste une
-- suggestion métier non implémentée ici.
DROP VIEW IF EXISTS audit.alerts;

CREATE VIEW audit.alerts AS
WITH latest_price_logs AS (
    -- Dernier prix journalisé par produit, selon la date puis l'identifiant.
    SELECT DISTINCT ON (logs.row_id)
        logs.row_id AS product_ean,
        logs.log_date,
        CAST(logs.new_value AS NUMERIC) AS logged_price
    FROM olap.logs AS logs
    WHERE logs.status = 'OBSERVED'
      AND logs.target_table = 'products'
      AND logs.field_name = 'price'
    ORDER BY logs.row_id, logs.log_date DESC, logs.id DESC
),
unknown_authors AS (
    SELECT
        logs.user_id AS actor_id,
        COUNT(*) AS events,
        MAX(logs.log_date) AS last_observed_on
    FROM olap.logs AS logs
    LEFT JOIN olap.employees AS employees
        ON employees.id = logs.user_id
    WHERE logs.status = 'OBSERVED'
      AND employees.id IS NULL
    GROUP BY logs.user_id
),
late_integration_events AS (
    SELECT
        logs.log_date AS observed_on,
        CAST('historical_logs' AS VARCHAR(30)) AS source,
        CAST(logs.row_id AS TEXT) AS target_id,
        sales.purchase_date AS purchase_date,
        logs.log_date AS integration_date,
        CAST(NULL AS UUID) AS operation_id
    FROM olap.logs AS logs
    JOIN olap.sales AS sales
        ON sales.id = logs.row_id
    WHERE logs.status = 'OBSERVED'
      AND logs.target_table = 'sales'
      AND logs.action = 'INSERT'
      AND logs.field_name = 'purchase_date'
      AND logs.log_date > CAST(logs.new_value AS DATE)
    UNION ALL
    SELECT
        logs.log_date,
        CAST('new_operations' AS VARCHAR(30)),
        CAST(logs.row_id AS TEXT),
        CAST(logs.new_value AS DATE),
        CAST(logs.logged_at AT TIME ZONE 'Europe/Paris' AS DATE),
        logs.operation_id
    FROM olap.logs AS logs
    WHERE logs.status = 'APPLIED'
      AND logs.target_table = 'sales'
      AND logs.action = 'INSERT'
      AND logs.field_name = 'purchase_date'
      AND CAST(logs.logged_at AT TIME ZONE 'Europe/Paris' AS DATE)
          > CAST(logs.new_value AS DATE)
)
SELECT
    CAST('PRICE_DIVERGENCE' AS VARCHAR(40)) AS alert_type,
    CAST('historical_logs' AS VARCHAR(30)) AS source,
    latest.log_date AS observed_on,
    CAST('products' AS VARCHAR(20)) AS target_table,
    CAST(products.ean AS TEXT) AS target_id,
    'Prix journalisé ' || CAST(latest.logged_price AS TEXT)
        || ', prix actuel ' || CAST(products.price AS TEXT)
        || '.' AS detail,
    CAST(NULL AS UUID) AS operation_id
FROM latest_price_logs AS latest
JOIN olap.products AS products
    ON products.ean = latest.product_ean
WHERE latest.logged_price <> products.price
UNION ALL
SELECT
    CAST('INVALID_IDENTIFIER' AS VARCHAR(40)),
    CAST('historical_logs' AS VARCHAR(30)),
    logs.log_date,
    logs.target_table,
    CAST(logs.row_id AS TEXT),
    'Identifiant de ' || CAST(LENGTH(logs.row_id) AS TEXT)
        || ' caractères pour une suppression d''employé, format attendu : '
        || '32 caractères hexadécimaux.',
    CAST(NULL AS UUID)
FROM olap.logs AS logs
WHERE logs.status = 'OBSERVED'
  AND logs.action = 'DELETE'
  AND logs.target_table = 'employees'
  AND (
      LENGTH(logs.row_id) <> 32
      OR TRANSLATE(logs.row_id, '0123456789abcdef', '') <> ''
  )
UNION ALL
SELECT
    CAST('UNKNOWN_AUTHOR' AS VARCHAR(40)),
    CAST('historical_logs' AS VARCHAR(30)),
    authors.last_observed_on,
    CAST('employees' AS VARCHAR(20)),
    CAST(authors.actor_id AS TEXT),
    'Auteur absent du référentiel, '
        || CAST(authors.events AS TEXT) || ' événement(s).',
    CAST(NULL AS UUID)
FROM unknown_authors AS authors
UNION ALL
SELECT
    CAST('LATE_INTEGRATION' AS VARCHAR(40)),
    events.source,
    events.observed_on,
    CAST('sales' AS VARCHAR(20)),
    events.target_id,
    'Date d''intégration postérieure à la date d''achat de '
        || CAST(events.integration_date - events.purchase_date AS TEXT)
        || ' jour(s).',
    events.operation_id
FROM late_integration_events AS events
UNION ALL
SELECT
    CAST('REJECTED_OPERATION' AS VARCHAR(40)),
    CAST('new_operations' AS VARCHAR(30)),
    logs.log_date,
    logs.target_table,
    CAST(logs.row_id AS TEXT),
    logs.rejection_code || ': ' || logs.rejection_reason,
    logs.operation_id
FROM olap.logs AS logs
WHERE logs.status = 'REJECTED'
ORDER BY observed_on, alert_type, target_id;
