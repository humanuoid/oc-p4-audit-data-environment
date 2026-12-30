-- Contrôles de la relation entre les ventes et les tickets.
--
-- Base : poc_olap
-- Schéma : olap et vues du schéma audit
-- Requêtes en lecture seule.
--
-- Un ticket de caisse comporte plusieurs lignes de vente : ticket_number
-- n'est donc pas unique dans olap.sales. Les contrôles portent sur la
-- présence d'un ticket, son unicité par client, l'employé et la date du
-- couple client-ticket, et les doublons de produit.

-- ============================================================
-- 1. GRANULARITÉ DES VENTES ET DES TICKETS
-- ============================================================

SELECT
    COUNT(*) AS lignes_vente,
    COUNT(DISTINCT id) AS identifiants_vente_distincts,
    COUNT(DISTINCT ticket_number) AS tickets_distincts,
    COUNT(DISTINCT (customer_id, ticket_number)) AS couples_client_ticket_distincts,
    COUNT(*) FILTER (WHERE ticket_number IS NULL OR BTRIM(ticket_number) = '')
        AS tickets_absents
FROM olap.sales;

-- ============================================================
-- 2. CHAQUE LIGNE DE VENTE PORTE UN TICKET ET UN IDENTIFIANT UNIQUE
-- ============================================================

SELECT
    COUNT(*) AS lignes_vente,
    COUNT(DISTINCT id) AS identifiants_distincts,
    COUNT(*) FILTER (WHERE ticket_number IS NULL OR BTRIM(ticket_number) = '')
        AS tickets_absents,
    CASE
        WHEN COUNT(*) = COUNT(DISTINCT id)
         AND COUNT(*) = COUNT(*) FILTER (
             WHERE ticket_number IS NOT NULL AND BTRIM(ticket_number) <> ''
         )
        THEN 'OK'
        ELSE 'ECHEC'
    END AS controle
FROM olap.sales;

-- ============================================================
-- 3. UN NUMÉRO DE TICKET NE DOIT PAS CONCERNER PLUSIEURS CLIENTS
-- ============================================================

WITH tickets AS (
    SELECT
        ticket_number,
        COUNT(DISTINCT customer_id) AS clients,
        COUNT(DISTINCT employee_id) AS employes
    FROM olap.sales
    GROUP BY ticket_number
)
SELECT
    COUNT(*) AS tickets_distincts,
    COUNT(*) FILTER (WHERE clients > 1) AS tickets_plusieurs_clients,
    MAX(clients) AS maximum_clients_par_ticket,
    COUNT(*) FILTER (WHERE employes > 1) AS tickets_plusieurs_employes,
    CASE
        WHEN COUNT(*) FILTER (WHERE clients > 1) = 0 THEN 'OK'
        ELSE 'ECHEC'
    END AS controle
FROM tickets;

-- ============================================================
-- 4. UN COUPLE CLIENT-TICKET ASSOCIE UN SEUL EMPLOYÉ
-- ============================================================

WITH couples AS (
    SELECT
        customer_id,
        ticket_number,
        COUNT(DISTINCT employee_id) AS employes
    FROM olap.sales
    GROUP BY customer_id, ticket_number
)
SELECT
    COUNT(*) AS couples_client_ticket,
    COUNT(*) FILTER (WHERE employes > 1) AS couples_plusieurs_employes,
    CASE
        WHEN COUNT(*) FILTER (WHERE employes > 1) = 0 THEN 'OK'
        ELSE 'ECHEC'
    END AS controle
FROM couples;

-- ============================================================
-- 5. UN COUPLE CLIENT-TICKET NE DOIT PAS ÊTRE RÉPARTI SUR DEUX DATES
-- ============================================================

WITH avant AS (
    SELECT
        customer_id,
        ticket_number,
        COUNT(DISTINCT purchase_date) AS dates
    FROM audit.sales_before_late_integration
    GROUP BY customer_id, ticket_number
),
apres AS (
    SELECT
        customer_id,
        ticket_number,
        COUNT(DISTINCT purchase_date) AS dates
    FROM audit.sales_after_late_integration
    GROUP BY customer_id, ticket_number
)
SELECT
    (SELECT COUNT(*) FROM avant) AS couples_avant_integration,
    (SELECT COUNT(*) FROM avant WHERE dates > 1)
        AS couples_multi_dates_avant_integration,
    (SELECT COUNT(*) FROM apres WHERE dates > 1)
        AS couples_multi_dates_apres_integration,
    CASE
        WHEN (SELECT COUNT(*) FROM avant WHERE dates > 1) = 0 THEN 'OK'
        ELSE 'ECHEC'
    END AS controle_avant_integration,
    CASE
        WHEN (SELECT COUNT(*) FROM apres WHERE dates > 1) = 0 THEN 'OK'
        ELSE 'ECHEC'
    END AS controle_apres_integration;

-- ============================================================
-- 6. UN PRODUIT NE DOIT PAS ÊTRE EN DOUBLE DANS UN MÊME COUPLE
-- ============================================================

WITH doublons AS (
    SELECT
        customer_id,
        ticket_number,
        ean,
        COUNT(*) AS lignes
    FROM olap.sales
    GROUP BY customer_id, ticket_number, ean
    HAVING COUNT(*) > 1
)
SELECT
    COUNT(*) AS groupes_ticket_produit_en_double,
    COALESCE(SUM(lignes), 0) AS lignes_concernees,
    CASE
        WHEN COUNT(*) = 0 THEN 'OK'
        ELSE 'ECHEC'
    END AS controle
FROM doublons;

-- ============================================================
-- 7. DOUBLONS ET RATTACHEMENT DES LIGNES INTÉGRÉES TARDIVEMENT
-- ============================================================

WITH doublons_internes AS (
    SELECT
        customer_id,
        employee_id,
        ean,
        ticket_number
    FROM audit.late_integration_sales
    GROUP BY customer_id, employee_id, ean, ticket_number
    HAVING COUNT(*) > 1
)
SELECT
    (SELECT COUNT(*) FROM audit.late_integration_sales)
        AS lignes_tardives,
    (
        SELECT COUNT(*)
        FROM audit.late_integration_sales
        WHERE ticket_present_before
    ) AS lignes_sur_ticket_deja_present,
    (
        SELECT COUNT(*)
        FROM audit.late_integration_sales
        WHERE same_employee_as_ticket
    ) AS lignes_avec_meme_employe,
    (
        SELECT COUNT(*)
        FROM audit.late_integration_sales
        WHERE product_already_present_in_ticket
    ) AS produits_deja_presents_dans_ticket,
    (
        SELECT COUNT(*)
        FROM audit.late_integration_sales
        WHERE product_already_bought_by_customer
    ) AS produits_deja_achetes_par_client,
    (SELECT COUNT(*) FROM doublons_internes)
        AS groupes_doublons_internes_tardifs;
