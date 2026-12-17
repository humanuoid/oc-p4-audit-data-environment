#!/usr/bin/env python3
"""Télécharge l'extraction OLAP et l'importe dans le schéma raw de poc_olap."""

import os
from datetime import datetime
from pathlib import Path

import openpyxl
import psycopg
import requests
from dotenv import load_dotenv
from openpyxl.utils.datetime import to_excel
from psycopg import sql

PROJECT_ROOT = Path(__file__).resolve().parents[1]
load_dotenv(PROJECT_ROOT / ".env")

SOURCE_URL = os.getenv("SOURCE_URL")
RAW_FILE = PROJECT_ROOT / "Resources" / "Extraction cube OLAP - 2024.08.14.xlsx"

# Feuille Excel -> table du schéma raw
SHEETS = {
    "Vente Détail": "vente_detail",
    "Produits": "produits",
    "Clients": "clients",
    "Calendrier": "calendrier",
    "Employé": "employe",
}


def format_number(number):
    return f"{number:,}".replace(",", " ")


def download_source():
    """Télécharge le classeur s'il n'est pas déjà présent localement."""
    if RAW_FILE.exists():
        return False, RAW_FILE.stat().st_size

    if not SOURCE_URL:
        raise SystemExit(
            "SOURCE_URL est absente. Copie .env.example vers .env "
            "puis renseigne l'URL source."
        )

    response = requests.get(SOURCE_URL, timeout=60)
    response.raise_for_status()
    RAW_FILE.parent.mkdir(parents=True, exist_ok=True)
    RAW_FILE.write_bytes(response.content)
    return True, len(response.content)


def cell_to_text(value):
    """Convertit une valeur Excel en texte, sans interprétation métier."""
    if value is None:
        return None
    if isinstance(value, datetime):
        # Excel stocke les dates comme un numéro de série (ex. 45518).
        serial = to_excel(value)
        return str(int(serial)) if serial.is_integer() else str(serial)
    if isinstance(value, float) and value.is_integer():
        return str(int(value))
    return str(value)


def read_workbook():
    """Lit les 5 feuilles et retourne {feuille: (en-têtes, lignes)}."""
    workbook = openpyxl.load_workbook(RAW_FILE, read_only=True, data_only=True)
    if set(workbook.sheetnames) != set(SHEETS):
        raise SystemExit(f"Feuilles inattendues dans le classeur : {workbook.sheetnames}")

    sheets = {}
    for sheet_name in SHEETS:
        rows = workbook[sheet_name].iter_rows(values_only=True)
        headers = list(next(rows))
        # Supprime les colonnes vides à droite (ex. Clients).
        while headers and headers[-1] is None:
            headers.pop()

        data = []
        for row in rows:
            values = row[: len(headers)]
            if all(value is None for value in values):
                continue
            data.append([cell_to_text(value) for value in values])
        sheets[sheet_name] = (headers, data)
    return sheets


def connection_params(dbname):
    return {
        "host": os.getenv("DB_HOST", "localhost"),
        "port": int(os.getenv("DB_PORT", "5432")),
        "user": os.getenv("DB_USER", "postgres"),
        "password": os.getenv("DB_PASSWORD", "postgres"),
        "dbname": dbname,
    }


def ensure_database(dbname):
    """Crée la base si elle n'existe pas et indique si elle a été créée."""
    last_error = None
    # La base postgres est la base de maintenance habituelle.
    # On essaie template1 si elle est absente.
    for maintenance_db in ("postgres", "template1"):
        try:
            with psycopg.connect(
                **connection_params(maintenance_db), autocommit=True
            ) as conn:
                with conn.cursor() as cur:
                    cur.execute(
                        "SELECT 1 FROM pg_database WHERE datname = %s",
                        (dbname,),
                    )
                    if cur.fetchone():
                        return False
                    cur.execute(
                        sql.SQL("CREATE DATABASE {}").format(sql.Identifier(dbname))
                    )
                    return True
        except psycopg.OperationalError as exc:
            last_error = exc

    raise SystemExit(
        "Connexion PostgreSQL impossible. Vérifie que Docker est démarré "
        f"(make up) et les variables DB_* du fichier .env.\n{last_error}"
    )


def import_raw(dbname, sheets):
    """Recrée le schéma raw et charge les feuilles dans des tables texte."""
    with psycopg.connect(**connection_params(dbname)) as conn:
        with conn.transaction():
            with conn.cursor() as cur:
                cur.execute("DROP SCHEMA IF EXISTS raw CASCADE")
                cur.execute("CREATE SCHEMA raw")
                cur.execute("CREATE SCHEMA IF NOT EXISTS olap")

                results = []
                for sheet_name, table_name in SHEETS.items():
                    headers, rows = sheets[sheet_name]
                    columns = sql.SQL(", ").join(
                        sql.SQL("{} text").format(sql.Identifier(header))
                        for header in headers
                    )
                    cur.execute(
                        sql.SQL("CREATE TABLE {}.{} ({})").format(
                            sql.Identifier("raw"),
                            sql.Identifier(table_name),
                            columns,
                        )
                    )

                    copy_query = sql.SQL("COPY {}.{} ({}) FROM STDIN").format(
                        sql.Identifier("raw"),
                        sql.Identifier(table_name),
                        sql.SQL(", ").join(
                            sql.Identifier(header) for header in headers
                        ),
                    )
                    with cur.copy(copy_query) as copy:
                        for row in rows:
                            copy.write_row(row)

                    cur.execute(
                        sql.SQL("SELECT count(*) FROM {}.{}").format(
                            sql.Identifier("raw"),
                            sql.Identifier(table_name),
                        )
                    )
                    count = cur.fetchone()[0]
                    if count != len(rows):
                        raise RuntimeError(
                            f"Écart de volume pour {sheet_name} : "
                            f"{count} lignes en base pour {len(rows)} lues."
                        )
                    results.append((sheet_name, table_name, count))
    return results


def main():
    dbname = os.getenv("DB_NAME", "poc_olap")

    print("1/4 Récupération du classeur source...")
    downloaded, size = download_source()
    status = "téléchargé" if downloaded else "déjà présent, téléchargement ignoré"
    print(f"    {RAW_FILE.relative_to(PROJECT_ROOT)} : {status}")
    print(f"    Taille : {format_number(size)} octets")

    print("2/4 Lecture du classeur...")
    sheets = read_workbook()
    for sheet_name, (headers, rows) in sheets.items():
        print(
            f"    {sheet_name} : {format_number(len(rows))} lignes, "
            f"{len(headers)} colonnes"
        )

    print(f"3/4 Préparation de la base {dbname}...")
    created = ensure_database(dbname)
    print("    Base créée." if created else "    Base déjà présente.")

    print("4/4 Import dans le schéma raw...")
    results = import_raw(dbname, sheets)
    for sheet_name, table_name, count in results:
        print(f"    {sheet_name} -> raw.{table_name} : {format_number(count)} lignes")
    total = sum(count for _sheet, _table, count in results)
    print(f"Import terminé : {format_number(total)} lignes chargées.")


if __name__ == "__main__":
    main()
