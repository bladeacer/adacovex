# adacovex release plan: v1.77.0 - v1.85.0

Current version: `1.79.0`. `v1.77.0` and `v1.78.0` are closed and recorded in
their changelogs. The work ahead runs from **`v1.79.0`** to **`v1.85.0`**:
configuration and scan scope, proof depth, SBOM parity, documentation
structure, performance, packaging, and the accuracy pass that prepares
`v2.0.0`.

## Proof-timing phase note

v1.78.0 and v1.79.0 fold into the **open `v1.63.0 - v1.79.0` phase**,
represented by `1.79.0`, in `docs/contributing/perf/prove-timing.md`. The
release-profile session read pipeline warm 384.4 ms +/- 9.4 ms, pipeline cold
442.8 ms +/- 20.4 ms, prove warm 721.9 ms +/- 18.6 ms, and 20 133 `newfstatat`
calls at load 3.44. The wall is within 2 percent of 1.78.0's 377.8 ms, and the
stat count is flat (20 170 to 20 133) for a tree with one more source file and
one `.gitignore` read per scan, far below 2x. Prove cold reads "not measured"
until the next quiet session fills it in.

## How work is distributed

| Version | Status | Theme | Items |
|---------|--------|-------|-------|
| v1.77.0 | closed | Glossary, diagnostics depth, and developer configuration | [`adacovex-1.77.0.md`](docs/changelogs/adacovex-1.77.0.md) |
| v1.78.0 | closed | Terminal voice: progress, paths, and diagnostics formats | [`adacovex-1.78.0.md`](docs/changelogs/adacovex-1.78.0.md) |
| v1.79.0 | current | Configuration and scan scope | R13 |
| v1.80.0 | planned | Proof diagnostics depth and autofix | R14 |
| v1.81.0 | planned | SBOM parity and housekeeping | R15 |
| v1.82.0 | planned | Documentation structure and attribution | R16 |
| v1.83.0 | planned | Proof performance and contract quality | R17 |
| v1.84.0 | planned | Packaging and third-party credit | R18 |
| v1.85.0 | planned | Release readiness before `v2.0.0` | R19 |

## Status (2026-12-05)

v1.78.0 is closed: its work is recorded in
[`adacovex-1.78.0.md`](docs/changelogs/adacovex-1.78.0.md), and the tree holds
version `1.79.0` (manifests, generated version spec, release and index
manifests, SBOM).

R13.1 is shipped: `--gnatprove-version` (with the project and global
`[prove] gnatprove-version` keys and `ADACOVEX_GNATPROVE_VERSION`) accepts
`auto`, `latest-major`, `latest-minor`, `latest-patch`, or a pinned version,
resolves a latest strategy through the Alire index (`alr show`), deploys the
release, and states the version and the rule in the run banner and the SBOM.
R13.2 is shipped: the source walk honours the target's root `.gitignore`,
`--no-gitignore` turns it off, and `[scan] gitignore` sets the project default.
R13.3 is shipped: the configuration parity gate now covers the action input
and the CI input table, and `[scan] skip-dir` closed one D17 key.

R13.1 covers gnatprove only. A target's other Alire dependencies keep the
constraints its manifest declares, because adacovex never rewrites a manifest.
Calendar versioning and an LTS channel are recorded on the debt register as
low priority, with no release assigned, because neither has a definition the
tool can check.

The debt register keeps its open row (D17, configuration keys the flags have
yet to gain) and now names the remaining surface. The 1.79.0 session is folded
into the open proof-timing phase, and `docs/stats/` carries its complete
measured set.

## Every change

Every change also updates, in the same change: `docs/`, Ada docstrings feeding
`docs/api-docs`, `docs/changelogs/adacovex-<version>.md`, the AGENTS.md source
tree (if the source layout changed), and the `just check` gates
(`docs-check`, `action-parity-check`, `config-parity-check`,
`docs-coverage-check`, `diagnostics-coverage-check`, `test-layout-check`,
`portability-check`, `surface-parity-check`, `version-consistency-check`,
`docs-tree`, `link-check`, `book-links-check`,
`python3 tools/gen-docs.py --check`, then `just book`). After `just test` and
`just prove`, run `just test-count` and `just proof-status`. Every change also
runs the warm-run perf check in AGENTS.md.

