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
performance, SBOM, and CI lookup pages. No page or link was removed.

## Test Suite

## Proof Results

## Traceability
