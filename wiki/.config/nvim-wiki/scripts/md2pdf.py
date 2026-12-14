#!/usr/bin/env python3
"""Convierte Markdown de Obsidian/Zettelkasten a PDF usando pandoc + weasyprint."""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

CALLOUT_LABELS = {
    "abstract": "Resumen",
    "summary": "Resumen",
    "tldr": "Resumen",
    "cite": "Cita",
    "quote": "Cita",
    "tip": "Consejo",
    "hint": "Consejo",
    "note": "Nota",
    "important": "Importante",
    "warning": "Advertencia",
    "attention": "Atención",
    "caution": "Precaución",
    "danger": "Peligro",
    "error": "Error",
    "info": "Información",
}

IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".svg", ".bmp", ".avif"}
IMG_DIRS = ("00-assets", "assets", "img", "images")


def resolve_output_dir() -> Path:
    """Devuelve ~/Downloads si existe, si no ~/Descargas, o crea ~/Downloads."""
    home = Path.home()
    downloads = home / "Downloads"
    descargas = home / "Descargas"
    if downloads.is_dir():
        return downloads
    if descargas.is_dir():
        return descargas
    downloads.mkdir(parents=True, exist_ok=True)
    return downloads


def build_output_path(
    fmt: str,
    source_path: Path | None,
    selection: bool,
) -> Path:
    """Construye la ruta automática del PDF según origen, selección y formato."""
    out_dir = resolve_output_dir()
    if source_path is not None:
        stem = source_path.stem
        if stem == "_index" and source_path.parent.name:
            stem = source_path.parent.name
    else:
        stem = "nota"

    suffix_sel = "-seleccion" if selection else ""
    suffix_fmt = "-carta" if fmt == "letter" else "-movil"
    return out_dir / f"{stem}{suffix_sel}{suffix_fmt}.pdf"


def strip_frontmatter(text: str) -> str:
    """Elimina el bloque YAML frontmatter al inicio del archivo si existe."""
    lines = text.splitlines(keepends=True)
    if not lines or lines[0].strip() != "---":
        return text
    for idx in range(1, len(lines)):
        if lines[idx].strip() in ("---", "..."):
            return "".join(lines[idx + 1 :])
    return text


def resolve_asset_path(
    target: str,
    note_dir: Path | None,
    vault_dir: Path | None,
) -> str:
    """Busca una imagen local en la nota o carpetas de assets del vault."""
    clean = target.strip()
    if re.match(r"^https?://", clean, re.IGNORECASE):
        return clean

    search_roots: list[Path] = []
    if note_dir is not None:
        search_roots.append(note_dir)
        for sub in IMG_DIRS:
            search_roots.append(note_dir / sub)
    if vault_dir is not None:
        for sub in IMG_DIRS:
            search_roots.append(vault_dir / sub)
        search_roots.append(vault_dir)

    for root in search_roots:
        candidate = root / clean
        if candidate.is_file():
            return candidate.resolve().as_uri()

    return clean


def convert_inline_links(
    line: str,
    note_dir: Path | None,
    vault_dir: Path | None,
) -> str:
    """Convierte ![[imagen]] y [[wikilinks]] fuera de código inline."""
    code_spans: list[str] = []

    def hold_code(match: re.Match[str]) -> str:
        code_spans.append(match.group(0))
        return f"\x00CODE{len(code_spans) - 1}\x00"

    # Protege segmentos `...` o ``...``
    protected = re.sub(r"(`+)([^`]|(?<!`)\1)*?\1", hold_code, line)

    def repl_embed(match: re.Match[str]) -> str:
        inner = match.group(1)
        target, *rest = inner.split("|", 1)
        alt = ""
        if rest and not rest[0].strip().isdigit():
            alt = rest[0].strip()
        ext = Path(target.strip()).suffix.lower()
        if ext in IMAGE_EXTS or ext == "":
            resolved = resolve_asset_path(target, note_dir, vault_dir)
            return f"![{alt}]({resolved})"
        label = alt or Path(target.strip()).stem
        return label

    protected = re.sub(r"!\[\[([^\]]+)\]\]", repl_embed, protected)

    def repl_wikilink(match: re.Match[str]) -> str:
        inner = match.group(1)
        # Soporta wikilinks con barra escapada dentro de tablas: [[archivo\|Desc]]
        if "\\|" in inner:
            _, label = inner.split("\\|", 1)
            return label.strip()
        if "|" in inner:
            _, label = inner.split("|", 1)
            return label.strip()
        if "#" in inner:
            target_part, anchor = inner.split("#", 1)
            base = Path(target_part.strip()).stem if target_part.strip() else ""
            anchor_clean = anchor.strip()
            return f"{base} ({anchor_clean})" if base else anchor_clean
        return Path(inner.strip()).stem or inner.strip()

    protected = re.sub(r"\[\[([^\]]+)\]\]", repl_wikilink, protected)

    for idx, code in enumerate(code_spans):
        protected = protected.replace(f"\x00CODE{idx}\x00", code)
    return protected


