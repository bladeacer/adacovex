# adacovex 1.82.0

Date: _2026-12-23_

Version bumped 1.81.0 -> 1.82.0.

## Changes

### C1: The perf report names the gnatprove the project proves with

The host profile on [Measured figures](../stats/index.md) recorded `unknown`
for gnatprove, because the measurement host has no `gnatprove` on its `PATH`.
adacovex resolves gnatprove through Alire, so `just perf-report` now reads the
`[[depends-on]]` pin from `alire-dev.toml` and prints it with the marker `via
Alire`. The pin comes from `tools/check-version-consistency.py`, the single
owner of that rule, so the report cannot name a version the gate rejects.

### C2: The section entry pages group their links by task

The [tutorial](../tutorial/index.md), [how-to](../how-to/index.md), and
[reference](../reference/index.md) entry pages had an uneven flow: the how-to
index linked reference pages under task headings, and it left the proving
pages out. The pages now group links in reading order -- install and set up,
assess a project, prove and diagnose, read the results, publish in CI, and
contribute -- and the reference index separates the proof, dashboard,
performance, SBOM, and CI lookup pages. No page or link was removed. The
[explanation](../explanation/index.md) index now separates quality and debt
from performance, and every entry has one line that says what the page covers.

### C3: The rewrite-block test accepts a finished page

`just tools-check` failed on every page whose rewrite was done, because the
test demanded a rewrite-notes block from every hand-written page. The block's
own first line says to delete it when the rewrite lands, so the test now
checks the shape only when a block is present. It still fails a page that
keeps a marker without a block, and the glossary pages gained the missing
Diataxis line.

## Test Suite

## Proof Results

## Traceability
