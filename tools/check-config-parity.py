#!/usr/bin/env python3
"""Check that the configuration keys, the CLI flags, and the docs agree.

`adacovex.toml` (the project file) and `<config>/adacovex.toml` (the global
file) accept a small set of keys.  This gate is the record of which CLI flag
each key mirrors, which flags deliberately stay on the command line, and
which keys are documented.  It fails when the three sources drift:

- a `Known_Flags` entry that is neither mapped to a key nor listed in
  FLAG_ONLY (a new flag must make that decision);
- a `FLAG_TO_KEY`, `ALIAS_OF`, or `FLAG_ONLY` entry that names a flag the
  parser no longer accepts;
- a key the config parsers read that has no row in the docs/reference/
  configuration.md key table, or a table row for a key no parser reads;
- a documented key whose mirror flag is wrong, or a key-only row that names
  a flag;
- a project key the committed sample `adacovex.toml` or the `adacovex init`
  scaffold does not name (an empty file and the shipped file must describe
  the same surface).

Sources of truth:

- CLI flags: the `Known_Flags` constant in src/core/adacovex-config.adb;
- keys: the dispatch in `Read_Settings` (src/core/adacovex-config.adb) and
  the global pin reader in `Global_GNATprove_Pin`
  (src/core/adacovex-prove.adb);
- docs: the `config-keys` table in docs/reference/configuration.md;
- samples: the committed `adacovex.toml` and the `Write_Sample_Project_File`
  literals in src/core/adacovex-config.adb.

Usage:
  python3 tools/check-config-parity.py            # check; exit 1 on drift
  python3 tools/check-config-parity.py --sources  # print the parsed sets
"""

import argparse
import importlib.util
import re
import sys
from pathlib import Path
from types import ModuleType
from typing import Dict, List, Set, Tuple

ROOT: Path = Path(__file__).resolve().parent.parent

Key = Tuple[str, str]  # (section, name)

# ---------------------------------------------------------------------------
# Expected mapping tables (the single source of truth for the parity rule).
# ---------------------------------------------------------------------------

# CLI flag -> the configuration key that carries the same setting.
FLAG_TO_KEY: Dict[str, Key] = {
    "coverage": ("prove", "coverage"),
    "no-coverage": ("prove", "coverage"),
    "jobs": ("prove", "jobs"),
    "level": ("prove", "level"),
    "timeout": ("prove", "timeout"),
    "steps": ("prove", "steps"),
    "memlimit": ("prove", "memlimit"),
    "excludes": ("complexity", "excludes"),
    "skip-path": ("complexity", "skip-path"),
    "cache-expiry": ("cache", "expiry-days"),
    "no-progress": ("output", "progress"),
    "no-gitignore": ("scan", "gitignore"),
    "skip-dir": ("scan", "skip-dir"),
    "gnatprove-version": ("prove", "gnatprove-version"),
}

# Keys with no mirroring flag: global-only settings, and a key whose flag was
# removed when the environment variable took over.
KEY_ONLY: Dict[Key, str] = {
    ("init", "scaffold"): "global-only switch for `adacovex init`",
}

