-- PH1 : chargement des données métier du schéma OLAP depuis raw.
--
-- Le script suppose que les tables olap existent et sont vides. Les logs
-- historiques sont chargés séparément par le script PH2.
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

COMMIT;
