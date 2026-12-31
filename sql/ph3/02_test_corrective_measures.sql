-- Tests des mesures correctives du prototype local PostgreSQL.
--
-- Le script regroupe ses essais dans une sous-transaction, puis l'annule.
-- La dernière partie vérifie que le prix, les ventes et les logs ont retrouvé
-- leur état initial.

DO $tests$
DECLARE
    v_baseline_ean TEXT;
    v_baseline_price NUMERIC;
    v_baseline_sales BIGINT;
    v_baseline_employees BIGINT;
    v_baseline_logs BIGINT;
    v_old_price NUMERIC;
    v_new_price NUMERIC;
    v_actor TEXT;
    v_customer TEXT;
    v_employee TEXT;
    v_sale_id TEXT;
    v_second_sale_id TEXT;
    v_fk_sale_id TEXT;
    v_fail_sale_id TEXT;
    v_unknown_actor TEXT;
    v_invalid_employee_id TEXT;
    v_purchase_date DATE;
    v_operation_id UUID;
    v_status VARCHAR;
    v_blocked BOOLEAN;
BEGIN
    SELECT products.ean, products.price
    INTO v_baseline_ean, v_baseline_price
    FROM olap.products AS products
    ORDER BY products.ean
    LIMIT 1;

    SELECT COUNT(*) INTO v_baseline_sales FROM olap.sales;
    SELECT COUNT(*) INTO v_baseline_employees FROM olap.employees;
    SELECT COUNT(*) INTO v_baseline_logs FROM olap.logs;

    -- Les quatre anomalies historiques observables.
    IF (
        SELECT COUNT(*)
        FROM audit.alerts AS alerts
        WHERE alerts.alert_type = 'PRICE_DIVERGENCE'
          AND alerts.source = 'historical_logs'
    ) <> 136 THEN
        RAISE EXCEPTION 'Audit historique : 136 prix divergents attendus.';
    END IF;

    IF (
        SELECT COUNT(*)
        FROM audit.alerts AS alerts
        WHERE alerts.alert_type = 'LATE_INTEGRATION'
          AND alerts.source = 'historical_logs'
    ) <> 1379 THEN
        RAISE EXCEPTION 'Audit historique : 1 379 intégrations tardives attendues.';
    END IF;

    IF (
        SELECT COUNT(*)
        FROM audit.alerts AS alerts
        WHERE alerts.alert_type = 'INVALID_IDENTIFIER'
          AND alerts.source = 'historical_logs'
    ) <> 2 THEN
        RAISE EXCEPTION 'Audit historique : 2 identifiants invalides attendus.';
    END IF;

    IF (
        SELECT COUNT(*)
        FROM audit.alerts AS alerts
        WHERE alerts.alert_type = 'UNKNOWN_AUTHOR'
          AND alerts.source = 'historical_logs'
    ) <> 1 THEN
        RAISE EXCEPTION 'Audit historique : 1 auteur inconnu attendu.';
    END IF;

    SELECT logs.user_id
    INTO v_unknown_actor
    FROM olap.logs AS logs
    LEFT JOIN olap.employees AS employees
        ON employees.id = logs.user_id
    WHERE logs.status = 'OBSERVED'
      AND employees.id IS NULL
    ORDER BY logs.id
    LIMIT 1;

    IF v_unknown_actor IS NULL THEN
        RAISE EXCEPTION 'Test auteur inconnu : aucun auteur historique trouvé.';
    END IF;

    SELECT logs.row_id
    INTO v_invalid_employee_id
    FROM olap.logs AS logs
    WHERE logs.status = 'OBSERVED'
      AND logs.action = 'DELETE'
      AND logs.target_table = 'employees'
      AND (
          LENGTH(logs.row_id) <> 32
          OR TRANSLATE(logs.row_id, '0123456789abcdef', '') <> ''
      )
    ORDER BY logs.id
    LIMIT 1;

    IF v_invalid_employee_id IS NULL THEN
        RAISE EXCEPTION 'Test suppression invalide : aucun identifiant historique trouvé.';
    END IF;

    SELECT BTRIM(employees.id)
    INTO v_actor
    FROM olap.employees AS employees
    ORDER BY employees.id
    LIMIT 1;

    SELECT BTRIM(customers.id)
    INTO v_customer
    FROM olap.customers AS customers
    ORDER BY customers.id
    LIMIT 1;

    v_employee := v_actor;
    v_old_price := v_baseline_price;
    v_new_price := v_old_price + 1.00;
    v_sale_id := 'TEST-' || LPAD('1', 30, '0');
    v_second_sale_id := 'TEST-' || LPAD('2', 30, '0');
    v_fk_sale_id := 'TEST-' || LPAD('9', 30, '0');
    v_fail_sale_id := 'TEST-FAIL-' || LPAD('3', 25, '0');
    v_purchase_date := CAST(
        CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Paris' AS DATE
    ) - 1;

    -- Sous-transaction contenant tous les essais, annulée en fin de bloc.
    BEGIN
        EXECUTE $create_function$
            CREATE OR REPLACE FUNCTION audit.test_fail_sale_write()
            RETURNS TRIGGER
            LANGUAGE plpgsql
            AS $function_body$
            BEGIN
                IF NEW.id LIKE 'TEST-FAIL-%' THEN
                    RAISE EXCEPTION 'Échec d''écriture simulé par le test.';
                END IF;
                RETURN NEW;
            END;
            $function_body$;
        $create_function$;

        EXECUTE $create_trigger$
            CREATE TRIGGER sales_test_fail_write
            BEFORE INSERT ON olap.sales
            FOR EACH ROW
            EXECUTE FUNCTION audit.test_fail_sale_write();
        $create_trigger$;

        -- 1. Mise à jour valide : prix modifié et valeurs ancienne et nouvelle journalisées.
        CALL audit.update_product_price(
            v_baseline_ean,
            v_new_price,
            v_actor,
            'PROCEDURE_TEST',
            'Test corrective measures: valid price update',
            v_operation_id,
            v_status
        );

        IF v_status <> 'APPLIED' THEN
            RAISE EXCEPTION 'Test prix valide : statut attendu APPLIED, obtenu %.', v_status;
        END IF;

        IF (
            SELECT products.price
            FROM olap.products AS products
            WHERE products.ean = v_baseline_ean
        ) <> v_new_price THEN
            RAISE EXCEPTION 'Test prix valide : le prix n''a pas été mis à jour.';
        END IF;

        IF (
            SELECT COUNT(*)
            FROM olap.logs AS logs
            WHERE logs.operation_id = v_operation_id
              AND logs.status = 'APPLIED'
              AND logs.target_table = 'products'
              AND logs.row_id = v_baseline_ean
              AND logs.action = 'UPDATE'
              AND logs.field_name = 'price'
              AND CAST(logs.old_value AS NUMERIC) = v_old_price
              AND CAST(logs.new_value AS NUMERIC) = v_new_price
              AND logs.user_id = v_actor
              AND logs.declared_origin = 'PROCEDURE_TEST'
              AND logs.reason = 'Test corrective measures: valid price update'
              AND logs.logged_at IS NOT NULL
        ) <> 1 THEN
            RAISE EXCEPTION 'Test prix valide : la ligne APPLIED du prix est incorrecte.';
        END IF;

        -- 2. Prix négatif : rejet journalisé, aucune modification métier.
        CALL audit.update_product_price(
            v_baseline_ean,
            -1.00,
            v_actor,
            'PROCEDURE_TEST',
            'Test corrective measures: negative price',
            v_operation_id,
            v_status
        );

        IF v_status <> 'REJECTED' THEN
            RAISE EXCEPTION 'Test prix négatif : statut attendu REJECTED.';
        END IF;

        IF (
            SELECT COUNT(*)
            FROM olap.logs AS logs
            WHERE logs.operation_id = v_operation_id
              AND logs.status = 'REJECTED'
              AND logs.target_table = 'products'
              AND logs.row_id = v_baseline_ean
              AND logs.rejection_code = 'PRICE_NEGATIVE'
              AND logs.field_name IS NULL
              AND logs.old_value IS NULL
              AND logs.new_value IS NULL
        ) <> 1 THEN
            RAISE EXCEPTION 'Test prix négatif : la ligne REJECTED est incorrecte.';
        END IF;

        IF EXISTS (
            SELECT 1
            FROM olap.logs AS logs
            WHERE logs.operation_id = v_operation_id
              AND logs.status = 'APPLIED'
        ) THEN
            RAISE EXCEPTION 'Test prix négatif : une ligne APPLIED existe pour le rejet.';
        END IF;

        IF (
            SELECT products.price
            FROM olap.products AS products
            WHERE products.ean = v_baseline_ean
        ) <> v_new_price THEN
            RAISE EXCEPTION 'Test prix négatif : le prix a été modifié.';
        END IF;

        IF NOT EXISTS (
            SELECT 1
            FROM audit.alerts AS alerts
            WHERE alerts.alert_type = 'REJECTED_OPERATION'
              AND alerts.source = 'new_operations'
              AND alerts.operation_id = v_operation_id
              AND alerts.target_id = v_baseline_ean
        ) THEN
            RAISE EXCEPTION 'Test prix négatif : le rejet est absent de la vue des alertes.';
        END IF;

        -- 3. Auteur inconnu : rejet journalisé avec l'auteur fourni.
        CALL audit.update_product_price(
            v_baseline_ean,
            v_old_price,
            v_unknown_actor,
            'PROCEDURE_TEST',
            'Test corrective measures: unknown author',
            v_operation_id,
            v_status
        );

        IF v_status <> 'REJECTED' OR (
            SELECT COUNT(*)
            FROM olap.logs AS logs
            WHERE logs.operation_id = v_operation_id
              AND logs.status = 'REJECTED'
              AND logs.rejection_code = 'ACTOR_UNKNOWN'
              AND logs.user_id = v_unknown_actor
        ) <> 1 THEN
            RAISE EXCEPTION 'Test auteur inconnu : rejet ACTOR_UNKNOWN attendu.';
        END IF;

        -- 4. Motif absent : rejet journalisé avec un motif nul.
        CALL audit.update_product_price(
            v_baseline_ean,
            v_old_price,
            v_actor,
            'PROCEDURE_TEST',
            '   ',
            v_operation_id,
            v_status
        );

        IF v_status <> 'REJECTED' OR (
            SELECT COUNT(*)
            FROM olap.logs AS logs
            WHERE logs.operation_id = v_operation_id
              AND logs.status = 'REJECTED'
              AND logs.rejection_code = 'REASON_MISSING'
              AND logs.reason IS NULL
        ) <> 1 THEN
            RAISE EXCEPTION 'Test motif absent : rejet REASON_MISSING attendu.';
        END IF;

        -- 4b. Identifiant invalide de l'échantillon : suppression refusée et tracée.
        CALL audit.delete_employee(
            v_invalid_employee_id,
            v_actor,
            'PROCEDURE_TEST',
            'Test corrective measures: invalid employee identifier',
            v_operation_id,
            v_status
        );

        IF v_status <> 'REJECTED' OR (
            SELECT COUNT(*)
            FROM olap.logs AS logs
            WHERE logs.operation_id = v_operation_id
              AND logs.status = 'REJECTED'
              AND logs.action = 'DELETE'
              AND logs.target_table = 'employees'
              AND logs.row_id = v_invalid_employee_id
              AND logs.rejection_code = 'EMPLOYEE_ID_INVALID'
        ) <> 1 THEN
            RAISE EXCEPTION 'Test suppression invalide : rejet EMPLOYEE_ID_INVALID attendu.';
        END IF;

        IF NOT EXISTS (
            SELECT 1
            FROM audit.alerts AS alerts
            WHERE alerts.alert_type = 'REJECTED_OPERATION'
              AND alerts.source = 'new_operations'
              AND alerts.operation_id = v_operation_id
              AND alerts.target_id = v_invalid_employee_id
        ) THEN
            RAISE EXCEPTION 'Test suppression invalide : le rejet est absent des alertes.';
        END IF;

        IF (SELECT COUNT(*) FROM olap.employees) <> v_baseline_employees THEN
            RAISE EXCEPTION 'Test suppression invalide : le nombre d''employés a changé.';
        END IF;

        -- 5. Écriture directe valide sur les produits : bloquée par le trigger.
        v_blocked := FALSE;
        BEGIN
            UPDATE olap.products
            SET price = v_old_price
            WHERE ean = v_baseline_ean;
        EXCEPTION
            WHEN OTHERS THEN
                v_blocked := TRUE;
        END;

        IF NOT v_blocked THEN
            RAISE EXCEPTION 'Test trigger : une écriture directe aurait dû être bloquée.';
        END IF;

        -- 6. Contraintes CHECK : prix négatif et non fini refusés.
        v_blocked := FALSE;
        EXECUTE 'ALTER TABLE olap.products DISABLE TRIGGER products_capture_operation_change';
        BEGIN
            UPDATE olap.products
            SET price = -1.00
            WHERE ean = v_baseline_ean;
        EXCEPTION
            WHEN check_violation THEN
                v_blocked := TRUE;
        END;
        EXECUTE 'ALTER TABLE olap.products ENABLE TRIGGER products_capture_operation_change';

        IF NOT v_blocked THEN
            RAISE EXCEPTION 'Test contrainte : le prix négatif aurait dû être refusé.';
        END IF;

        v_blocked := FALSE;
        EXECUTE 'ALTER TABLE olap.products DISABLE TRIGGER products_capture_operation_change';
        BEGIN
            UPDATE olap.products
            SET price = CAST('NaN' AS NUMERIC)
            WHERE ean = v_baseline_ean;
        EXCEPTION
            WHEN check_violation THEN
                v_blocked := TRUE;
        END;
        EXECUTE 'ALTER TABLE olap.products ENABLE TRIGGER products_capture_operation_change';

        IF NOT v_blocked THEN
            RAISE EXCEPTION 'Test contrainte : le prix non fini aurait dû être refusé.';
        END IF;

        -- 7. Clé étrangère : une vente avec un client inconnu est refusée.
        v_blocked := FALSE;
        EXECUTE 'ALTER TABLE olap.sales DISABLE TRIGGER sales_capture_operation_change';
        BEGIN
            INSERT INTO olap.sales (
                id, customer_id, employee_id, ean, purchase_date, ticket_number
            )
            VALUES (
                v_fk_sale_id,
                CAST('00000000000000000' AS CHAR(17)),
                CAST(v_employee AS CHAR(32)),
                v_baseline_ean,
                CURRENT_DATE,
                'TEST-FK'
            );
        EXCEPTION
            WHEN foreign_key_violation THEN
                v_blocked := TRUE;
        END;
        EXECUTE 'ALTER TABLE olap.sales ENABLE TRIGGER sales_capture_operation_change';

        IF NOT v_blocked THEN
            RAISE EXCEPTION 'Test clé étrangère : le client inconnu aurait dû être refusé.';
        END IF;

        -- 8. Insertion valide d'une vente intégrée le lendemain de l'achat.
        CALL audit.insert_sale(
            v_sale_id,
            v_customer,
            v_employee,
            v_baseline_ean,
            v_purchase_date,
            'TEST-TICKET',
            v_actor,
            'INTEGRATION_TEST',
            'Test corrective measures: valid sale insert',
            v_operation_id,
            v_status
        );

        IF v_status <> 'APPLIED' THEN
            RAISE EXCEPTION 'Test vente valide : statut attendu APPLIED.';
        END IF;

        IF NOT EXISTS (
            SELECT 1
            FROM olap.sales AS sales
            WHERE sales.id = v_sale_id
              AND BTRIM(sales.customer_id) = v_customer
              AND BTRIM(sales.employee_id) = v_employee
              AND sales.ean = v_baseline_ean
              AND sales.purchase_date = v_purchase_date
              AND sales.ticket_number = 'TEST-TICKET'
        ) THEN
            RAISE EXCEPTION 'Test vente valide : la vente ou ses champs diffèrent.';
        END IF;

        -- Les cinq lignes APPLIED doivent correspondre exactement aux cinq
        -- champs attendus, sans ligne manquante ni ligne supplémentaire.
        IF (
            WITH actual_logs AS (
                SELECT logs.field_name, logs.new_value
                FROM olap.logs AS logs
                WHERE logs.operation_id = v_operation_id
                  AND logs.status = 'APPLIED'
                  AND logs.target_table = 'sales'
                  AND logs.row_id = v_sale_id
                  AND logs.action = 'INSERT'
                  AND logs.user_id = v_actor
                  AND logs.declared_origin = 'INTEGRATION_TEST'
                  AND logs.reason = 'Test corrective measures: valid sale insert'
                  AND logs.old_value IS NULL
            ),
            expected_logs AS (
                SELECT expected.field_name, expected.new_value
                FROM (
                    VALUES
                        ('customer_id', v_customer),
                        ('employee_id', v_employee),
                        ('ean', v_baseline_ean),
                        ('purchase_date', TO_CHAR(v_purchase_date, 'YYYY-MM-DD')),
                        ('ticket_number', 'TEST-TICKET')
                ) AS expected(field_name, new_value)
            )
            SELECT
                (SELECT COUNT(*) FROM actual_logs) <> 5
                OR EXISTS (
                    SELECT field_name, new_value
                    FROM actual_logs
                    EXCEPT ALL
                    SELECT field_name, new_value
                    FROM expected_logs
                )
                OR EXISTS (
                    SELECT field_name, new_value
                    FROM expected_logs
                    EXCEPT ALL
                    SELECT field_name, new_value
                    FROM actual_logs
                )
        ) THEN
            RAISE EXCEPTION 'Test vente valide : les cinq lignes APPLIED sont incorrectes.';
        END IF;

        IF NOT EXISTS (
            SELECT 1
            FROM audit.alerts AS alerts
            WHERE alerts.alert_type = 'LATE_INTEGRATION'
              AND alerts.source = 'new_operations'
              AND alerts.operation_id = v_operation_id
              AND alerts.target_id = v_sale_id
              AND alerts.detail LIKE '%1 jour(s)%'
        ) THEN
            RAISE EXCEPTION 'Test vente valide : intégration tardive non détectée.';
        END IF;

        -- 9. Même vente une seconde fois : rejet pour identifiant déjà présent.
        CALL audit.insert_sale(
            v_sale_id,
            v_customer,
            v_employee,
            v_baseline_ean,
            v_purchase_date,
            'TEST-TICKET',
            v_actor,
            'INTEGRATION_TEST',
            'Test corrective measures: duplicate sale',
            v_operation_id,
            v_status
        );

        IF v_status <> 'REJECTED' OR (
            SELECT COUNT(*)
            FROM olap.logs AS logs
            WHERE logs.operation_id = v_operation_id
              AND logs.status = 'REJECTED'
              AND logs.rejection_code = 'SALE_ID_ALREADY_EXISTS'
              AND logs.target_table = 'sales'
              AND logs.row_id = v_sale_id
        ) <> 1 THEN
            RAISE EXCEPTION 'Test vente en double : rejet SALE_ID_ALREADY_EXISTS attendu.';
        END IF;

        -- 10. Client inconnu via la procédure : rejet journalisé, aucune vente.
        CALL audit.insert_sale(
            v_second_sale_id,
            '00000000000000000',
            v_employee,
            v_baseline_ean,
            CURRENT_DATE,
            'TEST-TICKET',
            v_actor,
            'INTEGRATION_TEST',
            'Test corrective measures: unknown customer',
            v_operation_id,
            v_status
        );

        IF v_status <> 'REJECTED' OR (
            SELECT COUNT(*)
            FROM olap.logs AS logs
            WHERE logs.operation_id = v_operation_id
              AND logs.status = 'REJECTED'
              AND logs.rejection_code = 'CUSTOMER_NOT_FOUND'
              AND logs.target_table = 'sales'
              AND logs.row_id = v_second_sale_id
        ) <> 1 THEN
            RAISE EXCEPTION 'Test client inconnu : rejet CUSTOMER_NOT_FOUND attendu.';
        END IF;

        IF EXISTS (
            SELECT 1
            FROM olap.sales AS sales
            WHERE sales.id = v_second_sale_id
        ) THEN
            RAISE EXCEPTION 'Test client inconnu : une vente a été créée.';
        END IF;

        -- 11. Échec pendant l'écriture : la vente est annulée, le rejet est journalisé.
        CALL audit.insert_sale(
            v_fail_sale_id,
            v_customer,
            v_employee,
            v_baseline_ean,
            v_purchase_date,
            'TEST-TICKET',
            v_actor,
            'INTEGRATION_TEST',
            'Test corrective measures: write failure',
            v_operation_id,
            v_status
        );

        IF v_status <> 'REJECTED' OR (
            SELECT COUNT(*)
            FROM olap.logs AS logs
            WHERE logs.operation_id = v_operation_id
              AND logs.status = 'REJECTED'
              AND logs.rejection_code = 'DATABASE_WRITE_FAILED'
              AND logs.target_table = 'sales'
              AND logs.row_id = v_fail_sale_id
        ) <> 1 THEN
            RAISE EXCEPTION 'Test échec d''écriture : rejet DATABASE_WRITE_FAILED attendu.';
        END IF;

        IF EXISTS (
            SELECT 1
            FROM olap.sales AS sales
            WHERE sales.id = v_fail_sale_id
        ) OR EXISTS (
            SELECT 1
            FROM olap.logs AS logs
            WHERE logs.operation_id = v_operation_id
              AND logs.status = 'APPLIED'
        ) THEN
            RAISE EXCEPTION 'Test échec d''écriture : la vente ou des lignes APPLIED subsistent.';
        END IF;

        IF NOT EXISTS (
            SELECT 1
            FROM audit.alerts AS alerts
            WHERE alerts.alert_type = 'REJECTED_OPERATION'
              AND alerts.source = 'new_operations'
              AND alerts.operation_id = v_operation_id
              AND alerts.target_id = v_fail_sale_id
        ) THEN
            RAISE EXCEPTION 'Test échec d''écriture : le rejet est absent de la vue des alertes.';
        END IF;

        -- Annule volontairement tous les essais de la sous-transaction.
        RAISE EXCEPTION 'ROLLBACK_TESTS_CORRECTIFS';
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLERRM <> 'ROLLBACK_TESTS_CORRECTIFS' THEN
                RAISE;
            END IF;
    END;

    -- Après l'annulation, aucune donnée ni aucune ligne de log de test ne subsiste.
    IF (
        SELECT products.price
        FROM olap.products AS products
        WHERE products.ean = v_baseline_ean
    ) <> v_baseline_price THEN
        RAISE EXCEPTION 'Rollback : le prix initial n''est pas restauré.';
    END IF;

    IF (SELECT COUNT(*) FROM olap.sales) <> v_baseline_sales THEN
        RAISE EXCEPTION 'Rollback : le volume des ventes a changé.';
    END IF;

    IF (SELECT COUNT(*) FROM olap.employees) <> v_baseline_employees THEN
        RAISE EXCEPTION 'Rollback : le nombre d''employés a changé.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM olap.sales AS sales
        WHERE sales.id LIKE 'TEST-%'
    ) THEN
        RAISE EXCEPTION 'Rollback : une vente de test subsiste.';
    END IF;

    IF (SELECT COUNT(*) FROM olap.logs) <> v_baseline_logs THEN
        RAISE EXCEPTION 'Rollback : le volume des logs a changé.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM olap.logs AS logs
        WHERE logs.declared_origin IN ('PROCEDURE_TEST', 'INTEGRATION_TEST')
    ) THEN
        RAISE EXCEPTION 'Rollback : une ligne de log de test subsiste.';
    END IF;

    IF to_regprocedure('audit.test_fail_sale_write()') IS NOT NULL THEN
        RAISE EXCEPTION 'Rollback : le trigger de test subsiste.';
    END IF;

    RAISE NOTICE 'Tests des mesures correctives : OK';
END;
$tests$;
