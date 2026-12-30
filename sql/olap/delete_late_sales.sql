-- Suppression des ventes intégrées tardivement le 15 août 2024 dans olap.sales.
--
-- Objectif : reconstituer le chiffre d'affaires avant l'intégration des
-- 1 379 ventes du 14 août 2024 journalisées le 15 août 2024. Après exécution,
-- le chiffre d'affaires attendu est de 275 186,59 € pour 39 998 ventes, au
-- lieu de 284 243,88 € pour 41 377 ventes.
--
-- Ce script modifie uniquement olap.sales. Les logs et le schéma raw ne sont
-- pas modifiés. La cible make load-olap recharge ensuite olap depuis raw.
--
-- Cible make : delete-late-sales (hors initialisation du projet).

BEGIN;

DELETE FROM olap.sales
WHERE id IN (
    SELECT DISTINCT row_id
    FROM olap.logs
    WHERE target_table = 'sales'
      AND action = 'INSERT'
      AND log_date = DATE '2024-08-15'
);

-- Contrôle après suppression : 39 998 ventes et 275 186,59 € de chiffre d'affaires.
SELECT
    COUNT(*) AS nombre_ventes,
    SUM(products.price) AS chiffre_affaires
FROM olap.sales
JOIN olap.products
    ON products.ean = sales.ean
WHERE sales.purchase_date = DATE '2024-08-14';

COMMIT;
