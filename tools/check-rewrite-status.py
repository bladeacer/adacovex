#!/usr/bin/env python3
"""Report which hand-written docs pages still carry a rewrite marker.

The docs rewrite is by hand.  Each hand-written page that needs a rewrite
carries a hidden block of `- <marker>` bullet lines with its key points.  The
marker is U+00AC.  A page with one or more markers is due; a page with none is
done.  This gate prints each due page and the counts so the rewrite progress
is visible in the gate summary.

Scanned set: Markdown under `docs/` except the generated trees and pages
(`api-docs/`, `changelogs/`, `glossary/`, `compliance/`, `tldr/`, `_build/`,
and `docs/test_result.md`), plus `README.md`.

The gate never fails on a page that is still due.  It fails only when the page
set cannot be scanned, so a missing `docs/` directory or an unreadable page
stops the run with an error.

`is_due()` is also the single source of truth the prose gates use to defer
their work-in-progress rules: check-docs.py and para-split.py skip their rules
while a page still carries the marker.  Deleting the rewrite-notes block makes
each rule active again, so the gates tighten automatically as the rewrite
lands.  check-surface-parity.py needs no deferral because it reads no prose
from README.md at all.

Usage:
  python3 tools/check-rewrite-status.py
"""

import re
import sys
from pathlib import Path
from typing import List, Optional, Tuple

ROOT: Path = Path(__file__).resolve().parent.parent

MARKER: str = "\u00ac"
MARKER_RE = re.compile(MARKER)

EXCLUDED_DIRS: frozenset = frozenset({
    "api-docs", "changelogs", "glossary", "compliance", "tldr", "_build",
})
EXCLUDED_FILES: frozenset = frozenset({"docs/test_result.md"})


class ScanError(Exception):
    """The hand-written page set or one page cannot be scanned."""


def hand_written_pages(root: Optional[Path] = None) -> List[Path]:
    """Return the hand-written Markdown pages under docs plus README.md."""
    base: Path = root if root is not None else ROOT
    docs: Path = base / "docs"
    if not docs.is_dir():
        raise ScanError(f"{docs} is not a directory")
    pages: List[Path] = []
    for path in sorted(docs.rglob("*.md")):
        parts: tuple = path.relative_to(docs).parts
        if parts and parts[0] in EXCLUDED_DIRS:
            continue
        rel: str = path.relative_to(base).as_posix()
        if rel in EXCLUDED_FILES:
            continue
        pages.append(path)
    readme: Path = base / "README.md"
    if not readme.is_file():
        raise ScanError(f"{readme} is not a file")
    pages.append(readme)
    return pages


def is_due(path: Path) -> bool:
    """Whether a page still carries the U+00AC rewrite marker."""
    try:
        text: str = path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        raise ScanError(f"cannot read {path}: {exc}")
    return MARKER_RE.search(text) is not None


def scan(root: Optional[Path] = None) -> Tuple[List[str], List[str]]:
    """Return sorted (due, done) page paths relative to root."""
    base: Path = root if root is not None else ROOT
    due: List[str] = []
    done: List[str] = []
    for path in hand_written_pages(base):
        rel: str = path.relative_to(base).as_posix()
        if is_due(path):
            due.append(rel)
        else:
            done.append(rel)
    return sorted(due), sorted(done)


def main() -> int:
    try:
        due, done = scan()
    except ScanError as exc:
        print(f"  ERROR: {exc}", file=sys.stderr)
        return 1
    print("=== Rewrite status ===")
    if due:
        print("  Due pages:")
        for rel in due:
            print(f"    {rel}")
    else:
        print("  No pages due.")
    print(f"  {len(due)} due, {len(done)} done "
          f"({len(due) + len(done)} hand-written pages).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
