#!/usr/bin/env python3
"""Télécharge les classeurs source s'ils ne sont pas déjà dans resources/."""

import os
from pathlib import Path

import requests
from dotenv import load_dotenv

PROJECT_ROOT = Path(__file__).resolve().parents[2]
load_dotenv(PROJECT_ROOT / ".env")

RAW_FILE = PROJECT_ROOT / "resources" / "extraction-cube-olap-2024-08-14.xlsx"
LOGS_FILE = PROJECT_ROOT / "resources" / "extraction-logs-2024.08.14.xlsx"

# Variable d'environnement, URL et fichier local de destination.
SOURCES = [
    ("SOURCE_URL", os.getenv("SOURCE_URL"), RAW_FILE),
    ("LOGS_URL", os.getenv("LOGS_URL"), LOGS_FILE),
]


def format_number(number):
    return f"{number:,}".replace(",", " ")


def download_source(url, path, env_name):
    """Télécharge un classeur si nécessaire et retourne l'état et la taille."""
    if path.exists():
        return "déjà présent, téléchargement ignoré", path.stat().st_size

    if not url:
        raise SystemExit(
            f"{env_name} est absente. Copie .env.example vers .env "
            "puis renseigne l'URL source."
        )

    response = requests.get(url, timeout=60)
    response.raise_for_status()
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(response.content)
    return "téléchargé", len(response.content)


def main():
    print("Téléchargement des classeurs source...")
    for env_name, url, path in SOURCES:
        status, size = download_source(url, path, env_name)
        print(f"    {path.relative_to(PROJECT_ROOT)} : {status}")
        print(f"    Taille : {format_number(size)} octets")


if __name__ == "__main__":
    main()