# CLI flags that intentionally have NO configuration key.  Keep this list to
# flags whose value is a property of the run, not of the project; anything
# else must gain a key (and a docs row) instead of a line here.
FLAG_ONLY: Dict[str, str] = {
    "target": "selects the run's target directory",
    "manifest": "selects the run's manifest file",
    "standard": "assessment selection (no key yet)",
    "dal": "assessment selection (no key yet)",
    "asil": "assessment selection (no key yet)",
    "class": "assessment selection (no key yet)",
    "relaxed": "assessment mode (no key yet)",
    "require-spark": "assessment gate (no key yet)",
    "require-docstrings": "assessment gate (no key yet)",
    "require-tests": "assessment gate (no key yet)",
    "require-proof": "assessment gate (no key yet)",
    "fail-on": "one-run CI policy (no key yet)",
    "no-svg": "report shape for one run (no key yet)",
    "no-sbom": "report shape for one run (no key yet)",
    "sbom-format": "report format for one run (no key yet)",
    "emit-svg": "SVG badge output path",
    "emit-markdown": "Markdown report output path",
    "emit-metrics": "metrics output path",
    "out": "output path",
    "verbose": "one run's verbosity (no key yet)",
    "quiet": "one run's verbosity (no key yet)",
    "diagnostics": "finding output shape for one run",
    "tz": "display timezone for one run",
    "cache": "cache enable is the default; only the expiry has a key",
    "no-cache": "one run's cache policy (no key yet)",
    "cache-dir": "cache location for the machine (no key yet)",
    "cache-max": "cache size policy (no key yet)",
    "cache-clear": "one-shot cache action",
    "compare-base": "differential base selection",
    "coverage-delta": "differential threshold",
    "force": "prove option beyond the six keys (no key yet)",
    "no-loop-unrolling": "prove option beyond the six keys (no key yet)",
    "no-inlining": "prove option beyond the six keys (no key yet)",
    "counterexamples": "prove option beyond the six keys (no key yet)",
    "args": "prove option beyond the six keys (no key yet)",
    "suppress-warnings": "prove option beyond the six keys (no key yet)",
    "fix": "autofix edits one target file for one run (no key yet)",
    "keep-fix": "autofix rollback policy for one run (no key yet)",
    "serve": "local dashboard server",
    "serve-workers": "local dashboard worker count",
    "theme": "local dashboard theme",
    "port": "local dashboard port",
    "watch": "local dashboard watch",
    "no-watch": "local dashboard watch off",
    "prove": "subcommand",
    "status": "subcommand",
    "sbom": "subcommand",
    "complexity": "subcommand",
    "spark-coverage": "subcommand",
    "completion": "subcommand",
    "man": "subcommand",
    "tldr": "subcommand",
    "version": "early-exit --version",
    "help": "early-exit --help",
    "check": "subcommand option (--check)",
    "dir": "subcommand option (--dir)",
    "export": "status output selector",
    "metrics": "status output selector",
    "group": "spark-coverage display option",
    "metric": "spark-coverage display option",
    "spark-format": "spark-coverage output option",
    "min-coverage": "spark-coverage display filter",
    "require-coverage": "spark-coverage gate",
    "gate-metric": "spark-coverage gate metric",
}

#  Alias and inverse spellings.  Each names a canonical flag above; the
#  configuration surface does not grow a second name per alias, so an alias
#  never appears in FLAG_ONLY as well.
ALIAS_OF: Dict[str, str] = {
    "workers": "serve-workers",
    "svg-path": "emit-svg",
    "md-path": "emit-markdown",
    "emit-md": "emit-markdown",
    "no-md": "emit-markdown",
    "strict": "relaxed",
    "diff": "compare-base",
    "base": "compare-base",
    "delta": "coverage-delta",
    "spark": "require-spark",
    "docstrs": "require-docstrings",
    "tests": "require-tests",
    "timezone": "tz",
    "format": "sbom-format",
}

DOCS: Path = ROOT / "docs" / "reference" / "configuration.md"
DOCS_BEGIN: str = "<!-- config-keys:begin -->"
DOCS_END: str = "<!-- config-keys:end -->"


# ---------------------------------------------------------------------------
# Parsing
# ---------------------------------------------------------------------------

def cli_flags(root: Path = ROOT) -> Set[str]:
    """Extract the CLI flag names from Known_Flags."""
    path = root / "src" / "core" / "adacovex-config.adb"
    text = path.read_text(encoding="utf-8")
    match = re.search(r"Known_Flags : constant String :=\s*(.*?);", text,
                      re.S)
    if match is None:
        raise SystemExit(f"  ERROR: Known_Flags not found in {path}")
    block = "".join(re.findall(r'"([^"]*)"', match.group(1)))
    return set(block.split())


def parser_keys(root: Path = ROOT) -> Dict[Key, str]:
    """Read every key the configuration parsers dispatch on."""
    keys: Dict[Key, str] = {}
    config = (root / "src" / "core" / "adacovex-config.adb").read_text(
        encoding="utf-8")
    for section, name in re.findall(
            r'In_(\w+) and then Key = "([^"]+)"', config):
        keys[(section.lower(), name)] = "Adacovex.Config"
    prove = (root / "src" / "core" / "adacovex-prove.adb").read_text(
        encoding="utf-8")
    pin = re.search(r"function Global_GNATprove_Pin.*?Name = \"([^\"]+)\"",
                    prove, re.S)
    if pin is not None:
        keys[("prove", pin.group(1))] = "Adacovex.Prove"
    return keys


def docs_keys(root: Path = ROOT) -> Dict[Key, Dict[str, str]]:
    """Read the documented key table (key -> its row cells)."""
    text = (root / "docs" / "reference" / "configuration.md").read_text(
        encoding="utf-8")
    if DOCS_BEGIN not in text or DOCS_END not in text:
        raise SystemExit(f"  ERROR: key table markers missing from {DOCS}")
    block = text[text.index(DOCS_BEGIN):text.index(DOCS_END)]
    rows: Dict[Key, Dict[str, str]] = {}
    for line in block.splitlines():
        line = line.strip()
        if not line.startswith("|") or line.startswith("|---"):
            continue
        cells = [cell.strip() for cell in line.strip("|").split("|")]
        if len(cells) < 5 or cells[0] == "Key":
            continue
        found = re.fullmatch(r"`\[(\w+)\] ([a-z0-9-]+)`", cells[0])
        if found is None:
            raise SystemExit(f"  ERROR: unparsable key cell {cells[0]!r}")
        rows[(found.group(1), found.group(2))] = {
            "scope": cells[1],
            "type": cells[2],
            "default": cells[3],
            "flags": set(re.findall(r"`--([a-z0-9-]+)`", cells[4])),
            "flag_cell": cells[4],
        }
    return rows


