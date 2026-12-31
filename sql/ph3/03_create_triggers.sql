-- PH3 : contexte de journalisation, triggers et capture des changements.
-- Les triggers écrivent uniquement dans olap.logs.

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
