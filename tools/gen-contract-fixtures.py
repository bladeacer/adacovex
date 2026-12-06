#!/usr/bin/env python3
"""Generate the contract-error fixture projects from one template per family.

Every case is a pair of standalone Alire crates: a **broken** variant that
carries one contract-writing mistake, and a **fixed** counterpart that proves.
The pair, the manifests, the project files, the READMEs, and the `case.toml`
metadata are mechanical, so this script owns them.

The input is `src/tests/projects/contract-errors/fixtures.toml`:

* `[family.<name>]` states the family title, the summary its README opens
  with, and the two package templates (a spec and a body). Each template
  carries `{{package}}` for the package name and `{{decls}}` for the case's
  declarations.
* `[[case]]` is one row per fixture kind: its family, the check kind the
  diagnostics block must name, the shape flags, its README prose, and the
  spec and body declarations for the broken and fixed variants.

A new kind therefore costs one row, not a project: the manifests, paths,
READMEs, and package wrappers come from the family template.

Usage:
  python3 tools/gen-contract-fixtures.py           # write every fixture
  python3 tools/gen-contract-fixtures.py --check   # fail when one is stale

Exit code 0 when every fixture is written (or current, with --check), 1 when
a fixture is stale.
"""

import argparse
import sys
import tomllib
from pathlib import Path
from typing import Dict, List, Tuple

ROOT: Path = Path(__file__).resolve().parent.parent
CONTRACT_DIR: Path = ROOT / "src" / "tests" / "projects" / "contract-errors"
TABLE: Path = CONTRACT_DIR / "fixtures.toml"

ALIRE: str = """\
name = "{crate}"
version = "0.1.0"
project-files = ["{crate}.gpr"]

[[depends-on]]
gnatprove = "^{pin}"
"""

GPR: str = """\
project {project} is
   for Source_Dirs use ("src");
   for Object_Dir use "obj";
end {project};
"""

VARIANT_README: str = """\
# {crate}

The {variant} variant of the `{name}` contract-error fixture. It carries its
own Alire manifest and GNAT project file, so `adacovex prove` can run over it
as a standalone project. The generator that writes it is
`tools/gen-contract-fixtures.py`; edit `fixtures.toml`, never this tree.
"""

CASE_META: str = """\
# Expected diagnostics for this contract-error fixture.
# kind is the warning the block must name; warning = true means the proof
# stays green and the finding prints with warning severity.
kind = "{kind}"
compile_error = {compile_error}
{extra}warning = {warning}
"""

FAMILY_README: str = """\
# {title}

{summary}

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
{rows}

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
"""

INDEX_README: str = """\
# Contract-error fixtures

One family per kind of contract a writer gets wrong. Every case is a
standalone Alire crate pair: a **broken** variant that carries the mistake and
a **fixed** counterpart that proves.

| Family | Cases | Contracts it covers |
|--------|-------|---------------------|
{rows}

`tools/gen-contract-fixtures.py` writes every tree from `fixtures.toml`, so a
new kind is one row, not a project.
"""


class FixtureError(Exception):
    """A table row that cannot be rendered."""


def load_table() -> Tuple[Dict[str, dict], List[dict]]:
    """Read the fixture table.

    @return The family map by name and the case rows in table order.
    """
    if not TABLE.is_file():
        raise SystemExit(f"error: fixture table missing: {TABLE}")
    data = tomllib.loads(TABLE.read_text(encoding="utf-8"))
    families: Dict[str, dict] = data.get("family", {})
    cases: List[dict] = data.get("case", [])
    if not families or not cases:
        raise SystemExit(f"error: {TABLE} needs a family map and cases")
    for row in cases:
        if row.get("family") not in families:
            raise SystemExit(
                f"error: case {row.get('name')!r} names unknown family "
                f"{row.get('family')!r}")
    return families, cases


def crate_names(name: str) -> Tuple[str, str]:
    """Return the crate and package name stems for a case.

    @param name  Case name in snake case.
    @return The crate stem and the package stem, both in their Ada casing.
    """
    words: List[str] = name.split("_")
    crate: str = "prove_diag_" + name
    package: str = "Prove_Diag_" + "_".join(word.capitalize() for word in words)
    return crate, package


def shape_label(row: dict) -> str:
    """State what the diagnostics block should do for one case.

    @param row  The case row.
    @return A short phrase for the family README table.
    """
    if row.get("compile_error"):
        return "the run fails with the compile error and no block"
    if row.get("warning"):
        return "the proof stays green and the finding is a warning"
    return "the run fails with a diagnostics block"


