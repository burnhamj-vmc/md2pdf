# md2pdf

Fast, headless command-line utility to export Markdown (`.md`) files to clean, print-styled PDFs using Pandoc (with automatic pure-Python Markdown + Pygments fallback) and headless Chrome/Edge.

## Quick Usage

```powershell
# Export notes.md -> notes.pdf in the same folder
md2pdf notes.md

# Custom output path, Table of Contents, and serif typography
md2pdf report.md -o C:\path\to\report.pdf --toc --theme serif

# Batch convert multiple Markdown files into an output folder
md2pdf docs/*.md -d dist/pdfs

# Convert and immediately open in your default PDF viewer (e.g. Okular)
md2pdf README.md --open

# Convert from stdin
Get-Content README.md | md2pdf - -o preview.pdf
```

## Standalone Windows Coworker Installer (`.zip` + `.bat`)

No Python, `uv`, Pandoc, or Administrator privileges required on the target PC — uses built-in Microsoft Edge or Google Chrome.

1. Download **`md2pdf-windows-installer.zip`** (from Releases or `dist/`).
2. Extract the archive and double-click **`install.bat`**.
3. Open a new PowerShell or Command Prompt and run `md2pdf notes.md`.
4. To remove cleanly, double-click **`uninstall.bat`**.

### Rebuilding the Standalone Installer ZIP

```powershell
.\packaging\Build-InstallerZip.ps1
```

## Development & Local Editable Install

```powershell
uv tool install --editable .
uv run ruff check .
uv run basedpyright
uv run pytest -v
```

## Environment Variables

- `MD2PDF_BROWSER`: Override the path to Chrome, Edge, or Chromium.
- `MD2PDF_PANDOC`: Override the path to `pandoc`.
