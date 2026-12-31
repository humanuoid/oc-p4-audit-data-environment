-- Requêtes de chiffre d'affaires du prototype local.
-- Base : poc_olap, schéma olap.
-- Périmètre : ventes du 14 août 2024.
--
-- L'extraction ne comporte qu'une seule date d'achat, le 14 août 2024. Les
-- 1 379 lignes insérées le 15 août sont datées du 14 août et rattachées à
-- des couples client-ticket déjà présents : l'audit retient cette date,
-- sous réserve de confirmation métier.
--
-- Le chiffre d'affaires est estimé comme la somme du prix catalogue des
-- produits achetés : olap.sales ne comporte ni quantité ni montant.
-- Un numéro de ticket peut concerner plusieurs clients : les requêtes
-- regroupent par client, employé ou date, jamais par ticket_number seul.

-- 1. Chiffre d'affaires total du 14 août 2024
SELECT
    COUNT(*) AS nombre_ventes,
    SUM(products.price) AS chiffre_affaires
FROM olap.sales
JOIN olap.products
    ON products.ean = sales.ean
WHERE sales.purchase_date = DATE '2024-08-14';

-- 2. Top 10 des clients par chiffre d'affaires du 14 août 2024
SELECT
    sales.customer_id,
    SUM(products.price) AS chiffre_affaires
FROM olap.sales
JOIN olap.products
    ON products.ean = sales.ean
WHERE sales.purchase_date = DATE '2024-08-14'
GROUP BY sales.customer_id
ORDER BY chiffre_affaires DESC, sales.customer_id
LIMIT 10;

-- 3. Onzième client par chiffre d'affaires du 14 août 2024
SELECT
    sales.customer_id,
    SUM(products.price) AS chiffre_affaires
FROM olap.sales
JOIN olap.products
    ON products.ean = sales.ean
WHERE sales.purchase_date = DATE '2024-08-14'
GROUP BY sales.customer_id
ORDER BY chiffre_affaires DESC, sales.customer_id
OFFSET 10
LIMIT 1;

-- 4. Chiffre d'affaires et part estimée par employé du 14 août 2024
WITH chiffre_affaires_total AS (
    SELECT SUM(products.price) AS montant
    FROM olap.sales
    JOIN olap.products
        ON products.ean = sales.ean
    WHERE sales.purchase_date = DATE '2024-08-14'
),
chiffre_affaires_employe AS (
    SELECT
        sales.employee_id,
        SUM(products.price) AS chiffre_affaires
    FROM olap.sales
    JOIN olap.products
        ON products.ean = sales.ean
    WHERE sales.purchase_date = DATE '2024-08-14'
    GROUP BY sales.employee_id
)
SELECT
    employees.pseudonym,
    chiffre_affaires_employe.chiffre_affaires,
    ROUND(
        chiffre_affaires_employe.chiffre_affaires * 100 / chiffre_affaires_total.montant,
        2
    ) AS part_pourcentage
FROM chiffre_affaires_employe
JOIN olap.employees
    ON employees.id = chiffre_affaires_employe.employee_id
CROSS JOIN chiffre_affaires_total
ORDER BY chiffre_affaires_employe.chiffre_affaires DESC, employees.pseudonym;

-- 5. Répartition du chiffre d'affaires par date d'achat
SELECT
    sales.purchase_date,
    COUNT(*) AS nombre_ventes,
    SUM(products.price) AS chiffre_affaires
FROM olap.sales
JOIN olap.products
    ON products.ean = sales.ean
GROUP BY sales.purchase_date
ORDER BY sales.purchase_date;
