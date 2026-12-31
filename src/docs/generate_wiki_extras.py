"""Génère les pages complémentaires du wiki MkDocs.

Ce script prépare deux éléments avant le rendu du site :

1. ``docs/journal.md`` : journal chronologique de l'enquête, construit à
   partir des métadonnées ``date``, ``phase`` et ``description`` déclarées
   dans l'en-tête YAML des fichiers Markdown de ``docs/``. Un fichier sans
   métadonnée ``date`` n'apparaît pas dans le journal.
2. ``docs/sql/`` : copie des scripts SQL du projet, pour que les liens du
   wiki (récrits vers ``../sql/...``) fonctionnent dans le site généré.

Ces deux éléments sont générés et ignorés par git : ne pas les éditer à la
main. Ils sont régénérés par ``make docs`` et ``make docs-build``.
"""

from __future__ import annotations

import re
import shutil
from datetime import date
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
DOCS_DIR = ROOT / "docs"
JOURNAL_PATH = DOCS_DIR / "journal.md"
SQL_SOURCE = ROOT / "sql"
SQL_MIRROR = DOCS_DIR / "sql"

H1_RE = re.compile(r"^#\s+(.+?)\s*$", re.MULTILINE)
MONTHS_FR = [
    "janvier", "février", "mars", "avril", "mai", "juin",
    "juillet", "août", "septembre", "octobre", "novembre", "décembre",
]
GENERATED_NOTE = (
    "<!-- Page générée par src/docs/generate_wiki_extras.py : "
    "ne pas éditer, elle est régénérée par `make docs`. -->"
)


def front_matter(text: str) -> dict:
    """Extrait l'en-tête YAML d'un fichier Markdown, ou un dict vide."""
    if not text.startswith("---\n"):
        return {}
    end = text.find("\n---", 4)
    if end == -1:
        return {}
    try:
        return yaml.safe_load(text[4:end]) or {}
    except yaml.YAMLError:
        return {}


def first_h1(text: str) -> str | None:
    match = H1_RE.search(text)
    return match.group(1).strip() if match else None


def load_entries() -> list[dict]:
    """Collecte les pages de docs/ qui déclarent une date d'enquête."""
    entries = []
    for path in sorted(DOCS_DIR.rglob("*.md")):
        text = path.read_text(encoding="utf-8")
        meta = front_matter(text)
        entry_date = meta.get("date")
        if not isinstance(entry_date, date):
            continue  # pas de date : page hors journal (accueil, plan, etc.)
        title = first_h1(text) or path.stem
        entries.append(
            {
                "date": entry_date,
                "phase": str(meta.get("phase", "")).strip(),
                "description": str(meta.get("description", "")).strip(),
                "title": title,
                "link": path.relative_to(DOCS_DIR).as_posix(),
            }
        )
    entries.sort(key=lambda e: (e["date"], e["phase"], e["title"]))
    return entries


def date_fr(value: date) -> str:
    return f"{value.day} {MONTHS_FR[value.month - 1]} {value.year}"


def write_journal(entries: list[dict]) -> None:
    lines = [
        "# Journal de l'enquête",
        "",
        GENERATED_NOTE,
        "",
        "Chronologie des documents produits pendant l'audit. Cette page est "
        "générée à partir des métadonnées `date`, `phase` et `description` de "
        "chaque fichier Markdown : ajouter un fichier avec ces trois clés le "
        "fait apparaître ici au prochain `make docs`.",
        "",
    ]
    current_date = None
    current_phase = None
    for entry in entries:
        if entry["date"] != current_date:
            current_date = entry["date"]
            current_phase = None
            lines += ["", f"## {date_fr(entry['date'])}", ""]
        if entry["phase"] != current_phase:
            current_phase = entry["phase"]
            if entry["phase"]:
                lines += ["", f"### {entry['phase']}", ""]
        bullet = f"- **[{entry['title']}]({entry['link']})**"
        description = entry["description"].rstrip(".")
        if description:
            bullet += f" — {description}."
        lines.append(bullet)
    lines.append("")
    JOURNAL_PATH.write_text("\n".join(lines).rstrip() + "\n", encoding="utf-8")


def mirror_sql() -> int:
    """Recopie sql/ dans docs/sql/ pour que les liens du wiki résolvent."""
    if SQL_MIRROR.exists():
        shutil.rmtree(SQL_MIRROR)
    shutil.copytree(SQL_SOURCE, SQL_MIRROR)
    return sum(1 for p in SQL_MIRROR.rglob("*.sql"))


def main() -> None:
    entries = load_entries()
    if not entries:
        raise SystemExit("Aucun fichier Markdown avec une métadonnée date : le journal serait vide.")
    write_journal(entries)
    sql_count = mirror_sql()
    print(f"docs/journal.md généré : {len(entries)} entrées.")
    print(f"docs/sql/ recopié : {sql_count} scripts SQL.")


if __name__ == "__main__":
    main()
