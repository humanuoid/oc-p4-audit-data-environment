-- Contrôles de la relation entre les ventes et les tickets.
-- Base : poc_olap, schémas olap et audit.
-- Requêtes en lecture seule.
--
-- Un ticket de caisse comporte plusieurs lignes de vente : ticket_number
-- n'est donc pas unique dans olap.sales. Un numéro de ticket peut aussi
-- être associé à plusieurs clients : 1 808 numéros distincts pour
-- 2 297 couples (customer_id, ticket_number).
--
-- Le couple (customer_id, ticket_number) est retenu comme clé de travail
-- pour les contrôles de cohérence. L'unicité globale du numéro seul est
-- une hypothèse de règle métier à confirmer : le contrôle 3 signale donc
-- un constat à qualifier, pas une erreur prouvée.

-- ============================================================
-- 1. GRANULARITÉ DES VENTES ET DES TICKETS
-- ============================================================

-- 1. Granularité des ventes, numéros de ticket et couples client-ticket
SELECT
    COUNT(*) AS lignes_vente,
    COUNT(DISTINCT id) AS identifiants_vente_distincts,
    COUNT(DISTINCT ticket_number) AS numeros_ticket_distincts,
    COUNT(DISTINCT (customer_id, ticket_number)) AS couples_client_ticket_distincts,
    COUNT(*) FILTER (WHERE ticket_number IS NULL OR BTRIM(ticket_number) = '')
        AS tickets_absents
FROM olap.sales;

-- ============================================================
-- 2. PRÉSENCE ET UNICITÉ DE L'IDENTIFIANT DE VENTE
-- ============================================================

-- 2. Chaque ligne de vente porte un identifiant unique et un numéro de ticket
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
-- 3. NUMÉROS DE TICKET ASSOCIÉS À PLUSIEURS CLIENTS
-- ============================================================

-- 3. Numéros de ticket associés à plusieurs clients et volume de lignes concerné
WITH tickets AS (
    SELECT
        ticket_number,
        COUNT(DISTINCT customer_id) AS clients,
        COUNT(DISTINCT employee_id) AS employes,
        COUNT(*) AS lignes
    FROM olap.sales
    GROUP BY ticket_number
)
SELECT
    COUNT(*) AS numeros_ticket_distincts,
    COUNT(*) FILTER (WHERE clients > 1) AS numeros_plusieurs_clients,
    MAX(clients) AS maximum_clients_par_numero,
    COUNT(*) FILTER (WHERE employes > 1) AS numeros_plusieurs_employes,
    COALESCE(SUM(lignes) FILTER (WHERE clients > 1), 0)
        AS lignes_sur_numero_partage,
    ROUND(
        100.0 * COALESCE(SUM(lignes) FILTER (WHERE clients > 1), 0)
            / NULLIF(SUM(lignes), 0),
        2
    ) AS part_lignes_sur_numero_partage,
    CASE
        WHEN COUNT(*) FILTER (WHERE clients > 1) = 0 THEN 'OK'
        ELSE 'A_QUALIFIER'
    END AS constat
FROM tickets;

-- ============================================================
-- 4. COHÉRENCE DU COUPLE CLIENT-TICKET
-- ============================================================

-- 4. Un couple client-ticket est associé à un seul employé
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
-- 5. DATES DU COUPLE CLIENT-TICKET
-- ============================================================

-- 5. Un couple client-ticket n'est pas réparti sur plusieurs dates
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
-- 6. PRODUITS RÉPÉTÉS DANS UN COUPLE CLIENT-TICKET
-- ============================================================

-- Explication : un même couple client-ticket-produit apparaît sur plusieurs
-- lignes avec des identifiants de vente distincts. Sans colonne quantité,
-- ces lignes peuvent correspondre à plusieurs unités ou à des doublons :
-- le constat est à qualifier avec le métier.

-- 6. Produits répétés dans un même couple client-ticket
WITH repetitions AS (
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
    COUNT(*) AS groupes_client_ticket_produit_repetes,
    COALESCE(SUM(lignes), 0) AS lignes_concernees,
    COALESCE(MAX(lignes), 0) AS maximum_lignes_par_groupe,
    CASE
        WHEN COUNT(*) = 0 THEN 'OK'
        ELSE 'A_QUALIFIER'
    END AS constat
FROM repetitions;

-- ============================================================
-- 7. LIGNES INTÉGRÉES TARDIVEMENT
-- ============================================================

-- 7. Rattachement des lignes tardives aux couples client-ticket existants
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
    ) AS lignes_sur_couple_deja_present,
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

-- ============================================================
-- 8. RÉPARTITION DES NUMÉROS SELON LE NOMBRE DE CLIENTS
-- ============================================================

-- 8. Répartition des numéros de ticket selon le nombre de clients
WITH tickets AS (
    SELECT
        ticket_number,
        COUNT(DISTINCT customer_id) AS clients,
        COUNT(DISTINCT employee_id) AS employes,
        COUNT(*) AS lignes
    FROM olap.sales
    GROUP BY ticket_number
)
SELECT
    clients AS clients_par_numero,
    COUNT(*) AS numeros,
    COUNT(*) FILTER (WHERE employes = 1) AS avec_un_seul_employe,
    COUNT(*) FILTER (WHERE employes > 1) AS avec_plusieurs_employes,
    SUM(lignes) AS lignes
FROM tickets
GROUP BY clients
ORDER BY clients;

-- ============================================================
-- 9. NOMBRE DE NUMÉROS DE TICKET PAR CLIENT
-- ============================================================

-- 9. Nombre de numéros de ticket associés à chaque client
WITH clients AS (
    SELECT
        customer_id,
        COUNT(DISTINCT ticket_number) AS numeros
    FROM olap.sales
    GROUP BY customer_id
)
SELECT
    COUNT(*) AS clients,
    COUNT(*) FILTER (WHERE numeros > 1) AS clients_plusieurs_numeros,
    MAX(numeros) AS maximum_numeros_par_client
FROM clients;
