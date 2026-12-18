-include .env

DB_NAME ?= poc_olap
DB_USER ?= postgres

.DEFAULT_GOAL := help
.PHONY: help env install up import create-olap load-olap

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

create-olap: env up ## Recrée le schéma olap et crée ses tables
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < docs/data/OLAP/create_tables.sql

load-olap: create-olap ## Recrée le schéma olap et charge ses données depuis raw
	docker compose exec -T postgres psql -U "$(DB_USER)" -d "$(DB_NAME)" -v ON_ERROR_STOP=1 < docs/data/OLAP/load_data.sql
