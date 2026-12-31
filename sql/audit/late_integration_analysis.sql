-- Analyse SQL avant/après de l'intégration tardive des ventes du 15 août 2024.
-- Base : poc_olap.
-- Vues : audit.sales_before_late_integration, audit.sales_after_late_integration,
--        audit.late_integration_sales, audit.late_integration_impact.
-- Référence : docs/analysis/late-integration.md.
--
-- Les vues sont créées par late_integration_views.sql. La cible make
-- analyze-late-integration recrée les vues puis exécute ce fichier.
-- L'audit retient le 14 août comme date d'achat pour les lignes tardives :
-- cette règle est une hypothèse cohérente avec le rattachement au couple
-- client-ticket, à confirmer avec le métier.

-- ============================================================
-- 1. ÉTATS AVANT ET APRÈS PAR DATE
-- ============================================================

-- 1. État avant intégration par date d'achat
SELECT
    sales.purchase_date,
    COUNT(*) AS nombre_ventes,
    SUM(products.price) AS chiffre_affaires
FROM audit.sales_before_late_integration AS sales
JOIN olap.products AS products
    ON products.ean = sales.ean
GROUP BY sales.purchase_date
ORDER BY sales.purchase_date;

-- 2. État après intégration par date d'achat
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
-- 2. RAPPROCHEMENT GLOBAL ET LIGNE À LIGNE
-- ============================================================

-- 3. Rapprochement global avant/après en ventes et chiffre d'affaires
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

-- 4. Intégrité du rapprochement ligne à ligne avant/après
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
-- 3. PREUVES PAR LE COUPLE CLIENT-TICKET
-- ============================================================

-- 5. Rattachement des lignes tardives aux couples client-ticket existants
SELECT
    COUNT(*) AS lignes_tardives,
    COUNT(*) FILTER (WHERE ticket_present_before)
        AS lignes_sur_couple_deja_present,
    COUNT(*) FILTER (WHERE same_employee_as_ticket)
        AS lignes_avec_meme_employe,
    COUNT(*) FILTER (WHERE product_already_present_in_ticket)
        AS produits_deja_presents_dans_ticket,
    COUNT(*) FILTER (WHERE product_already_bought_by_customer)
        AS produits_deja_achetes_par_client,
    COUNT(DISTINCT (customer_id, ticket_number)) AS couples_client_ticket,
    COUNT(DISTINCT ticket_number) AS numeros_ticket_distincts,
    COUNT(DISTINCT employee_id) AS employes_distincts
FROM audit.late_integration_sales;

-- 6. Chiffre d'affaires ajouté par l'intégration tardive
SELECT
    COUNT(*) AS nombre_ventes_ajoutees,
    SUM(products.price) AS chiffre_affaires_ajoute
FROM audit.late_integration_impact AS impact
JOIN olap.products AS products
    ON products.ean = impact.ean
WHERE impact.integrated_late;

-- ============================================================
-- 4. CONSTATS À QUALIFIER, AVANT ET APRÈS
-- ============================================================

-- 7. Numéros de ticket associés à plusieurs clients avant et après intégration
WITH avant AS (
    SELECT
        ticket_number,
        COUNT(DISTINCT customer_id) AS clients
    FROM audit.sales_before_late_integration
    GROUP BY ticket_number
),
apres AS (
    SELECT
        ticket_number,
        COUNT(DISTINCT customer_id) AS clients
    FROM audit.sales_after_late_integration
    GROUP BY ticket_number
),
numeros_partages AS (
    SELECT ticket_number
    FROM apres
    WHERE clients > 1
)
SELECT
    (SELECT COUNT(*) FROM avant) AS numeros_avant_integration,
    (SELECT COUNT(*) FROM avant WHERE clients > 1)
        AS numeros_partages_avant_integration,
    (SELECT COUNT(*) FROM apres) AS numeros_apres_integration,
    (SELECT COUNT(*) FROM apres WHERE clients > 1)
        AS numeros_partages_apres_integration,
    (
        SELECT COUNT(*)
        FROM audit.late_integration_sales AS late
        JOIN numeros_partages AS shared
            ON shared.ticket_number = late.ticket_number
    ) AS lignes_tardives_sur_numero_partage,
    (
        SELECT COUNT(DISTINCT late.ticket_number)
        FROM audit.late_integration_sales AS late
        JOIN numeros_partages AS shared
            ON shared.ticket_number = late.ticket_number
    ) AS numeros_partages_tardifs,
    (
        SELECT COUNT(DISTINCT (late.customer_id, late.ticket_number))
        FROM audit.late_integration_sales AS late
        JOIN numeros_partages AS shared
            ON shared.ticket_number = late.ticket_number
    ) AS couples_tardifs_sur_numero_partage;

-- 8. Produits répétés dans un couple client-ticket avant et après intégration
WITH avant AS (
    SELECT
        customer_id,
        ticket_number,
        ean,
        COUNT(*) AS lignes
    FROM audit.sales_before_late_integration
    GROUP BY customer_id, ticket_number, ean
    HAVING COUNT(*) > 1
),
apres AS (
    SELECT
        customer_id,
        ticket_number,
        ean,
        COUNT(*) AS lignes
    FROM audit.sales_after_late_integration
    GROUP BY customer_id, ticket_number, ean
    HAVING COUNT(*) > 1
)
SELECT
    (SELECT COUNT(*) FROM avant) AS groupes_avant_integration,
    (SELECT COALESCE(SUM(lignes), 0) FROM avant) AS lignes_avant_integration,
    (SELECT COUNT(*) FROM apres) AS groupes_apres_integration,
    (SELECT COALESCE(SUM(lignes), 0) FROM apres) AS lignes_apres_integration,
    (SELECT COALESCE(MAX(lignes), 0) FROM apres) AS maximum_lignes_par_groupe;
