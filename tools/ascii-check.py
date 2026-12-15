#!/usr/bin/env python3
"""Verify every source file in the repo is pure ASCII, except U+00AC in Markdown.

The docs rewrite uses the U+00AC character as a bullet marker in Markdown
pages to show which pages still need a handwritten rewrite.  The character is
allowed in `.md` files only; every other scanned file stays pure ASCII.

The old `make ascii-check` recipe used `grep -rIlP` with a `\\x20-\\x7E`
class.  `grep -P` (PCRE) is a GNU extension: it does not exist on BSD/macOS
grep, so the gate could not run on every developer machine.  This script
scans the tree in pure Python and reports any file containing a byte
outside the printable-ASCII range (plus tab).  In a git work tree it scans
the tracked files plus every non-ignored file, so gitignored build
products (the generated `config/` project files, for example) stay out of
scope on every platform; a plain directory is walked in full.  The
semantics of the check itself are the old gate's:

- scanned extensions: .ads .adb .md .py .toml .gpr
- the U+00AC character is allowed in `.md` files only
- excluded directories: `.git`, `.venv` (docs-build virtualenv),
  `alire`, `obj`, `skills`, `node_modules`, `playwright-report`,
  `test-results` (generated e2e output)
- tabs (\\t) and printable ASCII (0x20..0x7E) are allowed; anything else
  (including CRLF line endings and UTF-8 multi-byte characters) is a
  violation.

Generated e2e artefacts (`src/tests/e2e/dashboard/playwright-report/`,
`src/tests/e2e/dashboard/test-results/`) are gitignored but still land under
the scanned `.md` extension, so they are excluded by name the same way
`node_modules` is.

Usage:
  python3 tools/ascii-check.py   # scan the repo; exit 1 when any file fails

Exit code 0 when every scanned file is pure ASCII.
"""

import argparse
import subprocess
import sys
from pathlib import Path
from typing import Iterator, List, Tuple

ROOT: Path = Path(__file__).resolve().parent.parent

SKIP_DIRS: Tuple[str, ...] = (
    ".git",
    ".venv",
    "alire",
    "obj",
    "skills",
    "node_modules",
    # Generated Playwright output (gitignored, but .md so it would
    # otherwise trip the scan):
    "playwright-report",
    "test-results",
)

EXTENSIONS: Tuple[str, ...] = (".ads", ".adb", ".md", ".py", ".toml", ".gpr")


def parse_args(argv: Tuple[str, ...]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", default=str(ROOT),
                        help="directory to scan (default: repository root)")
    return parser.parse_args(argv)


def candidate_files(root: Path) -> Iterator[Path]:
    """Every file the gate inspects under root.

    In a git work tree that is the tracked files plus every non-ignored
    file (`git ls-files --cached --others --exclude-standard`): gitignored
    paths such as the generated `config/` project files are build products
    in whatever line-ending flavour the platform wrote, not sources, and a
    new source file is still covered before it is staged. A plain
    directory has no ignore rules, so it falls back to a full walk.
    """
    listing: bytes = b""
    try:
        listing = subprocess.run(
            ["git", "ls-files", "--cached", "--others", "--exclude-standard",
             "-z"],
            cwd=str(root), capture_output=True, check=True,
        ).stdout
    except (OSError, subprocess.CalledProcessError):
        listing = b""
    if listing:
        for rel in listing.decode("utf-8", "replace").split("\0"):
            if rel:
                yield root / rel
        return
    for path in root.rglob("*"):
        if not path.is_dir():
            yield path


def bad_files(root: Path) -> List[Path]:
    """Return every supported source file under root that is not pure ASCII."""
    bad: List[Path] = []
    for path in candidate_files(root):
        if path.suffix not in EXTENSIONS:
            continue
        if any(part in SKIP_DIRS for part in path.relative_to(root).parts):
            continue
        try:
            data: bytes = path.read_bytes()
        except OSError:
            continue
        try:
            text: str = data.decode("utf-8")
        except UnicodeDecodeError:
            bad.append(path)
            continue
        allowed: frozenset = frozenset("\u00ac") if path.suffix == ".md" \
            else frozenset()
        for char in text:
            # Allow tab, line feed (grep's line mode never sees it), and
            # printable ASCII.  Carriage return is rejected exactly as the
            # old `grep -P '[^\x20-\x7E\t]'` pattern rejected it, so CRLF
            # line endings still fail the gate.  Markdown may also carry the
            # U+00AC rewrite marker.
            if char in ("\t", "\n") or char in allowed:
                continue
            if ord(char) < 0x20 or ord(char) > 0x7E:
                bad.append(path)
                break
    return bad


def main() -> int:
    args = parse_args(tuple(sys.argv[1:]))
    root = Path(args.root).resolve()
    print("=== ASCII Charset Verification ===")
    bad = bad_files(root)
    if not bad:
        print("All source files are pure ASCII (Markdown may carry U+00AC).")
        return 0
    for path in sorted(bad):
        print(f"  NON-ASCII: {path.relative_to(root)}")
    print(f"{len(bad)} file(s) contain non-ASCII characters.")
    return 1


if __name__ == "__main__":
    sys.exit(main())