def _keys_in_text(lines: List[str]) -> Set[Key]:
    """Read (section, key) pairs from TOML-like lines, comments included."""
    found: Set[Key] = set()
    section = ""
    for raw in lines:
        line = raw.strip()
        if line.startswith("#"):
            line = line.lstrip("#").strip()
        header = re.fullmatch(r"\[([A-Za-z0-9_-]+)\]", line)
        if header is not None:
            section = header.group(1).lower()
            continue
        entry = re.match(r"([a-z0-9-]+)\s*=", line)
        if entry is not None and section:
            found.add((section, entry.group(1)))
    return found


def sample_keys(root: Path = ROOT) -> Set[Key]:
    """Read the committed sample `adacovex.toml`, commented keys included."""
    return _keys_in_text(
        (root / "adacovex.toml").read_text(encoding="utf-8").splitlines())


def init_keys(root: Path = ROOT) -> Set[Key]:
    """Read the keys the `adacovex init` scaffold writes."""
    text = (root / "src" / "core" / "adacovex-config.adb").read_text(
        encoding="utf-8")
    start = text.index("function Write_Sample_Project_File")
    end = text.index("end Write_Sample_Project_File;", start)
    body = text[start:end]
    lines: List[str] = []
    for literal in re.findall(r'Put_Line \(\s*F,\s*"((?:[^"]|"")*)"\)', body):
        lines.append(literal.replace('""', '"'))
    return _keys_in_text(lines)


# ---------------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------------

def _mapping_errors(flags: Set[str], keys: Dict[Key, str]) -> List[str]:
    """Check the flag-to-key tables against the parser's flag set."""
    errors: List[str] = []
    for flag in sorted(FLAG_TO_KEY):
        if flag not in flags:
            errors.append(f"FLAG_TO_KEY names `{flag}`, which is not a CLI"
                          " flag")
        elif FLAG_TO_KEY[flag] not in keys:
            errors.append(f"`--{flag}` maps to {FLAG_TO_KEY[flag]}, which no"
                          " config parser reads")
    for flag in sorted(FLAG_ONLY):
        if flag not in flags:
            errors.append(f"FLAG_ONLY names `{flag}`, which is not a CLI"
                          " flag")
    for alias, target in sorted(ALIAS_OF.items()):
        if alias not in flags:
            errors.append(f"ALIAS_OF names `{alias}`, which is not a CLI flag")
        if target not in flags:
            errors.append(f"ALIAS_OF maps `{alias}` to `{target}`, which is"
                          " not a CLI flag")
        if target in ALIAS_OF:
            errors.append(f"ALIAS_OF maps `{alias}` to `{target}`, which is"
                          " itself an alias")
    for flag in sorted(flags):
        listed = int(flag in FLAG_TO_KEY) + int(flag in FLAG_ONLY) \
            + int(flag in ALIAS_OF)
        if listed == 0:
            errors.append(
                f"CLI flag `--{flag}` has no configuration key and no"
                " documented reason; add a key, or a FLAG_ONLY line naming"
                " why it stays on the command line")
        elif listed > 1:
            errors.append(f"CLI flag `--{flag}` is listed in more than one"
                          " mapping table (an alias belongs in ALIAS_OF"
                          " only)")
    return errors


def _docs_errors(keys: Dict[Key, str], docs: Dict[Key, Dict[str, str]],
                 flags: Set[str]) -> List[str]:
    """Check the documented key table against the parsers and the flags."""
    errors: List[str] = []
    for key in sorted(set(keys) - set(docs)):
        errors.append(f"config key {key} is read but has no row in the"
                      f" {DOCS.name} key table")
    for key in sorted(set(docs) - set(keys)):
        errors.append(f"the {DOCS.name} key table documents {key}, which no"
                      " config parser reads")
    for key in sorted(set(docs) & set(keys)):
        row = docs[key]
        expected = "global" if key in KEY_ONLY else "both"
        if row["scope"] != expected:
            errors.append(f"{key}: scope reads {row['scope']!r}, expected"
                          f" {expected!r}")
        missing = [flag for flag, mapped in FLAG_TO_KEY.items()
                   if mapped == key and flag not in row["flags"]]
        extra = sorted(row["flags"] - {flag for flag, mapped in
                                       FLAG_TO_KEY.items() if mapped == key})
        if missing:
            errors.append(f"{key}: the Flag cell omits"
                          f" {', '.join('--' + f for f in missing)}")
        if extra:
            errors.append(f"{key}: the Flag cell names"
                          f" {', '.join('--' + e for e in extra)}, which is"
                          " not mapped to this key")
        if key in KEY_ONLY and row["flags"]:
            errors.append(f"{key}: a key-only setting must not name a flag")
        for flag in sorted(row["flags"]):
            if flag not in flags:
                errors.append(f"{key}: the Flag cell names `--{flag}`, which"
                              " is not a CLI flag")
    return errors


