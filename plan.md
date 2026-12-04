# adacovex release plan: v1.77.0 - v1.85.0

Current version: `1.77.0`. `v1.77.0` is closed and recorded in its changelog.
The work ahead runs from **`v1.78.0`** to **`v1.85.0`**: terminal output,
configuration, proof depth, SBOM parity, documentation structure, performance,
packaging, and the accuracy pass that prepares `v2.0.0`.

## Proof-timing phase note

v1.77.0 folds into the **open `v1.63.0 - v1.77.0` phase**, represented by
`1.77.0`, in `docs/contributing/perf/prove-timing.md`. The final session read
pipeline warm 378.9 ms, prove warm 667.8 ms, and 19 241 `newfstatat` calls at
load 3.28, so every wall is within 7 percent of the quiet 1.76.0 column. The
stat count is 1.2 percent above 1.76.0 for a slightly larger tree, so no stat
gap opened. Prove cold reads "not measured" until the next quiet session fills
it in.

## How work is distributed

| Version | Status | Theme | Items |
|---------|--------|-------|-------|
| v1.77.0 | closed | Glossary, diagnostics depth, and developer configuration | [`adacovex-1.77.0.md`](docs/changelogs/adacovex-1.77.0.md) |
| v1.78.0 | next | Terminal voice: progress, paths, and diagnostics formats | R12 |
| v1.79.0 | planned | Configuration and scan scope | R13 |
| v1.80.0 | planned | Proof diagnostics depth and autofix | R14 |
| v1.81.0 | planned | SBOM parity and housekeeping | R15 |
| v1.82.0 | planned | Documentation structure and attribution | R16 |
| v1.83.0 | planned | Proof performance and contract quality | R17 |
| v1.84.0 | planned | Packaging and third-party credit | R18 |
| v1.85.0 | planned | Release readiness before `v2.0.0` | R19 |

## Status (2026-12-03)

v1.77.0 is closed: the tree holds version `1.77.0` (manifests, generated
version spec, SBOM), and its changelog is
[`adacovex-1.77.0.md`](docs/changelogs/adacovex-1.77.0.md). The v1.78.0 work is
complete and recorded in [`adacovex-1.78.0.md`](docs/changelogs/adacovex-1.78.0.md):
R12.1-R12.7, 2652/2652 native tests across 30 categories, 239 CLI e2e checks,
388 prove-e2e checks over 24 committed fixture projects, 271 tools tests, and
1060 VCs at Gold.

The debt register holds one open row (D17, configuration keys the flags have
yet to gain), and `docs/stats/` records the 1.77.0 session at load 3.28.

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

## v1.78.0 - Terminal voice: progress, paths, and diagnostics formats

The theme is the run as a person reads it: one line that moves while long work
runs, paths a reader recognises, and a diagnostics format a machine can consume.

### R12.1 - A progress bar in plain ASCII

**Goal:** A long run shows how far it has got, in one line, without spamming
the scroll buffer. The style is a mix of ffmpeg's steady status line and
pacman's calm, labelled progress.

**Design:**
- [x] Add `Adacovex.Progress`, a renderer with no dependency and no terminal
  control beyond carriage return. It draws
  `[####------] 12/59 unit(s)  proof` in ASCII only, so a pipe, a screen
  reader, and a plain log file all read the same text.
- [x] Redraw in place only when stdout is a terminal. When stdout is not a
  terminal, or `CI`, `NO_COLOR`, `--quiet`, or `--verbose` is set, print one
  line per phase instead, so a log stays readable and diffable.
- [x] Keep the bar width from `COLUMNS` (default 80, clamped to 40..120) and pad
  the redraw with spaces, so a shorter line never leaves a stale tail.
- [x] Colour the filled part with `Adacovex.Ansi`. The glyphs stay ASCII in every
  case; colour is decoration, never information.

**Where it applies:** the assessment pipeline and the `sbom` pipeline. Each
phase draws one line (`[####------] 3/8 compliance`) with a dynamic total:
only the SVG, Markdown, SBOM, and server phases the run will actually reach
are counted.

**Shipped shape:** `Adacovex.Progress` renders the bar, `--no-progress`,
`--verbose`, and `[output] progress` turn it off, and a piped run prints one
line per phase. The filled cells are coloured through `Adacovex.Ansi`, and
the glyphs stay ASCII. The prove loop streams gnatprove's combined output
through a pipe (`GNAT.Expect`), copies it byte for byte into the capture
file, and draws `Phase N of M` as `N/M prove`; the replay, findings, and
cache below are unchanged. A per-unit bar is still not shipped: gnatprove
reports phases, not units, and the spike measured the per-unit route out.

**The x/y source needs a spike first.** gnatprove reports `Phase N of M`, not
a unit count, so live unit progress needs one of two routes:
- [ ] run gnatprove once per unit (`-u`), which the per-unit cache already models
  and which gives a true `x/y` at the cost of repeated startup (rejected: the
  measured start-up floor makes an 84-unit project pay about 91 s before it
  proves anything); or
- [x] read `Phase N of M` for a phase bar now, and add the unit bar when
  gnatprove's stream exposes units (chosen; see the spike below).

