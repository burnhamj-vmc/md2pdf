"""Print-optimized CSS themes for Markdown-to-PDF rendering."""

from __future__ import annotations

from typing import Literal

from pygments.formatters import HtmlFormatter

ThemeName = Literal["github", "serif"]

COMMON_CSS = """
@page {
  size: letter;
  margin: 16mm 18mm;
}

* {
  box-sizing: border-box;
}

html {
  -webkit-print-color-adjust: exact;
  print-color-adjust: exact;
}

body {
  margin: 0 auto;
  max-width: 100%;
  line-height: 1.6;
  overflow-wrap: break-word;
}

h1, h2, h3, h4, h5, h6 {
  line-height: 1.25;
  margin-top: 1.35em;
  margin-bottom: 0.5em;
  break-after: avoid-page;
  page-break-after: avoid;
}

h1 {
  font-size: 1.9em;
  padding-bottom: 0.25em;
  border-bottom: 1px solid #d0d7de;
  margin-top: 0;
}

h2 {
  font-size: 1.45em;
  padding-bottom: 0.2em;
  border-bottom: 1px solid #d8dee4;
}

h3 { font-size: 1.2em; }
h4 { font-size: 1.05em; }

p, ul, ol, dl, blockquote, table, pre {
  margin-top: 0;
  margin-bottom: 0.9em;
}

ul, ol {
  padding-left: 1.75em;
}

li + li {
  margin-top: 0.2em;
}

ul.task-list {
  list-style: none;
  padding-left: 1.4em;
}

ul.task-list input[type="checkbox"] {
  margin: 0 0.5em 0.15em -1.3em;
  vertical-align: middle;
}

a {
  color: #0969da;
  text-decoration: none;
}

a:hover {
  text-decoration: underline;
}

img, svg {
  max-width: 100%;
  height: auto;
  break-inside: avoid;
}

hr {
  border: 0;
  border-top: 1px solid #d0d7de;
  margin: 1.5em 0;
}

blockquote {
  margin-left: 0;
  padding: 0.15em 1em;
  color: #57606a;
  border-left: 4px solid #d0d7de;
}

code {
  font-family: "Cascadia Code", "JetBrains Mono", Consolas, "Courier New", monospace;
  font-size: 0.87em;
  background-color: #f6f8fa;
  padding: 0.15em 0.35em;
  border-radius: 4px;
}

pre {
  background-color: #f6f8fa;
  border: 1px solid #d0d7de;
  border-radius: 6px;
  padding: 0.85em 1em;
  overflow-x: auto;
  white-space: pre-wrap;
  word-break: break-word;
  break-inside: avoid;
}

pre code {
  background: transparent;
  padding: 0;
  border-radius: 0;
  font-size: 0.84em;
}

div.sourceCode {
  margin-bottom: 0.9em;
}

table {
  width: 100%;
  border-collapse: collapse;
  display: table;
  font-size: 0.94em;
  break-inside: auto;
}

tr {
  break-inside: avoid;
  page-break-inside: avoid;
}

th, td {
  border: 1px solid #d0d7de;
  padding: 0.45em 0.7em;
  text-align: left;
  vertical-align: top;
}

th {
  background-color: #f6f8fa;
  font-weight: 600;
}

tr:nth-child(even) td {
  background-color: #fcfcfd;
}

/* GitHub-Flavored Markdown Alerts (Pandoc + fallback) */
div.note, div.tip, div.important, div.warning, div.caution {
  border-left: 4px solid #0969da;
  background-color: #f6f8fa;
  border-radius: 0 6px 6px 0;
  padding: 0.65em 1em;
  margin-bottom: 1em;
  break-inside: avoid;
}

div.note > div.title,
div.tip > div.title,
div.important > div.title,
div.warning > div.title,
div.caution > div.title {
  font-weight: 700;
  margin-bottom: 0.25em;
}

div.note > div.title p,
div.tip > div.title p,
div.important > div.title p,
div.warning > div.title p,
div.caution > div.title p {
  margin: 0;
}

div.note { border-left-color: #0969da; background-color: #eef6ff; }
div.note > div.title { color: #0969da; }

div.tip { border-left-color: #1a7f37; background-color: #eefbf2; }
div.tip > div.title { color: #1a7f37; }

div.important { border-left-color: #8250df; background-color: #f7f1ff; }
div.important > div.title { color: #8250df; }

div.warning { border-left-color: #9a6700; background-color: #fff8e6; }
div.warning > div.title { color: #9a6700; }

div.caution { border-left-color: #cf222e; background-color: #ffeff0; }
div.caution > div.title { color: #cf222e; }

#TOC {
  background-color: #f6f8fa;
  border: 1px solid #d0d7de;
  border-radius: 6px;
  padding: 0.8em 1.2em;
  margin-bottom: 1.5em;
}
"""

THEME_OVERRIDES: dict[ThemeName, str] = {
    "github": """
body {
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", "Noto Sans",
               Helvetica, Arial, sans-serif, "Segoe UI Emoji";
  font-size: 10.5pt;
  color: #1f2328;
}
""",
    "serif": """
body {
  font-family: Georgia, Cambria, "Times New Roman", Times, serif, "Segoe UI Emoji";
  font-size: 11pt;
  color: #1a1a1a;
}
h1, h2, h3, h4, h5, h6 {
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif;
}
""",
}


def build_stylesheet(theme: ThemeName = "github", extra_css: str | None = None) -> str:
    """Assemble the complete CSS stylesheet including syntax highlighting and theme rules."""
    formatter: HtmlFormatter[str] = HtmlFormatter(style="default")
    pygments_css: str = formatter.get_style_defs(".codehilite")  # pyright: ignore[reportUnknownMemberType, reportUnknownVariableType]
    parts: list[str] = [COMMON_CSS, THEME_OVERRIDES[theme], pygments_css]
    if extra_css:
        parts.append(extra_css)
    return "\n".join(parts)
