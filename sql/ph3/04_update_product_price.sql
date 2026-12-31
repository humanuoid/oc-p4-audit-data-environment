-- PH3 : mise à jour d'un prix produit avec validation et journalisation.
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
