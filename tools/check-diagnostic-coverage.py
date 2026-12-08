#!/usr/bin/env python3
"""Check the diagnostics support matrix against the code and fixtures.

`docs/contributing/proving-diagnostics.md` holds one row per gnatprove check
kind (between the `diagnostic-matrix` markers).  The row states whether the
kind is Supported, Hinted, or a Fallback, which fix-hint keyword covers it,
and which fixture proves it.

This gate fails when the three sources drift:

* a `Fix_Hint` keyword in `Adacovex.Prove_Output` has no matrix row;
* a case under `src/tests/projects/contract-errors/<family>/` has no
  matrix row;
* a row marked Supported names a fixture that does not exist;
* a row names a fixture but is not marked Supported;
* a matrix case has no worked example on the usage page, or the page names a
  case the matrix does not;
* a check kind that can print a counterexample has no block on
  `docs/usage/prove-counterexamples.md`, a block names no matrix kind, or a
  block prints no counterexample line.


Usage: python3 tools/check-diagnostic-coverage.py
Exit code 0 when the matrix agrees with the code, the fixtures, and the
worked-example page, 1 when it does not.
"""

import re
import sys
from pathlib import Path
from typing import Dict, List, Set, Tuple

ROOT: Path = Path(__file__).resolve().parent.parent
MATRIX: Path = ROOT / "docs" / "contributing" / "proving-diagnostics.md"
PROVE_OUTPUT: Path = ROOT / "src" / "core" / "adacovex-prove_output.adb"
CONTRACT_DIR: Path = ROOT / "src" / "tests" / "projects" / "contract-errors"
EXAMPLES: Path = ROOT / "docs" / "usage" / "prove-diagnostics.md"
COUNTEREXAMPLE_PAGE: Path = (ROOT / "docs" / "usage" /
                             "prove-counterexamples.md")

BEGIN_MARKER: str = "<!-- diagnostic-matrix:begin -->"
END_MARKER: str = "<!-- diagnostic-matrix:end -->"
EXAMPLES_BEGIN: str = "<!-- diagnostics-examples:begin -->"
EXAMPLES_END: str = "<!-- diagnostics-examples:end -->"
COUNTEREXAMPLE_BEGIN: str = "<!-- counterexample-examples:begin -->"
COUNTEREXAMPLE_END: str = "<!-- counterexample-examples:end -->"
#  The matrix counterexample shapes that print a breaking input or the
#  reason the provers found none.
COUNTEREXAMPLE_SHAPES: Set[str] = {"yes", "budget"}

Row = Dict[str, str]


def matrix_rows() -> List[Row]:
    text = MATRIX.read_text(encoding="utf-8")
    if BEGIN_MARKER not in text or END_MARKER not in text:
        raise SystemExit(f"error: {MATRIX} is missing the diagnostic-matrix "
                         "markers")
    block = text[text.index(BEGIN_MARKER):text.index(END_MARKER)]
    rows: List[Row] = []
    for raw in block.splitlines():
        line = raw.strip()
        if not line.startswith("|") or line.startswith("|---"):
            continue
        cells = [cell.strip() for cell in line.strip("|").split("|")]
        if len(cells) < 6 or cells[0] == "Case":
            continue
        case = cells[0].strip("`")
        rows.append({
            "case": case,
            "kind": cells[1],
            "keywords": cells[2],
            "counterexample": cells[3],
            "status": cells[4],
            "fixture": cells[5].strip("`"),
        })
    return rows


def fix_hint_keywords() -> Set[str]:
    text = PROVE_OUTPUT.read_text(encoding="utf-8")
    start = text.index("function Fix_Hint")
    end = text.index("end Fix_Hint;", start)
    return set(re.findall(r'Index \(Kind, "([^"]+)"\)', text[start:end]))


def fixture_names() -> Set[str]:
    names: Set[str] = set()
    if CONTRACT_DIR.is_dir():
        for meta in CONTRACT_DIR.rglob("case.toml"):
            names.add(meta.parent.name)
    return names


def example_cases() -> Set[str]:
    """The cases the worked-example page prints a block for."""
    if not EXAMPLES.is_file():
        return set()
    text = EXAMPLES.read_text(encoding="utf-8")
    if EXAMPLES_BEGIN not in text or EXAMPLES_END not in text:
        return set()
    block = text[text.index(EXAMPLES_BEGIN):text.index(EXAMPLES_END)]
    return set(re.findall(r"^### `([^`]+)`", block, re.MULTILINE))


