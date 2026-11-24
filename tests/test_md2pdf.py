"""Unit, property-based (Hypothesis), and end-to-end PDF tests for md2pdf."""

from __future__ import annotations

from pathlib import Path

import pytest
from hypothesis import given, settings
from hypothesis import strategies as st

from md2pdf.cli import resolve_output_path, run_cli
from md2pdf.renderer import (
    ConversionError,
    RenderOptions,
    build_standalone_html,
    convert_gfm_alerts_for_python_markdown,
    find_browser,
    read_markdown_text,
)


def test_resolve_output_path_defaults(tmp_path: Path) -> None:
    md_file = tmp_path / "report.md"
    assert (
        resolve_output_path(str(md_file), output=None, output_dir=None) == tmp_path / "report.pdf"
    )

    out_dir = tmp_path / "pdfs"
    assert (
        resolve_output_path(str(md_file), output=None, output_dir=out_dir) == out_dir / "report.pdf"
    )

    explicit = tmp_path / "custom.pdf"
    assert resolve_output_path(str(md_file), output=explicit, output_dir=out_dir) == explicit


def test_python_markdown_alert_conversion() -> None:
    md = "> [!WARNING]\n> Reboot required after patching.\n"
    converted = convert_gfm_alerts_for_python_markdown(md)
    assert '<div class="warning">' in converted
    assert '<div class="title"><p>Warning</p></div>' in converted
    assert "Reboot required after patching." in converted


@settings(max_examples=40, deadline=None)
@given(
    title=st.text(min_size=1, max_size=60),
    body=st.text(
        alphabet=st.characters(blacklist_categories=("Cs",), blacklist_characters="\x00"),
        min_size=0,
        max_size=300,
    ),
    theme=st.sampled_from(["github", "serif"]),
)
def test_build_standalone_html_escapes_title_and_never_crashes(
    title: str,
    body: str,
    theme: str,
) -> None:
    options = RenderOptions(
        theme="github" if theme == "github" else "serif",
        title=title,
        prefer_pandoc=False,
    )
    doc = build_standalone_html(body, options)
    assert doc.startswith("<!DOCTYPE html>")
    assert "</html>" in doc
    assert "<script>" not in doc.split("<body>", maxsplit=1)[0]


def test_missing_input_returns_nonzero_exit(tmp_path: Path) -> None:
    missing = tmp_path / "does-not-exist.md"
    rc = run_cli([str(missing)])
    assert rc == 1


def test_missing_browser_raises_conversion_error(tmp_path: Path) -> None:
    with pytest.raises(ConversionError):
        find_browser(str(tmp_path / "nope-chrome.exe"))


def test_read_markdown_text_handles_windows_encodings(tmp_path: Path) -> None:
    utf8_bom = tmp_path / "bom.md"
    utf8_bom.write_bytes(b"\xef\xbb\xbf# Heading\n")
    assert read_markdown_text(utf8_bom) == "# Heading\n"

    utf16_ps = tmp_path / "out-file.md"
    utf16_ps.write_bytes("# PowerShell Out-File\n".encode("utf-16"))
    assert read_markdown_text(utf16_ps) == "# PowerShell Out-File\n"

    cp1252_doc = tmp_path / "word.md"
    cp1252_doc.write_bytes("Smart quote \x92 test\n".encode("latin1"))
    assert "Smart quote \u2019 test" in read_markdown_text(cp1252_doc)


def test_end_to_end_cli_generates_valid_pdf(tmp_path: Path) -> None:
    sample_md = tmp_path / "sample.md"
    output_pdf = tmp_path / "sample.pdf"
    sample_md.write_text(
        "# Incident Summary 🚀\n\n"
        "> [!NOTE]\n"
        "> Exported headlessly via `md2pdf`.\n\n"
        "| Service | Status |\n"
        "| :--- | :--- |\n"
        "| Auth API | Healthy |\n\n"
        "```python\n"
        "def ok() -> bool:\n"
        "    return True\n"
        "```\n",
        encoding="utf-8",
    )

    rc = run_cli([str(sample_md), "-o", str(output_pdf), "--toc"])
    assert rc == 0
    assert output_pdf.is_file()
    pdf_bytes = output_pdf.read_bytes()
    assert pdf_bytes.startswith(b"%PDF-")
    assert len(pdf_bytes) > 1000
