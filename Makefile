.DEFAULT_GOAL := help
.PHONY: help env install up import

help: ## Affiche cette aide
	@awk 'BEGIN {FS = ":.*## "}; /^[a-zA-Z_-]+:.*## / {printf "  %-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

env: ## Crée le fichier .env s'il est absent
	@test -f .env || (cp .env.example .env && echo ".env créé depuis .env.example")

install: ## Installe les dépendances Python avec uv
	uv sync

up: ## Démarre PostgreSQL et pgAdmin avec Docker
	docker compose up -d --wait

import: env install up ## Crée .env, installe les dépendances, démarre Docker et importe les données
	uv run python scripts/import_raw.py