The spike measures both shapes on `../Ada_CRDT` and on a small fixture, then
picks one. The answer is recorded in `docs/contributing/architecture-pipeline.md`
and the plan's decision list.

**Work:**
- [x] Unit `Adacovex.Progress` with contracts, plus tests for the width, the
  non-terminal fallback, and the padding.
- [x] Wire `prove`, the scan, and the SBOM walk to it.
- [x] One `--no-progress` escape hatch, wired through the config parser, the
  action input, the docs input table, and the configuration key table.

**Tests:** native renderer tests; a CLI e2e check that a piped run has no
carriage returns; a prove-e2e check that the phase line appears once.

**Verify:** `just test`, `just cli-e2e`, `just prove-e2e`, `just check`.

### R12.2 - One calm output rhythm

**Goal:** The run reads as grouped, labelled phases with a stable header, in
the ffmpeg tradition of "one banner, then status", and the pacman tradition of
"a short label, then the detail".

**Work:**
- [x] Keep the version banner, then one labelled line per phase (`scan`,
  `proof`, `tests`, `compliance`, `render`), then the summary block.
- [x] Put the cache and option lines under the phase they belong to, not in one
  flat list before the work starts.
- [x] Normalise the `filtered:` and `duplicates:` footers to one phrasing that
  states what was hidden and how to see it.

**Tests:** snapshot tests for the banner and phase labels; `surface-parity`
keeps the usage block honest.

**Verify:** `just test`, `just cli-e2e`.

### R12.3 - Paths resolve before they print

**Goal:** A reader sees `/home/data/Desktop/projects/Ada_CRDT/alire.toml`,
never `/home/data/Desktop/projects/adacovex/../Ada_CRDT/alire.toml`.

**Work:**
- [x] Resolve `..` segments and a trailing slash once, when the target is read,
  and print the resolved form in the manifest, project, proof-tree, and SBOM
  lines.
- [x] Keep the user's input in the option summary, so a reader can still see what
  they typed.
- [x] Add the canonical form to the JSON API payload, beside the input form.

**Tests:** path helper tests for `..`, a repeated separator, and a relative
input; a CLI e2e check on the banner lines.

**Verify:** `just test`, `just cli-e2e`.

### R12.4 - The man page reads in the order a reader asks

**Goal:** An alias sits beside the flag it aliases, and SEE ALSO names only
tools that have a manual page.

**Work:**
- [x] Render an alias entry immediately after its canonical option, so
  `--workers` follows `--serve-workers` and `--timezone` follows `--tz`.
- [x] Drop `alr(1)` and `gnatprove(1)` from SEE ALSO, because neither ships a man
  page. Point at `adacovex help prove` and `adacovex status` instead.
- [x] State the ordering rule in `docs/usage/cli-reference.md` and in the man
  renderer docstring, so a later option table change keeps it.

**Tests:** extend the man renderer tests to assert adjacency and the SEE ALSO
set.

**Verify:** `just test`, `just man`, `just check`.

### R12.5 - Diagnostics as Markdown and JSON Lines

**Goal:** A CI job can read one finding per line, and a report can embed the
block without a copy step.

**Work:**
- [x] Extend `--diagnostics` with `md` and `jsonl`. Plain `json` stays the
  pretty-printed array, and `jsonl` is one object per line.
- [x] Give each format the same fields: check kind, file, line, column, message,
  counterexample, fix hint, and category.
- [x] Document the schema on `docs/usage/prove-diagnostics.md`, with one example
  per format, and add the flag value to `--help`, the man page, and completion.

**Tests:** a prove-e2e check per format over one broken fixture, and a schema
test that every field is present.

**Verify:** `just prove-e2e`, `just check`.

### R12.6 - Counterexamples and fix hints reach every failure

**Goal:** A failed check states the input that breaks it and the change that
fixes it, not only when a fixture happens to be covered.

**Work:**
- [x] Audit `Fix_Hint` against the diagnostics matrix and add the missing kinds.
- [x] Print the counterexample in the diagnostics block whenever the prover
  supplies one, and say plainly when the run had no counterexample to search
  for (for example a flow error).
- [x] Cover the `../Ada_CRDT` dogfood run: the four warnings it prints today
  (`Ctx` set but not used, statement has no effect, unreachable statement) each
  get a hint and an example, and each is classified instead of falling through
  to the generic message.

**Shipped shape:** a proof warning is now a finding. The pass classifies
`assigned value never read`, `statement has no effect`, and `unreachable
statement`, prints each with a `warning:` severity and its own hint, and never
counts one as unproved or changes the exit code. Every finding states its
counterexample, or `none (<reason>)` when the prover supplied none, the run
went to flow analysis, or the provers gave up. Each warning has a broken/fixed
fixture pair that proves green, so the matrix row is Supported (warning shape)
and the worked-example page prints its block. The Ada_CRDT run now reports 11
distinct warnings over 8 named findings.

**Tests:** prove-e2e per new hint; `diagnostics-coverage-check`.

