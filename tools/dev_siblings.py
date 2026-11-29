#!/usr/bin/env python3
"""Read the developer's local sibling projects from `adacovex-dev.toml`.

The SBOM parser regression checks run the whole pipeline over real
workspaces next to the checkout (a Cargo workspace, an npm workspace, a
CMake tree). No contributor needs one: the committed fixture projects under
`src/tests/projects/` are the CI evidence. The repository therefore ships one
`[[siblings]]` table per known project, and each entry is optional:

    [[siblings]]
    name = "polars"
    path = "../polars"
    ecosystem = ["cargo", "pypi", "github"]

`name` labels the checks, `path` is relative to the repository root, and
`ecosystem` lists the package ecosystems the project may register (the purl
type after `pkg:`). An entry whose path is absent never runs and never
fails: the target records a skip with the reason `missing_reason` returns, so
a clean clone and a CI runner read no sibling at all.

adacovex itself never reads this file; it is a developer configuration, and
`just cli-e2e` is its only reader.

Pure stdlib (tomllib is stdlib from Python 3.11).
"""

import tomllib
from pathlib import Path
from typing import Any, List, NamedTuple, Tuple

ROOT: Path = Path(__file__).resolve().parent.parent
MANIFEST_NAME: str = "adacovex-dev.toml"


class Sibling(NamedTuple):
    """One sibling project a developer checkout may provide."""

    name: str
    path: str
    ecosystems: Tuple[str, ...]


def manifest_path(root: Path = ROOT) -> Path:
    """Return the developer manifest path for a repository root.

    @param root  Repository root that holds the manifest.
    @return The `adacovex-dev.toml` path under that root.
    """
    return root / MANIFEST_NAME


def _text(entry: Any, key: str, index: str) -> str:
    """Read one required, non-empty string from a sibling entry.

    @param entry  Parsed `[[siblings]]` table.
    @param key  Key to read.
    @param index  Entry label for the error message.
    @return The value with surrounding whitespace removed.
    """
    value = entry.get(key) if isinstance(entry, dict) else None
    if not isinstance(value, str) or not value.strip():
        raise ValueError(
            f"{MANIFEST_NAME}: sibling {index} needs a non-empty {key!r}")
    return value.strip()


def _ecosystems(entry: Any, index: str) -> Tuple[str, ...]:
    """Read an entry's ecosystem list, normalised to purl type names.

    @param entry  Parsed `[[siblings]]` table.
    @param index  Entry label for the error message.
    @return The ecosystem names, without a `pkg:` prefix or trailing slash.
    """
    value = entry.get("ecosystem") if isinstance(entry, dict) else None
    if isinstance(value, str):
        value = [value]
    if not isinstance(value, list) or not value:
        raise ValueError(
            f"{MANIFEST_NAME}: sibling {index} needs a non-empty"
            " 'ecosystem' list")
    names: List[str] = []
    for item in value:
        if not isinstance(item, str) or not item.strip():
            raise ValueError(
                f"{MANIFEST_NAME}: sibling {index} has an empty ecosystem"
                " name")
        name = item.strip().removeprefix("pkg:").rstrip("/")
        if name:
            names.append(name)
    if not names:
        raise ValueError(
            f"{MANIFEST_NAME}: sibling {index} has no ecosystem name")
    return tuple(names)


def load_siblings(root: Path = ROOT) -> Tuple[Sibling, ...]:
    """Read every `[[siblings]]` entry from the developer manifest.

    A missing manifest is the empty default: no sibling, no check, no error.

    @param root  Repository root that holds the manifest.
    @return The entries in file order.
    @raises ValueError  When an entry is malformed or a name repeats.
    """
    path = manifest_path(root)
    if not path.is_file():
        return ()
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    entries = data.get("siblings", [])
    if not isinstance(entries, list):
        raise ValueError(
            f"{MANIFEST_NAME}: 'siblings' must be a list of tables")
    siblings: List[Sibling] = []
    seen: set[str] = set()
    for number, entry in enumerate(entries, 1):
        index = f"#{number}"
        name = _text(entry, "name", index)
        if name in seen:
            raise ValueError(
                f"{MANIFEST_NAME}: sibling name {name!r} repeats")
        seen.add(name)
        siblings.append(Sibling(name, _text(entry, "path", index),
                                _ecosystems(entry, index)))
    return tuple(siblings)


def resolve(root: Path, sibling: Sibling) -> Path:
    """Return the sibling's checkout path.

    @param root  Repository root the entry's path is relative to.
    @param sibling  Entry to resolve.
    @return The path named by the entry, absolute when the entry is absolute.
    """
    return root / sibling.path


def missing_reason(root: Path, sibling: Sibling) -> str:
    """Return why a sibling cannot run here, or "" when it can.

    @param root  Repository root the entry's path is relative to.
    @param sibling  Entry to check.
    @return The skip reason a target prints, or "" for a present checkout.
    """
    if resolve(root, sibling).is_dir():
        return ""
    return (f"{MANIFEST_NAME} lists {sibling.path!r} for {sibling.name!r},"
            " but that directory does not exist")


def ecosystem_prefixes(sibling: Sibling) -> Tuple[str, ...]:
    """Return the purl prefixes a sibling's ecosystems allow.

    @param sibling  Entry whose ecosystems to convert.
    @return One `pkg:<type>/` prefix per ecosystem.
    """
    return tuple(f"pkg:{name}/" for name in sibling.ecosystems)
