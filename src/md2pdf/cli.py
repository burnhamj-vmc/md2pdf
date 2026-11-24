"""Command-line interface for md2pdf."""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
from collections.abc import Sequence
from pathlib import Path

from md2pdf.renderer import (
    ConversionError,
    RenderOptions,
    build_standalone_html,
    convert_markdown_file,
    find_browser,
    print_html_to_pdf,
)
from md2pdf.styles import ThemeName


def resolve_output_path(
    input_arg: str,
    *,
    output: Path | None,
    output_dir: Path | None,
) -> Path:
    """Compute the destination PDF path for an input file or stdin (`-`)."""
    if output is not None:
        return output

    stem = "stdin" if input_arg == "-" else Path(input_arg).stem
    filename = f"{stem}.pdf"
    if output_dir is not None:
        return output_dir / filename
    if input_arg == "-":
        return Path.cwd() / filename
    return Path(input_arg).with_suffix(".pdf")


def build_parser() -> argparse.ArgumentParser:
    """Create the CLI argument parser."""
    parser = argparse.ArgumentParser(
        prog="md2pdf",
        description="Export Markdown (.md) files to clean PDFs headlessly from the command line.",
    )
    parser.add_argument(
        "inputs",
        nargs="+",
        help="Markdown file path(s) to convert, or '-' to read Markdown from stdin.",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        help="Output PDF file path (valid when converting a single input).",
    )
    parser.add_argument(
        "-d",
        "--output-dir",
        type=Path,
        help="Directory to write generated PDF(s) into.",
    )
    parser.add_argument(
        "-t",
        "--theme",
        choices=("github", "serif"),
        default="github",
        help="Built-in print typography theme (default: github).",
    )
    parser.add_argument(
        "--css",
        type=Path,
        help="Optional path to an additional custom CSS stylesheet.",
    )
    parser.add_argument(
        "--toc",
        action="store_true",
        help="Generate a Table of Contents at the top of the document.",
    )
    parser.add_argument(
        "--landscape",
        action="store_true",
        help="Use landscape page orientation.",
    )
    parser.add_argument(
        "--header-footer",
        action="store_true",
        help="Include Chromium print header and page-number footer.",
    )
    parser.add_argument(
        "--no-pandoc",
        action="store_true",
        help="Force the pure-Python Markdown parser even if Pandoc is installed.",
    )
    parser.add_argument(
        "--browser",
        help="Explicit path to Chrome/Edge/Chromium executable (overrides MD2PDF_BROWSER).",
    )
    parser.add_argument(
        "--open",
        action="store_true",
        dest="open_after",
        help="Open generated PDF(s) in the default system viewer (e.g., Okular).",
    )
    return parser


def open_in_default_viewer(pdf_path: Path) -> None:
    """Open a PDF file in the user's default viewer."""
    if sys.platform == "win32":
        os.startfile(pdf_path)  # noqa: S606
    elif sys.platform == "darwin":
        subprocess.Popen(["open", str(pdf_path)])
    else:
        subprocess.Popen(["xdg-open", str(pdf_path)])


def run_cli(argv: Sequence[str] | None = None) -> int:
    """Execute the md2pdf CLI and return a POSIX exit status."""
    parser = build_parser()
    args = parser.parse_args(argv)

    inputs: list[str] = args.inputs
    if args.output is not None and len(inputs) > 1:
        parser.error("--output (-o) can only be used with a single input; use --output-dir (-d).")
    if inputs.count("-") > 1:
        parser.error("stdin ('-') can only be specified once.")

    try:
        extra_css: str | None = None
        if args.css is not None:
            if not args.css.is_file():
                raise ConversionError(f"Custom CSS file not found: {args.css}")
            extra_css = args.css.read_text(encoding="utf-8")

        browser_path = find_browser(args.browser)
        theme: ThemeName = args.theme
        options = RenderOptions(
            theme=theme,
            toc=args.toc,
            header_footer=args.header_footer,
            landscape=args.landscape,
            extra_css=extra_css,
            prefer_pandoc=not args.no_pandoc,
        )

        for input_item in inputs:
            dest_pdf = resolve_output_path(
                input_item,
                output=args.output,
                output_dir=args.output_dir,
            )
            if input_item == "-":
                md_text = sys.stdin.read()
                html_doc = build_standalone_html(md_text, options, base_dir=Path.cwd())
                written = print_html_to_pdf(
                    html_doc,
                    dest_pdf,
                    browser_path=browser_path,
                    header_footer=options.header_footer,
                )
            else:
                written = convert_markdown_file(
                    Path(input_item),
                    dest_pdf,
                    options,
                    browser_path=browser_path,
                )

            print(f"{written}")
            if args.open_after:
                open_in_default_viewer(written)

    except ConversionError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    return 0
