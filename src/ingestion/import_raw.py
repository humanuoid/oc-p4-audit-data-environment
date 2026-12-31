#!/usr/bin/env python3
"""Charge les classeurs Excel dans les tables du schéma raw de poc_olap.

Les tables doivent déjà exister : elles sont créées par
sql/ph1/01_create_raw_tables.sql (make create-raw). Le téléchargement des classeurs
est géré séparément par src/ingestion/download_sources.py (make download).
"""

import os
from datetime import datetime
from pathlib import Path

import openpyxl
import psycopg
from dotenv import load_dotenv
from openpyxl.utils.datetime import to_excel

PROJECT_ROOT = Path(__file__).resolve().parents[2]
load_dotenv(PROJECT_ROOT / ".env")

RAW_FILE = PROJECT_ROOT / "resources" / "extraction-cube-olap-2024-08-14.xlsx"
LOGS_FILE = PROJECT_ROOT / "resources" / "extraction-logs-2024.08.14.xlsx"

# Pour chaque classeur : feuille Excel -> table du schéma raw.
WORKBOOKS = [
    (
        RAW_FILE,
        {
            "Vente Détail": "vente_detail",
            "Produits": "produits",
            "Clients": "clients",
            "Calendrier": "calendrier",
            "Employé": "employe",
        },
    ),
    (
        LOGS_FILE,
        {
            "Logs": "logs",
        },
    ),
]


def format_number(number):
    return f"{number:,}".replace(",", " ")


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


def read_sheet(workbook, sheet_name):
    """Lit une feuille et retourne ses en-têtes et ses lignes en texte."""
    rows = workbook[sheet_name].iter_rows(values_only=True)
    headers = list(next(rows))
    # Supprime les colonnes vides à droite (ex. Clients, Logs).
    while headers and headers[-1] is None:
        headers.pop()

    data = []
    for row in rows:
        values = list(row[: len(headers)])
        if all(value is None for value in values):
            continue
        # Complète les lignes plus courtes (ex. DELETE des logs) avec NULL.
        while len(values) < len(headers):
            values.append(None)
        data.append([cell_to_text(value) for value in values])
    return headers, data


def quote_identifier(name):
    """Entoure un nom de colonne de guillemets SQL."""
    return '"' + name.replace('"', '""') + '"'


def import_table(cursor, table_name, headers, rows):
    """Charge une table raw avec COPY et vérifie le nombre de lignes."""
    columns = ", ".join(quote_identifier(header) for header in headers)
    copy_query = f"COPY raw.{table_name} ({columns}) FROM STDIN"
    with cursor.copy(copy_query) as copy:
        for row in rows:
            copy.write_row(row)

    cursor.execute(f"SELECT COUNT(*) FROM raw.{table_name}")
    count = cursor.fetchone()[0]
    if count != len(rows):
        raise RuntimeError(
            f"Écart de volume pour raw.{table_name} : "
            f"{count} lignes en base pour {len(rows)} lues."
        )
    return count


def main():
    dbname = os.getenv("DB_NAME", "poc_olap")

    for workbook_path, _sheets in WORKBOOKS:
        if not workbook_path.exists():
            raise SystemExit(
                f"Classeur introuvable : {workbook_path.name}. "
                "Lance make download."
            )

    print("Lecture des classeurs et import dans raw...")
    results = []
    with psycopg.connect(
        host=os.getenv("DB_HOST", "localhost"),
        port=int(os.getenv("DB_PORT", "5432")),
        user=os.getenv("DB_USER", "postgres"),
        password=os.getenv("DB_PASSWORD", "postgres"),
        dbname=dbname,
    ) as conn:
        with conn.transaction():
            with conn.cursor() as cur:
                for workbook_path, sheets in WORKBOOKS:
                    workbook = openpyxl.load_workbook(
                        workbook_path, read_only=True, data_only=True
                    )
                    if set(workbook.sheetnames) != set(sheets):
                        raise SystemExit(
                            f"Feuilles inattendues dans le classeur "
                            f"{workbook_path.name} : {workbook.sheetnames}"
                        )
                    for sheet_name, table_name in sheets.items():
                        headers, rows = read_sheet(workbook, sheet_name)
                        count = import_table(cur, table_name, headers, rows)
                        results.append((table_name, len(headers), count))
                    workbook.close()

    for table_name, columns, count in results:
        print(
            f"    raw.{table_name} : {format_number(count)} lignes, "
            f"{columns} colonnes"
        )
    total = sum(count for _table, _columns, count in results)
    print(f"Import terminé : {format_number(total)} lignes chargées.")


if __name__ == "__main__":
    main()
