# Proving and writing SPARK proofs

<!-- no-covex-docs-loc: proof guide with worked examples, the line cap does not apply -->

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: how-to.
- ¬ How adacovex runs gnatprove through adacovex prove and how the proof result is graded.
- ¬ What a proof contains: verification conditions, proof levels Stone to Platinum, and SPARK proof coverage.
- ¬ Writing SPARK contracts: Pre, Post, Global, SPARK_Mode, loop invariants; bodies must opt in to SPARK_Mode On.
- ¬ Strict versus relaxed mode and proof patches for vendored code; links to patches and diagnostics pages.
- ¬ Proof discipline: no third SPARK_Mode Off package and no justified VCs.
-->

adacovex runs [gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove), reads its summary, and grades the result against
the [SPARK assurance levels](../api-docs/adacovex-spark-levels.md). This page
is the guide to both halves: **how proving works** under adacovex, and
**how to write proofs** -- contracts in your own code, and -- when the code
is vendored and cannot be modified -- **[proof patches](../glossary/ste100/tooling-terms.md#technical-name-proof-patch)** that add the
contracts for you (see [Proof patches over vendored code](proving-patches.md)).

## Proving a project with adacovex

```bash
adacovex prove --target=.
```

The `prove` [subcommand](../glossary/ste100/tooling-terms.md#technical-name-subcommand) (full options:
[CLI reference -- the `prove` subcommand](../reference/cli-reference-flags.md#the-prove-subcommand)):

1. **Resolves gnatprove** without requiring the target to declare it:
   manifest pin > global pin > `$PATH` > cached [toolkit](../glossary/ste100/tooling-terms.md#technical-name-toolkit) > download. Full
   order and per-method detail:
   [Architecture -- GNATprove toolchain resolution](../explanation/architecture-dependencies.md#gnatprove-toolchain-resolution-prove-subcommand).
2. **Runs gnatprove** against the target (or against a patched tree copy
   when proof patches are present -- see
   [Proof patches over vendored code](proving-patches.md#proof-patches-proving-vendored-dependencies))
   and writes the summary to `<target>/obj/gnatprove/gnatprove.out` -- the same
   location the assessment pipeline discovers -- with the per-check results in
   its `gnatprove.sarif` sibling (see
   [The SARIF report](#the-sarif-report)).
 3. **Falls through to the full assessment**. The assessment parses the fresh
    summary. One command both proves and assesses. The `--require-*` CI gates
   apply to the proof run directly (`--require-spark=Gold
    --require-proof=100` and more; see
   [CLI reference -- CI threshold gates](../reference/cli-reference-options.md#ci-threshold-gates---require-)).

The [result cache](../glossary/ste100/tooling-terms.md#technical-name-result-cache) serves unchanged targets so repeated runs are cheap.
`--force` bypasses the cache and forces a full gnatprove reanalysis. A target
without a `gnatprove.out` at all is graded `Stone` with proof metrics `N/A`.
Run `prove` to generate one.

### Supported gnatprove versions

The documented floor is gnatprove 15.1.0. The parser carries the 15.x and 16.x
summary layouts, the SARIF report, the per-unit (`-u`) option, and the proof
options that adacovex sends; the 1.8.0 proof record read 503 VCs on gnatprove
15.1.0. Newer 15.x and 16.x releases need no adacovex change.

The dev manifest pins `~16.1.0` for reproducible measurements, not because a
newer prover is required. A caret range resolves the latest 16.x release, so
the tilde keeps the local and CI runs on one minor line.

### The two caches -- why prove timings vary

`prove` interacts with two independent caches, and knowing which one is
cold explains every timing you will see:

- The **result cache** (`<cache>/<version>/`, or `--cache-dir`) is
  adacovex's own store. Its whole-run entry is keyed on the proof-input
  content hash (every `.ads`/`.adb`, the `.gpr`, and the option string). A
  hit serves the stored proof and skips gnatprove -- the short-circuit that
  makes an unchanged tree prove in tens of milliseconds. A partial edit still
  runs gnatprove once, because the project proof is assembled from one run.
- The **per-unit entries** (`proveunit:`) key each unit by resolved path,
  content, `with` closure, options, and identity; the run reports `N/M hit`.
- The **gnatprove session store** (`<target>/obj/gnatprove/`) is
  gnatprove's internal per-unit session. When adacovex does spawn
  gnatprove (a result-cache miss), the session decides the cost: a
  complete session re-analyses only changed units; a wiped or partial
  session re-analyses from scratch.

Concretely, for an unchanged target:

| Result cache | gnatprove session | What a `prove` run costs |
|--------------|-------------------|--------------------------|
| hit | any | ~tens of ms -- the short-circuit |
| miss | complete | a few seconds -- gnatprove re-verifies quickly, then re-stores |
| miss | wiped | the full solver run -- tens of seconds on a large proof |
| miss | partial | lands between the two -- gnatprove re-analyses the missing units |

The partial-session row is the easy one to misread: a targeted
`gnatprove -u <unit>` run, a killed proof, or a hand-delete under
`obj/gnatprove/` leaves the session incomplete, and the next result-cache
miss re-proves just the gap -- so consecutive runs alternate between
instant and multi-second. Once one full `prove` completes, the session is
complete again and back-to-back runs stay at the short-circuit. This is
content-keyed cache behaviour, not a cache fault: any source edit (or a
docs edit that changes the bundled manual in `src/`) legitimately changes
the key and re-proves once.

`just bench` samples both extremes (prove warm = hit; prove cold = result
cache *and* session wiped), so its numbers are always one of the stable
shapes. Category definitions and current figures:
[Performance](../explanation/perf/index.md).

### Prove output: concise locally, raw in CI

A local `prove` run captures the gnatprove output and replays it once
the run finishes. The replay keeps every actionable line: check results,
errors, warnings, and the summary. It drops the `Phase N of M:` progress
lines, the suppression-tagged notice blocks with their continuation
lines, and the blank lines those drops leave behind. Runs of blank lines
collapse to one.

When standard output is a terminal, the capture streams through a pipe and
the phase line follows gnatprove's own `Phase N of M:` as `N/M prove`; the
capture file stays byte-identical. Every other run keeps the batch capture.

The replay opens and closes with one blank line, so it never runs into
the lines adacovex prints around it. When it removes notices, it states
so on one line:

```
  filtered: 9 informational notice(s) hidden (--verbose shows them)
```

When gnatprove fails, the final line adds the failure detail, for
example `ERROR: gnatprove exited with code 1 (error lines: 2 above)`.

When the run leaves unproved checks, a [diagnostics block](../glossary/ste100/proof-terms.md#technical-name-diagnostics-block) follows the
replay. The block names the prover identity, the source location and
check kind of each finding, and one fix hint:

```
  proof:     2 unproved check(s) (prover 16.1.0)
    adacovex-types.adb:54:08  postcondition
    adacovex-prove.adb:120:14  range check
  fix:       state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

An initialization finding is marked `(flow analysis)`, the block lists at
most eight findings, and it says how many it left out. The fix hint
follows the first check's kind: a bound check needs a subtype constraint
or a precondition, a postcondition needs the loop invariant it derives
from, an assertion needs the fact stated where the body makes it true, a
termination check needs a `Loop_Variant`, and an initialization finding
needs the object written before its first read. A run with no finding
prints no block.

The two output modes are fixed. Locally the mode is **concise**: the
capture, the replay, and the diagnostics block. `--verbose` turns the
capture off and streams the raw prover output live with no block. CI
passes `--verbose`, so CI keeps the full, unedited prover stream.

The flags that drive this behaviour: `--quiet`, `--suppress-warnings`,
and `--suppress-warnings=SETS`.
[CLI reference -- the `prove` subcommand](../reference/cli-reference-flags.md#the-prove-subcommand).

The block shapes, what each check kind asks you to change, and how to tell a
budget problem from a real counterexample are on
[Reading a prove failure](proving-diagnostics.md).

### The SARIF report

Every `prove` run leaves two files in `<target>/obj/gnatprove/`. The
summary `gnatprove.out` holds the category counts, and its sibling
`gnatprove.sarif` holds one result per reported check (unit, line, check
kind, message) in
[SARIF](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html),
the OASIS Static Analysis Results Interchange Format.

The assessment and `adacovex spark-coverage` read the pair, and the result
cache stores and restores both, so a warm run over a wiped tree leaves the
same pair a real run does. Because [SARIF](../glossary/ste100/identifiers.md#technical-name-sarif) is an open standard, ordinary
consumers open the file without adacovex: an editor plugin such as the
SARIF Viewer extension for VS Code lists every finding with clickable
locations, and GitHub code scanning ingests it through the `upload-sarif`
action.

The consumer side -- what the `spark-coverage` report shows over the pair,
and its coverage gate -- is on
[CLI reference -- `spark-coverage`](../reference/cli-reference-flags.md#spark-coverage).

## What a proof contains

gnatprove reports [verification conditions](../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc) (VCs) per check category. The
summary in `gnatprove.out` breaks them down as:

| Category | What it covers |
|----------|----------------|
| Run-time checks | Index bounds, overflow, division-by-zero, range checks -- absence of run-time errors |
| Assertions | User `pragma Assert` statements and pre/postcondition checks |
| Functional contracts | `Pre` / `Post` / `Global` contract satisfaction |
| Data dependencies | Flow analysis: uninitialized reads, effective `Global` contracts |
| Initialization | All objects initialized before first use |
| Termination | `Loop_Variant` / recursion bounds (subprograms proved terminating) |

The honest **proved** count is `total - justified - unproved` (flow plus
provers). The [assurance level](../api-docs/adacovex-spark-levels.md) is
derived from how many of each category were discharged:

- **Stone** -- no proof run or nothing analyzable;
- **Bronze** -- flow analysis clean (data dependencies, initialization);
- **Silver** -- run-time checks proved, assertions proved;
- **Gold** -- functional contracts proved on top;
- **Platinum** -- every VC proved (**0 unproved**, and in adacovex's own gate
  **0 justified** -- no `pragma Annotate` justifications) **and** full proof
  coverage: every subprogram the [SPARK coverage report](../reference/cli-reference-flags.md#spark-coverage)
  assesses proved. A project that proves every check it reports but leaves
  subprograms outside the proof is Gold, not Platinum.

Justified VCs count neither as proved nor as unproved. Only unproved VCs
downgrade the level. For a [DAL](../glossary/ste100/proof-terms.md#technical-name-design-assurance-level-dal) assessment, the level must meet the requirement
of the tier (`--dal=C` needs Bronze, `--dal=A` needs Gold, and more) -- see
[DAL levels](../api-docs/adacovex-dal-levels.md).

## Writing proofs: SPARK contracts

A proof starts with contracts in the source, written as Ada aspects:

```ada
package Body_Vec is

   function Clamp (Value : in Integer; Lo : in Integer; Hi : in Integer)
     return Integer
     with Pre  => Lo <= Hi,
          Post => Clamp'Result in Lo .. Hi;

end Body_Vec;
```

Rules that matter in practice:

- **`SPARK_Mode => On` selects what gnatprove analyses.** Without it a unit
  is out of proof scope. It can be declared on the package
  (`package P with SPARK_Mode => On is`), on individual subprograms, or
  both -- adacovex's own source uses package-level On on pure units and
  per-subprogram On aspects inside default-off bodies.
- **A body is analysed only when the body itself opts in.** Declaring
  `SPARK_Mode => On` on the *spec* does not make gnatprove analyse the body.
  The body must declare it too (on the `package body` line or per subprogram).
  This is the rule that makes proof patches necessary for vendored code -- see
  below.
- **I/O bodies are skipped by design.** A body that calls `Ada.Text_IO` (which
  is `SPARK_Mode Off`) cannot be analysed. gnatprove reports the unit out of
proof scope. This never drags the assessed level down -- it means those
bodies are not proved.
- **Contracts are proved against the body.** gnatprove proves that every
  possible body execution satisfies the declared `Pre`/`Post`. Callers must in
  turn establish the `Pre` before calling.
- **`--steps` controls the proof budget.** gnatprove's default step limit can
  produce solver-timeout false negatives. adacovex runs with `--steps 10000`
  by default so such timeouts are not reported as unproved. An explicit
  `--steps=N` overrides.

The goal for a clean proof: every VC in every category proved, 0 unproved,
0 justified.

## See also

- [Proof patches over vendored code](proving-patches.md) -- the full guide
  to `.ads`/`.adb` patches that add [SPARK](../glossary/ste100/ada-terms.md#technical-name-spark) contracts over vendored
  dependencies
- [SPARK assurance levels](../api-docs/adacovex-spark-levels.md) -- Stone to
  Platinum, per-category objectives
- [CLI reference -- the `prove` subcommand](../reference/cli-reference-flags.md#the-prove-subcommand)
  -- flags, gnatprove resolution, the fall-through assessment
- [CLI reference -- CI threshold gates](../reference/cli-reference-options.md#ci-threshold-gates---require-)
  -- `--require-spark` / `--require-proof` / `--require-tests`
- [Target project requirements](../reference/target-projects.md) -- what a project must provide
- [Architecture -- proof patches](../explanation/architecture-verification.md#proof-patches-spark-contracts-over-vendored-dependencies)
  -- the design, the merge engine, and the patched-copy pipeline
- [Performance](../explanation/perf/index.md) -- benchmark categories for the prove scenarios and
  the current timings
- [The proof ledger](../explanation/proof/16.1.0-ledger.md) -- how adacovex's own proof
  is tracked
