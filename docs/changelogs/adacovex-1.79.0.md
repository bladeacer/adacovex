# adacovex 1.79.0

Date: _2026-12-05_

Version bumped 1.78.0 -> 1.79.0.

## Changes

### C1: The source walk honours the target's `.gitignore`

A tree that git already ignores is not authored source. The source walk now
reads `<target>/.gitignore` and skips every directory and `.ads` file the
file lists, so a generated or dependency tree never counts in the docstring
coverage. The reader lives in `Adacovex.Gitignore`, and the walk asks it once
per directory and file with the path relative to the target root.

The accepted grammar is the part of gitignore a project uses in practice: a
blank line and a `#` comment, a `!` negation whose last match decides, a
trailing `/` for directories only, an anchored rule for a leading or embedded
slash, and the `*`, `?`, and `**` wildcards. A path below an ignored directory
is ignored too, and a negation cannot re-include it, which is the rule git
applies. A rule the loader cannot keep, because the file has more than 128
patterns or a pattern is wider than 128 characters, is printed on standard
error instead of passing silently.

`--no-gitignore` scans every directory for one run, and `[scan] gitignore`
sets the same choice for a project. An explicit `--skip-dir` name and the
built-in directory list always apply. The system-tool scan keeps its own
rule: a generated build tree is skipped by the build-system predicate
whatever `.gitignore` says. The action gains a `no-gitignore` input.

### C2: Configuration parity reaches the CI surfaces

`just config-parity-check` now also reads the composite action's inputs and
the CI input table. Every configuration key has a CLI mirror, and that mirror
must be reachable from the action and documented in its input table. A keyed
flag the action deliberately leaves out must carry a `CLI_ONLY` reason in the
action-parity gate, so the omission is stated once instead of drifting. The
gate reports both failures and the tools suite covers each one.

## Test Suite

Native suite: 2672/2672 passing across 30 categories, 0 skips.

The new checks cover the matcher grammar (a directory-only rule, a negation,
an anchored rule, the wildcards, a double star, and a path below an ignored
directory), the scan scope with and without gitignore support, an explicit
skip name beside the new rules, and the new `[scan] gitignore` key with its
command-line override. `just tools-check` passes 274 tests, including the two
new parity cases.

## Proof Results

The new unit keeps its matcher in `SPARK_Mode On` code: the recursive match
proves termination with a `Subprogram_Variant`, and every dependency,
range, overflow, and length check is discharged at the gate's 10 000-step
budget. No `SPARK_Mode (Off)` pragma was added outside the two exempted
packages, and no justified VC was added.

The tree proves at the default budget (gnatprove 16.1.0: 1141 VCs, 0 unproved,
0 justified). Self-assessment: Gold, 100% docstrings, DAL-C Achieved, ASIL B
and Class A Achieved under `--standard=all`.

The warm pipeline read 20 133 `newfstatat` calls, 0.2 percent below the
20 170 recorded for 1.78.0 and far below 2x, so the change widened no stat
gap. The same release-profile session read pipeline warm 384.4 ms +/- 9.4 ms
over 10 runs at load 3.44, within 2 percent of the 1.78.0 figure. One
`.gitignore` read per scan is inside that movement.

## Traceability

HLR-SCAN: the source walk honours the target's root `.gitignore` by default,
`--no-gitignore` scans every directory, an explicit skip name still applies,
and the system-tool scan keeps its own build-system rule.

HLR-CONFIG: every configuration key with a CLI mirror reaches the composite
action and a row in the CI input table, or the flag carries a documented
reason for staying on the command line.