def convert_callouts(lines: list[str]) -> list[str]:
    """Convierte callouts de Obsidian (> [!TIPO] Título) en fenced divs de Pandoc."""
    out: list[str] = []
    i = 0
    n = len(lines)
    fence_char: str | None = None
    fence_len = 0

    callout_re = re.compile(r"^(\s*)>\s*\[!([A-Za-z0-9_-]+)\][+-]?(?:\s+(.*))?$")

    while i < n:
        line = lines[i]
        fence_match = re.match(r"^\s*(```+|~~~+)", line)
        if fence_match:
            marker = fence_match.group(1)
            ch = marker[0]
            if fence_char is None:
                fence_char, fence_len = ch, len(marker)
            elif (
                ch == fence_char
                and len(marker) >= fence_len
                and re.match(rf"^\s*{re.escape(ch)}+\s*$", line)
            ):
                fence_char, fence_len = None, 0
            out.append(line)
            i += 1
            continue

        if fence_char is not None:
            out.append(line)
            i += 1
            continue

        cm = callout_re.match(line)
        if not cm:
            out.append(line)
            i += 1
            continue

        indent = cm.group(1)
        ctype = cm.group(2).lower()
        raw_title = (cm.group(3) or "").strip()
        title = raw_title if raw_title else CALLOUT_LABELS.get(ctype, ctype.capitalize())

        # Recolectar líneas consecutivas del mismo callout con la misma indentación
        body_re = re.compile(rf"^{re.escape(indent)}>(?: ?(.*))?$")
        body_lines: list[str] = []
        i += 1
        while i < n:
            bm = body_re.match(lines[i])
            if not bm:
                break
            body_lines.append(bm.group(1) or "")
            i += 1

        # Evita choque si el cuerpo ya contiene bloques :::
        fence_colons = "::::"
        out.append(f"{indent}{fence_colons} {{.callout .callout-{ctype}}}")
        out.append(f"{indent}::: {{.callout-title}}")
        out.append(f"{indent}{title}")
        out.append(f"{indent}:::")
        if body_lines:
            out.append("")
            for bl in body_lines:
                out.append(f"{indent}{bl}" if bl else "")
        out.append(f"{indent}{fence_colons}")
        continue

    return out


def preprocess_markdown(
    raw_text: str,
    note_dir: Path | None,
    vault_dir: Path | None,
) -> str:
    """Aplica todas las transformaciones respetando bloques de código."""
    text = strip_frontmatter(raw_text)
    lines = text.splitlines()

    processed_lines: list[str] = []
    fence_char: str | None = None
    fence_len = 0

    for line in lines:
        fence_match = re.match(r"^\s*(```+|~~~+)", line)
        if fence_match:
            marker = fence_match.group(1)
            ch = marker[0]
            if fence_char is None:
                fence_char, fence_len = ch, len(marker)
            elif (
                ch == fence_char
                and len(marker) >= fence_len
                and re.match(rf"^\s*{re.escape(ch)}+\s*$", line)
            ):
                fence_char, fence_len = None, 0
            processed_lines.append(line)
            continue

        if fence_char is not None:
            processed_lines.append(line)
        else:
            processed_lines.append(convert_inline_links(line, note_dir, vault_dir))

    processed_lines = convert_callouts(processed_lines)
    return "\n".join(processed_lines) + "\n"