def render_case(row: dict, families: Dict[str, dict], pin: str) -> Dict[Path, str]:
    """Render every file of one case pair.

    @param row  The case row.
    @param families  The family map, whose templates wrap the declarations.
    @param pin  The gnatprove pin the fixture manifests declare.
    @return A map from the file path to its content.
    """
    name: str = row["name"]
    family: dict = families[row["family"]]
    crate, package = crate_names(name)
    files: Dict[Path, str] = {}
    base: Path = CONTRACT_DIR / row["family"] / name
    extra: str = ""
    if row.get("shape"):
        extra = f'shape = "{row["shape"]}"\n'
    files[base / "case.toml"] = CASE_META.format(
        kind=row.get("kind", ""),
        compile_error="true" if row.get("compile_error") else "false",
        warning="true" if row.get("warning") else "false",
        extra=extra)
    files[base / "README.md"] = row["readme"].strip() + "\n"
    for variant in ("broken", "fixed"):
        vcrate: str = f"{crate}_{variant}"
        vpackage: str = f"{package}_{variant.capitalize()}"
        root: Path = base / variant
        files[root / "alire.toml"] = ALIRE.format(crate=vcrate, pin=pin)
        files[root / f"{vcrate}.gpr"] = GPR.format(project=vpackage)
        files[root / "README.md"] = VARIANT_README.format(
            crate=vcrate, variant=variant, name=name)
        spec: str = family["spec_template"].replace(
            "{{package}}", vpackage).replace(
                "{{decls}}", row[variant + "_spec"].strip("\n") + "\n")
        body: str = family["body_template"].replace(
            "{{package}}", vpackage).replace(
                "{{decls}}", row[variant + "_body"].strip("\n") + "\n")
        files[root / "src" / f"{vcrate}.ads"] = spec
        files[root / "src" / f"{vcrate}.adb"] = body
    return files


def render_readmes(families: Dict[str, dict],
                   cases: List[dict]) -> Dict[Path, str]:
    """Render the family READMEs and the fixture-root index.

    @param families  The family map.
    @param cases  The case rows.
    @return A map from the README path to its content.
    """
    files: Dict[Path, str] = {}
    index_rows: List[str] = []
    for family_name, family in families.items():
        members: List[dict] = [
            row for row in cases if row["family"] == family_name]
        rows: List[str] = [
            f"| `{row['name']}` | `{row.get('kind', '')}` | "
            f"{shape_label(row)} | "
            f"`{family_name}/{row['name']}/` |"
            for row in members
        ]
        files[CONTRACT_DIR / family_name / "README.md"] = FAMILY_README.format(
            title=family["title"],
            summary=family["summary"].strip(),
            rows="\n".join(rows))
        index_rows.append(
            f"| [{family['title']}]({family_name}/README.md) | "
            f"{len(members)} | {family['summary'].strip()} |")
    files[CONTRACT_DIR / "README.md"] = INDEX_README.format(
        rows="\n".join(index_rows))
    return files


def case_paths() -> List[Path]:
    """Return every directory that holds a committed case.

    @return The case directories, found by their `case.toml`.
    """
    return sorted(path.parent for path in CONTRACT_DIR.rglob("case.toml"))


def main() -> int:
    """Write or verify every fixture tree.

    @return 0 when the fixtures are written or current, 1 when one is stale.
    """
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true",
                        help="verify the committed trees instead of writing")
    args = parser.parse_args()
    pin: str = "16.1.0"
    for manifest in (ROOT / "alire-dev.toml", ROOT / "alire.toml"):
        text: str = manifest.read_text(encoding="utf-8")
        for line in text.splitlines():
            stripped: str = line.strip().replace(" ", "")
            if stripped.startswith("gnatprove="):
                pin = stripped.split("=", 1)[1].strip('"')
                break
    families, cases = load_table()
    files: Dict[Path, str] = {}
    try:
        for row in cases:
            files.update(render_case(row, families, pin))
    except (FixtureError, KeyError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    files.update(render_readmes(families, cases))

    stale: List[Path] = []
    for path, content in files.items():
        current: str = ""
        if path.is_file():
            current = path.read_text(encoding="utf-8")
        if current != content:
            stale.append(path)
            if not args.check:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(content, encoding="utf-8")
    expected: set = {
        path for path in files if path.name != "obj"}
    for case in case_paths():
        for variant in ("broken", "fixed"):
            crate, _ = crate_names(case.name)
            root: Path = case / variant
            for path in root.rglob("*"):
                if path.is_file() and "obj" not in path.parts and \
                        path not in expected and path.name not in (
                            "alire.toml", f"{crate}_{variant}.gpr",
                            "README.md", f"{crate}_{variant}.ads",
                            f"{crate}_{variant}.adb"):
                    stale.append(path)
    if args.check:
        if stale:
            for path in stale:
                print(f"  stale: {path.relative_to(ROOT)}", file=sys.stderr)
            print(f"Contract fixtures FAILED ({len(stale)} file(s))",
                  file=sys.stderr)
            return 1
        print(f"Contract fixtures: {len(cases)} case(s) in "
              f"{len(families)} family(ies), all current.")
        return 0
    print(f"Contract fixtures: {len(cases)} case(s) in {len(families)} "
          f"family(ies), {len(files)} file(s) written.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
