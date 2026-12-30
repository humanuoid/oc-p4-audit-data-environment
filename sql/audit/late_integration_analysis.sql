-- Analyse SQL avant/après de l'intégration tardive des ventes du 15 août 2024.
--
-- Base : poc_olap
-- Vues : audit.sales_before_late_integration,
--        audit.sales_after_late_integration,
--        audit.late_integration_sales,
--        audit.late_integration_impact
-- Référence : docs/analysis/late-integration.md
--
-- Les vues sont créées par late_integration_views.sql. La cible make
-- analyze-late-integration recrée les vues puis exécute ce fichier.

-- ============================================================
-- 1. ÉTAT AVANT INTÉGRATION PAR DATE
-- ============================================================

SELECT
    sales.purchase_date,
    COUNT(*) AS nombre_ventes,
    SUM(products.price) AS chiffre_affaires
FROM audit.sales_before_late_integration AS sales
JOIN olap.products AS products
    ON products.ean = sales.ean
GROUP BY sales.purchase_date
ORDER BY sales.purchase_date;

-- ============================================================
-- 2. ÉTAT APRÈS INTÉGRATION PAR DATE
-- ============================================================

SELECT
    sales.purchase_date,
    COUNT(*) AS nombre_ventes,
    SUM(products.price) AS chiffre_affaires
FROM audit.sales_after_late_integration AS sales
JOIN olap.products AS products
    ON products.ean = sales.ean
GROUP BY sales.purchase_date
ORDER BY sales.purchase_date;

-- ============================================================
-- 3. RAPPROCHEMENT GLOBAL AVANT/APRÈS
-- ============================================================

WITH avant AS (
    SELECT
        COUNT(*) AS nombre_ventes,
        SUM(products.price) AS chiffre_affaires
    FROM audit.sales_before_late_integration AS sales
    JOIN olap.products AS products
        ON products.ean = sales.ean
),
apres AS (
    SELECT
        COUNT(*) AS nombre_ventes,
        SUM(products.price) AS chiffre_affaires
    FROM audit.sales_after_late_integration AS sales
    JOIN olap.products AS products
        ON products.ean = sales.ean
)
SELECT
    avant.nombre_ventes AS ventes_avant,
    apres.nombre_ventes AS ventes_apres,
    apres.nombre_ventes - avant.nombre_ventes AS ecart_ventes,
    avant.chiffre_affaires AS ca_avant,
    apres.chiffre_affaires AS ca_apres,
    apres.chiffre_affaires - avant.chiffre_affaires AS ecart_ca
FROM avant
CROSS JOIN apres;

-- ============================================================
-- 4. INTÉGRITÉ DU RAPPROCHEMENT LIGNE À LIGNE
-- ============================================================

SELECT
    COUNT(*) AS lignes_comparees,
    COUNT(*) FILTER (WHERE present_before) AS lignes_avant,
    COUNT(*) FILTER (WHERE present_after) AS lignes_apres,
    COUNT(*) FILTER (WHERE integrated_late) AS lignes_ajoutees_tardivement,
    COUNT(*) FILTER (WHERE removed) AS lignes_supprimees,
    COUNT(*) FILTER (WHERE purchase_date_changed) AS dates_modifiees,
    COUNT(*) FILTER (WHERE other_fields_changed) AS autres_champs_modifies
FROM audit.late_integration_impact;

-- ============================================================
-- 5. PREUVES PAR LE TICKET DES LIGNES INTÉGRÉES TARDIVEMENT
-- ============================================================

SELECT
    COUNT(*) AS lignes_tardives,
    COUNT(*) FILTER (WHERE ticket_present_before)
        AS lignes_sur_ticket_deja_present,
    COUNT(*) FILTER (WHERE same_employee_as_ticket)
        AS lignes_avec_meme_employe,
    COUNT(*) FILTER (WHERE product_already_present_in_ticket)
        AS produits_deja_presents_dans_ticket,
    COUNT(*) FILTER (WHERE product_already_bought_by_customer)
        AS produits_deja_achetes_par_client,
    COUNT(DISTINCT (customer_id, ticket_number)) AS couples_client_ticket,
    COUNT(DISTINCT ticket_number) AS tickets_distincts,
    COUNT(DISTINCT employee_id) AS employes_distincts
FROM audit.late_integration_sales;

-- ============================================================
-- 6. CHIFFRE D'AFFAIRES AJOUTÉ PAR L'INTÉGRATION TARDIVE
-- ============================================================

SELECT
    COUNT(*) AS nombre_ventes_ajoutees,
    SUM(products.price) AS chiffre_affaires_ajoute
FROM audit.late_integration_impact AS impact
JOIN olap.products AS products
    ON products.ean = impact.ean
WHERE impact.integrated_late;
