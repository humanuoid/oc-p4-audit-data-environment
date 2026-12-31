-- PH3 : scénarios de démonstration des mesures correctives.
-- À exécuter sur une base fraîchement reconstruite avec make load-ph3.
--
-- Les écritures passent par les procédures : un INSERT direct dans les tables
-- métier serait refusé par les triggers ou les contraintes.
-- Les cas valides produisent des lignes APPLIED ; les cas invalides produisent
-- des lignes REJECTED et des alertes. Les lignes sont conservées en base.

-- Auteur présent dans olap.employees.
-- Auteur absent de olap.employees (auteur historique inconnu).
-- Client et produit de l'échantillon.
-- Produit inexistant pour la vente invalide.
--
-- Les 56 employés de l'échantillon sont référencés par des ventes : une
-- suppression valide ne peut donc pas aboutir. Les deux appels de suppression
-- montrent les deux refus prévus.

-- 1. Prix : version valide avec un auteur connu.
CALL audit.update_product_price(
    '1004247999153',
    4.59,
    '07c8b678f8e6f0cb04480ef9ebba10ce',
    'DEMO_PH3',
    'Démonstration : mise à jour de prix valide',
    NULL,
    NULL
);

-- 2. Prix : version invalide avec un auteur connu.
CALL audit.update_product_price(
    '1004247999153',
    -1.00,
    '07c8b678f8e6f0cb04480ef9ebba10ce',
    'DEMO_PH3',
    'Démonstration : prix négatif refusé',
    NULL,
    NULL
);

-- 3. Auteur inconnu : tentative avec un prix valide.
CALL audit.update_product_price(
    '1004247999153',
    5.59,
    '08c8b678f8e6f0caz05880ef4ebba10az',
    'DEMO_PH3',
    'Démonstration : auteur inconnu refusé',
    NULL,
    NULL
);

-- 4. Vente : version valide avec une intégration tardive d'un jour.
CALL audit.insert_sale(
    'DEMO-PH3-SALE-000000000000000000001',
    'CUST-00QETTAN10VF',
    '07c8b678f8e6f0cb04480ef9ebba10ce',
    '1004247999153',
    CAST(CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Paris' AS DATE) - 1,
    'DEMO-PH3-TICKET',
    '07c8b678f8e6f0cb04480ef9ebba10ce',
    'DEMO_PH3',
    'Démonstration : vente valide intégrée le lendemain',
    NULL,
    NULL
);

-- 5. Vente : version invalide avec un produit inconnu.
CALL audit.insert_sale(
    'DEMO-PH3-SALE-000000000000000000002',
    'CUST-00QETTAN10VF',
    '07c8b678f8e6f0cb04480ef9ebba10ce',
    '0000000000000',
    CAST(CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Paris' AS DATE) - 1,
    'DEMO-PH3-TICKET',
    '07c8b678f8e6f0cb04480ef9ebba10ce',
    'DEMO_PH3',
    'Démonstration : vente avec produit inconnu refusée',
    NULL,
    NULL
);

-- 6. Suppression : identifiant invalide de l'échantillon.
CALL audit.delete_employee(
    'c3d4e5f6789a0b1c2def3456789abcde1',
    '07c8b678f8e6f0cb04480ef9ebba10ce',
    'DEMO_PH3',
    'Démonstration : suppression avec identifiant invalide',
    NULL,
    NULL
);

-- 7. Suppression : identifiant valide mais employé référencé par des ventes.
CALL audit.delete_employee(
    '07c8b678f8e6f0cb04480ef9ebba10ce',
    '07c8b678f8e6f0cb04480ef9ebba10ce',
    'DEMO_PH3',
    'Démonstration : suppression d''un employé référencé refusée',
    NULL,
    NULL
);
