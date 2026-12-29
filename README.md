# P4 - Auditer un environnement de données

Audit d’une architecture de données existante, analyse des logs et recommandations pour améliorer la résilience des bases de données.

## Missions

1. Auditer l’architecture et les données de l’entreprise.
2. Analyser les logs de la base de données.
3. Faire des recommandations pour l’entreprise.

## Livrables

- Un support de présentation, reconstruit en reveal.js à partir du template OpenClassrooms et exporté en PDF.
- Un rapport d'audit au format PDF.

## POC OLAP

Le prototype local utilise PostgreSQL via Docker, avec la base `poc_olap` organisée en deux schémas :

| Schéma | Rôle | Contenu |
| --- | --- | --- |
| `raw` | Zone d'atterrissage | 5 tables texte issues directement des feuilles du classeur, sans contrainte ni transformation |
| `olap` | Modèle cible | 4 tables : les dimensions `customers`, `employees`, `products` et la table de faits `sales`, décrites dans [docs/data/olap/README.md](docs/data/olap/README.md) |

L'objectif est de disposer d'une base locale reproductible contenant une couche brute fidèle au fichier fourni par l'entreprise et une couche modélisée prête pour les requêtes SQL de vérification du chiffre d'affaires et, plus tard, l'analyse des logs et les mesures correctives.

### Prérequis

- Docker avec Docker Compose
- `uv` pour l'environnement Python
- `make`
- Node.js et npm pour le support de présentation et les diagrammes Mermaid
- Un accès réseau pour télécharger le classeur, uniquement s'il n'est pas déjà présent dans `resources/`

### Démarrage rapide

Depuis la racine du projet :

```bash
make import
make load-olap
```

Ces commandes :

1. créent `.env` à partir de `.env.example` s'il est absent ;
2. installent les dépendances Python avec `uv sync` ;
3. démarrent PostgreSQL et pgAdmin avec `docker compose up -d --wait` ;
4. téléchargent le classeur s'il est absent, le lisent et importent les 5 feuilles dans le schéma `raw` ;
5. créent la base `poc_olap` si elle n'existe pas et vérifient les volumes chargés ;
6. recréent le schéma `olap`, créent ses 4 tables avec leurs contraintes et chargent leurs données depuis `raw`.

Attention : `make load-olap` supprime les tables et les données existantes dans `olap`, les recrée, puis les recharge depuis `raw`.

### Cibles Make

```bash
make help         # liste les cibles disponibles
make env          # crée .env depuis .env.example s'il est absent
make install      # installe les dépendances Python avec uv sync
make up           # démarre PostgreSQL et pgAdmin et attend qu'ils soient prêts
make import       # enchaîne env, install, up puis l'import dans raw
make create-olap  # recrée le schéma olap et crée ses 4 tables
make load-olap    # recrée le schéma olap et charge ses 4 tables depuis raw
make slides        # sert le deck reveal.js sur http://localhost:4173/
make slides-vendor # prépare le deck : copie reveal.js et construit les polices
make slides-pdf    # ouvre le deck prêt pour l'export PDF (?print-pdf)
```

### Configuration

La configuration locale se trouve dans `.env`, non versionné. Il est créé depuis `.env.example` par `make env` ou `make import`.

| Variable | Valeur par défaut | Rôle |
| --- | --- | --- |
| `DB_HOST` | `localhost` | Hôte PostgreSQL |
| `DB_PORT` | `5432` | Port PostgreSQL |
| `DB_USER` | `postgres` | Utilisateur PostgreSQL |
| `DB_PASSWORD` | `postgres` | Mot de passe PostgreSQL |
| `DB_NAME` | `poc_olap` | Base de données cible |
| `SOURCE_URL` | URL de la PJ2 dans `.env.example` | URL de téléchargement du classeur, utilisée seulement s'il est absent localement |

Le classeur est enregistré sous `resources/extraction-cube-olap-2024-08-14.xlsx`. Ce fichier n'est pas versionné (`resources/*.xlsx` est dans `.gitignore`).

