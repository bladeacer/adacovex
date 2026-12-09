#!/usr/bin/env python3
"""Fail when a public subprogram is declared and never used.

adacovex declares its helper subprograms in package specs, and the Ada
compiler does not warn about a library-level entity that nothing in the
closure calls -- measured on this tree, a full `-gnatwu` build reports
none. A subprogram that a refactor left behind therefore compiles
silently and stays in the specification and the API reference.

The rule is deliberately narrow so that it never reports a false
positive:

* a subprogram declared in a non-test `src/**/*.ads` and defined in its
  package body is *used* when its name appears anywhere else in the
  tree -- another unit, the same body outside its definition, the native
  suite, or the Python end-to-end and tooling scripts;
* an Ada comment is never a use, because a docstring that names a
  removed subprogram is exactly the drift this gate looks for;
* the definition itself (`procedure Name ... is`) is not a use.

A subprogram that is spec-visible but part of the public surface a caller
outside this repository may use goes in `ALLOW` with its reason, so the
exception is reviewed with the code.

Usage:
  python3 tools/check-unused-subprograms.py

Exit code 0 when every declared subprogram is used, 1 otherwise.
"""

import re
import sys
from pathlib import Path
from typing import Dict, List, Set, Tuple

ROOT: Path = Path(__file__).resolve().parent.parent
SRC: Path = ROOT / "src"
TESTS: Path = SRC / "tests"
TOOLS: Path = ROOT / "tools"

#  Generated units carry data constants only; no hand-written subprogram
#  lives there, and a generator rewrites them.
GENERATED = (
    "adacovex-dashboard_template.ads",
    "adacovex-docs_template.ads",
    "adacovex-tldr_template.ads",
    "adacovex_version_info.ads",
)

DECLARATION = re.compile(
    r"^\s*(?:generic\s+)?(procedure|function)\s+([A-Za-z][A-Za-z0-9_]*)")

#  (module directory, subprogram name, reason) for a deliberate public
#  entry point that no file in this repository calls.
ALLOW: Tuple[Tuple[str, str, str], ...] = ()


def _code_lines(text: str) -> List[str]:
    """Return the text's lines with the Ada comment part removed.

    @param text  File content.
    @return One entry per line, trailing comments dropped.
    """
    lines: List[str] = []
    for raw in text.splitlines():
        marker = raw.find("--")
        lines.append(raw if marker < 0 else raw[:marker])
    return lines


def _definitions(lines: List[str], name: str) -> Set[int]:
    """Return the line indexes that form a definition of name.

    A definition starts at the `procedure`/`function` keyword and runs to
    the line that states the end of the profile (`is` for a body, `;` for
    a null declaration). Those lines name the subprogram without calling
    it, so they are not uses.

    @param lines  Comment-free lines of the package body.
    @param name  Subprogram name.
    @return Line indexes that belong to a definition block.
    """
    pattern = re.compile(
        r"^\s*(?:overriding\s+|not\s+overriding\s+)?(?:procedure|function)\s+"
        + re.escape(name) + r"\b", re.IGNORECASE)
    spans: Set[int] = set()
    index = 0
    while index < len(lines):
        if pattern.match(lines[index]):
            end = index
            while end < len(lines) and not re.search(r"(\bis|\;)\s*$",
                                                     lines[end]):
                end += 1
            spans.update(range(index, min(end + 1, len(lines))))
            index = end + 1
        else:
            index += 1
    return spans


def _is_end_line(line: str, name: str) -> bool:
    """Return whether line closes the definition of name.

    `end Name;` names the subprogram it closes; it is not a use, so the
    scan would otherwise find every subprogram used by its own body.

    @param line  Comment-free source line.
    @param name  Subprogram name.
    @return True for an `end` line that names the subprogram.
    """
    return re.match(r"^\s*end\s+" + re.escape(name) + r"\s*;\s*$", line,
                    re.IGNORECASE) is not None


