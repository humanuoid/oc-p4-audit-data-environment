-- Analyse systématique des alertes historiques et correctives.
-- Base : poc_olap. Requêtes en lecture seule.
-- Les règles d'alerte sont définies dans sql/ph3/01_apply_corrective_measures.sql.

-- 1. Synthèse des alertes par type et par source.
SELECT
    alerts.alert_type,
    alerts.source,
    COUNT(*) AS alerts
FROM audit.alerts AS alerts
GROUP BY alerts.alert_type, alerts.source
ORDER BY alerts.alert_type, alerts.source;

-- 2. Détail des alertes, de la plus récente à la plus ancienne.
SELECT
    alerts.alert_type,
    alerts.source,
    alerts.observed_on,
    alerts.target_table,
    alerts.target_id,
    alerts.detail,
    alerts.operation_id
FROM audit.alerts AS alerts
ORDER BY alerts.observed_on DESC, alerts.alert_type, alerts.target_id;
