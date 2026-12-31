-- PH2 : chargement des logs historiques dans olap.logs.
--
-- Le script suppose que olap.logs existe avec ses colonnes historiques et
-- qu'elle est vide. Il est exécuté sur l'état PH1 avant les mesures
-- correctives de la PH3. Le schéma raw n'est pas modifié.

BEGIN;

-- Logs : une ligne par champ modifié, à partir de raw.logs.
-- La date du log est convertie depuis le numéro de série Excel. Pour les
-- champs purchase_date et registration_date, new_value est aussi converti en
-- date lisible au format AAAA-MM-JJ. Les autres new_value restent en texte.
-- field_name et new_value restent NULL pour les suppressions. L'identifiant id
-- est généré. Les noms de tables et de colonnes sont alignés sur le modèle
-- olap. hash_mdp reste inchangé : cette colonne n'existe pas dans
-- olap.employees, les données nominatives restant dans raw.employe.
WITH mapped_logs AS (
    SELECT
        "id_user" AS user_id,
        DATE '1899-12-30' + CAST("date" AS INTEGER) AS log_date,
        "action" AS action,
        CASE "table_insert"
            WHEN 'Ventes' THEN 'sales'
            WHEN 'Produits' THEN 'products'
            WHEN 'Client' THEN 'customers'
            WHEN 'Employé' THEN 'employees'
        END AS target_table,
        "id_ligne" AS row_id,
        CASE "champs"
            WHEN 'CUSTUMER_ID' THEN 'customer_id'
            WHEN 'id_employe' THEN 'employee_id'
            WHEN 'EAN' THEN 'ean'
            WHEN 'Date' THEN 'purchase_date'
            WHEN 'ID ticket' THEN 'ticket_number'
            WHEN 'prix' THEN 'price'
            WHEN 'date_inscription' THEN 'registration_date'
            ELSE "champs"
        END AS field_name,
        "detail" AS new_value
    FROM raw.logs
),
translated_logs AS (
    SELECT
        user_id,
        log_date,
        action,
        target_table,
        row_id,
        field_name,
        CASE
            WHEN field_name IN ('purchase_date', 'registration_date')
            THEN TO_CHAR(
                DATE '1899-12-30' + CAST(new_value AS INTEGER),
                'YYYY-MM-DD'
            )
            ELSE new_value
        END AS new_value
    FROM mapped_logs
)
INSERT INTO olap.logs (
    user_id,
    log_date,
    action,
    target_table,
    row_id,
    field_name,
    new_value
)
SELECT
    user_id,
    log_date,
    action,
    target_table,
    row_id,
    field_name,
    new_value
FROM translated_logs;

COMMIT;
