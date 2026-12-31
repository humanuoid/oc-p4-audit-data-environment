-- PH3 : mesures correctives du prototype local PostgreSQL.
--
-- Ce script s'exécute après le chargement PH2 et modifie les tables
-- olap.products et olap.logs : contraintes de prix, colonnes correctives de
-- journal, triggers, procédures et vues d'alerte. Il ne modifie ni raw ni le
-- contenu des lignes historiques. Il peut être réexécuté sans supprimer les
-- opérations déjà journalisées dans olap.logs.
--
-- Principes :
--   - les écritures critiques passent par les procédures ;
--   - les triggers capturent les changements réellement appliqués ;
--   - les procédures ne valident pas la transaction de l'appelant ;
--   - un rejet est journalisé puis validé par l'appelant avec COMMIT ;
--   - un ROLLBACK de l'appelant annule la donnée et ses lignes de log.

CREATE SCHEMA IF NOT EXISTS audit;

-- PH3 : modifications des tables de base.
-- Ce fichier est le seul qui modifie olap.products et olap.logs.
-- Il est réexécutable sans supprimer les opérations déjà journalisées.

ALTER TABLE olap.products
    DROP CONSTRAINT IF EXISTS products_price_nonnegative;
ALTER TABLE olap.products
    ADD CONSTRAINT products_price_nonnegative CHECK (price >= 0);
ALTER TABLE olap.products
    DROP CONSTRAINT IF EXISTS products_price_finite;
ALTER TABLE olap.products
    ADD CONSTRAINT products_price_finite CHECK (
        price <> CAST('NaN' AS NUMERIC)
        AND price <> CAST('Infinity' AS NUMERIC)
        AND price <> CAST('-Infinity' AS NUMERIC)
    );

ALTER TABLE olap.logs
    ADD COLUMN IF NOT EXISTS operation_id UUID;
ALTER TABLE olap.logs
    ADD COLUMN IF NOT EXISTS logged_at TIMESTAMPTZ;
ALTER TABLE olap.logs
    ADD COLUMN IF NOT EXISTS old_value TEXT;
ALTER TABLE olap.logs
    ADD COLUMN IF NOT EXISTS status VARCHAR NOT NULL DEFAULT 'OBSERVED';
ALTER TABLE olap.logs
    ADD COLUMN IF NOT EXISTS declared_origin VARCHAR NOT NULL DEFAULT 'UNKNOWN';
ALTER TABLE olap.logs
    ADD COLUMN IF NOT EXISTS reason TEXT;
ALTER TABLE olap.logs
    ADD COLUMN IF NOT EXISTS rejection_code VARCHAR;
ALTER TABLE olap.logs
    ADD COLUMN IF NOT EXISTS rejection_reason TEXT;

ALTER TABLE olap.logs
    DROP CONSTRAINT IF EXISTS logs_status_check;
ALTER TABLE olap.logs
    ADD CONSTRAINT logs_status_check CHECK (
        status IN ('OBSERVED', 'APPLIED', 'REJECTED')
    );
ALTER TABLE olap.logs
    DROP CONSTRAINT IF EXISTS logs_origin_not_blank;
ALTER TABLE olap.logs
    ADD CONSTRAINT logs_origin_not_blank CHECK (
        BTRIM(declared_origin) <> ''
    );
ALTER TABLE olap.logs
    DROP CONSTRAINT IF EXISTS logs_result_check;
ALTER TABLE olap.logs
    ADD CONSTRAINT logs_result_check CHECK (
        (
            status = 'OBSERVED'
            AND operation_id IS NULL
            AND logged_at IS NULL
            AND rejection_code IS NULL
            AND rejection_reason IS NULL
        )
        OR (
            status = 'APPLIED'
            AND operation_id IS NOT NULL
            AND logged_at IS NOT NULL
            AND rejection_code IS NULL
            AND rejection_reason IS NULL
        )
        OR (
            status = 'REJECTED'
            AND operation_id IS NOT NULL
            AND logged_at IS NOT NULL
            AND rejection_code IS NOT NULL
            AND BTRIM(rejection_code) <> ''
            AND rejection_reason IS NOT NULL
            AND BTRIM(rejection_reason) <> ''
        )
    );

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

