-- Chargement du schéma OLAP du prototype local PostgreSQL depuis le schéma raw.
--
-- Le script suppose que les cinq tables olap existent et sont vides.
-- La cible make load-olap recrée les tables avant de l'exécuter, puis crée
-- les vues d'analyse de l'intégration tardive dans le schéma audit.
-- Le schéma raw n'est pas modifié et la date d'achat du ticket est conservée.
--
-- Les dates sources sont des numéros de série Excel. Excel compte les jours
-- depuis le 1er janvier 1900, mais considère à tort 1900 comme une année
-- bissextile et insère un faux 29 février 1900. Pour les dates postérieures
-- au 28 février 1900, l'origine de conversion est donc le 1899-12-30.

BEGIN;

-- Clients : l'identifiant naturel et la date d'inscription sont conservés.
INSERT INTO olap.customers (id, registration_date)
SELECT
    "CUSTUMER_ID" AS id,
    DATE '1899-12-30' + CAST("date_inscription" AS INTEGER) AS registration_date
FROM raw.clients;

-- Employés pseudonymisés : les données nominatives restent dans raw.employe.
-- ROW_NUMBER() attribue un numéro séquentiel aux employés classés par
-- identifiant croissant. LPAD complète ce numéro avec des zéros à gauche
-- pour former un pseudonyme sur trois chiffres, de EMP-001 à EMP-056.
WITH numbered_employees AS (
    SELECT
        "id_employe",
        "date_debut",
        ROW_NUMBER() OVER (ORDER BY "id_employe") AS employee_number
    FROM raw.employe
)
INSERT INTO olap.employees (id, pseudonym, start_date)
SELECT
    "id_employe" AS id,
    'EMP-' || LPAD(CAST(employee_number AS VARCHAR), 3, '0') AS pseudonym,
    DATE '1899-12-30' + CAST("date_debut" AS INTEGER) AS start_date
FROM numbered_employees;

-- Produits : l'EAN reste la clé naturelle et le prix texte devient numérique.
INSERT INTO olap.products (ean, name, category, department, price)
SELECT
    "EAN" AS ean,
    "Libelle_produit" AS name,
    "categorie" AS category,
    "Rayon" AS department,
    CAST("prix" AS NUMERIC) AS price
FROM raw.produits;

-- Ventes : les dimensions sont déjà chargées pour satisfaire les clés étrangères.
-- Le ticket_number est repris tel quel : le fait qu'un même numéro soit
-- associé à plusieurs clients est conservé dans olap.sales sans conclusion
-- sur sa qualification métier.
INSERT INTO olap.sales (
    id,
    customer_id,
    employee_id,
    ean,
    purchase_date,
    ticket_number
)
SELECT
    "ID_BDD" AS id,
    "CUSTOMER_ID" AS customer_id,
    "id_employe" AS employee_id,
    "EAN" AS ean,
    DATE '1899-12-30' + CAST("Date achat" AS INTEGER) AS purchase_date,
    "ID ticket" AS ticket_number
FROM raw.vente_detail;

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