## Working constraints

1. `src/core/adacovex-prove.adb` sits just under the 600 cyclomatic cap. Put
   new I/O helpers in `Adacovex.Prove_Output` or a sibling unit, and run
   `just complexity-check` after a change there.
2. `src/tests/e2e/prove/prove_diagnostics.py` sets `NO_COLOR=1` so the text
   assertions compare plain output. Keep that when adding checks.
3. New units must prove at 0 unproved and 0 justified VCs. A terminal
   renderer keeps its buffer arithmetic in `SPARK_Mode On` code with bounds
   contracts, and never opens a third `SPARK_Mode (Off)` package.
4. `just test-count` rewrites the live docs and the AGENTS.md tree. Commit the
   generated manifests as-is.
5. `just check` runs `fmt` first. Re-run the full chain after a source edit.
6. `surface-parity-check` ties the `--help` usage block, the man SYNOPSIS, the
   cli-reference usage fence, and the completion lists to the parser's
   subcommand set. A help restructure changes all five surfaces in one change.

---

## v1.78.0 - Terminal voice (closed)

Closed and recorded in
[`adacovex-1.78.0.md`](docs/changelogs/adacovex-1.78.0.md): the ASCII progress
line, one calm output rhythm, resolved paths, the ordered man page, Markdown
and JSON Lines diagnostics, warning findings with hints, and version-ref
resolution.

---

## v1.79.0 - Configuration and scan scope

### R13.1 - A versioning strategy for gnatprove and the Ada dependencies

**Goal:** A user states how a tool version is chosen, once, instead of pinning
a path by hand.

**Work:**
- [x] Add the strategies: latest major, latest minor, latest patch, and a pinned
  version (`=x.y.z`). State the precedence: CLI flag, then
  `ADACOVEX_GNATPROVE_VERSION`, then project file, then global file, then the
  built-in default. `Adacovex.Prover_Version` owns the grammar, the Alire
  selector, and the baseline rule.
- [x] Cover gnatprove. A target's other Alire dependencies keep the constraints
  its manifest declares, because adacovex never rewrites a manifest; another
  language's ecosystem stays out of scope. The configuration page states both
  boundaries.
- [x] Pin the actual resolution in the run banner and the SBOM, so a report states
  the version that was used and the rule that chose it. The banner prints
  `prover: gnatprove <version> (<rule>)`, and the state record at
  `<data>/toolkit/prover-state.txt` feeds the CycloneDX tool entry, the
  metadata property, and the SPDX creator.
- [x] Record a request for calendar versioning and for an LTS channel as low
  priority, with no release assigned. Neither has a definition adacovex can
  check today; both are on the debt register.
- [x] Record the minimum supported gnatprove version: the oldest release that
  carries the output, SARIF, unit (`-u`), and option features the code reads.
  The parser tests carry shapes from 15.1.0 and 16.1.0, and the 1.8.0 record
  proved the tree with 15.1.0, so 15.1.0 is the documented floor. It is on the
  proving guide and the platforms page.
- [x] Compare the 16.2.0 solver against 16.1.0 with a paired
  `prove --no-cache` run on one box, and record the wall time and the VC count
  for both. Two reverse-order pairs on the 1.78.0 tree (1060 VCs, result cache
  and session wiped) read 16.2.0 at 127.4 s and 119.7 s and 16.1.0 at 139.5 s
  and 153.1 s. Both pairs favour 16.2.0, but the host load moved between runs,
  so the figure is indicative, not a controlled benchmark. Do not adopt yet:
  no stable `gnat_native` 16.2.0 resolves for local and CI use.

**Tests:** native config tests per strategy and precedence; a CLI e2e reject
path for an unknown strategy.

**Verify:** `just test`, `just cli-e2e`, `just config-parity-check`.