-- Contexte de journalisation partagé par les triggers et les procédures.
-- Les valeurs sont locales à la transaction courante.
CREATE OR REPLACE PROCEDURE audit.read_operation_context(
    OUT p_operation_id UUID,
    OUT p_actor_id TEXT,
    OUT p_declared_origin TEXT,
    OUT p_reason TEXT
)
LANGUAGE plpgsql
AS $$
BEGIN
    p_operation_id := CAST(
        NULLIF(current_setting('audit.operation_id', true), '') AS UUID
    );
    p_actor_id := NULLIF(current_setting('audit.actor_id', true), '');
    p_declared_origin := COALESCE(
        NULLIF(current_setting('audit.declared_origin', true), ''),
        'UNKNOWN'
    );
    p_reason := NULLIF(current_setting('audit.reason', true), '');
END;
$$;

CREATE OR REPLACE PROCEDURE audit.set_operation_context(
    p_operation_id UUID,
    p_actor_id TEXT,
    p_declared_origin TEXT,
    p_reason TEXT
)
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM set_config('audit.operation_id', CAST(p_operation_id AS TEXT), true);
    PERFORM set_config('audit.actor_id', p_actor_id, true);
    PERFORM set_config('audit.declared_origin', p_declared_origin, true);
    PERFORM set_config('audit.reason', p_reason, true);
END;
$$;

CREATE OR REPLACE PROCEDURE audit.clear_operation_context()
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM set_config('audit.operation_id', '', true);
    PERFORM set_config('audit.actor_id', '', true);
    PERFORM set_config('audit.declared_origin', '', true);
    PERFORM set_config('audit.reason', '', true);
END;
$$;

