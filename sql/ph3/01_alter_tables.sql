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