**Toolchain pin (decided 2026-12-04):** keep the dev and CI gnatprove pin on
the latest stable release that both the local toolchain and the CI compiler
can install, currently 16.1.0. The pin is `~16.1.0`: a caret let `alr`
resolve 16.2.0 silently, and the comparison above ran that way. gnatprove
16.2.0 is published and proves this tree cleanly (1237 VCs, 0 unproved), but
the newest `gnat_native` crate is 16.2.0-pre0, so CI cannot pair it with a
stable 16.2 compiler. The only reason to move is the reported 16.2.0 solver
performance, so revisit when `alr show gnat_native=16.2.0` resolves.
adacovex relies on long-standing gnatprove features, so the pin gives
reproducibility rather than a feature floor, and
`just version-consistency-check` keeps every manifest, ledger, and example on
the chosen version.

### R13.2 - Skip directories respect `.gitignore` by default

**Goal:** A generated tree is skipped because git already says it is ignored.

**Work:**
- [x] Read the target's `.gitignore` patterns and apply them to the scan walk.
  `Adacovex.Gitignore` reads the file once and answers for every directory and
  `.ads` file the walk meets.
- [x] Add one opt-out (`--no-gitignore`) and one configuration key
  (`[scan] gitignore`). The precedence is explicit `--skip-dir`, then
  `.gitignore`, then the built-in defaults.
- [x] Keep the system-tool scan on its own rule: a generated build tree is skipped
  by the build-system predicate, whatever `.gitignore` says.

**Shipped shape:** the grammar covers a comment, a `!` negation, a directory
only rule, an anchored rule, and the `*`, `?`, and `**` wildcards; a path
below an ignored directory stays ignored. The per-file scan cache is keyed by
file content, so an ignore-file edit needs no cache-key change: a file that
newly falls under a rule is simply not visited. A rule beyond the 128-pattern
or 128-character cap is printed on standard error.

**Tests:** a matcher set and a scan-scope set in the scanner suite; the config
key with its flag override in the configuration suite.

**Verify:** `just test`, `just cli-e2e`, `just config-parity-check`.

### R13.3 - Parity reaches the CI surfaces

**Goal:** A new key, flag, or action input cannot land in one surface only.

**Work:**
- [x] Extend `config-parity-check` to assert that a key with a CLI mirror also has
  an action input when the flag has one, and a row in the CI input table.
- [x] Close D17 where a key is cheap to add, and keep the rest on the documented
  reason list. `[scan] skip-dir` joins `[scan] gitignore`, and
  `[prove] gnatprove-version` now has a CLI flag and a project-file row; the
  assessment selection, the remaining prove options, and the cache policy stay
  on the documented reason list.

**Tests:** the gate and two unit tests, one per failure direction.

**Verify:** `just config-parity-check`, `just action-parity-check`, `just check`.

---

## v1.80.0 - Proof diagnostics depth and autofix

### R14.1 - Contract families, each with a fixture project

**Goal:** A reader can find the diagnostics for the kind of contract they
wrote.

**Work:**
- [x] Group the fixture projects under `src/tests/projects/contract-errors/` into
  families: preconditions, postconditions, ghost code, arrays and access types,
  records and predicates, arithmetic and ranges, loops, flow, statements and
  calls, type conversions, floating point, and modular types.
- [x] Give each family a README that states the contracts it covers and the checks
  it expects.
- [x] Generate variants programmatically from one template per family, so a new
  kind costs a row, not a project (`tools/gen-contract-fixtures.py` over
  `contract-errors/fixtures.toml`).

**Tests:** `prove_diagnostics.py` gains a family run; `test-layout-check` keeps
every fixture project complete.

**Verify:** `just prove-e2e`, `just test-layout-check`.

### R14.2 - Autofix for two provable warnings

**Goal:** `adacovex prove --fix` applies the mechanical fix for a warning,
then proves again and reports whether the warning is gone.

**Work:**
- [x] Fix `statement has no effect` and `this statement is never reached` only.
  Each fix is a source edit with a stated rationale, and nothing else changes
  (`Adacovex.Prove_Fix`).
