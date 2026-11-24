"""Markdown-to-HTML and headless Chromium HTML-to-PDF conversion pipeline."""

from __future__ import annotations

import html
import os
import re
import shutil
import subprocess
import tempfile
from dataclasses import dataclass
from pathlib import Path

import markdown

from md2pdf.styles import ThemeName, build_stylesheet

ALERT_RE = re.compile(
    r"^>\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*\n((?:>.*\n?)*)",
    re.IGNORECASE | re.MULTILINE,
)

BROWSER_ENV_VAR = "MD2PDF_BROWSER"
PANDOC_ENV_VAR = "MD2PDF_PANDOC"

DEFAULT_WINDOWS_BROWSERS: tuple[str, ...] = (
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
)

BROWSER_COMMANDS: tuple[str, ...] = (
    "chrome",
    "google-chrome",
    "chromium",
    "chromium-browser",
    "msedge",
    "microsoft-edge",
)


class ConversionError(RuntimeError):
    """Raised when Markdown-to-PDF conversion fails."""


@dataclass(frozen=True)
class RenderOptions:
    """Configuration options controlling Markdown-to-PDF output."""

    theme: ThemeName = "github"
    toc: bool = False
    header_footer: bool = False
    landscape: bool = False
    extra_css: str | None = None
    title: str | None = None
    prefer_pandoc: bool = True


def find_browser(explicit_path: str | None = None) -> Path:
    """Locate a Chromium-based browser executable (Chrome, Edge, or Chromium)."""
    candidates: list[str] = []
    if explicit_path:
        candidates.append(explicit_path)
    env_browser = os.environ.get(BROWSER_ENV_VAR)
    if env_browser:
        candidates.append(env_browser)

    for candidate in candidates:
        resolved = shutil.which(candidate) or candidate
        path = Path(resolved)
        if path.is_file():
            return path
        raise ConversionError(f"Configured browser executable not found: {candidate}")

    for cmd in BROWSER_COMMANDS:
        found = shutil.which(cmd)
        if found:
            return Path(found)

    for win_path in DEFAULT_WINDOWS_BROWSERS:
        path = Path(win_path)
        if path.is_file():
            return path

    raise ConversionError(
        "Could not find Chrome, Edge, or Chromium. "
        f"Install one or set {BROWSER_ENV_VAR} to the browser executable path."
    )


def find_pandoc() -> Path | None:
    """Locate Pandoc if installed or configured via MD2PDF_PANDOC."""
    env_pandoc = os.environ.get(PANDOC_ENV_VAR)
    if env_pandoc:
        resolved = shutil.which(env_pandoc) or env_pandoc
        path = Path(resolved)
        if path.is_file():
            return path
        raise ConversionError(f"Configured Pandoc executable not found: {env_pandoc}")

    found = shutil.which("pandoc")
    return Path(found) if found else None


def convert_gfm_alerts_for_python_markdown(md_text: str) -> str:
    """Transform GitHub `[!NOTE]` blockquote alerts into Pandoc-compatible alert divs."""

    def _replace(match: re.Match[str]) -> str:
        kind = match.group(1).lower()
        label = kind.capitalize()
        raw_lines = match.group(2).splitlines()
        body_lines = [re.sub(r"^>\s?", "", line) for line in raw_lines]
        body_html = markdown.markdown("\n".join(body_lines), extensions=["fenced_code", "tables"])
        return (
            f'<div class="{kind}">\n'
            f'<div class="title"><p>{html.escape(label)}</p></div>\n'
            f"{body_html}\n"
            f"</div>\n"
        )

    return ALERT_RE.sub(_replace, md_text)


def render_markdown_body_python(md_text: str, *, toc: bool = False) -> str:
    """Render Markdown to an HTML body fragment using Python-Markdown + Pygments."""
    prepared = convert_gfm_alerts_for_python_markdown(md_text)
    extensions: list[str] = [
        "fenced_code",
        "tables",
        "sane_lists",
        "codehilite",
    ]
    if toc:
        extensions.append("toc")
        prepared = "[TOC]\n\n" + prepared

    return markdown.markdown(
        prepared,
        extensions=extensions,
        extension_configs={"codehilite": {"guess_lang": False, "css_class": "codehilite"}},
    )


PANDOC_BODY_TEMPLATE = """$if(highlighting-css)$
<style>
$highlighting-css$
</style>
$endif$
$if(toc)$
<nav id="TOC" role="doc-toc">
$toc$
</nav>
$endif$
$body$
"""