def _sample_errors(docs: Dict[Key, Dict[str, str]], sample: Set[Key],
                   init: Set[Key]) -> List[str]:
    """Check that the committed sample and the scaffold name every key."""
    errors: List[str] = []
    project = {key for key, row in docs.items() if row["scope"] == "both"}
    for where, found in (("adacovex.toml", sample),
                         ("the adacovex init scaffold", init)):
        for key in sorted(project - found):
            errors.append(f"{where} does not name the project key {key}")
        for key in sorted(found - project):
            errors.append(f"{where} names {key}, which is not a project key")
    return errors


def _action_module() -> ModuleType:
    """Load the action-parity gate, the single owner of the CI mapping."""
    path = ROOT / "tools" / "check-action-parity.py"
    spec = importlib.util.spec_from_file_location("check_action_parity", path)
    if spec is None or spec.loader is None:
        raise SystemExit(f"  ERROR: cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _ci_surface_errors(flags: Set[str]) -> List[str]:
    """Check every keyed flag against the action inputs and their docs rows.

    A configuration key has a CLI mirror. That mirror must be reachable from
    the composite action (an input) and the input must have a row in the CI
    input table. A keyed flag the action deliberately leaves out must carry a
    CLI_ONLY reason in the action-parity gate, so the omission is stated once
    instead of drifting.
    """
    module = _action_module()
    inputs: Set[str] = module.action_inputs()
    docs: Set[str] = module.docs_inputs()
    cli_only: Dict[str, str] = module.CLI_ONLY
    errors: List[str] = []
    for flag in sorted(FLAG_TO_KEY):
        if flag not in flags:
            continue
        expected: str = module.expected_input(flag)
        if expected in inputs:
            if expected not in docs:
                errors.append(
                    f"`--{flag}` maps to {FLAG_TO_KEY[flag]} and has the"
                    f" action input `{expected}`, but that input has no row"
                    " in docs/reference/ci-cd-action.md")
        elif flag not in cli_only:
            errors.append(
                f"`--{flag}` maps to {FLAG_TO_KEY[flag]}, but the action"
                f" exposes no input for it and no CLI_ONLY reason says why")
    return errors


def check(root: Path = ROOT) -> int:
    """Run every parity check; return 0 on success, 1 on drift."""
    flags = cli_flags(root)
    keys = parser_keys(root)
    docs = docs_keys(root)
    errors: List[str] = []
    errors.extend(_mapping_errors(flags, keys))
    errors.extend(_docs_errors(keys, docs, flags))
    errors.extend(_sample_errors(docs, sample_keys(root), init_keys(root)))
    errors.extend(_ci_surface_errors(flags))
    if errors:
        for error in errors:
            print(f"  ERROR: {error}")
        print(f"  Configuration parity check FAILED ({len(errors)} error(s))")
        return 1
    keys_with_flags = len({key for key in FLAG_TO_KEY.values()})
    print(f"  config keys: {len(keys)} | mirrored by {keys_with_flags}"
          f" flag(s) | key-only: {len(KEY_ONLY)}")
    print("  every keyed flag reaches the action and its CI input row")
    print(f"  CLI flags: {len(flags)} | mapped: {len(FLAG_TO_KEY)} |"
          f" aliases: {len(ALIAS_OF)} | documented exceptions:"
          f" {len(FLAG_ONLY)}")
    print("  Configuration parity check passed.")
    return 0


def main(argv: List[str]) -> int:
    """Parse the arguments and run the requested mode."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sources", action="store_true",
                        help="print the parsed key and flag sets")
    args = parser.parse_args(argv)
    if args.sources:
        print(f"flags: {sorted(cli_flags())}")
        print(f"keys: {sorted(parser_keys())}")
        print(f"docs: {sorted(docs_keys())}")
        print(f"sample: {sorted(sample_keys())}")
        print(f"init: {sorted(init_keys())}")
        return 0
    return check()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