-- Journalisation commune d'un rejet, sans modification de la cible.
CREATE OR REPLACE PROCEDURE audit.log_rejection(
    p_operation_id UUID,
    p_actor_id TEXT,
    p_action TEXT,
    p_target_table TEXT,
    p_target_id TEXT,
    p_declared_origin TEXT,
    p_reason TEXT,
    p_rejection_code TEXT,
    p_rejection_reason TEXT
)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO olap.logs (
        operation_id,
        logged_at,
        user_id,
        log_date,
        action,
        target_table,
        row_id,
        field_name,
        old_value,
        new_value,
        status,
        declared_origin,
        reason,
        rejection_code,
        rejection_reason
    )
    VALUES (
        p_operation_id,
        CURRENT_TIMESTAMP,
        COALESCE(p_actor_id, 'UNKNOWN'),
        CAST(CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Paris' AS DATE),
        p_action,
        p_target_table,
        COALESCE(p_target_id, 'UNKNOWN'),
        NULL,
        NULL,
        NULL,
        'REJECTED',
        COALESCE(NULLIF(BTRIM(p_declared_origin), ''), 'UNKNOWN'),
        p_reason,
        p_rejection_code,
        p_rejection_reason
    );
END;
$$;

-- Capture d'une mise à jour de prix réalisée dans le contexte d'une procédure.
-- Les valeurs et le statut sont écrits dans olap.logs, la table de log unique.
CREATE OR REPLACE FUNCTION audit.capture_product_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_operation_id UUID;
    v_actor_id TEXT;
    v_declared_origin TEXT;
    v_reason TEXT;
BEGIN
    CALL audit.read_operation_context(
        v_operation_id,
        v_actor_id,
        v_declared_origin,
        v_reason
    );

    IF v_operation_id IS NULL THEN
        RAISE EXCEPTION
            'Une écriture sur olap.products doit passer par audit.update_product_price.';
    END IF;

    IF v_actor_id IS NULL OR v_reason IS NULL THEN
        RAISE EXCEPTION 'Contexte de journalisation incomplet pour olap.products.';
    END IF;

    IF TG_OP <> 'UPDATE' THEN
        RAISE EXCEPTION
            'Seule la mise à jour du prix par une procédure est prise en charge.';
    END IF;

    IF (NEW.ean, NEW.name, NEW.category, NEW.department)
       IS DISTINCT FROM (OLD.ean, OLD.name, OLD.category, OLD.department) THEN
        RAISE EXCEPTION
            'La procédure ne peut pas modifier les autres champs du produit.';
    END IF;

    IF OLD.price IS NOT DISTINCT FROM NEW.price THEN
        RAISE EXCEPTION 'Aucune modification de prix à journaliser.';
    END IF;

    INSERT INTO olap.logs (
        operation_id,
        logged_at,
        user_id,
        log_date,
        action,
        target_table,
        row_id,
        field_name,
        old_value,
        new_value,
        status,
        declared_origin,
        reason
    )
    VALUES (
        v_operation_id,
        CURRENT_TIMESTAMP,
        v_actor_id,
        CAST(
            CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Paris' AS DATE
        ),
        'UPDATE',
        'products',
        CAST(NEW.ean AS TEXT),
        'price',
        CAST(OLD.price AS TEXT),
        CAST(NEW.price AS TEXT),
        'APPLIED',
        v_declared_origin,
        v_reason
    );

    RETURN NULL;
END;
$$;

-- Capture d'une insertion de vente réalisée dans le contexte d'une procédure.
-- Les cinq lignes produites partagent operation_id, l'auteur et le motif.
CREATE OR REPLACE FUNCTION audit.capture_sale_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_operation_id UUID;
    v_actor_id TEXT;
    v_declared_origin TEXT;
    v_reason TEXT;
    v_logged_on DATE;
BEGIN
    CALL audit.read_operation_context(
        v_operation_id,
        v_actor_id,
        v_declared_origin,
        v_reason
    );

    IF v_operation_id IS NULL THEN
        RAISE EXCEPTION
            'Une écriture sur olap.sales doit passer par audit.insert_sale.';
    END IF;

    IF v_actor_id IS NULL OR v_reason IS NULL THEN
        RAISE EXCEPTION 'Contexte de journalisation incomplet pour olap.sales.';
    END IF;

    IF TG_OP <> 'INSERT' THEN
        RAISE EXCEPTION
            'Seule l''insertion d''une vente par une procédure est prise en charge.';
    END IF;

    v_logged_on := CAST(
        CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Paris' AS DATE
    );

    INSERT INTO olap.logs (
        operation_id,
        logged_at,
        user_id,
        log_date,
        action,
        target_table,
        row_id,
        field_name,
        old_value,
        new_value,
        status,
        declared_origin,
        reason
    )
    SELECT
        v_operation_id,
        CURRENT_TIMESTAMP,
        v_actor_id,
        v_logged_on,
        'INSERT',
        'sales',
        CAST(NEW.id AS TEXT),
        fields.field_name,
        NULL,
        fields.new_value,
        'APPLIED',
        v_declared_origin,
        v_reason
    FROM (
        VALUES
            ('customer_id', BTRIM(NEW.customer_id)),
            ('employee_id', BTRIM(NEW.employee_id)),
            ('ean', CAST(NEW.ean AS TEXT)),
            ('purchase_date', TO_CHAR(NEW.purchase_date, 'YYYY-MM-DD')),
            ('ticket_number', CAST(NEW.ticket_number AS TEXT))
    ) AS fields(field_name, new_value);

    RETURN NULL;
END;
$$;

-- Capture d'une suppression d'employé réalisée dans le contexte d'une procédure.
CREATE OR REPLACE FUNCTION audit.capture_employee_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_operation_id UUID;
    v_actor_id TEXT;
    v_declared_origin TEXT;
    v_reason TEXT;
BEGIN
    CALL audit.read_operation_context(
        v_operation_id,
        v_actor_id,
        v_declared_origin,
        v_reason
    );

    IF v_operation_id IS NULL THEN
        RAISE EXCEPTION
            'Une écriture sur olap.employees doit passer par audit.delete_employee.';
    END IF;

    IF v_actor_id IS NULL OR v_reason IS NULL THEN
        RAISE EXCEPTION 'Contexte de journalisation incomplet pour olap.employees.';
    END IF;

    IF TG_OP <> 'DELETE' THEN
        RAISE EXCEPTION
            'Seule la suppression d''un employé par une procédure est prise en charge.';
    END IF;

    INSERT INTO olap.logs (
        operation_id,
        logged_at,
        user_id,
        log_date,
        action,
        target_table,
        row_id,
        field_name,
        old_value,
        new_value,
        status,
        declared_origin,
        reason
    )
    VALUES (
        v_operation_id,
        CURRENT_TIMESTAMP,
        v_actor_id,
        CAST(
            CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Paris' AS DATE
        ),
        'DELETE',
        'employees',
        CAST(OLD.id AS TEXT),
        NULL,
        NULL,
        NULL,
        'APPLIED',
        v_declared_origin,
        v_reason
    );

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS products_capture_operation_change ON olap.products;
CREATE TRIGGER products_capture_operation_change
AFTER INSERT OR UPDATE OR DELETE ON olap.products
FOR EACH ROW
EXECUTE FUNCTION audit.capture_product_change();

DROP TRIGGER IF EXISTS sales_capture_operation_change ON olap.sales;
CREATE TRIGGER sales_capture_operation_change
AFTER INSERT OR UPDATE OR DELETE ON olap.sales
FOR EACH ROW
EXECUTE FUNCTION audit.capture_sale_change();

DROP TRIGGER IF EXISTS employees_capture_operation_change ON olap.employees;
CREATE TRIGGER employees_capture_operation_change
AFTER INSERT OR UPDATE OR DELETE ON olap.employees
FOR EACH ROW
EXECUTE FUNCTION audit.capture_employee_change();

-- Mise à jour d'un prix produit avec validation, transaction et journalisation.
-- La procédure ne fait ni COMMIT ni ROLLBACK : l'appelant valide ou annule.
CREATE OR REPLACE PROCEDURE audit.update_product_price(
    IN p_ean TEXT,
    IN p_new_price NUMERIC,
    IN p_actor_id TEXT,
    IN p_declared_origin TEXT,
    IN p_reason TEXT,
    OUT p_operation_id UUID,
    OUT p_status VARCHAR
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_ean TEXT := NULLIF(BTRIM(p_ean), '');
    v_actor_id TEXT := NULLIF(BTRIM(p_actor_id), '');
    v_reason TEXT := NULLIF(BTRIM(p_reason), '');
    v_declared_origin TEXT := COALESCE(
        NULLIF(BTRIM(p_declared_origin), ''),
        'UNKNOWN'
    );
    v_operation_id UUID := gen_random_uuid();
    v_rejection_code VARCHAR;
    v_rejection_message TEXT;
    v_current_price NUMERIC;
    v_sqlstate TEXT;
    v_error_message TEXT;
BEGIN
    p_operation_id := v_operation_id;
    p_status := NULL;

    IF v_actor_id IS NULL THEN
        v_rejection_code := 'ACTOR_MISSING';
        v_rejection_message := 'L''auteur de l''opération est obligatoire.';
    ELSIF NOT EXISTS (
        SELECT 1
        FROM olap.employees AS employees
        WHERE BTRIM(employees.id) = v_actor_id
    ) THEN
        v_rejection_code := 'ACTOR_UNKNOWN';
        v_rejection_message := 'L''auteur n''existe pas dans olap.employees.';
    ELSIF v_reason IS NULL THEN
        v_rejection_code := 'REASON_MISSING';
        v_rejection_message := 'Le motif de l''opération est obligatoire.';
    ELSIF v_ean IS NULL THEN
        v_rejection_code := 'PRODUCT_ID_MISSING';
        v_rejection_message := 'L''identifiant du produit est obligatoire.';
    ELSIF p_new_price IS NULL THEN
        v_rejection_code := 'PRICE_MISSING';
        v_rejection_message := 'Le nouveau prix est obligatoire.';
    ELSIF p_new_price = CAST('NaN' AS NUMERIC)
       OR p_new_price = CAST('Infinity' AS NUMERIC)
       OR p_new_price = CAST('-Infinity' AS NUMERIC) THEN
        v_rejection_code := 'PRICE_NOT_FINITE';
        v_rejection_message := 'Le prix doit être un nombre fini.';
    ELSIF p_new_price < 0 THEN
        v_rejection_code := 'PRICE_NEGATIVE';
        v_rejection_message := 'Le prix ne peut pas être négatif.';
    END IF;

    IF v_rejection_code IS NULL THEN
        SELECT products.price
        INTO v_current_price
        FROM olap.products AS products
        WHERE products.ean = v_ean
        FOR UPDATE;

        IF NOT FOUND THEN
            v_rejection_code := 'PRODUCT_NOT_FOUND';
            v_rejection_message :=
                'Le produit n''existe pas dans olap.products.';
        ELSIF v_current_price = p_new_price THEN
            v_rejection_code := 'PRICE_UNCHANGED';
            v_rejection_message :=
                'Le nouveau prix est identique au prix actuel.';
        END IF;
    END IF;

    IF v_rejection_code IS NOT NULL THEN
        CALL audit.log_rejection(
            v_operation_id,
            v_actor_id,
            'UPDATE',
            'products',
            v_ean,
            v_declared_origin,
            v_reason,
            v_rejection_code,
            v_rejection_message
        );

        p_status := 'REJECTED';
        RETURN;
    END IF;

    CALL audit.set_operation_context(
        v_operation_id,
        v_actor_id,
        v_declared_origin,
        v_reason
    );

    BEGIN
        UPDATE olap.products
        SET price = p_new_price
        WHERE ean = v_ean;
    EXCEPTION
        WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS
                v_sqlstate = RETURNED_SQLSTATE,
                v_error_message = MESSAGE_TEXT;

            CALL audit.clear_operation_context();
            CALL audit.log_rejection(
                v_operation_id,
                v_actor_id,
                'UPDATE',
                'products',
                v_ean,
                v_declared_origin,
                v_reason,
                'DATABASE_WRITE_FAILED',
                v_sqlstate || ': ' || v_error_message
            );

            p_status := 'REJECTED';
            RETURN;
    END;

    CALL audit.clear_operation_context();
    p_status := 'APPLIED';
END;
$$;

-- Insertion d'une vente avec validation, transaction et journalisation.
-- La procédure ne fait ni COMMIT ni ROLLBACK : l'appelant valide ou annule.
CREATE OR REPLACE PROCEDURE audit.insert_sale(
    IN p_id TEXT,
    IN p_customer_id TEXT,
    IN p_employee_id TEXT,
    IN p_ean TEXT,
    IN p_purchase_date DATE,
    IN p_ticket_number TEXT,
    IN p_actor_id TEXT,
    IN p_declared_origin TEXT,
    IN p_reason TEXT,
    OUT p_operation_id UUID,
    OUT p_status VARCHAR
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_id TEXT := NULLIF(BTRIM(p_id), '');
    v_customer_id TEXT := NULLIF(BTRIM(p_customer_id), '');
    v_employee_id TEXT := NULLIF(BTRIM(p_employee_id), '');
    v_ean TEXT := NULLIF(BTRIM(p_ean), '');
    v_ticket_number TEXT := NULLIF(BTRIM(p_ticket_number), '');
    v_actor_id TEXT := NULLIF(BTRIM(p_actor_id), '');
    v_reason TEXT := NULLIF(BTRIM(p_reason), '');
    v_declared_origin TEXT := COALESCE(
        NULLIF(BTRIM(p_declared_origin), ''),
        'UNKNOWN'
    );
    v_operation_id UUID := gen_random_uuid();
    v_rejection_code VARCHAR;
    v_rejection_message TEXT;
    v_sqlstate TEXT;
    v_error_message TEXT;
BEGIN
    p_operation_id := v_operation_id;
    p_status := NULL;

    IF v_actor_id IS NULL THEN
        v_rejection_code := 'ACTOR_MISSING';
        v_rejection_message := 'L''auteur de l''opération est obligatoire.';
    ELSIF NOT EXISTS (
        SELECT 1
        FROM olap.employees AS employees
        WHERE BTRIM(employees.id) = v_actor_id
    ) THEN
        v_rejection_code := 'ACTOR_UNKNOWN';
        v_rejection_message := 'L''auteur n''existe pas dans olap.employees.';
    ELSIF v_reason IS NULL THEN
        v_rejection_code := 'REASON_MISSING';
        v_rejection_message := 'Le motif de l''opération est obligatoire.';
    ELSIF v_id IS NULL OR LENGTH(v_id) > 35 THEN
        v_rejection_code := 'SALE_ID_INVALID';
        v_rejection_message :=
            'L''identifiant de vente doit contenir de 1 à 35 caractères.';
    ELSIF EXISTS (
        SELECT 1
        FROM olap.sales AS sales
        WHERE sales.id = v_id
    ) THEN
        v_rejection_code := 'SALE_ID_ALREADY_EXISTS';
        v_rejection_message := 'Une vente porte déjà cet identifiant.';
    ELSIF v_customer_id IS NULL THEN
        v_rejection_code := 'CUSTOMER_ID_MISSING';
        v_rejection_message := 'L''identifiant du client est obligatoire.';
    ELSIF NOT EXISTS (
        SELECT 1
        FROM olap.customers AS customers
        WHERE BTRIM(customers.id) = v_customer_id
    ) THEN
        v_rejection_code := 'CUSTOMER_NOT_FOUND';
        v_rejection_message := 'Le client n''existe pas dans olap.customers.';
    ELSIF v_employee_id IS NULL THEN
        v_rejection_code := 'EMPLOYEE_ID_MISSING';
        v_rejection_message := 'L''identifiant de l''employé est obligatoire.';
    ELSIF NOT EXISTS (
        SELECT 1
        FROM olap.employees AS employees
        WHERE BTRIM(employees.id) = v_employee_id
    ) THEN
        v_rejection_code := 'EMPLOYEE_NOT_FOUND';
        v_rejection_message :=
            'L''employé n''existe pas dans olap.employees.';
    ELSIF v_ean IS NULL THEN
        v_rejection_code := 'PRODUCT_ID_MISSING';
        v_rejection_message := 'L''identifiant du produit est obligatoire.';
    ELSIF NOT EXISTS (
        SELECT 1
        FROM olap.products AS products
        WHERE products.ean = v_ean
    ) THEN
        v_rejection_code := 'PRODUCT_NOT_FOUND';
        v_rejection_message := 'Le produit n''existe pas dans olap.products.';
    ELSIF p_purchase_date IS NULL THEN
        v_rejection_code := 'PURCHASE_DATE_MISSING';
        v_rejection_message := 'La date d''achat est obligatoire.';
    ELSIF p_purchase_date = CAST('infinity' AS DATE)
       OR p_purchase_date = CAST('-infinity' AS DATE) THEN
        v_rejection_code := 'PURCHASE_DATE_INVALID';
        v_rejection_message := 'La date d''achat doit être une date finie.';
    ELSIF v_ticket_number IS NULL THEN
        v_rejection_code := 'TICKET_NUMBER_MISSING';
        v_rejection_message := 'Le numéro de ticket est obligatoire.';
    END IF;

    IF v_rejection_code IS NOT NULL THEN
        CALL audit.log_rejection(
            v_operation_id,
            v_actor_id,
            'INSERT',
            'sales',
            v_id,
            v_declared_origin,
            v_reason,
            v_rejection_code,
            v_rejection_message
        );

        p_status := 'REJECTED';
        RETURN;
    END IF;

    CALL audit.set_operation_context(
        v_operation_id,
        v_actor_id,
        v_declared_origin,
        v_reason
    );

    BEGIN
        INSERT INTO olap.sales (
            id,
            customer_id,
            employee_id,
            ean,
            purchase_date,
            ticket_number
        )
        VALUES (
            v_id,
            CAST(v_customer_id AS CHAR(17)),
            CAST(v_employee_id AS CHAR(32)),
            v_ean,
            p_purchase_date,
            v_ticket_number
        );
    EXCEPTION
        WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS
                v_sqlstate = RETURNED_SQLSTATE,
                v_error_message = MESSAGE_TEXT;

            CALL audit.clear_operation_context();

            IF v_sqlstate = '23505' THEN
                v_rejection_code := 'SALE_ID_ALREADY_EXISTS';
                v_rejection_message :=
                    'Une vente porte déjà cet identifiant.';
            ELSE
                v_rejection_code := 'DATABASE_WRITE_FAILED';
                v_rejection_message :=
                    v_sqlstate || ': ' || v_error_message;
            END IF;

            CALL audit.log_rejection(
                v_operation_id,
                v_actor_id,
                'INSERT',
                'sales',
                v_id,
                v_declared_origin,
                v_reason,
                v_rejection_code,
                v_rejection_message
            );

            p_status := 'REJECTED';
            RETURN;
    END;

    CALL audit.clear_operation_context();
    p_status := 'APPLIED';
END;
$$;

-- Suppression d'un employé avec validation de l'identifiant et journalisation.
-- Les deux identifiants invalides observés dans les logs historiques servent
-- de cas de démonstration du rejet.
CREATE OR REPLACE PROCEDURE audit.delete_employee(
    IN p_employee_id TEXT,
    IN p_actor_id TEXT,
    IN p_declared_origin TEXT,
    IN p_reason TEXT,
    OUT p_operation_id UUID,
    OUT p_status VARCHAR
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_employee_id TEXT := NULLIF(BTRIM(p_employee_id), '');
    v_actor_id TEXT := NULLIF(BTRIM(p_actor_id), '');
    v_reason TEXT := NULLIF(BTRIM(p_reason), '');
    v_declared_origin TEXT := COALESCE(
        NULLIF(BTRIM(p_declared_origin), ''),
        'UNKNOWN'
    );
    v_operation_id UUID := gen_random_uuid();
    v_rejection_code VARCHAR;
    v_rejection_message TEXT;
    v_sqlstate TEXT;
    v_error_message TEXT;
    v_employee_id_caracteres_invalides TEXT;
BEGIN
    p_operation_id := v_operation_id;
    p_status := NULL;

    -- TRANSLATE retire les caractères hexadécimaux autorisés ; s'il reste
    -- un caractère, l'identifiant contient un caractère invalide.
    v_employee_id_caracteres_invalides := TRANSLATE(
        v_employee_id,
        '0123456789abcdef',
        ''
    );

    IF v_actor_id IS NULL THEN
        v_rejection_code := 'ACTOR_MISSING';
        v_rejection_message := 'L''auteur de l''opération est obligatoire.';
    ELSIF NOT EXISTS (
        SELECT 1
        FROM olap.employees AS employees
        WHERE BTRIM(employees.id) = v_actor_id
    ) THEN
        v_rejection_code := 'ACTOR_UNKNOWN';
        v_rejection_message := 'L''auteur n''existe pas dans olap.employees.';
    ELSIF v_reason IS NULL THEN
        v_rejection_code := 'REASON_MISSING';
        v_rejection_message := 'Le motif de l''opération est obligatoire.';
    ELSIF v_employee_id IS NULL THEN
        v_rejection_code := 'EMPLOYEE_ID_MISSING';
        v_rejection_message := 'L''identifiant de l''employé est obligatoire.';
    ELSIF LENGTH(v_employee_id) <> 32
       OR v_employee_id_caracteres_invalides <> '' THEN
        v_rejection_code := 'EMPLOYEE_ID_INVALID';
        v_rejection_message :=
            'L''identifiant de l''employé doit contenir 32 caractères hexadécimaux.';
    ELSIF NOT EXISTS (
        SELECT 1
        FROM olap.employees AS employees
        WHERE BTRIM(employees.id) = v_employee_id
    ) THEN
        v_rejection_code := 'EMPLOYEE_NOT_FOUND';
        v_rejection_message :=
            'L''employé n''existe pas dans olap.employees.';
    END IF;

    IF v_rejection_code IS NOT NULL THEN
        CALL audit.log_rejection(
            v_operation_id,
            v_actor_id,
            'DELETE',
            'employees',
            v_employee_id,
            v_declared_origin,
            v_reason,
            v_rejection_code,
            v_rejection_message
        );

        p_status := 'REJECTED';
        RETURN;
    END IF;

    CALL audit.set_operation_context(
        v_operation_id,
        v_actor_id,
        v_declared_origin,
        v_reason
    );

    BEGIN
        DELETE FROM olap.employees
        WHERE id = CAST(v_employee_id AS CHAR(32));

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Employé absent au moment de la suppression.';
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS
                v_sqlstate = RETURNED_SQLSTATE,
                v_error_message = MESSAGE_TEXT;

            CALL audit.clear_operation_context();

            IF v_sqlstate = '23503' THEN
                v_rejection_code := 'EMPLOYEE_REFERENCED';
                v_rejection_message :=
                    'L''employé est référencé par des ventes et ne peut pas être supprimé.';
            ELSE
                v_rejection_code := 'DATABASE_WRITE_FAILED';
                v_rejection_message :=
                    v_sqlstate || ': ' || v_error_message;
            END IF;

            CALL audit.log_rejection(
                v_operation_id,
                v_actor_id,
                'DELETE',
                'employees',
                v_employee_id,
                v_declared_origin,
                v_reason,
                v_rejection_code,
                v_rejection_message
            );

            p_status := 'REJECTED';
            RETURN;
    END;

    CALL audit.clear_operation_context();
    p_status := 'APPLIED';
END;
$$;

-- Vue unique des points à qualifier, historiques et correctifs.
-- Les lignes historiques sont celles qui gardent status = 'OBSERVED'.
-- La vue ne modifie aucune donnée. La forte variation d'un prix reste une
-- suggestion métier non implémentée ici.
DROP VIEW IF EXISTS audit.alerts;

CREATE VIEW audit.alerts AS
WITH price_logs AS (
    SELECT
        logs.id AS log_id,
        logs.log_date,
        logs.row_id AS product_ean,
        CAST(logs.new_value AS NUMERIC) AS logged_price
    FROM olap.logs AS logs
    WHERE logs.status = 'OBSERVED'
      AND logs.target_table = 'products'
      AND logs.field_name = 'price'
),
latest_price_dates AS (
    SELECT
        price_logs.product_ean,
        MAX(price_logs.log_date) AS latest_log_date
    FROM price_logs
    GROUP BY price_logs.product_ean
),
latest_price_log_ids AS (
    SELECT
        price_logs.product_ean,
        MAX(price_logs.log_id) AS latest_log_id
    FROM price_logs
    JOIN latest_price_dates AS dates
        ON dates.product_ean = price_logs.product_ean
       AND dates.latest_log_date = price_logs.log_date
    GROUP BY price_logs.product_ean
),
latest_price_logs AS (
    SELECT
        price_logs.log_id,
        price_logs.log_date,
        price_logs.product_ean,
        price_logs.logged_price
    FROM latest_price_log_ids AS latest_ids
    JOIN price_logs
        ON price_logs.log_id = latest_ids.latest_log_id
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