def render_markdown_with_pandoc(
    md_text: str,
    pandoc_path: Path,
    *,
    toc: bool = False,
) -> str:
    """Render Markdown to an HTML5 fragment using Pandoc (`gfm+alerts`)."""
    with tempfile.TemporaryDirectory(
        prefix="md2pdf-pandoc-",
        ignore_cleanup_errors=True,
    ) as tmp_dir_str:
        template_file = Path(tmp_dir_str) / "body.html5"
        template_file.write_text(PANDOC_BODY_TEMPLATE, encoding="utf-8")

        cmd: list[str] = [
            str(pandoc_path),
            "-f",
            "gfm+alerts",
            "-t",
            "html5",
            "--standalone",
            f"--template={template_file}",
            "--syntax-highlighting=pygments",
        ]
        if toc:
            cmd.append("--toc")

        result = subprocess.run(
            cmd,
            input=md_text,
            text=True,
            encoding="utf-8",
            capture_output=True,
            check=False,
        )

    if result.returncode != 0:
        stderr = result.stderr.strip() or "unknown pandoc error"
        raise ConversionError(f"Pandoc failed (exit {result.returncode}): {stderr}")
    return result.stdout


def build_standalone_html(
    md_text: str,
    options: RenderOptions,
    *,
    base_dir: Path | None = None,
) -> str:
    """Convert Markdown text into a complete standalone HTML5 document ready for printing."""
    pandoc_path = find_pandoc() if options.prefer_pandoc else None
    if pandoc_path is not None:
        body_html = render_markdown_with_pandoc(md_text, pandoc_path, toc=options.toc)
    else:
        body_html = render_markdown_body_python(md_text, toc=options.toc)

    extra_css = options.extra_css or ""
    if options.landscape:
        extra_css = extra_css + "\n@page { size: letter landscape; }\n"

    stylesheet = build_stylesheet(theme=options.theme, extra_css=extra_css or None)
    safe_title = html.escape(options.title or "Document")

    base_tag = ""
    if base_dir is not None:
        resolved_dir = base_dir.resolve()
        dir_uri = resolved_dir.as_uri()
        if not dir_uri.endswith("/"):
            dir_uri += "/"
        base_tag = f'  <base href="{html.escape(dir_uri, quote=True)}" />\n'

    return (
        "<!DOCTYPE html>\n"
        '<html lang="en">\n'
        "<head>\n"
        '  <meta charset="utf-8" />\n'
        f"{base_tag}"
        f"  <title>{safe_title}</title>\n"
        "  <style>\n"
        f"{stylesheet}\n"
        "  </style>\n"
        "</head>\n"
        "<body>\n"
        f"{body_html}\n"
        "</body>\n"
        "</html>\n"
    )


def print_html_to_pdf(
    html_content: str,
    output_pdf: Path,
    *,
    browser_path: Path,
    header_footer: bool = False,
) -> Path:
    """Render standalone HTML content into a PDF file using headless Chromium."""
    output_pdf = output_pdf.resolve()
    output_pdf.parent.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(
        prefix="md2pdf-",
        ignore_cleanup_errors=True,
    ) as tmp_dir_str:
        tmp_dir = Path(tmp_dir_str)
        html_file = tmp_dir / "document.html"
        profile_dir = tmp_dir / "browser-profile"
        profile_dir.mkdir(parents=True, exist_ok=True)
        html_file.write_text(html_content, encoding="utf-8")

        cmd: list[str] = [
            str(browser_path),
            "--headless",
            "--disable-gpu",
            "--disable-extensions",
            "--no-first-run",
            "--no-default-browser-check",
            f"--user-data-dir={profile_dir}",
            f"--print-to-pdf={output_pdf}",
        ]
        if not header_footer:
            cmd.append("--no-pdf-header-footer")
        cmd.append(html_file.resolve().as_uri())

        result = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=60,
            check=False,
        )

    if not output_pdf.is_file() or output_pdf.stat().st_size == 0:
        stderr = result.stderr.strip() or f"exit code {result.returncode}"
        raise ConversionError(f"Browser failed to generate PDF '{output_pdf}': {stderr}")

    return output_pdf


def read_markdown_text(input_path: Path) -> str:
    """Read Markdown text handling UTF-8/BOM, UTF-16 (Out-File), and cp1252."""
    raw = input_path.read_bytes()
    if raw.startswith((b"\xff\xfe", b"\xfe\xff")):
        return raw.decode("utf-16")
    try:
        return raw.decode("utf-8-sig")
    except UnicodeDecodeError:
        return raw.decode("cp1252")


def convert_markdown_file(
    input_path: Path,
    output_pdf: Path,
    options: RenderOptions,
    *,
    browser_path: Path | None = None,
) -> Path:
    """Read a Markdown file and export it to PDF."""
    if not input_path.is_file():
        raise ConversionError(f"Input Markdown file does not exist: {input_path}")

    md_text = read_markdown_text(input_path)
    effective_options = RenderOptions(
        theme=options.theme,
        toc=options.toc,
        header_footer=options.header_footer,
        landscape=options.landscape,
        extra_css=options.extra_css,
        title=options.title or input_path.stem,
        prefer_pandoc=options.prefer_pandoc,
    )
    html_doc = build_standalone_html(
        md_text,
        effective_options,
        base_dir=input_path.resolve().parent,
    )
    resolved_browser = browser_path or find_browser()
    return print_html_to_pdf(
        html_doc,
        output_pdf,
        browser_path=resolved_browser,
        header_footer=effective_options.header_footer,
    )
