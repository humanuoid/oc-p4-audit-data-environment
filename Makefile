-include .env

DB_NAME ?= poc_olap
DB_USER ?= postgres
PSQL = docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1

.DEFAULT_GOAL := help
.PHONY: help env install up download create-raw import-raw import create-olap load-ph1 check-ph1 load-ph2 check-ph2 load-ph3 analyze-ph3 demo-ph3 reset-audit load-olap slides slides-vendor slides-pdf docs docs-build report-pdf

help: ## Affiche cette aide
	@awk 'BEGIN {FS = ":.*## "}; /^[a-zA-Z0-9_-]+:.*## / {printf "  %-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

env: ## Crée le fichier .env s'il est absent
	@test -f .env || (cp .env.example .env && echo ".env créé depuis .env.example")

install: ## Installe les dépendances Python avec uv
	uv sync

up: ## Démarre PostgreSQL et pgAdmin avec Docker
	docker compose up -d --wait

download: env install up ## Crée .env, installe les dépendances, démarre Docker et télécharge les classeurs
	uv run python src/ingestion/download_sources.py

create-raw: env up ## Recrée le schéma raw et crée ses 6 tables
	$(PSQL) < sql/ph1/01_create_raw_tables.sql

import-raw: download create-raw ## Charge les données des classeurs dans le schéma raw
	uv run python src/ingestion/import_raw.py

import: import-raw ## Télécharge les sources, recrée raw et importe les données

create-olap: env up ## PH1 : recrée le schéma olap de base et ses 5 tables
	$(PSQL) < sql/ph1/02_create_olap_tables.sql

load-ph1: create-olap ## PH1 : recrée olap de base, nettoie audit et charge les données métier
	$(PSQL) < sql/ph1/00_reset_audit_schema.sql
	$(PSQL) < sql/ph1/03_load_olap_data.sql

check-ph1: env up ## PH1 : contrôles raw, contrôle OLAP et requêtes de chiffre d'affaires
	$(PSQL) < sql/ph1/04_verify_raw_data.sql
	$(PSQL) < sql/ph1/05_verify_olap_data.sql
	$(PSQL) < sql/ph1/06_query_revenue.sql

load-ph2: load-ph1 ## PH2 : reconstruit PH1, charge les logs et crée les vues d'audit
	$(PSQL) < sql/ph2/01_load_historical_logs.sql
	$(PSQL) < sql/ph2/02_create_late_integration_views.sql

check-ph2: env up ## PH2 : contrôles des logs, des tickets et analyse de l'intégration tardive
	$(PSQL) < sql/ph2/03_verify_historical_logs.sql
	$(PSQL) < sql/ph2/04_verify_log_anomalies.sql
	$(PSQL) < sql/ph2/05_verify_tickets.sql
	$(PSQL) < sql/ph2/06_analyze_late_integration.sql

load-ph3: load-ph2 ## PH3 : reconstruit PH2 puis applique toutes les mesures correctives
	$(PSQL) < sql/ph3/01_alter_tables.sql
	$(PSQL) < sql/ph3/02_create_audit_views.sql
	$(PSQL) < sql/ph3/03_create_triggers.sql
	$(PSQL) < sql/ph3/04_update_product_price.sql
	$(PSQL) < sql/ph3/05_insert_sale.sql
	$(PSQL) < sql/ph3/06_delete_employee.sql

analyze-ph3: env up ## PH3 : restitue la vue unique des alertes en lecture seule
	$(PSQL) < sql/ph3/07_analyze_alerts.sql

demo-ph3: env up ## PH3 : joue les scénarios de démonstration valides et invalides
	$(PSQL) < sql/ph3/08_demo_operations.sql

reset-audit: env up ## Reconstruit les objets audit et réapplique PH3 sans supprimer olap.logs
	$(PSQL) < sql/ph1/00_reset_audit_schema.sql
	$(PSQL) < sql/ph3/01_alter_tables.sql
	$(PSQL) < sql/ph3/02_create_audit_views.sql
	$(PSQL) < sql/ph3/03_create_triggers.sql
	$(PSQL) < sql/ph3/04_update_product_price.sql
	$(PSQL) < sql/ph3/05_insert_sale.sql
	$(PSQL) < sql/ph3/06_delete_employee.sql

load-olap: load-ph3 ## Reconstruit tout le prototype, de la PH1 à la PH3

slides: ## Sert le support de présentation reveal.js sur http://localhost:4173/
	@test -f presentation/vendor/reveal/reveal.js && test -f presentation/dist/main.css \
		|| { echo "Le deck n'est pas préparé : lance d'abord make slides-vendor."; exit 1; }
	npm run slides

slides-vendor: ## Prépare le deck : copie reveal.js et construit les polices
	npm run slides:vendor
	npm run slides:fonts

slides-pdf: ## Ouvre le deck prêt pour l'export PDF (?print-pdf) dans le navigateur
	@curl -sf -o /dev/null http://localhost:4173/ \
		|| { echo "Le serveur du deck n'est pas lancé : lance d'abord make slides."; exit 1; }
	@open "http://localhost:4173/index.html?print-pdf"
	@echo ""
	@echo "Dans le navigateur : Cmd+P, destination « Enregistrer au format PDF »"
	@echo "  - marges : aucune"
	@echo "  - cocher « graphiques d'arrière-plan »"
	@echo "Enregistrer sous deliverables/support-audit-cube-olap.pdf"

docs: ## Copie les scripts SQL pour le wiki, puis sert le wiki sur http://localhost:8000/
	rm -rf docs/sql && cp -R sql docs/sql
	uv run mkdocs serve

docs-build: ## Génère le wiki statique dans site/ (ouvrable hors ligne)
	rm -rf docs/sql && cp -R sql docs/sql
	uv run mkdocs build
	@echo "Wiki généré : ouvrir site/index.html"

report-pdf: ## Exporte le rapport d'audit en PDF dans deliverables/
	uv run python src/report/export_pdf.py
