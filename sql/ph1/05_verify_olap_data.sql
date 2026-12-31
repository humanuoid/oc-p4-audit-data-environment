-- PH1 : contrôles de présence des données métier de raw dans olap
--
-- Base : poc_olap
-- Schémas : raw (données importées du classeur) et olap (base PH1 chargée)
--
-- Le script compare les quatre tables métier reprises dans olap. Les logs
-- historiques sont contrôlés en PH2 par 03_verify_historical_logs.sql.
-- La requête renvoie une ligne par table avec :
--   - le nombre de lignes dans raw et dans olap ;
--   - le nombre de lignes de raw absentes de olap ;
--   - le nombre de lignes de olap introuvables dans raw ;
--   - le résultat du contrôle : OK ou ECHEC.
--
-- Les comparaisons utilisent EXCEPT ALL : cette opération retire d'un
-- ensemble les lignes identiques présentes dans l'autre ensemble, en tenant
-- compte du nombre d'occurrences. Un écart nul dans les deux sens signifie
-- que les deux ensembles de lignes sont identiques.
--
-- 1. Comparaison ligne à ligne des tables raw et olap
WITH
-- Les dates de raw sont des numéros de série Excel. Comme dans 03_load_olap_data.sql,
-- on ajoute ce numéro à la date d'origine 1899-12-30 (Excel insère à tort un
-- 29 février 1900, d'où cette origine). Le CAST en INTEGER est nécessaire pour
-- additionner ce texte à une DATE.

-- Clients : lignes attendues dans olap.customers à partir de raw.clients.
clients_attendus AS (
    SELECT
        "CUSTUMER_ID" AS id,
        DATE '1899-12-30' + CAST("date_inscription" AS INTEGER) AS registration_date
    FROM raw.clients
),
clients_charges AS (
    SELECT
        id,
        registration_date
    FROM olap.customers
),

-- Employés : le pseudonyme est généré au chargement, donc seules les données
-- issues de raw.employe (id et date de début) sont comparées.
employes_attendus AS (
    SELECT
        "id_employe" AS id,
        DATE '1899-12-30' + CAST("date_debut" AS INTEGER) AS start_date
    FROM raw.employe
),
employes_charges AS (
    SELECT
        id,
        start_date
    FROM olap.employees
),

-- Produits : le prix texte de raw.produits est converti en nombre dans olap.
produits_attendus AS (
    SELECT
        "EAN" AS ean,
        "Libelle_produit" AS name,
        "categorie" AS category,
        "Rayon" AS department,
        CAST("prix" AS NUMERIC) AS price
    FROM raw.produits
),
produits_charges AS (
    SELECT
        ean,
        name,
        category,
        department,
        price
    FROM olap.products
),

-- Ventes : lignes attendues dans olap.sales à partir de raw.vente_detail.
ventes_attendues AS (
    SELECT
        "ID_BDD" AS id,
        "CUSTOMER_ID" AS customer_id,
        "id_employe" AS employee_id,
        "EAN" AS ean,
        DATE '1899-12-30' + CAST("Date achat" AS INTEGER) AS purchase_date,
        "ID ticket" AS ticket_number
    FROM raw.vente_detail
),
ventes_chargees AS (
    SELECT
        id,
        customer_id,
        employee_id,
        ean,
        purchase_date,
        ticket_number
    FROM olap.sales
),

-- Synthèse des écarts pour chaque table reprise dans olap.
controles AS (
    SELECT
        'raw.clients' AS table_raw,
        'olap.customers' AS table_olap,
        (SELECT COUNT(*) FROM clients_attendus) AS lignes_raw,
        (SELECT COUNT(*) FROM clients_charges) AS lignes_olap,
        (
            SELECT COUNT(*)
            FROM (
                SELECT id, registration_date FROM clients_attendus
                EXCEPT ALL
                SELECT id, registration_date FROM clients_charges
            ) AS ecart
        ) AS lignes_raw_absentes_olap,
        (
            SELECT COUNT(*)
            FROM (
                SELECT id, registration_date FROM clients_charges
                EXCEPT ALL
                SELECT id, registration_date FROM clients_attendus
            ) AS ecart
        ) AS lignes_olap_en_trop
    UNION ALL
    SELECT
        'raw.employe',
        'olap.employees',
        (SELECT COUNT(*) FROM employes_attendus),
        (SELECT COUNT(*) FROM employes_charges),
        (
            SELECT COUNT(*)
            FROM (
                SELECT id, start_date FROM employes_attendus
                EXCEPT ALL
                SELECT id, start_date FROM employes_charges
            ) AS ecart
        ),
        (
            SELECT COUNT(*)
            FROM (
                SELECT id, start_date FROM employes_charges
                EXCEPT ALL
                SELECT id, start_date FROM employes_attendus
            ) AS ecart
        )
    UNION ALL
    SELECT
        'raw.produits',
        'olap.products',
        (SELECT COUNT(*) FROM produits_attendus),
        (SELECT COUNT(*) FROM produits_charges),
        (
            SELECT COUNT(*)
            FROM (
                SELECT ean, name, category, department, price
                FROM produits_attendus
                EXCEPT ALL
                SELECT ean, name, category, department, price
                FROM produits_charges
            ) AS ecart
        ),
        (
            SELECT COUNT(*)
            FROM (
                SELECT ean, name, category, department, price
                FROM produits_charges
                EXCEPT ALL
                SELECT ean, name, category, department, price
                FROM produits_attendus
            ) AS ecart
        )
    UNION ALL
    SELECT
        'raw.vente_detail',
        'olap.sales',
        (SELECT COUNT(*) FROM ventes_attendues),
        (SELECT COUNT(*) FROM ventes_chargees),
        (
            SELECT COUNT(*)
            FROM (
                SELECT
                    id,
                    customer_id,
                    employee_id,
                    ean,
                    purchase_date,
                    ticket_number
                FROM ventes_attendues
                EXCEPT ALL
                SELECT
                    id,
                    customer_id,
                    employee_id,
                    ean,
                    purchase_date,
                    ticket_number
                FROM ventes_chargees
            ) AS ecart
        ),
        (
            SELECT COUNT(*)
            FROM (
                SELECT
                    id,
                    customer_id,
                    employee_id,
                    ean,
                    purchase_date,
                    ticket_number
                FROM ventes_chargees
                EXCEPT ALL
                SELECT
                    id,
                    customer_id,
                    employee_id,
                    ean,
                    purchase_date,
                    ticket_number
                FROM ventes_attendues
            ) AS ecart
        )
)

SELECT
    table_raw,
    table_olap,
    lignes_raw,
    lignes_olap,
    lignes_raw_absentes_olap,
    lignes_olap_en_trop,
    CASE
        WHEN lignes_raw = lignes_olap
         AND lignes_raw_absentes_olap = 0
         AND lignes_olap_en_trop = 0
        THEN 'OK'
        ELSE 'ECHEC'
    END AS controle
FROM controles
ORDER BY table_raw;