def counterexample_kinds() -> List[str]:
    """The distinct check kinds whose matrix row shows a counterexample."""
    kinds: List[str] = []
    for row in matrix_rows():
        if row["counterexample"] in COUNTEREXAMPLE_SHAPES:
            if row["kind"] not in kinds:
                kinds.append(row["kind"])
    return kinds


def counterexample_sections() -> Dict[str, str]:
    """The generated counterexample blocks, keyed by their contract kind."""
    if not COUNTEREXAMPLE_PAGE.is_file():
        return {}
    text = COUNTEREXAMPLE_PAGE.read_text(encoding="utf-8")
    if COUNTEREXAMPLE_BEGIN not in text or COUNTEREXAMPLE_END not in text:
        return {}
    block = text[text.index(COUNTEREXAMPLE_BEGIN):
                 text.index(COUNTEREXAMPLE_END)]
    sections: Dict[str, str] = {}
    current: str = ""
    buffer: List[str] = []
    for line in block.splitlines():
        if line.startswith("### "):
            if current:
                sections[current] = "\n".join(buffer)
            current = line[len("### "):].strip()
            buffer = [line]
        elif current:
            buffer.append(line)
    if current:
        sections[current] = "\n".join(buffer)
    return sections


def main() -> int:
    rows = matrix_rows()
    cases = {row["case"] for row in rows}
    fixtures = fixture_names()
    keywords = fix_hint_keywords()
    documented: Set[str] = set()
    for row in rows:
        for keyword in row["keywords"].replace(",", " ").split():
            documented.add(keyword.strip("`"))

    problems: List[str] = []

    for keyword in sorted(keywords - documented):
        problems.append(f"Fix_Hint keyword {keyword!r} has no matrix row")
    for keyword in sorted(documented - keywords):
        if keyword != "fallback" and keyword != "none":
            problems.append(f"matrix keyword {keyword!r} has no Fix_Hint branch")

    for name in sorted(fixtures - cases):
        problems.append(f"fixture {name!r} has no matrix row")
    for row in rows:
        if not row["status"].startswith("Supported"):
            continue
        fixture = row["fixture"]
        if fixture != "-" and fixture not in fixtures:
            problems.append(
                f"Supported row {row['case']!r} names missing fixture "
                f"{fixture!r}")
    for row in rows:
        if row["fixture"] != "-" and row["fixture"] not in fixtures:
            problems.append(
                f"row {row['case']!r} names a fixture that does not exist")
        if row["fixture"] != "-" and not row["status"].startswith("Supported"):
            problems.append(
                f"row {row['case']!r} names fixture {row['fixture']!r} but"
                f" reads {row['status']!r}; a proven pair is Supported")

    examples = example_cases()
    for name in sorted(cases - examples):
        problems.append(
            f"case {name!r} has no worked example on {EXAMPLES.relative_to(ROOT)}")
    for name in sorted(examples - cases):
        problems.append(
            f"worked example {name!r} has no matrix row")

    kinds = counterexample_kinds()
    counterexamples = counterexample_sections()
    for kind in kinds:
        if kind not in counterexamples:
            problems.append(
                f"contract kind {kind!r} has no counterexample block on"
                f" {COUNTEREXAMPLE_PAGE.relative_to(ROOT)}")
    for kind in sorted(set(counterexamples) - set(kinds)):
        problems.append(
            f"counterexample block {kind!r} names no matrix kind")
    for kind, block in counterexamples.items():
        if "counterexample:" not in block:
            problems.append(
                f"counterexample block {kind!r} prints no counterexample"
                " line")
    if list(counterexamples) != [k for k in kinds if k in counterexamples]:
        problems.append(
            f"the counterexample blocks on"
            f" {COUNTEREXAMPLE_PAGE.relative_to(ROOT)} are out of matrix order")

    if problems:
        for problem in problems:
            print(f"  {problem}", file=sys.stderr)
        print(f"Diagnostic coverage check FAILED "
              f"({len(problems)} problem(s))", file=sys.stderr)
        return 1
    print(f"Diagnostic coverage: {len(rows)} matrix row(s), "
          f"{len(fixtures)} fixture(s), {len(examples)} worked example(s), "
          f"{len(counterexamples)} counterexample block(s), "
          f"{len(keywords)} hint keyword(s).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