### Services locaux

- PostgreSQL : `127.0.0.1:5432`, base `poc_olap`
- pgAdmin : `http://localhost:5050`

Les identifiants par défaut sont définis dans `compose.yml` et `.env.example`.

### Vérifier le prototype

Volumes attendus après l'import : 41 377 lignes pour `raw.vente_detail`, 18 040 pour `raw.produits`, 2 297 pour `raw.clients`, 1 999 pour `raw.calendrier` et 56 pour `raw.employe`.

Volumes attendus après `make load-olap` : 2 297 lignes pour `olap.customers`, 56 pour `olap.employees`, 18 040 pour `olap.products` et 41 377 pour `olap.sales`.

Le script [sql/audit/olap_verifications.sql](sql/audit/olap_verifications.sql) contrôle, pour chacune des quatre tables reprises dans `olap`, que chaque ligne de `raw` se retrouve à l'identique dans `olap` après les conversions prévues. Il renvoie les volumes, les lignes absentes dans chaque sens et un résultat `OK` ou `ECHEC`.

```sql
-- Tables du schéma raw
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'raw'
ORDER BY table_name;

-- Tables du schéma olap
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'olap'
ORDER BY table_name;

-- Volumes chargés dans raw
SELECT COUNT(*) AS lignes FROM raw.vente_detail;
SELECT COUNT(*) AS lignes FROM raw.produits;
SELECT COUNT(*) AS lignes FROM raw.clients;
SELECT COUNT(*) AS lignes FROM raw.calendrier;
SELECT COUNT(*) AS lignes FROM raw.employe;

-- Volumes chargés dans olap
SELECT COUNT(*) AS lignes FROM olap.customers;
SELECT COUNT(*) AS lignes FROM olap.employees;
SELECT COUNT(*) AS lignes FROM olap.products;
SELECT COUNT(*) AS lignes FROM olap.sales;

-- Exemple de lecture d'une colonne dont le nom contient un espace
SELECT "Date achat", "EAN"
FROM raw.vente_detail
LIMIT 5;
```

### Source des données

Le fichier source est la PJ2 de la mission 1 : `Extraction à plat de la base de données OLAP`.

- URL : `https://s3.eu-west-1.amazonaws.com/course.oc-static.com/projects/922_Data+Engineer/922_P4/Copie+de+Extraction+cube+OLAP+-+14+aout+2024.xlsx`
- Nom local canonique : `resources/extraction-cube-olap-2024-08-14.xlsx`
- Le fichier n'est pas versionné : `resources/*.xlsx` est dans `.gitignore`.
- S'il est déjà présent dans `resources/`, il est réutilisé. Sinon, le script le télécharge avec `requests` et un timeout, puis l'enregistre sous son nom local canonique.

Le classeur contient 5 feuilles, qui correspondent à 5 tables brutes :

| Feuille | Table `raw` | Colonnes | Lignes |
| --- | --- | --- | --- |
| `Vente Détail` | `raw.vente_detail` | 6 | 41 377 |
| `Produits` | `raw.produits` | 5 | 18 040 |
| `Clients` | `raw.clients` | 2 | 2 297 |
| `Calendrier` | `raw.calendrier` | 8 | 1 999 |
| `Employé` | `raw.employe` | 7 | 56 |

### Choix pour l'import brut

- **Une table par feuille**, nommée en minuscules sans accent.
- **Colonnes d'origine conservées telles quelles**, y compris les majuscules, espaces et l'orthographe `CUSTUMER_ID`. En SQL, les noms qui contiennent des majuscules ou des espaces doivent être mis entre guillemets, par exemple `SELECT "Date achat" FROM raw.vente_detail;`.
- **Toutes les colonnes sont de type `text`** : aucune conversion de date ou de nombre n'est faite dans `raw`. Les entiers sont écrits sans décimale inutile et les dates restent des numéros de série Excel (`45518` pour le 14/08/2024). Les conversions sont faites explicitement dans `olap`.
- **Colonnes et lignes vides ignorées** : les colonnes sans en-tête et les lignes entièrement vides ne sont pas importées. Les cellules vides deviennent `NULL`.
- **Aucune contrainte** dans `raw` : pas de clé primaire, pas de clé étrangère, pas de typage métier.