- [x] Re-run the affected unit after the edit. A warning that survives is reported
  as not fixed, and the edit is rolled back unless `--keep-fix` is given.
- [x] Never fix a file the user did not opt into: the default report names the
  files and the exit code stays 1 (`--fix` reports; `--fix=PATH` opts in).

**Tests:** a fixture pair per warning; an end-to-end check that the fix lands,
the warning disappears, and a second run is clean.

**Verify:** `just prove-e2e`, `just test`.

### R14.3 - Counterexample documentation

**Goal:** Every way to enable a counterexample is documented with its output.

**Work:**
- [ ] Document `--counterexamples=on|off`, its cache-identity effect, and one
  worked block per supported contract kind.
- [ ] Add the page to the diagnostics coverage gate, so a removed example fails CI.
- [ ] Audit the contextual help and the man page for the flag: one description,
  one default, one related flag.

**Tests:** `diagnostics-coverage-check` and `docs-coverage-check`.

**Verify:** `just check`.

---

## v1.81.0 - SBOM parity and housekeeping

### R15.1 - A clean-room SBOM parity suite

**Goal:** adacovex can state which ecosystems and fields it reads, and prove
it, without copying another tool.

**Work:**
- [ ] Write the compatibility suite from published specifications and from the
  fixture projects, never from syft's source.
- [ ] Add one fixture project per ecosystem: npm, Python, Cargo, Go, Composer,
  Gem, Pub, Cran, Hackage, Opam, NuGet, Maven, and Swift.
- [ ] Compare the generated SBOM with the expected component list, licence
  expression, scope, and PURL for each fixture.
- [ ] Publish the support table on `docs/usage/sbom.md`, with the fixture that
  backs each row.

**Tests:** the new parity suite in `just test` (native) or `just tools-check`,
whichever owns the fixture walk.

**Verify:** `just sbom`, `just test`, `just tools-check`.

### R15.2 - Housekeeping: unused code and artefacts

**Goal:** The tree carries no dead unit, no unused flag, and no stray artefact.

**Work:**
- [ ] Sweep for unused subprograms, unused constants, and private operations, and
  remove them with the proof and the suite kept green.
- [ ] Remove stale generated artefacts and any file the docs no longer link.
- [ ] Add a cheap gate for an unused public subprogram, if the compiler warnings
  cannot cover it.

**Tests:** the full suite plus `just complexity-check`.

**Verify:** `just check`, `just prove`.

---

## v1.82.0 - Documentation structure and attribution

### R16.1 - A Diataxis-shaped manual

**Goal:** A reader finds a tutorial, a how-to, a reference, or an explanation
by the shape of the question.

**Work:**
- [ ] Map every page to one Diataxis kind, then move and rename pages into the
  four sections. Keep `docs/compliance/` and `docs/badges/` where they are,
  because their paths are published artefacts.
- [ ] Keep every old URL working with a redirect or a stub page that links to the
  new home, so a bookmarked link never dies.
- [ ] State the map on `docs/index.md` and on the site-transparency page.

**Tests:** `docs-tree`, `link-check`, `book-links-check`, `docs-coverage-check`.

**Verify:** `just book`, `just check`.

### R16.2 - Credit the framework, once

**Goal:** The Diataxis framework is credited under CC BY-SA 4.0 in both
credits surfaces, and the two pages cite each other instead of repeating the
text.

**Work:**
- [ ] Add Diataxis (Daniele Procida, CC BY-SA 4.0) to `docs/CREDITS.md` and
  `docs/THIRD_PARTY_NOTICES.md`, with a link to the shallow clone reference
  `../diataxis-documentation-framework` only in the contributor note.
- [ ] Make one page the full record and the other a short link, so the two cannot
  drift.
- [ ] Keep the licence text out of the manual bundle only if the licence permits
  it; otherwise bundle the notice.

**Tests:** `check-docs.py` for the attribution block; `book-links-check`.

**Verify:** `just book`, `just check`.

### R16.3 - A code span never splits across a paragraph