**Verify:** `just run-ada-crdt`, `just prove-e2e`, `just diagnostics-coverage-check`.

### R12.7 - A ref pulls the version it names, and a lost URL keeps a home

**Goal:** `@v1.4.0` runs `1.4.0`, `@v1.4` the highest `1.4.y`, `@v1` the
highest `1.x.y`, and `@latest` the highest version of all. A missing page on
the manual, online or offline, shows the manual's own 404 page with a link
home.

**Work:**
- [x] Resolve every version ref from the published releases, version-sorted, in
  the action's download step and in `install.sh`; use an exact `vX.Y.Z` as
  given and never let `/releases/latest` order decide a floating ref.
  `install.sh` also takes `vMAJOR` / `vMAJOR.MINOR` and names the release
  asset correctly.
- [x] Move a floating release tag only forward in `release.yml`, so a maintenance
  release or a re-run cannot pull `latest`, `vMAJOR`, or `vMAJOR.MINOR` back
  to an older version.
- [x] Copy `docs/_extra/404.html` into the Sphinx build root through
  `html_extra_path`, bundle it, and return it with a 404 status for a missing
  `/docs/...` page. Its link cuts back to the manual root at any address
  depth.

**Tests:** a dashboard e2e check that a missing manual page returns the 404
page and that its home link points at `/docs/`; a native check that
`404.html` is bundled; `book-links-check`.

**Verify:** `just test`, `just e2e`, `just book`, `just check`.

---

## v1.79.0 - Configuration and scan scope

### R13.1 - A versioning strategy for gnatprove and the Ada dependencies

**Goal:** A user states how a tool version is chosen, once, instead of pinning
a path by hand.

**Work:**
- [ ] Add the strategies: latest major, latest minor, latest patch, and a pinned
  version (`=x.y.z`). State the precedence: CLI flag, then project file, then
  global file, then the built-in default.
- [ ] Cover gnatprove and the Ada dependency set first. Keep another language's
  ecosystem out of scope for now, and say so on the configuration page.
- [ ] Pin the actual resolution in the run banner and the SBOM, so a report states
  the version that was used and the rule that chose it.
- [ ] Record a request for calendar versioning and for an LTS channel as low
  priority, with no release assigned. Neither has a definition adacovex can
  check today.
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
16.2.0 is published and proves this tree cleanly (1060 VCs, 0 unproved), but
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
- [ ] Read the target's `.gitignore` patterns when `--skip-dir` is not set, and
  apply them to the scan walk.
- [ ] Add one opt-out (`--no-gitignore`) and one configuration key. The precedence
  is explicit `--skip-dir`, then `.gitignore`, then the built-in defaults.
- [ ] Keep the system-tool scan on its own rule: a generated build tree is skipped
  by the build-system predicate, whatever `.gitignore` says.

**Tests:** fixture projects with a `.gitignore`; cache-key tests for a changed
ignore file; portability tests stay green.

**Verify:** `just test`, `just cli-e2e`, `just config-parity-check`.

### R13.3 - Parity reaches the CI surfaces

**Goal:** A new key, flag, or action input cannot land in one surface only.

**Work:**
- [ ] Extend `config-parity-check` to assert that a key with a CLI mirror also has
  an action input when the flag has one, and a row in the CI input table.
- [ ] Close D17 where a key is cheap to add, and keep the rest on the documented
  reason list.

**Tests:** extend the gate and its unit tests.

**Verify:** `just config-parity-check`, `just action-parity-check`, `just check`.

---

## v1.80.0 - Proof diagnostics depth and autofix

### R14.1 - Contract families, each with a fixture project

**Goal:** A reader can find the diagnostics for the kind of contract they
wrote.

**Work:**
- [ ] Group the fixture projects under `src/tests/projects/contract-errors/` into
  families: preconditions, postconditions, quantifiers, ghost code, arrays and
  access types, floating point, modular types, discriminants, and expression
  functions.
- [ ] Give each family a README that states the contracts it covers and the checks
  it expects.
- [ ] Generate variants programmatically from one template per family, so a new
  kind costs a row, not a project.

**Tests:** `prove_diagnostics.py` gains a family run; `test-layout-check` keeps
every fixture project complete.

**Verify:** `just prove-e2e`, `just test-layout-check`.

### R14.2 - Autofix for two provable warnings

**Goal:** `adacovex prove --fix` applies the mechanical fix for a warning,
then proves again and reports whether the warning is gone.

**Work:**
- [ ] Fix `statement has no effect` and `this statement is never reached` only.
  Each fix is a source edit with a stated rationale, and nothing else changes.
- [ ] Re-run the affected unit after the edit. A warning that survives is reported
  as not fixed, and the edit is rolled back unless `--keep-fix` is given.
- [ ] Never fix a file the user did not opt into: the default report names the
  files and the exit code stays 1.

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
   built-in defaults.
7. R15.1: the SBOM parity suite is a clean-room implementation from the
   published specifications. syft is reference material, never a dependency.
8. R16.1: `docs/compliance/` and `docs/badges/` keep their paths, because the
   published artefacts point at them.
9. R19: the certification-scope change waits for `v2.0.0`.
