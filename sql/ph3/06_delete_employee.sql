-- PH3 : suppression d'un employé avec validation de l'identifiant et journalisation.
-- La procédure ne fait ni COMMIT ni ROLLBACK : l'appelant valide ou annule.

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
