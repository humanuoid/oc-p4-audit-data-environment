-- Vérifications SQL de l'extraction brute.
-- Base : poc_olap, schéma raw.
-- Requêtes en lecture seule qui justifient les chiffres de
-- docs/data/raw/raw-data.md et du classeur dictionnaire-donnees.xlsx.
-- Les chiffres propres aux logs sont justifiés par
-- sql/ph2/03_verify_historical_logs.sql et sql/ph2/04_verify_log_anomalies.sql.

-- Nombre de colonnes par table
SELECT
    table_name,
    COUNT(*) AS colonnes
FROM information_schema.columns
WHERE table_schema = 'raw'
GROUP BY table_name
ORDER BY table_name;

-- Liste des colonnes de chaque table
SELECT
    table_name,
    ordinal_position,
    column_name
FROM information_schema.columns
WHERE table_schema = 'raw'
ORDER BY table_name, ordinal_position;

-- Nombre de lignes par table de l'extraction (hors logs) et total
WITH volumes AS (
    SELECT 'vente_detail' AS table_name, COUNT(*) AS lignes
    FROM raw.vente_detail
    UNION ALL
    SELECT 'produits', COUNT(*)
    FROM raw.produits
    UNION ALL
    SELECT 'clients', COUNT(*)
    FROM raw.clients
    UNION ALL
    SELECT 'calendrier', COUNT(*)
    FROM raw.calendrier
    UNION ALL
    SELECT 'employe', COUNT(*)
    FROM raw.employe
),
total AS (
    SELECT SUM(lignes) AS total_lignes
    FROM volumes
)
SELECT
    volumes.table_name,
    volumes.lignes,
    total.total_lignes
FROM volumes
CROSS JOIN total
ORDER BY volumes.table_name;

-- Explication : Excel compte les jours depuis le 1900-01-01, mais considère
-- à tort 1900 comme une année bissextile et insère un faux 29 février 1900.
-- Pour les dates postérieures au 28 février 1900, l'origine de conversion
-- est donc le 1899-12-30.

-- Étendue, continuité et unicité des dates du calendrier
SELECT
    COUNT(*) AS lignes,
    COUNT(DISTINCT "date") AS dates_distinctes,
    DATE '1899-12-30' + MIN(CAST("date" AS INTEGER)) AS premier_jour,
    DATE '1899-12-30' + MAX(CAST("date" AS INTEGER)) AS dernier_jour,
    MAX(CAST("date" AS INTEGER)) - MIN(CAST("date" AS INTEGER)) + 1
        AS plage_attendue
FROM raw.calendrier;

-- Conversion des numéros de série cités dans la documentation
SELECT
    DATE '1899-12-30' + 43831 AS exemple_43831,
    DATE '1899-12-30' + 45518 AS exemple_45518;

