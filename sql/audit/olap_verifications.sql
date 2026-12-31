-- Contrôles de présence des données de raw dans olap
--
-- Base : poc_olap
-- Schémas : raw (données importées du classeur) et olap (prototype chargé)
--
-- Le script compare, pour chacune des cinq tables reprises dans olap,
-- les lignes attendues à partir de raw avec les lignes réellement chargées.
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
-- Correspondance des tables :
--   raw.clients      -> olap.customers
--   raw.employe      -> olap.employees (id et date de début ; le pseudonyme
--                       est généré, les colonnes nominatives restent dans raw)
--   raw.produits     -> olap.products
--   raw.vente_detail -> olap.sales
--   raw.logs         -> olap.logs (colonnes alignées et date convertie ;
--                       l'identifiant id est généré au chargement)
--
-- raw.calendrier n'a pas de table correspondante dans olap : les dates sont
-- converties directement en colonnes DATE.
--
-- Un second contrôle vérifie que chaque user_id de olap.logs existe dans
-- olap.employees (aucune clé étrangère n'est définie dans le schéma). Il
-- renvoie une synthèse avec un résultat OK ou ECHEC, puis le détail des
-- user_id absents.

-- 1. Comparaison ligne à ligne des tables raw et olap
WITH
-- Les dates de raw sont des numéros de série Excel. Comme dans load_data.sql,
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
-- Le CAST en NUMERIC est nécessaire pour comparer ce texte au nombre chargé.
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
-- Le ticket_number est comparé tel quel, partage entre clients compris.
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

-- Logs : les valeurs texte de raw.logs sont converties et alignées sur le
-- modèle olap comme dans load_data.sql. Les new_value de purchase_date et
-- registration_date deviennent des dates lisibles AAAA-MM-JJ. L'identifiant id
-- est généré au chargement et n'est donc pas comparé.
logs_attendus AS (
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
        CASE
            WHEN "champs" IN ('Date', 'date_inscription')
            THEN TO_CHAR(
                DATE '1899-12-30' + CAST("detail" AS INTEGER),
                'YYYY-MM-DD'
            )
            ELSE "detail"
        END AS new_value
    FROM raw.logs
),
logs_charges AS (
    SELECT
        user_id,
        log_date,
        action,
        target_table,
        row_id,
        field_name,
        new_value
    FROM olap.logs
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
                SELECT * FROM clients_attendus
                EXCEPT ALL
                SELECT * FROM clients_charges
            ) AS ecart
        ) AS lignes_raw_absentes_olap,
        (
            SELECT COUNT(*)
            FROM (
                SELECT * FROM clients_charges
                EXCEPT ALL
                SELECT * FROM clients_attendus
            ) AS ecart
        ) AS lignes_olap_en_trop
    UNION ALL
    SELECT
        'raw.employe' AS table_raw,
        'olap.employees' AS table_olap,
        (SELECT COUNT(*) FROM employes_attendus) AS lignes_raw,
        (SELECT COUNT(*) FROM employes_charges) AS lignes_olap,
        (
            SELECT COUNT(*)
            FROM (
                SELECT * FROM employes_attendus
                EXCEPT ALL
                SELECT * FROM employes_charges
            ) AS ecart
        ) AS lignes_raw_absentes_olap,
        (
            SELECT COUNT(*)
            FROM (
                SELECT * FROM employes_charges
                EXCEPT ALL
                SELECT * FROM employes_attendus
            ) AS ecart
        ) AS lignes_olap_en_trop
    UNION ALL
    SELECT
        'raw.produits' AS table_raw,
        'olap.products' AS table_olap,
        (SELECT COUNT(*) FROM produits_attendus) AS lignes_raw,
        (SELECT COUNT(*) FROM produits_charges) AS lignes_olap,
        (
            SELECT COUNT(*)
            FROM (
                SELECT * FROM produits_attendus
                EXCEPT ALL
                SELECT * FROM produits_charges
            ) AS ecart
        ) AS lignes_raw_absentes_olap,
        (
            SELECT COUNT(*)
            FROM (
                SELECT * FROM produits_charges
                EXCEPT ALL
                SELECT * FROM produits_attendus
            ) AS ecart
        ) AS lignes_olap_en_trop
    UNION ALL
    SELECT
        'raw.vente_detail' AS table_raw,
        'olap.sales' AS table_olap,
        (SELECT COUNT(*) FROM ventes_attendues) AS lignes_raw,
        (SELECT COUNT(*) FROM ventes_chargees) AS lignes_olap,
        (
            SELECT COUNT(*)
            FROM (
                SELECT * FROM ventes_attendues
                EXCEPT ALL
                SELECT * FROM ventes_chargees
            ) AS ecart
        ) AS lignes_raw_absentes_olap,
        (
            SELECT COUNT(*)
            FROM (
                SELECT * FROM ventes_chargees
                EXCEPT ALL
                SELECT * FROM ventes_attendues
            ) AS ecart
        ) AS lignes_olap_en_trop
    UNION ALL
    SELECT
        'raw.logs' AS table_raw,
        'olap.logs' AS table_olap,
        (SELECT COUNT(*) FROM logs_attendus) AS lignes_raw,
        (SELECT COUNT(*) FROM logs_charges) AS lignes_olap,
        (
            SELECT COUNT(*)
            FROM (
                SELECT * FROM logs_attendus
                EXCEPT ALL
                SELECT * FROM logs_charges
            ) AS ecart
        ) AS lignes_raw_absentes_olap,
        (
            SELECT COUNT(*)
            FROM (
                SELECT * FROM logs_charges
                EXCEPT ALL
                SELECT * FROM logs_attendus
            ) AS ecart
        ) AS lignes_olap_en_trop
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

-- Explication : user_id n'a pas de clé étrangère vers olap.employees. Ce
-- contrôle synthétise les user_id présents dans olap.logs sans employé
-- correspondant.

-- 2. Synthèse des utilisateurs des logs absents de olap.employees
WITH utilisateurs_absents AS (
    SELECT
        l.user_id,
        COUNT(*) AS lignes
    FROM olap.logs AS l
    LEFT JOIN olap.employees AS e
        ON l.user_id = e.id
    WHERE e.id IS NULL
    GROUP BY l.user_id
)
SELECT
    (SELECT COUNT(*) FROM olap.logs) AS lignes_logs,
    (SELECT COUNT(DISTINCT user_id) FROM olap.logs) AS utilisateurs_distincts,
    (SELECT COUNT(*) FROM utilisateurs_absents) AS utilisateurs_absents,
    COALESCE(SUM(lignes), 0) AS lignes_utilisateur_absent,
    CASE
        WHEN (SELECT COUNT(*) FROM utilisateurs_absents) = 0 THEN 'OK'
        ELSE 'ECHEC'
    END AS controle
FROM utilisateurs_absents;

-- Explication : ce détail vérifie aussi si le user_id est la cible d'un
-- DELETE d'employé, pour distinguer un utilisateur inconnu d'un utilisateur
-- supprimé entre temps.

-- 3. Détail des utilisateurs des logs absents de olap.employees
WITH employes_supprimes AS (
    SELECT DISTINCT row_id
    FROM olap.logs
    WHERE target_table = 'employees'
      AND action = 'DELETE'
)
SELECT
    l.user_id,
    LENGTH(l.user_id) AS longueur,
    COUNT(*) AS lignes,
    (s.row_id IS NOT NULL) AS cible_d_un_delete
FROM olap.logs AS l
LEFT JOIN olap.employees AS e
    ON l.user_id = e.id
LEFT JOIN employes_supprimes AS s
    ON s.row_id = l.user_id
WHERE e.id IS NULL
GROUP BY l.user_id, LENGTH(l.user_id), s.row_id
ORDER BY lignes DESC;

-- 4. Structure et types des colonnes de olap.logs
SELECT
    column_name,
    data_type,
    is_nullable
FROM information_schema.columns
WHERE table_schema = 'olap'
  AND table_name = 'logs'
ORDER BY ordinal_position;

-- 5. Volumétrie, utilisateurs, lignes ciblées et dates des logs
SELECT
    COUNT(*) AS lignes,
    COUNT(DISTINCT user_id) AS utilisateurs_distincts,
    COUNT(DISTINCT row_id) AS lignes_ciblees_distinctes,
    MIN(log_date) AS date_min,
    MAX(log_date) AS date_max
FROM olap.logs;

-- 6. Répartition des logs par action
SELECT
    action,
    COUNT(*) AS lignes
FROM olap.logs
GROUP BY action
ORDER BY action;

-- 7. Répartition des logs par action, table cible et champ
SELECT
    action,
    target_table,
    field_name,
    COUNT(*) AS lignes
FROM olap.logs
GROUP BY action, target_table, field_name
ORDER BY action, target_table, field_name;