def _uses(name: str, declaring: Path, body: Path,
          corpus: Dict[Path, List[str]], root: Path = ROOT) -> List[str]:
    """Return the files that use name outside its own definition.

    @param name  Subprogram name.
    @param declaring  The package spec that declares name.
    @param body  The package body, or a path that does not exist.
    @param corpus  Comment-free lines of every file the gate reads.
    @return One readable use site per file.
    """
    word = re.compile(r"\b" + re.escape(name) + r"\b", re.IGNORECASE)
    sites: List[str] = []
    for path, lines in corpus.items():
        if path == declaring:
            continue
        if path == body:
            spans = _definitions(lines, name)
            hits = [index for index, line in enumerate(lines)
                    if word.search(line) and index not in spans
                    and not _is_end_line(line, name)]
            if hits:
                sites.append(f"{_rel(path, root)}:{hits[0] + 1}")
            continue
        for index, line in enumerate(lines):
            if word.search(line):
                sites.append(f"{_rel(path, root)}:{index + 1}")
                break
    return sites


def _corpus(root: Path) -> Dict[Path, List[str]]:
    """Read every file that can use a subprogram.

    @param root  Repository root to read.
    @return Comment-free lines keyed by path.
    """
    src = root / "src"
    corpus: Dict[Path, List[str]] = {}
    for path in sorted(src.rglob("*.ad[sb]")):
        text = path.read_text(encoding="utf-8", errors="replace")
        corpus[path] = _code_lines(text)
    scripts = list((src / "tests").rglob("*.py"))
    scripts += list((root / "tools").glob("*.py"))
    for path in sorted(scripts):
        corpus[path] = path.read_text(
            encoding="utf-8", errors="replace").splitlines()
    return corpus


def _specs(root: Path) -> List[Path]:
    """Return the hand-written package specs the gate reads.

    @param root  Repository root to read.
    @return Spec paths under `src/`, excluding tests and generated units.
    """
    src = root / "src"
    tests = src / "tests"
    specs: List[Path] = []
    for path in sorted(src.rglob("*.ads")):
        if path.name in GENERATED:
            continue
        try:
            path.relative_to(tests)
        except ValueError:
            specs.append(path)
    return specs


def _rel(path: Path, root: Path) -> str:
    """Return a path relative to root, or the path itself.

    @param path  Path to describe.
    @param root  Root the path should sit below.
    @return Root-relative path when one exists.
    """
    try:
        return str(path.relative_to(root))
    except ValueError:
        return str(path)


def unused(root: Path = ROOT, allow: Tuple[Tuple[str, str, str], ...] = ALLOW
           ) -> List[Tuple[str, str]]:
    """Return every declared subprogram that nothing uses.

    @param root  Repository root to read.
    @param allow  Documented exceptions, as (directory, name, reason).
    @return (declaration site, subprogram name) pairs.
    """
    corpus = _corpus(root)
    allowed = {(directory, name) for directory, name, _ in allow}
    findings: List[Tuple[str, str]] = []
    for spec in _specs(root):
        body = spec.with_suffix(".adb")
        lines = _code_lines(spec.read_text(encoding="utf-8", errors="replace"))
        seen: Set[str] = set()
        for index, line in enumerate(lines):
            match = DECLARATION.match(line)
            if match is None:
                continue
            name = match.group(2)
            if name in seen:
                continue
            seen.add(name)
            if (spec.parent.name, name) in allowed:
                continue
            if _uses(name, spec, body, corpus, root):
                continue
            findings.append((f"{_rel(spec, root)}:{index + 1}", name))
    return findings


def main() -> int:
    """Run the check and return the exit code.

    @return 0 when every declared subprogram is used, 1 otherwise.
    """
    findings = unused()
    if findings:
        for site, name in findings:
            print(f"  {site}: {name} is declared but never used",
                  file=sys.stderr)
        print(f"Unused subprogram check FAILED ({len(findings)} finding(s))",
              file=sys.stderr)
        return 1
    print(f"Unused subprograms: {len(_specs(ROOT))} spec(s), "
          "every declared subprogram is used.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