**Goal:** A finding from the 1.77.0 audit cannot return: an inline code span
that opens in one paragraph and closes in the next, which renders as two
fragments.

**Work:**
- [ ] Repair the spans the audit found in the older changelogs.
- [ ] Add the check to `tools/check-docs.py`: a paragraph with an odd number of
  backticks outside a fenced block fails, and `--fix` joins the two halves.

**Tests:** the new check over the docs and the changelogs.

**Verify:** `just docs-check`, `just check`.

### R16.4 - Help and man coverage for every flag

**Goal:** No flag reaches a user without a description that states its default
and its effect.

**Work:**
- [ ] Extend `docs-coverage-check` to a help audit: every `Known_Flags` entry has
  a description, a default, and a related flag in the one option table.
- [ ] Add the check to `just check` and the CI quality job.

**Tests:** the gate itself and its unit tests.

**Verify:** `just docs-coverage-check`, `just check`.

---

## v1.83.0 - Proof performance and contract quality

### R17.1 - The coverage share of a warm prove

**Goal:** A warm `prove` spends its time in the proof, not in a second walk.

**Work:**
- [ ] Measure the coverage step against the full warm run, and record the split on
  `docs/contributing/perf/prove-timing.md`.
- [ ] Serve the coverage summary from the proof cache when the inputs are
  unchanged, so a cache hit does not re-walk the tree.
- [ ] Keep the stat count at or below the 19 241 recorded for 1.77.0.
- [ ] Start from [`docs/stats/syscall-detail.md`](docs/stats/syscall-detail.md),
  which records the warm profile at the time of R12.1: 19 426 `newfstatat`
  calls, 535 of them the repeated macOS platform probe, and the per-directory
  repeats that the walkers still make.

**Tests:** the cache and coverage tests; a paired run before and after.

**Verify:** `just perf-report`, `just check`.

### R17.2 - Contract quality review

**Goal:** Each contract states what the code promises, with no redundant
precondition and no missing postcondition.

**Work:**
- [ ] Review the public subprogram contracts for a redundant precondition, a
  missing postcondition, a weak loop invariant, and an over-wide `Global`.
- [ ] Write the findings and the fixes on `docs/contributing/proving.md`, one
  example per flaw.
- [ ] Keep the VC count and the proof time in the same change; a contract change
  that adds no VCs is either redundant or untested.

**Tests:** `just prove` with 0 unproved and 0 justified VCs.

**Verify:** `just prove`, `just proof-status`.

### R17.3 - Cold `just check` fits a short wait

**Goal:** A fresh clone runs the gate set in a time a contributor accepts.

**Work:**
- [ ] Time every gate on a fresh tree and record the table on
  `docs/contributing/perf/check-pipeline.md`.
- [ ] Remove a repeated full build, a repeated Sphinx run, and any gate that walks
  the tree twice.
- [ ] Keep the warm pipeline under the recorded figure and the stat count flat.

**Tests:** the gate timings themselves; `just perf-report`.

**Verify:** `just check`, `just perf-report`.

---

## v1.84.0 - Packaging and third-party credit

### R18.1 - An AppImage for the release

**Goal:** A user without Alire can run adacovex from one file.

**Work:**
- [ ] Add an AppImage job that calls `mgrojo/alr2appimage-action`, not a
  hand-written recipe.
- [ ] Credit the action (MIT) and `alr2appimage` (GPLv3) in `docs/CREDITS.md` and
  `docs/THIRD_PARTY_NOTICES.md`, because the action calls the tool.
- [ ] Publish the AppImage beside the tarballs, with its checksum and its
  attestation, and name the release asset on the installation page.

**Tests:** the workflow builds the AppImage on a tag; the docs gates cover the
new links.

**Verify:** the release workflow on a dry run, `just check`.

---

## v1.85.0 - Release readiness before v2.0.0

### R19.1 - The standards claim is fact-checked

**Goal:** The documentation states what adacovex can check and what a
certification authority still has to decide.

**Work:**
- [ ] Check the DAL, ASIL, and class criteria against the published standards and
  the authority guidance, and record the sources beside each claim.