### Reproductibilité

Le script [src/ingestion/import_raw.py](src/ingestion/import_raw.py), exposé par la cible `make import`, est le point d'entrée unique. À chaque exécution, il :

1. récupère le classeur source : s'il est déjà présent dans `resources/`, il est réutilisé ; sinon il est téléchargé ;
2. lit les 5 feuilles en conservant les valeurs brutes ;
3. crée la base `poc_olap` si elle n'existe pas ;
4. recrée entièrement le schéma `raw` et charge les 5 tables dans une transaction ;
5. vérifie le nombre de lignes chargées par rapport au nombre de lignes lues ;
6. laisse le schéma `olap` intact.

En cas d'erreur pendant l'import, la transaction est annulée et l'état précédent de `raw` est conservé. Une deuxième exécution produit donc le même résultat, sans doublon.

La cible `make create-olap` exécute [sql/olap/create_tables.sql](sql/olap/create_tables.sql). Elle recrée le schéma `olap` et ses quatre tables dans une transaction, sans modifier `raw`. Toute donnée déjà présente dans `olap` est supprimée.

La cible `make load-olap` dépend de `make create-olap` : elle recrée les quatre tables vides, puis exécute [sql/olap/load_data.sql](sql/olap/load_data.sql) dans une transaction pour les charger depuis `raw`. Les dimensions sont chargées avant `sales` pour respecter les clés étrangères : `customers` depuis `raw.clients`, `employees` depuis `raw.employe` (pseudonyme attribué par ordre croissant d'`id`), `products` depuis `raw.produits`, puis `sales` depuis `raw.vente_detail`. Les dates sont converties avec `DATE '1899-12-30' + CAST(colonne_source AS INTEGER)`, en tenant compte du faux 29 février 1900 introduit par Excel. La table `raw.calendrier` n'est pas reprise dans `olap`. Une exécution directe du script sur des tables déjà remplies échouerait sur les clés primaires ; la cible Make recrée les tables avant de charger. Le chargement est rejouable et produit le même résultat, sans doublon. Le schéma `raw` n'est pas modifié. Si le chargement échoue, ses insertions sont annulées, mais les données `olap` précédentes ont déjà été supprimées par la recréation des tables.

## Structure du projet

| Dossier | Rôle |
| --- | --- |
| `src/` | Code Python exécutable ; l'ingestion des données se trouve dans `src/ingestion/`. |
| `sql/` | Scripts SQL exécutés sur PostgreSQL : `sql/audit/` pour les vérifications, `sql/olap/` pour la création et le chargement du modèle et `sql/queries/` pour les requêtes métier. |
| `docs/` | Documentation et analyses du projet, dont [les résultats du chiffre d'affaires](docs/queries/revenue.md). |
| `resources/` | Fichiers fournis ou téléchargés, conservés comme sources. |
| `deliverables/` | Livrables finaux OpenClassrooms, créé au moment de leur préparation. |

```text
.
├── .env.example
├── .gitignore
├── Makefile
├── README.md
├── compose.yml
├── deliverables/                             (non versionné, rempli par l'export PDF du deck)
├── docs/
│   ├── README.md
│   ├── architecture/
│   │   ├── architecture.mmd
│   │   ├── architecture.png
│   │   ├── architecture.svg
│   │   └── README.md
│   └── data/
│       ├── raw/
│       │   ├── dictionnaire-donnees.xlsx
│       │   ├── relations.mmd
│       │   ├── relations.png
│       │   ├── relations.svg
│       │   └── README.md
│       ├── olap/
│       │   ├── README.md
│       │   ├── schema-relationnel.mmd
│       │   ├── schema-relationnel.png
│       │   └── schema-relationnel.svg
│       └── queries/
│           └── revenue.md
├── package-lock.json
├── package.json
├── pyproject.toml
├── uv.lock
├── presentation/
│   ├── index.html                            (16 slides reveal.js)
│   ├── css/
│   │   └── theme/charte.css                   (thème charte du deck)
│   ├── src/
│   │   └── main.js                           (imports JS des polices @fontsource)
│   ├── dist/                                 (non versionné : build esbuild des polices)
│   ├── assets/
│   │   └── diagrams/                         (architecture.svg + aperçus charte : relations et olap)
│   ├── scripts/
│   │   └── copy-slides-vendor.mjs
│   └── vendor/                               (non versionné : copie reveal.js, make slides-vendor)
├── sql/
│   ├── audit/
│   │   ├── olap_verifications.sql
│   │   └── raw_verifications.sql
│   ├── olap/
│   │   ├── create_tables.sql
│   │   └── load_data.sql
│   └── queries/
│       └── revenue_queries.sql
├── src/
│   └── ingestion/
│       └── import_raw.py
└── resources/
    ├── extraction-cube-olap-2024-08-14.xlsx   (téléchargé, ignoré par git)
    ├── schema-architecture.jpg
    └── template-support-presentation.pptx
```

Les livrables finaux seront placés dans `deliverables/` au moment de leur préparation.

## Support de présentation

Le support de présentation est reconstruit en [reveal.js](https://revealjs.com) à partir du template OpenClassrooms `resources/template-support-presentation.pptx` : mêmes gabarits (couverture, section, contenu), polices Montserrat et Lato, palette bleu `#058DC7`, bandes diagonales décoratives, format 16:9. Il fonctionne entièrement hors ligne : reveal.js est copié dans `presentation/vendor/` et les polices Montserrat et Lato sont importées en JS depuis les paquets npm `@fontsource` installés localement, puis assemblées par esbuild — aucune requête réseau. `presentation/vendor/` et `presentation/dist/` ne sont pas versionnés : tout est régénéré par `make slides-vendor`.

Les 16 slides suivent le déroulé du template : mission, analyse de la base (architecture, dictionnaire, schéma relationnel), prototype, requêtes SQL avec les résultats réels du 14 août 2024, puis les slides d'analyse des logs et de recommandations — pour l'instant des gabarits vides clairement marqués « À compléter », en attente des missions 2 et 3.

Les slides remplies de la mission 1 sont écrites pour l'équipe métier : résultats et messages clés, sans choix techniques. Ceux-ci vivent dans les notes présentateur (touche `S`), qui portent le discours de soutenance de chaque slide — orienté mission, fluide et aéré, les termes techniques expliqués à leur première occurrence.

```bash
npm install         # installe reveal.js, les polices @fontsource et esbuild
make slides-vendor  # copie reveal.js et construit les polices
make slides         # sert le deck sur http://localhost:4173/ (127.0.0.1)
```

Le deck est alors sur http://localhost:4173/.

Export PDF (`make slides-pdf`) : la cible ouvre le deck en mode impression
reveal.js (`index.html?print-pdf`) dans le navigateur ; dans la boîte de
dialogue d'impression, destination « Enregistrer au format PDF », marges à
« aucune », « graphiques d'arrière-plan » cochés — reveal pose automatiquement
une taille de page 16:9. Enregistrer sous
`deliverables/support-audit-cube-olap.pdf`.

Détails :

- `presentation/index.html` : les 16 slides et la configuration reveal (numérotation, ancres, fragments, notes présentateur via la touche `S`).
- `presentation/css/theme/charte.css` : le thème charte, reconstitué depuis le XML du PPTX.
- `presentation/assets/diagrams/` : `architecture.svg` copié depuis `docs/`, plus deux vues simplifiées rendues par la CLI Mermaid aux couleurs de la charte (entités bleu `#058DC7`, lignes d'attributs alternant blanc et `#F3F3F3`, relations grises `#999999`, police Lato) : `relations-apercu.mmd` — tables et clés de jointure de l'extraction, slide 5 — et `schema-olap-apercu.mmd` — schéma `olap`, slide 6. Les schémas complets restent dans `docs/data/raw/` et `docs/data/olap/`. Après toute régénération (`npm run diagram:apercu`), incrémenter le `?v=` des balises `<img>` correspondantes dans `index.html` pour contourner le cache du navigateur.
- Netteté Safari/WebKit : reveal ajuste le deck avec un `transform: scale()` que WebKit rastérise une seule fois avant de le réduire au GPU — à échelle fractionnaire, tout le texte devient flou (Firefox et Chromium re-rastérisent, eux, à la taille finale). Un script en fin d'`index.html` remplace ce transform par un `zoom` CSS équivalent ; comme la fonction de layout de reveal réécrit les styles de `.slides` à chaque changement de slide, un `MutationObserver` reprend la main après chaque réécriture : la netteté tient à travers la navigation, les fragments, l'overview et les redimensionnements.
- `presentation/scripts/copy-slides-vendor.mjs` : copie les fichiers `dist` de reveal.js depuis `node_modules/` vers `presentation/vendor/`. À rejouer après `npm update`.
- Polices : `presentation/src/main.js` importe les CSS `@fontsource/montserrat` et `@fontsource/lato` (subsets latin et latin-ext, graisses 400/700 + italique), à la façon documentée par Fontsource. `npm run slides:fonts` (lancé par `make slides-vendor`) les assemble avec esbuild en `presentation/dist/main.css` et `presentation/dist/assets/` ; le HTML ne référence que ce fichier construit — `presentation/dist/` n'est pas versionné (`.gitignore`).
- Export PDF : `make slides-pdf` ouvre le deck en mode impression (`?print-pdf`) dans le navigateur ; l'impression (marges « aucune », « graphiques d'arrière-plan » activés) produit les 16 pages 16:9, à enregistrer dans `deliverables/` (non versionné : `.gitignore`).

## Diagrammes Mermaid

Les schémas sont écrits en Mermaid dans `docs/architecture/` et `docs/data/`, puis rendus avec la CLI Mermaid installée via npm.

Prérequis : Node.js et npm.

```bash
npm install                     # installe la CLI Mermaid
npm run diagram                 # génère tous les diagrammes
npm run diagram:architecture    # schéma de l'architecture de l'entreprise
npm run diagram:raw             # relations entre les tables de l'extraction
npm run diagram:olap            # schéma relationnel du schéma olap
npm run diagram:apercu          # aperçus du deck (relations et olap) aux couleurs de la charte
```

- Architecture : source `docs/architecture/architecture.mmd`, sorties `architecture.svg` et `architecture.png`, documentation `docs/architecture/README.md`.
- RAW : source `docs/data/raw/relations.mmd`, sorties `relations.svg` et `relations.png`, documentation `docs/data/raw/README.md`.
- OLAP : source `docs/data/olap/schema-relationnel.mmd`, sorties `schema-relationnel.svg` et `schema-relationnel.png`, documentation `docs/data/olap/README.md`.
- Aperçus du deck : sources `presentation/assets/diagrams/relations-apercu.mmd` et `schema-olap-apercu.mmd`, sorties SVG du même dossier — vues simplifiées aux couleurs de la charte (voir « Support de présentation »).

## Étapes suivantes

1. ~~Répondre aux questions d'Hugo avec des requêtes SQL~~ : fait, résultats dans [docs/queries/revenue.md](docs/queries/revenue.md) et intégrés aux slides 7 à 9 du support.
2. Intégrer `Logs.xlsx` et analyser les modifications de la base, puis compléter les slides 10 et 11 du support.
3. Ajouter les mesures correctives dans le prototype : clés étrangères, contraintes, triggers, procédures stockées, puis compléter les slides 12 à 15 du support.