-- Bornes, cohérence des attributs de date, noms de mois et trimestres
WITH calendrier AS (
    SELECT
        "annee",
        "mois",
        "Jour",
        "jour_semaine",
        "mois_nom",
        "annee_mois",
        "trimestre",
        DATE '1899-12-30' + CAST("date" AS INTEGER) AS jour
    FROM raw.calendrier
),
calendrier_converti AS (
    SELECT
        CAST("annee" AS INTEGER) AS annee,
        CAST("mois" AS INTEGER) AS mois,
        CAST("Jour" AS INTEGER) AS jour_du_mois,
        CAST("jour_semaine" AS INTEGER) AS jour_semaine,
        "mois_nom",
        CAST("annee_mois" AS INTEGER) AS annee_mois,
        "trimestre",
        jour
    FROM calendrier
),
calendrier_attendu AS (
    SELECT
        calendrier_converti.annee,
        calendrier_converti.mois,
        calendrier_converti.jour_du_mois,
        calendrier_converti.jour_semaine,
        calendrier_converti.mois_nom,
        calendrier_converti.annee_mois,
        calendrier_converti.trimestre,
        CAST(EXTRACT(YEAR FROM calendrier_converti.jour) AS INTEGER)
            AS annee_attendue,
        CAST(EXTRACT(MONTH FROM calendrier_converti.jour) AS INTEGER)
            AS mois_attendu,
        CAST(EXTRACT(DAY FROM calendrier_converti.jour) AS INTEGER)
            AS jour_attendu,
        CAST(EXTRACT(DOW FROM calendrier_converti.jour) AS INTEGER) + 1
            AS jour_semaine_attendu,
        CAST(DATE_TRUNC('month', calendrier_converti.jour) AS DATE)
            AS debut_mois,
        CAST(EXTRACT(QUARTER FROM calendrier_converti.jour) AS INTEGER)
            AS trimestre_attendu
    FROM calendrier_converti
)
SELECT
    MIN(annee) AS annee_min,
    MAX(annee) AS annee_max,
    MIN(mois) AS mois_min,
    MAX(mois) AS mois_max,
    MIN(jour_du_mois) AS jour_min,
    MAX(jour_du_mois) AS jour_max,
    MIN(jour_semaine) AS jour_semaine_min,
    MAX(jour_semaine) AS jour_semaine_max,
    COUNT(CASE WHEN annee <> annee_attendue THEN 1 END)
        AS annee_incoherente,
    COUNT(CASE WHEN mois <> mois_attendu THEN 1 END)
        AS mois_incoherent,
    COUNT(CASE WHEN jour_du_mois <> jour_attendu THEN 1 END)
        AS jour_incoherent,
    COUNT(CASE WHEN jour_semaine <> jour_semaine_attendu THEN 1 END)
        AS jour_semaine_incoherent,
    COUNT(CASE WHEN mois_nom <> LOWER(mois_nom) THEN 1 END)
        AS mois_nom_non_minuscule,
    COUNT(
        CASE
            WHEN DATE '1899-12-30' + annee_mois <> debut_mois THEN 1
        END
    ) AS annee_mois_incoherent,
    COUNT(
        CASE
            WHEN trimestre <> 'Q' || CAST(trimestre_attendu AS TEXT) THEN 1
        END
    ) AS trimestre_incoherent,
    COUNT(DISTINCT annee_mois) AS annee_mois_distincts,
    COUNT(DISTINCT trimestre) AS trimestres_distincts,
    MIN(LENGTH(mois_nom)) AS mois_nom_longueur_min,
    MAX(LENGTH(mois_nom)) AS mois_nom_longueur_max,
    MIN(LENGTH(trimestre)) AS trimestre_longueur_min,
    MAX(LENGTH(trimestre)) AS trimestre_longueur_max
FROM calendrier_attendu;

-- Identifiants clients : unicité, longueur et format.
-- TRANSLATE retire tous les caractères autorisés ; s'il reste un caractère,
-- le format est invalide.
SELECT
    COUNT(*) AS clients,
    COUNT(DISTINCT "CUSTUMER_ID") AS ids_distincts,
    MIN(LENGTH("CUSTUMER_ID")) AS longueur_min,
    MAX(LENGTH("CUSTUMER_ID")) AS longueur_max,
    COUNT(
        CASE
            WHEN LENGTH("CUSTUMER_ID") = 17
             AND LEFT("CUSTUMER_ID", 5) = 'CUST-'
             AND TRANSLATE(
                     SUBSTRING("CUSTUMER_ID" FROM 6 FOR 12),
                     'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789',
                     ''
                 ) = ''
            THEN 1
        END
    ) AS ids_format_cust
FROM raw.clients;

-- Identifiants, logins, emails, formats et longueurs
SELECT
    COUNT(*) AS employes,
    COUNT(DISTINCT "id_employe") AS ids_distincts,
    COUNT(DISTINCT "employe") AS logins_distincts,
    COUNT(DISTINCT "mail") AS mails_distincts,
    MIN(LENGTH("employe")) AS login_longueur_min,
    MAX(LENGTH("employe")) AS login_longueur_max,
    MAX(LENGTH("prenom")) AS prenom_longueur_max,
    MAX(LENGTH("nom")) AS nom_longueur_max,
    MIN(LENGTH("mail")) AS mail_longueur_min,
    MAX(LENGTH("mail")) AS mail_longueur_max,
    COUNT(
        CASE
            WHEN LENGTH("id_employe") = 32
             AND TRANSLATE("id_employe", '0123456789abcdef', '') = ''
            THEN 1
        END
    ) AS ids_32_hex,
    COUNT(
        CASE
            WHEN LENGTH("hash_mdp") = 32
             AND TRANSLATE("hash_mdp", '0123456789abcdef', '') = ''
            THEN 1
        END
    ) AS hash_32_hex,
    COUNT(
        CASE
            WHEN LENGTH("mail") > LENGTH('@supersmartmarket.fr')
             AND RIGHT("mail", LENGTH('@supersmartmarket.fr'))
                 = '@supersmartmarket.fr'
             AND STRPOS(
                     LEFT(
                         "mail",
                         LENGTH("mail") - LENGTH('@supersmartmarket.fr')
                     ),
                     '@'
                 ) = 0
            THEN 1
        END
    ) AS mails_domaine
