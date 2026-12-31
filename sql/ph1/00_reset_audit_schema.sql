-- Réinitialisation des objets du schéma audit du prototype local.
--
-- Cette opération supprime les vues, fonctions et procédures du schéma audit.
-- Elle ne touche ni à olap ni à olap.logs. Elle est utilisée au démarrage de
-- load-ph1 et par make reset-audit. Le premier réinstalle PH2 et PH3 ensuite ;
-- le second réapplique PH3 seul.

DROP SCHEMA IF EXISTS audit CASCADE;
CREATE SCHEMA audit;
