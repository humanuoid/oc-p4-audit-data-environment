-include .env

DB_NAME ?= poc_olap
DB_USER ?= postgres

.DEFAULT_GOAL := help
.PHONY: help env install up download create-raw import-raw import create-olap load-olap create-late-integration-views analyze-late-integration audit-sql slides slides-vendor slides-pdf docs docs-build report-pdf

help: ## Affiche cette aide
	@awk 'BEGIN {FS = ":.*## "}; /^[a-zA-Z_-]+:.*## / {printf "  %-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

env: ## Crée le fichier .env s'il est absent
	@test -f .env || (cp .env.example .env && echo ".env créé depuis .env.example")

install: ## Installe les dépendances Python avec uv
	uv sync

up: ## Démarre PostgreSQL et pgAdmin avec Docker
	docker compose up -d --wait

download: env install up ## Crée .env, installe les dépendances, démarre Docker et télécharge les classeurs
	uv run python src/ingestion/download_sources.py

create-raw: env up ## Recrée le schéma raw et crée ses 6 tables
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/raw/create_tables.sql

import-raw: download create-raw ## Charge les données des classeurs dans le schéma raw
	uv run python src/ingestion/import_raw.py

import: import-raw ## Télécharge les sources, recrée raw et importe les données

create-olap: env up ## Recrée le schéma olap et crée ses tables
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/olap/create_tables.sql

load-olap: create-olap ## Recrée olap, charge raw et crée les vues avant/après intégration tardive
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/olap/load_data.sql
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/audit/late_integration_views.sql

create-late-integration-views: env up ## Crée les vues SQL avant/après de l'intégration tardive
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/audit/late_integration_views.sql

analyze-late-integration: create-late-integration-views ## Rejoue l'analyse SQL avant/après de l'intégration tardive
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/audit/late_integration_analysis.sql

audit-sql: env up ## Rejoue les contrôles SQL en lecture seule sur une base chargée
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/audit/raw_verifications.sql
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/audit/olap_verifications.sql
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/audit/ticket_verifications.sql
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/audit/logs_verifications.sql
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/audit/late_integration_analysis.sql
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < sql/queries/revenue_queries.sql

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
