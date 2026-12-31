"""Exporte le rapport d'audit Markdown du wiki vers un PDF paginé.

La mise en page reprend la structure du modèle Word fourni : page de garde,
sommaire, puis les neuf sections du rapport avec une pagination en pied de
page. Le rendu HTML est imprimé par Google Chrome en mode headless.
"""

from __future__ import annotations

import argparse
import html
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

import markdown

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_SOURCE = ROOT / "docs" / "audit-report.md"
DEFAULT_OUTPUT = (
    ROOT / "deliverables" / "Monin_Emmanuel_1_rapport-audit_122026.pdf"
)
CSS_FILE = Path(__file__).with_name("report.css")


def parse_front_matter(text: str) -> tuple[dict[str, str], str]:
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        return {}, text

    for index in range(1, len(lines)):
        if lines[index].strip() == "---":
            metadata: dict[str, str] = {}
            for line in lines[1:index]:
                if ":" not in line:
                    continue
                key, value = line.split(":", 1)
                metadata[key.strip()] = value.strip().strip("\"'")
            return metadata, "\n".join(lines[index + 1 :]).lstrip("\n")

    return {}, text


def extract_title(body: str) -> tuple[str, str]:
    match = re.search(r"^#\s+(.+?)\s*$", body, flags=re.MULTILINE)
    if not match:
        return "", body
    title = match.group(1).strip()
    body = body[: match.start()] + body[match.end() :]
    return title, body.lstrip("\n")


def iter_toc_tokens(tokens: list[dict]) -> list[dict]:
    entries: list[dict] = []
    for token in tokens:
        entries.append(token)
        entries.extend(iter_toc_tokens(token.get("children", [])))
    return entries


def strip_local_links(html_text: str) -> str:
    """Transforme les liens locaux en texte pour éviter des URL temporaires."""

    def replace(match: re.Match[str]) -> str:
        target, label = match.group(1), match.group(2)
        if target.startswith(("http://", "https://", "mailto:", "#")):
            return match.group(0)
        return f'<span class="local-ref">{label}</span>'

    return re.sub(
        r'<a href="([^"]+)">(.*?)</a>',
        replace,
        html_text,
        flags=re.DOTALL,
    )


def build_html(source: Path, css: str) -> str:
    metadata, body = parse_front_matter(source.read_text(encoding="utf-8"))
    heading_title, body = extract_title(body)
    title = metadata.get("title") or heading_title
    subtitle = metadata.get("subtitle", "")
    client = metadata.get("client", "")
    author = metadata.get("author", "")
    version = metadata.get("version", "")
    date = metadata.get("date", "")

    converter = markdown.Markdown(
        extensions=["extra", "sane_lists", "toc"],
        extension_configs={"toc": {"permalink": False, "toc_depth": "2-2"}},
    )
    body_html = strip_local_links(converter.convert(body))

    toc_items = [
        token for token in iter_toc_tokens(converter.toc_tokens) if token["level"] == 2
    ]
    toc_html = "\n".join(
        f'<li><a href="#{html.escape(token["id"], quote=True)}">'
        f'{html.escape(token["name"])}</a></li>'
        for token in toc_items
    )

    meta_left = client
    if author:
        meta_left = f"{meta_left} · {author}" if meta_left else author
    meta_right = " · ".join(part for part in (version, date) if part)

    return f"""<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)}</title>
<style>
{css}
</style>
</head>
<body>
  <section class="cover">
    <div class="cover-band">
      <p class="cover-kicker">{html.escape(client)}</p>
      <h1>{html.escape(title)}</h1>
      <p class="cover-subtitle">{html.escape(subtitle)}</p>
    </div>
    <div class="cover-footer">
      <p>{html.escape(meta_left)}</p>
      <p>{html.escape(meta_right)}</p>
    </div>
  </section>
  <section class="toc-page">
    <h2>Sommaire</h2>
    <ul class="report-toc">
      {toc_html}
    </ul>
  </section>
  <main class="report-body">
    {body_html}
  </main>
</body>
</html>
"""


def find_chrome() -> str:
    env_bin = os.environ.get("CHROME_BIN")
    if env_bin and Path(env_bin).exists():
        return env_bin

    mac_path = Path("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
    if mac_path.exists():
        return str(mac_path)

    for name in (
        "google-chrome",
        "google-chrome-stable",
        "chromium",
        "chromium-browser",
        "chrome",
        "msedge",
    ):
        found = shutil.which(name)
        if found:
            return found

    raise RuntimeError(
        "Google Chrome ou Chromium est introuvable. Définir CHROME_BIN pour "
        "indiquer le chemin de l'exécutable."
    )


def export_pdf(source: Path, output: Path, keep_html: Path | None = None) -> None:
    source = source.resolve()
    output = output.resolve()
    if not source.exists():
        raise FileNotFoundError(f"Source introuvable : {source}")

    generated_html = build_html(source, CSS_FILE.read_text(encoding="utf-8"))
    output.parent.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="audit-report-") as temp_dir:
        temp_path = Path(temp_dir)
        html_path = keep_html.resolve() if keep_html else temp_path / "audit-report.html"
        html_path.parent.mkdir(parents=True, exist_ok=True)
        html_path.write_text(generated_html, encoding="utf-8")

        profile_dir = temp_path / "chrome-profile"
        command = [
            find_chrome(),
            "--headless",
            "--disable-gpu",
            "--no-first-run",
            "--no-default-browser-check",
            "--no-pdf-header-footer",
            f"--user-data-dir={profile_dir}",
            f"--print-to-pdf={output}",
            html_path.as_uri(),
        ]
        result = subprocess.run(
            command,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            text=True,
            check=False,
        )
        if result.returncode != 0 or not output.exists() or output.stat().st_size == 0:
            raise RuntimeError(
                "Échec de l'export PDF par Chrome :\n" + (result.stderr or "sortie vide")
            )

    print(f"PDF généré : {output} ({output.stat().st_size:,} octets)")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--source",
        type=Path,
        default=DEFAULT_SOURCE,
        help="Fichier Markdown source (défaut : docs/audit-report.md).",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=DEFAULT_OUTPUT,
        help=(
            "Fichier PDF de sortie (défaut : "
            "deliverables/Monin_Emmanuel_1_rapport-audit_122026.pdf)."
        ),
    )
    parser.add_argument(
        "--html",
        type=Path,
        default=None,
        help="Conserver le HTML intermédiaire à ce chemin.",
    )
    args = parser.parse_args()
    export_pdf(args.source, args.output, args.html)


if __name__ == "__main__":
    main()