- [ ] Clarify the role in the usage pages and the README: adacovex prepares a
  codebase for assessment. It does not certify, and it cannot state a level
  above what one tool can show.
- [ ] State the ceiling: a self-check cannot establish DAL-A or DAL-B, and the
  pages say so before they show a badge.

**Tests:** docs gates, plus a review note in `docs/contributing/debt.md` for
the claim the team cannot support yet.

**Verify:** `just check`.

### R19.2 - The v2.0.0 gate list

**Goal:** `v2.0.0` starts with its breaking work already listed.

**Work:**
- [ ] Record the certification-scope change, any compliance verdict wording, and
  the deprecations that need a major version.
- [ ] Record the standard levels each claim can support, and which one needs an
  external assessor.
- [ ] Name the release that removes each deprecated form and the replacement.

**Tests:** none; the list is the record.

**Verify:** review on the first `v2.0.0` planning session.

---

## Deferred to v2.0.0: the certification scope

The standards work is deliberately outside `v1.78.0 - v1.85.0`. The plan does
not claim to certify code, and it does not claim a level above what one tool
can show.

Why it waits for a major release:
- a compliance verdict changes meaning, so it needs a breaking-version note;
- a public assessment output changes, so a consumer must be able to opt in;
- the ceiling (DAL-C and its peers) changes what a badge states.

v1.85.0 writes the fact-check and the wording only. The verdict change, the
badge change, and the removal of the higher-level claim ship in `v2.0.0`.

## Per-release checklist (apply to every version)

1. Implement the version's items (code + tests).
2. Update `docs/`, the Ada docstrings, and `docs/changelogs/adacovex-<version>.md`.
3. Regenerate `src/adacovex_version_info.ads` (`just build`), `sbom.json`
   (`just sbom`), and `src/adacovex-docs_template.ads` (`just book`).
4. Run `just check`, then `just test`, `just prove`, `just test-count`,
   `just proof-status`, and `just perf-report`. Wire any new gate into
   `just check`, `tools/tasks.py` (`CHECK_GATES`), the CI jobs, and the
   AGENTS.md task table.
5. Update AGENTS.md if the source layout, CLI flags, SBOM behaviour, or
   dashboard features drifted.
6. Suggest a Conventional Commit message (British English, at most 72
   characters, scope from `docs/contributing/commits.md`); do not commit
   unless asked. If the release spans several components, suggest the atomic
   commit chain from the AGENTS.md rule.
7. State which version the change belongs to and whether it needs a MAJOR
   version. R12.5 adds flag values only, so it ships in a minor release.
8. When the release closes, replace its item detail in this plan with a
   changelog link.

## Decisions (resolved)

1. R6: `docs/glossary/` is the reader-facing home for the STE100 terms.
2. R8: a sibling project is a local extra. CI reads the committed fixtures.
3. R9: configuration parity is a CI gate before 2.0.0.
4. R11: the release trusts no green `main`. It re-runs the quality gates and a
   pre-release coverage delta on the tagged tree.
5. R12.1: the progress bar is ASCII only, and it draws gnatprove's phase
   count rather than a unit count. Colour decorates the filled cells, and a
   non-terminal stream, `--verbose`, `--no-progress`, `CI`, or `NO_COLOR`
   gets one line per phase. The per-unit route was rejected on the measured
   start-up floor: one one-unit gnatprove run at `--level=1 -j1` takes
   1083 ms on the smallest fixture, so the 84 source files of `../Ada_CRDT`
   would pay about 91 s of start-up before the proof work begins.
6. R13.2: explicit `--skip-dir` wins over `.gitignore`, which wins over the
   built-in defaults. The `.gitignore` rule applies in strict mode too, because
   a tree git already ignores is not authored source.
7. R15.1: the SBOM parity suite is a clean-room implementation from the
   published specifications. syft is reference material, never a dependency.
8. R16.1: `docs/compliance/` and `docs/badges/` keep their paths, because the
   published artefacts point at them.
9. R19: the certification-scope change waits for `v2.0.0`.
