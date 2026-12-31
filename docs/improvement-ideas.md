---
description: "Pistes d'amélioration envisagées à partir des constats des phases 1 et 2, en attente de qualification pour la phase 3."
---

# Pistes d'amélioration

Boîte à idées issue des constats des phases 1 et 2, en vue de la phase 3
de la mission (faire des recommandations). Rien n'est acté ici : chaque
piste demande une décision métier, un test sur le prototype et une
évaluation de son impact avant de devenir une recommandation.

| Piste | Constat qui la motive |
| --- | --- |
| Contrainte `CHECK` sur la plage de prix des produits, et validation typée des valeurs à l'insertion pour rejeter les données invalides avant l'écriture | 136 prix journalisés divergents (45 292 à 45 639), proches de numéros de série de dates Excel, sur 575 mises à jour de prix |
| Alerte sur les mises à jour hors norme ou hors plage | les mêmes prix divergents, et 2 suppressions d'employés visant des identifiants invalides (33 caractères au lieu de 32) |
| Journaliser ce qui a été tenté, rejeté ou effectivement appliqué | les logs actuels ne décrivent que ce qui a été écrit : l'intégration tardive de 1 379 lignes le lendemain du 14 août n'a laissé aucune trace d'origine ni de motivation |
| Tracer le canal d'origine de la modification (site internet ou magasin physique) | les événements journalisés ne permettent pas de dire par quel canal les ventes du 14 août sont arrivées le 15 |
| Enregistrer l'ancienne valeur avant un `UPDATE` | les logs ne contiennent que la nouvelle valeur : aucun rapprochement avant/après n'est possible sur les 7 mots de passe et les 575 prix |

Les questions ouvertes du [rapport de synthèse](audit-report.md)
conditionnent plusieurs de ces pistes : unicité du numéro de ticket,
qualification des produits répétés, statut des prix divergents. Elles
seront tranchées avec le métier avant la rédaction des recommandations.
