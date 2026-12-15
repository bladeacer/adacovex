# adacovex 1.80.0

Date: _2026-12-08_

Version bumped 1.79.0 -> 1.80.0.

## Changes

### C1: Contract diagnostics are grouped into families

The fixture projects under `src/tests/projects/contract-errors/` are grouped
into twelve contract families: arithmetic, arrays, floating point, flow, ghost
code, loops, modular types, postconditions, preconditions, records,
statements, and types. Each family has a README that states the contracts it
covers and the checks it expects, so a reader finds the diagnostics for the
kind of contract they wrote.

A new kind of mistake costs a row in
`src/tests/projects/contract-errors/fixtures.toml`, not a hand-written
project. `tools/gen-contract-fixtures.py` writes every case tree from that
table, with its `case.toml`, its metadata, and its broken and fixed variants.
`just test-layout-check` runs the generator with `--check`, so a committed
tree that drifts from its row fails CI. The prove diagnostics suite reads the
same table, so the family list, the matrix, and the fixtures cannot disagree.

### C2: `prove --fix` repairs two proof warnings

`adacovex prove --fix` reports the files that hold a fixable proof warning and
exits `1` without editing anything. `--fix=PATH` (repeatable) opts one file in:
the run removes the statement, proves the target again with a full reanalysis,
and reports whether the warning is gone. A warning that survives rolls the
edit back, unless `--keep-fix` is given. A file the list does not name is never
touched.

Only two warnings are mechanical enough to repair: `statement has no effect`
and `unreachable statement`. The edit planner lives in `Adacovex.Prove_Fix`,
which keeps its classification and edit rules in `SPARK_Mode On` code. Each
warning has its own broken and fixed fixture pair, and the end-to-end suite
checks that the fix lands, the warning disappears, and a second run is clean.

### C3: Every counterexample switch is documented with its output

The new page [Counterexamples](../how-to/prove-counterexamples.md) states the
five forms that request a breaking input and the one form that skips the
search. It states the cache effect: the switch is part of the gnatprove option
string and therefore of the proof result-cache identity, so `on` and `off`
keep separate cache entries. It also shows one generated block per contract
kind in the diagnostics matrix.

`just diagnostics-coverage-check` now fails when a kind that can print a
counterexample has no block, when a block names no matrix kind, when a block
prints no counterexample line, or when the blocks fall out of matrix order.
`adacovex help --counterexamples` works; the help footer already advertised it,
but the topic had no branch. The man-page entry now states the default and the
related flag `--diagnostics`.

## Test Suite

Native suite: 2711/2711 passing across 30 categories, 0 skips. The release adds
10 tests to the 2701 of 1.79.0: the fix flags, the rollback and keep-fix
paths, and the CLI reject cases around them.

The prove diagnostics end-to-end suite gained the counterexample page check and
runs the twelve families. `just tools-check` passes 275 tests, including the
new diagnostics-gate case for the counterexample blocks.

## Proof Results

`Adacovex.Prove_Fix` keeps its classification and edit rules in `SPARK_Mode
On` code with `Global => null` contracts, and its statement scan carries the
loop invariants the prover needs. No `SPARK_Mode (Off)` pragma was added
outside the two exempted packages, and no justified VC was added.

The gate reads 1237 VCs under gnatprove 16.1.0 with 0 unproved and 0
justified, 39 more than the 1198 the 1.79.0 session recorded, all from the new
unit. The SPARK level stays Gold, and `just run-self` keeps the DAL-C tier.

The quiet release-profile session read 20 562 `newfstatat` calls, 2.1 percent
above the 20 133 recorded for 1.79.0 and far below 2x. It started at load
0.77, and its own build raised the recorded reading to 1.90. Pipeline warm
read 417.8 ms, within 9 percent of the 1.79.0 column, and the release dry run
read 418.6 ms at load 2.94.

The earlier 786.4 ms sample at load 3.13 was the `powersave` governor, not the
code. No change widened the stat gap, and the 1.80.0 column supplies the
complete measured set.

## Traceability

HLR-PROOF: `prove` classifies every check kind it reports, prints one
diagnostics block per run, and offers a mechanical repair for the two
fixable proof warnings. The repair is opt-in per file, re-proves the target,
and rolls back an edit that does not remove the warning.

HLR-CLI: every flag has an explicit long spelling and a contextual help entry.
`--counterexamples` states its default and its related flag in the option
table, and `adacovex help --counterexamples` prints the prove help section.
