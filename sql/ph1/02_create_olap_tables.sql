-- Création du schéma OLAP du prototype local PostgreSQL.
--
-- Le schéma olap est recréé à chaque exécution : ses tables et ses données
-- existantes sont supprimées. Le schéma raw n'est pas modifié.

BEGIN;

DROP SCHEMA IF EXISTS olap CASCADE;
CREATE SCHEMA olap;

-- Clients : l'identifiant naturel est conservé comme clé primaire.
CREATE TABLE olap.customers (
    id CHAR(17) NOT NULL,
    registration_date DATE NOT NULL,
    CONSTRAINT customers_pkey PRIMARY KEY (id)
);

-- Employés pseudonymisés : les données nominatives restent dans raw.employe.
CREATE TABLE olap.employees (
    id CHAR(32) NOT NULL,
    pseudonym VARCHAR(7) NOT NULL,
    start_date DATE NOT NULL,
    CONSTRAINT employees_pkey PRIMARY KEY (id),
    CONSTRAINT employees_pseudonym_key UNIQUE (pseudonym)
);

-- Produits : l'EAN est conservé comme clé primaire.
CREATE TABLE olap.products (
    ean VARCHAR(13) NOT NULL,
    name VARCHAR NOT NULL,
    category VARCHAR NOT NULL,
    department VARCHAR NOT NULL,
    price NUMERIC NOT NULL,
    CONSTRAINT products_pkey PRIMARY KEY (ean)
);

-- Ventes : les trois clés étrangères sont créées après les tables référencées.
-- ticket_number est associé à plusieurs clients : constat conservé sans correction.
CREATE TABLE olap.sales (
    id VARCHAR(35) NOT NULL,
    customer_id CHAR(17) NOT NULL,
    employee_id CHAR(32) NOT NULL,
    ean VARCHAR(13) NOT NULL,
    purchase_date DATE NOT NULL,
    ticket_number VARCHAR NOT NULL,
    CONSTRAINT sales_pkey PRIMARY KEY (id),
    CONSTRAINT sales_customer_id_fkey FOREIGN KEY (customer_id)
        REFERENCES olap.customers (id),
    CONSTRAINT sales_employee_id_fkey FOREIGN KEY (employee_id)
        REFERENCES olap.employees (id),
    CONSTRAINT sales_ean_fkey FOREIGN KEY (ean)
        REFERENCES olap.products (ean)
);

-- Logs : une ligne par champ modifié, reprise du classeur Logs.xlsx.
-- row_id identifie la ligne concernée dans la table désignée par
-- target_table. field_name et new_value sont NULL pour les suppressions.
-- Les colonnes correctives sont ajoutées par sql/ph3/01_apply_corrective_measures.sql.
CREATE TABLE olap.logs (
    id BIGINT GENERATED ALWAYS AS IDENTITY,
    user_id VARCHAR NOT NULL,
    log_date DATE NOT NULL,
    action VARCHAR NOT NULL,
    target_table VARCHAR NOT NULL,
    row_id VARCHAR NOT NULL,
    field_name VARCHAR,
    new_value VARCHAR,
    CONSTRAINT logs_pkey PRIMARY KEY (id)
);

COMMIT;
