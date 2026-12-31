-- PH3 : insertion d'une vente avec validation et journalisation.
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
