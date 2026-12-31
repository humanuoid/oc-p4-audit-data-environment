-- Vues SQL avant/après l'intégration tardive des ventes du 15 août 2024.
--
-- L'audit retient la date d'achat portée par le couple client-ticket : les
-- 1 379 lignes insérées le 15 août complètent des couples déjà présents le
-- 14 août. Cette règle est une hypothèse cohérente, à confirmer. Elles
-- restent donc datées du 14 août dans les vues.
--
-- Les vues rendent les deux états interrogeables :
--   - avant intégration : 39 998 ventes, 275 186,59 € ;
--   - après intégration : 41 377 ventes, 284 243,88 €.
--
-- Cible make : create-late-integration-views (appelée aussi par load-olap).

DROP SCHEMA IF EXISTS audit CASCADE;
CREATE SCHEMA audit;

-- État après intégration : toutes les ventes du modèle olap.
CREATE OR REPLACE VIEW audit.sales_after_late_integration AS
SELECT
    id,
    customer_id,
    employee_id,
    ean,
    purchase_date,
    ticket_number
FROM olap.sales;

-- État avant intégration : ventes déjà présentes avant les insertions du
-- 15 août, soit les 39 998 lignes insérées le 14 août.
CREATE OR REPLACE VIEW audit.sales_before_late_integration AS
SELECT
    sales.id,
    sales.customer_id,
    sales.employee_id,
    sales.ean,
    sales.purchase_date,
    sales.ticket_number
FROM olap.sales AS sales
WHERE NOT EXISTS (
    SELECT 1
    FROM olap.logs AS logs
    WHERE logs.target_table = 'sales'
      AND logs.action = 'INSERT'
      AND logs.log_date = DATE '2024-08-15'
      AND logs.row_id = sales.id
);

-- Lignes ajoutées par l'intégration tardive, avec les contrôles de ticket.
CREATE OR REPLACE VIEW audit.late_integration_sales AS
WITH late_ids AS (
    SELECT DISTINCT row_id
    FROM olap.logs
    WHERE target_table = 'sales'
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