FROM raw.employe;

-- Présence d'accents dans les logins, prénoms et noms.
-- TRANSLATE retire les caractères accentués ; si le texte change, il
-- contenait au moins un accent.
WITH caracteres_accentues AS (
    SELECT 'éèêëàâäîïôöùûüçÉÈÊËÀÂÄÎÏÔÖÙÛÜÇ' AS caracteres
)
SELECT
    COUNT(
        CASE
            WHEN TRANSLATE(employe."employe", caracteres.caracteres, '')
                 <> employe."employe"
            THEN 1
        END
    ) AS logins_avec_accent,
    COUNT(
        CASE
            WHEN TRANSLATE(employe."prenom", caracteres.caracteres, '')
                 <> employe."prenom"
            THEN 1
        END
    ) AS prenoms_avec_accent,
    COUNT(
        CASE
            WHEN TRANSLATE(employe."nom", caracteres.caracteres, '')
                 <> employe."nom"
            THEN 1
        END
    ) AS noms_avec_accent
FROM raw.employe AS employe
CROSS JOIN caracteres_accentues AS caracteres;

-- EAN : unicité, longueurs, zéros initiaux et longueurs des libellés
SELECT
    COUNT(*) AS produits,
    COUNT(DISTINCT "EAN") AS eans_distincts,
    MIN(LENGTH("EAN")) AS ean_longueur_min,
    MAX(LENGTH("EAN")) AS ean_longueur_max,
    COUNT(
        CASE
            WHEN LENGTH("EAN") = 0
              OR TRANSLATE("EAN", '0123456789', '') <> ''
            THEN 1
        END
    ) AS eans_non_numeriques,
    COUNT(CASE WHEN LEFT("EAN", 1) = '0' THEN 1 END) AS eans_zero_initial,
    MAX(LENGTH("categorie")) AS categorie_longueur_max,
    MAX(LENGTH("Rayon")) AS rayon_longueur_max,
    MAX(LENGTH("Libelle_produit")) AS libelle_longueur_max
FROM raw.produits;

-- Répartition des EAN par longueur
SELECT
    LENGTH("EAN") AS longueur,
    COUNT(*) AS produits
FROM raw.produits
GROUP BY LENGTH("EAN")
ORDER BY longueur;

-- Format des prix : un nombre entier ou décimal, avec un seul point.
-- TRANSLATE retire les chiffres et le point ; il ne doit rester aucun
-- autre caractère.
WITH prix_analyses AS (
    SELECT
        "prix",
        LENGTH("prix") AS longueur,
        STRPOS("prix", '.') AS position_point,
        LENGTH("prix") - LENGTH(REPLACE("prix", '.', '')) AS nombre_points,
        TRANSLATE("prix", '0123456789.', '') AS caracteres_invalides
    FROM raw.produits
),
prix_formates AS (
    SELECT
        "prix",
        CASE
            WHEN "prix" IS NULL THEN NULL
            WHEN nombre_points = 0 THEN
                longueur > 0 AND caracteres_invalides = ''
            WHEN nombre_points = 1 THEN
                position_point > 1
                AND position_point < longueur
                AND caracteres_invalides = ''
            ELSE FALSE
        END AS format_valide
    FROM prix_analyses
)
SELECT
    COUNT(CASE WHEN format_valide = FALSE THEN 1 END) AS prix_non_numeriques
FROM prix_formates;

-- Volumes, identifiants et longueurs de l'extraction brute
SELECT
    COUNT(*) AS lignes,
    COUNT(DISTINCT "ID_BDD") AS ids_distincts,
    MIN(LENGTH("ID_BDD")) AS id_longueur_min,
    MAX(LENGTH("ID_BDD")) AS id_longueur_max,
    MIN(LENGTH("CUSTOMER_ID")) AS customer_id_longueur_min,
    MAX(LENGTH("CUSTOMER_ID")) AS customer_id_longueur_max,
    MIN(LENGTH("id_employe")) AS id_employe_longueur_min,
    MAX(LENGTH("id_employe")) AS id_employe_longueur_max,
    MIN(LENGTH("EAN")) AS ean_longueur_min,
    MAX(LENGTH("EAN")) AS ean_longueur_max
