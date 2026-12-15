#!/usr/bin/env python3
"""Shared repo-file discovery for the doc-sync tools.

Both tools/update-proof-status.py and tools/update-test-count.py rewrite
anchored metric phrases (VC counts, SPARK level, test counts) across the
repo.  The file set must be derived from the tree, not maintained as a
hardcoded list, so a new doc file carrying a metric is picked up
automatically and can never go stale.  This module owns that discovery.

Rules:

  * every text file under the repo root is a candidate;
  * generated outputs are excluded: docs/api-docs/ (gnatdoc), docs/badges/
    (SVG), docs/test_result.md (just test), sbom.json, obj/, bin/,
    the docs Sphinx build output (docs/_build), the Python virtualenv
    (.venv), the Alire build state (alire.lock, alire/settings.toml,
    alire/build_hash_inputs), and the two generated Ada specs
    (src/adacovex_version_info.ads, src/adacovex-dashboard_template.ads);
  * historical records are excluded: past-release changelogs
    (docs/changelogs/adacovex-<v>.md other than the current dev changelog
    derived from the version in alire-dev.toml), past proof ledgers
    (docs/explanation/proof/*-ledger.md other than the one for the gnatprove version
    pinned in alire-dev.toml), and
    their release-time numbers;
  * the tool scripts themselves (tools/*.py) are excluded: they contain the
    anchored patterns as regex source and must never be rewritten.

The release + index manifests (alire/releases/*.toml, index/**/covex-*.toml)
carry the crate description, so they stay in the scanned set: a metric phrase
added to the description must reach every copy, or `just description CHECK=1`
(and therefore bump-version / release) would re-propagate a stale value.

The description deliberately carries no metric. A test count or a VC count is
a vanity number that moves on almost every change, and a past release's
manifest describing the current tree's suite or proof surface is misleading,
so the manifests state the SPARK level only. Nothing here syncs a count into
them, and `just description CHECK=1` is the gate that keeps that true.
"""

import os
import re
from pathlib import Path
from typing import Iterator, Optional

ROOT: Path = Path(__file__).resolve().parent.parent

# Directories that never carry live metric phrases: generated output,
GENERATED_DIRS: frozenset = frozenset({
    ".git", ".venv", "obj", "bin", "dist", "docs/api-docs", "docs/badges",
    "docs/_build", "tools",
})

#  Directory names pruned wherever they appear, before their contents are
#  read.  A vendored tree (src/tests/e2e/dashboard/node_modules) and a build
#  cache can be
#  larger than the repository, and filtering them after `rglob` made the
#  metric-sync checks the slowest gates in `just check`.
PRUNE_NAMES: frozenset = frozenset({
    ".git", ".venv", "__pycache__", "node_modules", "obj", "bin", "dist",
})

# Individual generated/build-state files.
GENERATED_FILES: frozenset = frozenset({
    "docs/test_result.md",
    "sbom.json",
    "src/adacovex_version_info.ads",
    "src/adacovex-dashboard_template.ads",
})

# Text suffixes a metric phrase could appear in.
TEXT_SUFFIXES: frozenset = frozenset({".md", ".toml", ".yml", ".yaml", ".map", ".txt"})


def dev_version() -> Optional[str]:
    """Return the `version = "x.y.z"` from alire-dev.toml, or None."""
    path: Path = ROOT / "alire-dev.toml"
    if not path.exists():
        return None
    m: Optional[re.Match] = re.search(
        r'^version\s*=\s*"(\d+\.\d+\.\d+)"', path.read_text(errors="replace"),
        re.M,
    )
    return m.group(1) if m else None


def gnatprove_version() -> Optional[str]:
    """Return the gnatprove version pinned in alire-dev.toml, or None."""
    path: Path = ROOT / "alire-dev.toml"
    if not path.exists():
        return None
    m: Optional[re.Match] = re.search(
        r'^gnatprove\s*=\s*"\^?(\d+\.\d+\.\d+)"',
        path.read_text(errors="replace"),
        re.M,
    )
    return m.group(1) if m else None


def current_changelog() -> Path:
    """Path of the current dev changelog (derived, never hardcoded)."""
    v: Optional[str] = dev_version()
    return ROOT / "docs" / "changelogs" / (f"adacovex-{v}.md" if v else ".none")


def current_ledger() -> Path:
    """Path of the current proof ledger (derived, never hardcoded)."""
    v: Optional[str] = gnatprove_version()
    return ROOT / "docs" / "explanation" / "proof" / (f"{v}-ledger.md" if v else ".none")


def iter_live_files() -> Iterator[Path]:
    """Yield every repo file whose metric phrases may need syncing."""
    current: frozenset = frozenset({current_changelog(), current_ledger()})
    for dirpath, dirnames, filenames in os.walk(ROOT):
        rel_dir = Path(dirpath).relative_to(ROOT)
        kept: list = []
        for name in sorted(dirnames):
            rel = (rel_dir / name).as_posix()
            if name in PRUNE_NAMES or rel in GENERATED_DIRS:
                continue
            kept.append(name)
        dirnames[:] = kept
        for name in sorted(filenames):
            p = Path(dirpath) / name
            rel = p.relative_to(ROOT)
            parts: tuple = rel.parts
            if rel.as_posix() in GENERATED_FILES:
                continue
            # Historical records: past-release changelogs and past proof
            # ledgers, except the current ones.  A hub page such as
            # docs/explanation/proof/index.md carries *current* metrics, so it stays live.
            if parts[:2] == ("docs", "changelogs") and p not in current:
                continue
            if parts[:3] == ("docs", "explanation", "proof") \
                    and p.name.endswith("-ledger.md") and p not in current:
                continue
            # Only text files that could carry metric phrases.
            if p.name != "Makefile" and p.suffix not in TEXT_SUFFIXES:
                continue
            # Skip binary files (NUL-byte sniff) and unreadable files.
            try:
                data: bytes = p.read_bytes()
            except OSError:
                continue
            if b"\x00" in data:
                continue
            yield p


def live_files() -> list:
    """All live files as a sorted list (stable order for --check output)."""
    return sorted(iter_live_files(), key=lambda p: p.relative_to(ROOT).as_posix())


def record_free_files() -> list:
    """Live files that a metric sync may rewrite: every release record is out.

    A changelog states what its release measured, so a later run must never
    restate it.  Until the version is bumped the newest changelog still
    matches the version in alire-dev.toml, so live_files alone would treat
    it as the dev changelog and rewrite it.

    @return The live files, with docs/changelogs/ excluded.
    """
    return [
        p for p in live_files()
        if p.relative_to(ROOT).parts[:2] != ("docs", "changelogs")]
