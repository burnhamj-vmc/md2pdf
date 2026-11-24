"""md2pdf package entrypoint."""

from __future__ import annotations

import sys

from md2pdf.cli import run_cli


def main() -> None:
    """CLI script entrypoint installed by uv/pip."""
    raise SystemExit(run_cli(sys.argv[1:]))


__all__ = ["main", "run_cli"]