def render_pdf(
    markdown_text: str,
    css_path: Path,
    output_pdf: Path,
    base_dir: Path,
    doc_title: str,
) -> None:
    """Ejecuta pandoc -> weasyprint para producir el archivo PDF."""
    pandoc_bin = shutil.which("pandoc")
    weasyprint_bin = shutil.which("weasyprint")
    if not pandoc_bin:
        raise RuntimeError("No se encontró 'pandoc' en el PATH.")
    if not weasyprint_bin:
        raise RuntimeError("No se encontró 'weasyprint' en el PATH.")

    pandoc_cmd = [
        pandoc_bin,
        "-f",
        "markdown+task_lists+pipe_tables+fenced_divs+strikeout+tex_math_dollars",
        "--standalone",
        f"--metadata=pagetitle:{doc_title}",
        f"--css={css_path}",
        "-t",
        "html5",
    ]

    p_res = subprocess.run(
        pandoc_cmd,
        input=markdown_text.encode("utf-8"),
        capture_output=True,
        check=False,
    )
    if p_res.returncode != 0:
        err = p_res.stderr.decode("utf-8", errors="replace").strip()
        raise RuntimeError(f"Error en pandoc: {err}")

    output_pdf.parent.mkdir(parents=True, exist_ok=True)
    weasy_cmd = [
        weasyprint_bin,
        "--base-url",
        base_dir.resolve().as_uri() + "/",
        "-",
        str(output_pdf),
    ]

    w_res = subprocess.run(
        weasy_cmd,
        input=p_res.stdout,
        capture_output=True,
        check=False,
    )
    if w_res.returncode != 0:
        err = w_res.stderr.decode("utf-8", errors="replace").strip()
        raise RuntimeError(f"Error en weasyprint: {err}")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Exporta notas o selecciones Markdown a PDF (Carta o Móvil)."
    )
    parser.add_argument(
        "--format",
        required=True,
        choices=["letter", "mobile"],
        help="Formato de página: 'letter' (Carta) o 'mobile' (Teléfono vertical).",
    )
    parser.add_argument(
        "--input",
        type=Path,
        default=None,
        help="Archivo Markdown de entrada. Si se omite, lee desde stdin.",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=None,
        help="Ruta de salida del PDF. Por defecto usa ~/Downloads o ~/Descargas.",
    )
    parser.add_argument(
        "--source-path",
        type=Path,
        default=None,
        help="Ruta original de la nota (para nombrar el PDF y resolver imágenes al usar stdin).",
    )
    parser.add_argument(
        "--vault-dir",
        type=Path,
        default=None,
        help="Raíz del vault Zettelkasten para resolver imágenes en 00-assets/.",
    )
    parser.add_argument(
        "--selection",
        action="store_true",
        help="Añade el sufijo '-seleccion' al nombre automático del PDF.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()

    script_dir = Path(__file__).resolve().parent
    css_dir = script_dir.parent / "pdf"
    css_path = css_dir / ("letter.css" if args.format == "letter" else "mobile.css")
    if not css_path.is_file():
        print(f"No se encontró la hoja de estilos: {css_path}", file=sys.stderr)
        return 1

    if args.input is not None:
        if not args.input.is_file():
            print(f"No existe el archivo de entrada: {args.input}", file=sys.stderr)
            return 1
        raw_md = args.input.read_text(encoding="utf-8")
        source_path = args.source_path or args.input
    else:
        raw_md = sys.stdin.read()
        source_path = args.source_path

    if not raw_md.strip():
        print("El contenido Markdown a exportar está vacío.", file=sys.stderr)
        return 1

    note_dir = source_path.resolve().parent if source_path is not None else Path.cwd()
    vault_dir = args.vault_dir.resolve() if args.vault_dir is not None else None
    base_dir = note_dir

    output_pdf = (
        args.output.expanduser()
        if args.output is not None
        else build_output_path(args.format, source_path, args.selection)
    )

    doc_title = (
        source_path.parent.name
        if source_path is not None and source_path.stem == "_index"
        else (source_path.stem if source_path is not None else "Nota")
    )

    try:
        clean_md = preprocess_markdown(raw_md, note_dir, vault_dir)
        render_pdf(clean_md, css_path, output_pdf, base_dir, doc_title)
    except Exception as exc:
        print(str(exc), file=sys.stderr)
        return 1

    print(str(output_pdf))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