FROM raw.vente_detail;

-- Explication : un même numéro de ticket est associé à plusieurs clients.
-- Le numéro seul ne suffit pas à identifier un ticket ; le couple
-- (CUSTOMER_ID, ID ticket) est retenu comme clé de travail pour l'audit.

-- Numéros de ticket, couples client-ticket et dates d'achat
SELECT
    COUNT(DISTINCT "ID ticket") AS numeros_ticket_distincts,
    (
        SELECT COUNT(*)
        FROM (
            SELECT DISTINCT "CUSTOMER_ID", "ID ticket"
            FROM raw.vente_detail
        ) AS couples_client_ticket
    ) AS couples_client_ticket_distincts,
    MIN(LENGTH("ID ticket")) AS ticket_longueur_min,
    MAX(LENGTH("ID ticket")) AS ticket_longueur_max,
    COUNT(
        CASE
            WHEN LENGTH("ID ticket") > 2
             AND LEFT("ID ticket", 2) = 't_'
             AND TRANSLATE(
                     SUBSTRING("ID ticket" FROM 3),
                     '0123456789',
                     ''
                 ) = ''
            THEN 1
        END
    ) AS tickets_format_t,
    COUNT(DISTINCT "Date achat") AS dates_distinctes,
    MIN(DATE '1899-12-30' + CAST("Date achat" AS INTEGER)) AS date_min,
    MAX(DATE '1899-12-30' + CAST("Date achat" AS INTEGER)) AS date_max
FROM raw.vente_detail;

-- Numéros de ticket associés à plusieurs clients dans l'extraction brute
WITH tickets AS (
    SELECT
        "ID ticket" AS ticket_number,
        COUNT(DISTINCT "CUSTOMER_ID") AS clients,
        COUNT(DISTINCT "id_employe") AS employes,
        COUNT(*) AS lignes
    FROM raw.vente_detail
    GROUP BY "ID ticket"
),
couples_client_ticket AS (
    SELECT DISTINCT "CUSTOMER_ID", "ID ticket"
    FROM raw.vente_detail
)
SELECT
    COUNT(*) AS numeros_ticket_distincts,
    COUNT(CASE WHEN clients > 1 THEN 1 END) AS numeros_plusieurs_clients,
    MAX(clients) AS maximum_clients_par_numero,
    COUNT(
        CASE
            WHEN clients > 1 AND employes > 1 THEN 1
        END
    ) AS numeros_partages_plusieurs_employes,
    COALESCE(
        SUM(CASE WHEN clients > 1 THEN lignes END),
        0
    ) AS lignes_sur_numero_partage,
    (SELECT COUNT(*) FROM couples_client_ticket)
        AS couples_client_ticket_distincts
FROM tickets;

-- Nombre de valeurs absentes dans les tables référencées
SELECT
    (
        SELECT COUNT(*)
        FROM raw.clients AS client
        WHERE NOT EXISTS (
            SELECT 1
            FROM raw.calendrier AS jour
            WHERE jour."date" = client."date_inscription"
        )
    ) AS clients_date_absente,
    (
        SELECT COUNT(*)
        FROM raw.employe AS employe
        WHERE NOT EXISTS (
            SELECT 1
            FROM raw.calendrier AS jour
            WHERE jour."date" = employe."date_debut"
        )
    ) AS employes_date_absente,
    (
        SELECT COUNT(*)
        FROM raw.vente_detail AS vente
        WHERE NOT EXISTS (
            SELECT 1
            FROM raw.calendrier AS jour
            WHERE jour."date" = vente."Date achat"
        )
    ) AS ventes_date_absente,
    (
        SELECT COUNT(*)
        FROM raw.vente_detail AS vente
        WHERE NOT EXISTS (
            SELECT 1
            FROM raw.clients AS client
            WHERE client."CUSTUMER_ID" = vente."CUSTOMER_ID"
        )
    ) AS ventes_client_absent,
    (
        SELECT COUNT(*)
        FROM raw.vente_detail AS vente
        WHERE NOT EXISTS (
            SELECT 1
            FROM raw.employe AS employe
            WHERE employe."id_employe" = vente."id_employe"
        )
    ) AS ventes_employe_absent,
    (
        SELECT COUNT(*)
        FROM raw.vente_detail AS vente
        WHERE NOT EXISTS (
            SELECT 1
            FROM raw.produits AS produit
            WHERE produit."EAN" = vente."EAN"
        )
    ) AS ventes_produit_absent;
