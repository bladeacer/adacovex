# PLAN

adacovex is a zero-dependency Ada/SPARK verification and compliance toolkit at
1.81.0. Releases 1.77.0 to 1.81.0 are closed in their changelogs. This plan
runs v1.82.0 to v1.85.0: a Diataxis manual in the maintainer's own words,
proof performance, packaging, and the accuracy pass before v2.0.0. Every change
follows AGENTS.md, and the `Check:` target on a feature is the local run.

## Standing rules

- The docs rewrite is by hand. Each hand-written page that needs a rewrite
  carries a hidden block at its top of `- ¬` bullet lines. Each bullet states
  one key point or detail of the original intent so the maintainer can use
  their own words. A page with a `¬` bullet is due; a page with no `¬` is
  done. Use `¬` only for these blocks, because the checker is one regex
  search for `¬`.
- Leave `docs/api-docs/`, `docs/changelogs/`, and `docs/glossary/` out of the
  `¬` marker set. `docs/stats/` and the other generated records keep their
  `¬` bullets outside the generated regions.
- For every future code change that needs a docs change, name in the plan
  entry each file under `docs/` to update and its key points before the
  change starts. When the change lands, add or update the `- ¬` bullets in
  the same change.

## v1.82.0

### docs: Map the manual to Diataxis

Files:
- edit `docs/index.md`
- edit `docs/site-transparency.md`
- create `docs/tutorial/index.md`
- create `docs/how-to/index.md`
- create `docs/reference/index.md`
- create `docs/explanation/index.md`
- move `docs/usage/*.md` -> `docs/how-to/` and `docs/reference/`
- move `docs/contributing/*.md` -> `docs/how-to/`, `docs/reference/`, or `docs/explanation/`
- move `docs/proof/*.md` -> `docs/explanation/`

Check: just check

- [x] Give every hand-written page one Diataxis kind, and write the kind in the
  page's `¬` key-point block at the top of the page.
- [x] Move and rename the usage, contributing, and proof pages into the four
  sections, so a reader picks a door by the shape of the question.
- [x] Keep `docs/compliance/`, `docs/badges/`, `docs/changelogs/`,
  `docs/api-docs/`, `docs/stats/`, `docs/glossary/`, and `docs/tldr/` at their
  paths, because a published artefact or the CLI links there.
- [x] Hold the glossary, the installation page, the contributor guide, the
  benchmarks, the API reference, and the changelog index to three clicks or
  fewer from `docs/index.md`.
- [x] State the map and the click depth on `docs/index.md` and on
  `docs/site-transparency.md`.
- [ ] Maintainer to rewrite rest of documentation in their own words
- [ ] use a script to check first second and third order links within docs, to test that
any target page lands within three clicks from site root, add as part of just check. can be run separately as links-check.

### feat: Mark every page for the rewrite

Files:
- create `tools/check-rewrite-status.py`
- edit `tools/ascii-check.py`
- edit `tools/taskkit/gates.py`
- edit `tools/taskkit/checks.py`
- edit `tools/tasks.py`
- edit `justfile`
- edit `.github/workflows/ci.yml`
- edit `tools/test_tasks.py`
- edit `tools/test_misc.py`
- edit `tools/testsupport.py`
- edit `AGENTS.md`
- edit `docs/contributing/developer-guide.md`
- edit every hand-written page under `docs/` and `README.md`

Check: just rewrite-check

- [x] Add a hidden block at the top of each hand-written page with `- ¬`
  bullet lines that state the page's key points and original intent. Leave
  `docs/api-docs/`, `docs/changelogs/`, and `docs/glossary/` unmarked.
- [x] Make the checker a regex search for `¬`: a page with one or more `¬`
  bullets is due, and a page with no `¬` is done.
- [x] Print each due page and the count of due and done pages, so the rewrite
  progress is visible in the gate summary.
- [x] Never fail on a page that is still due; fail only when the marker set
  is impossible to scan.
- [x] Wire the gate into `just check`, the task list, the CI quality job, and
  the AGENTS.md task table.
- [x] Allow the `¬` character in Markdown in `tools/ascii-check.py`, and add a
  unit test for the Markdown marker and the rejected non-Markdown case.
- [x] Add the marker block to every hand-written page under `docs/` and
  `README.md`, with the key points taken from the page itself.

### docs: Rewrite the manual in our own words

Files:
- edit `docs/usage/*.md`
- edit `docs/contributing/*.md`
- edit `docs/contributing/perf/*.md`
- edit `docs/proof/*.md`
- edit `docs/stats/*.md`
- edit `docs/glossary/ste100/*.md`

Check: just check

#### Change R16.6a: Page notes

- [x] Summarise each page's key points in its `¬` block, in one line each, before
  any prose changes.
- [ ] Explain every page in the maintainer's own words on top of those points,
  and keep the original meaning, the figures, and the commands unchanged.

#### Change R16.6b: Usage and how-to pages

- [ ] Rewrite the usage section first, because a reader meets it before the
  contributor pages.
- [ ] Keep every command, flag, and exit code exactly as the binary prints it.

#### Change R16.6c: Contributor, proof, and stats pages

- [ ] Rewrite the contributor pages, and keep the build, gate, and proof
  recipes as they run.
- [ ] Rewrite the proof records and the stats pages in plain words, and never
  restate a measured figure that a table already carries.

#### Change R16.6d: Glossary, changelogs, and API pages

- [ ] Rewrite the glossary entries as definitions a reader can apply, and add a
  Technical Name to `docs/glossary/ste100/index.md` before the first use.
- [ ] Leave the changelog and compliance prose alone unless a reader cannot
  follow it; the entries and the tables are the record.
- [ ] Read every generated page under `docs/api-docs/` and confirm each
  subprogram entry has description text; fix the Ada docstring, then run
  `just doc`.
- [ ] Delete each page's `¬` bullet block when its rewrite reads correctly, so
  the checker reports the page as done. Do not add `¬` blocks to the API,
  changelog, or glossary pages.
- [ ] Hold the STE100 rules and the four-sentence paragraph rule on every
  rewritten page.

### docs: Rewrite the README from its own notes

Files:
- edit `README.md`

Check: just check

- [x] Write the key pointers the README must carry as `- ¬` bullet lines in
  its hidden block at the top of the file: what adacovex is, what it checks,
  the install line, the first command, the standards, where the manual starts,
  and how to contribute.
- [x] Keep the badges, the link list, the tables, and the CLI reference block;
  the maintainer keeps, reorders, and rewrites them.
- [x] Leave the prose to the maintainer, and rewrite it only after the manual is
  done, so the README points at the final page addresses.
- [ ] Check every link and every command in the new README before the item is
  ticked.

### docs: Credit the framework once

Files:
- edit `docs/CREDITS.md`
- edit `docs/THIRD_PARTY_NOTICES.md`
- edit `docs/contributing/developer-guide.md`

Check: just docs-check

- [ ] Add Diataxis (Daniele Procida, CC BY-SA 4.0) to `docs/CREDITS.md` and to
  `docs/THIRD_PARTY_NOTICES.md`.
- [ ] Keep one page as the full record and make the other a short link, so the
  two cannot drift.
- [ ] Name the local reference clone `../diataxis-documentation-framework` in
  the contributor note only, never in the user docs.
- [ ] Bundle the notice unless the licence forbids it.

### fix: Keep a code span inside one paragraph

Files:
- edit `tools/check-docs.py`
- edit `tools/test_docs_gates.py`
- edit the changelog pages the audit named

Check: just docs-check

- [ ] Fail a paragraph that holds an odd number of backticks outside a fenced
  block, because the span renders as two fragments.
- [ ] Join the two halves in `--fix` mode, so the gate and the fixer agree.
- [ ] Repair the spans the 1.77.0 audit found in the older changelogs.

### feat: Describe every flag in the help and the man page

Files:
- edit `tools/check-docs-coverage.py`
- edit `src/core/adacovex-cli_help.ads`
- edit `tools/test_tasks.py`
- edit `AGENTS.md`

Check: just docs-coverage-check

- [ ] Extend `docs-coverage-check` to a help audit: every `Known_Flags` entry
  carries a description, a default, and a related flag in the one option table.
- [ ] Fill the gaps the audit reports in the option table.
- [ ] Keep the gate in `just check` and in the CI quality job.

### build: Group the just targets and organise the help output

Files:
- edit `justfile`
- edit `tools/tasks.py`
- edit `tools/taskkit/checks.py`
- edit `tools/test_tasks.py`
- edit `AGENTS.md`
- edit `docs/how-to/developer-guide.md`
- edit `docs/reference/platforms.md`
- edit `docs/how-to/installation.md`

Check: just gates

- [x] Show only the main tasks in `just help`, grouped as `core`, `docs`,
  `quality`, `performance`, and `release`.
- [x] Hide the single gate and sync recipes from the list with `[private]`,
  and keep every one callable by name.
- [x] Add `just gates` to run every cheap static gate in one pass, and
  `just docs` to run the API docs and the manual together; `just sync` and
  `just check` keep their grouped invocations.
- [x] Document the grouped list and the hidden recipes on the developer guide,
  the platforms page, the installation page, the `AGENTS.md` task table, and
  the rewrite-notes blocks of the changed pages.
- [x] Add a test that every cheap gate label exists in the `check` registry
  and that `gates` is registered.

### build: Add `docs-watch` for manual development

Files:
- create `tools/docs-watch.py`
- edit `tools/taskkit/gates.py`
- edit `tools/tasks.py`
- edit `tools/test_tasks.py`
- edit `justfile`
- edit `Makefile`
- edit `AGENTS.md`
- edit `docs/how-to/developer-guide.md`
- edit `docs/reference/developer-guide-layout.md`

Check: just docs-watch

- [x] Add `just docs-watch` (and `make docs-watch`) to build and serve the
  Sphinx manual, rebuild when a page changes, and never regenerate the Ada
  manual spec.
- [x] Show `docs-watch` in the visible docs group of `just help` and
  `make help`.
- [x] Document the development-only task on the contributor pages and the
  `AGENTS.md` task table.

### fix: Serve the rendered manual with docs-serve

Files:
- create `tools/docs-serve.py`
- edit `tools/taskkit/gates.py`
- edit `justfile`
- edit `tools/test_tasks.py`
- edit `AGENTS.md`
- edit `docs/reference/developer-guide-layout.md`
- edit `docs/how-to/developer-guide.md`

Check: just docs-serve, just tools-check

- [x] Build the Furo + MyST site into `docs/_build/html` and serve those
  rendered pages, never the raw Markdown source.
- [x] Stop cleanly on Ctrl+C, Ctrl+D, or SIGTERM without a traceback.
- [x] Leave the embedded Ada manual spec untouched, unlike `book-serve`.
- [x] Add `docs-venv` to the just recipe so the served site has Sphinx.
- [x] State the new behaviour in the rewrite-notes blocks of
  `docs/reference/developer-guide-layout.md` and
  `docs/how-to/developer-guide.md`, and in the `AGENTS.md` task table.
- [x] Pin the registration, the rendered directory, and the shutdown handlers
  in `tools/test_tasks.py`.

### docs: Make the manual the authoritative introduction and slim the README

Files:
- edit `alire/long-description.txt`
- edit `alire.toml`
- edit `alire-dev.toml`
- edit `README.md`
- edit `docs/index.md`
- edit `docs/how-to/index.md` and the grouped how-to pages
- edit `docs/reference/index.md`, `docs/explanation/index.md`, and `docs/tutorial/index.md`

Check: just docs-check

- [x] Rewrite `alire/long-description.txt` around the product overview (Assess,
  Differential, Audit, Compliance, Out of the box, Verification, Extension,
  eXperience) and sync the Alire manifests.
- [x] Make the manual the authoritative source: add an introduction page that
  says what adacovex is and does, split it into pages where it helps, and keep
  detail out of the README.
- [ ] Nest the sidebar toctree by category (`how-to/<category>/<page>.md`), so
  the sidebar reads how-to -> category -> page.
- [x] Rewrite the README to branding, audience, the `What is adacovex`
  overview, a short quick start, and sparse links to the manual.

### build: Align the Makefile list and add `check-lite`

Files:
- edit `justfile`
- edit `Makefile`
- edit `tools/tasks.py`
- edit `tools/taskkit/checks.py`
- edit `tools/test_tasks.py`
- edit `AGENTS.md`
- edit `docs/how-to/developer-guide.md`

Check: just check-lite

- [x] Keep `rewrite-check` and `complexity-check` visible under the `quality`
  group instead of hidden.
- [x] Make `tools/tasks.py --list` print the same grouped task list as
  `just help`, so `make help` matches the `just` list.
- [x] Add the missing Makefile targets (`docs`, `gates`, `check-lite`,
  `rewrite-check`, `unused-check`, `config-parity-check`, `docs-tree-check`,
  `version-source-check`).
- [x] Add `check-lite`: the `check` pipeline without the build, test,
  gnatprove, and SPARK gates (build, complexity, CLI end-to-end, native tests,
  SPARK proof, prove diagnostics, SBOM).
- [x] Document `check-lite`, the grouped `make help`, and the visible
  `rewrite-check` and `complexity-check` recipes on the developer guide and
  the `AGENTS.md` task table.

### fix: Keep the quality gates usable during the rewrite

Files:
- edit `tools/check-rewrite-status.py`
- edit `tools/check-docs.py`
- edit `tools/para-split.py`
- edit `tools/check-surface-parity.py`
- edit `tools/test_docs_gates.py`
- edit `AGENTS.md`
- edit `docs/how-to/developer-guide.md`
- edit `docs/reference/developer-guide-layout.md`

Check: just docs-check, just para-split-check, just surface-parity-check, python3 tools/tests.py

- [x] Make `is_due()` in `check-rewrite-status.py` the one source of truth a
  gate reads: `docs-check` and `para-split-check` defer the prose rules of a
  page that still carries the U+00AC rewrite marker, and resume as soon as
  its rewrite-notes block is deleted. The rules themselves and the fixers
  stay unchanged, so a draft is skipped without weakening a finished page.
- [x] Put the root README.md outside both prose gates for good. It is a
  personal-voice landing page and an exception to the Simplified Technical
  English rules, so its prose is neither checked nor rewritten, notes or no
  notes.
- [x] Drop the README tagline check from `check-surface-parity.py` entirely.
  The gate compares the CLI surfaces only; the manual, tldr, man page, and
  `--help` are the authoritative description after the rewrite. No gate
  scrapes prose from a README the maintainer is rewriting by hand.
- [x] Pin both behaviours with unit tests in `tools/test_docs_gates.py`,
  including a test that surface parity never reads `README.md`.
- [x] Document the deferral and the authoritative surfaces on `AGENTS.md`
  and the two contributor pages, updating their `¬` blocks with the new
  points.

### build: Drop docs-serve and give docs-watch a live reload

Files:
- delete `tools/docs-serve.py`
- edit `tools/docs-watch.py`
- edit `tools/taskkit/gates.py`
- edit `tools/tasks.py`
- edit `tools/test_tasks.py`
- edit `tools/testsupport.py`
- edit `tools/test_misc.py`
- edit `tools/tests.py`
- edit `justfile`
- edit `Makefile`
- edit `AGENTS.md`
- edit `docs/how-to/developer-guide.md`
- edit `docs/reference/developer-guide-layout.md`

Check: just tools-check, just check-lite (manual: just docs-watch)

- [x] Remove `docs-serve` from the task runner, both front ends, and the docs.
  It built and served the manual once; `docs-watch` already covers that use
  with live rebuilds.
- [x] Inject a small polling script into each built page and add a no-cache
  build-version endpoint to the watch server. The browser reloads when a
  rebuild finishes, so a docs edit needs no manual refresh.
- [x] Test that the reload script targets the endpoint, that injection is
  idempotent, and that the endpoint serves the current build version.

### docs: Remove the perf optimisation history page

Files:
- delete `docs/explanation/perf/optimisation-history.md` (already deleted)
- edit `docs/index.md`
- edit `docs/explanation/index.md`
- edit `docs/reference/performance.md`
- edit `docs/explanation/perf/index.md`
- edit `docs/explanation/perf/prove-timing.md`

Check: just docs-check, just book, just docs-tree

- [x] Delete the page and every living-docs link and toctree entry that names
  it; past release changelogs keep their historical mentions.
- [x] Regenerate the AGENTS.md tree (`just docs-tree`) and the bundled manual
  spec (`just book`) so the generated trees drop the page.
- [ ] Run `just check` once the version bump and perf-report are done, as part
  of the v1.82.0 release work.
- [ ] Write `docs/changelogs/adacovex-1.82.0.md` once the other v1.82.0
  changes are in; left open on purpose so the changelog lands as one record.

## v1.83.0

### perf: Address the 1.80-1.82 regression findings

Files:
- delete `1.80-1.82-regression-findings.md` (project root, when done)

Check: just perf-report

- [ ] Read `1.80-1.82-regression-findings.md` and fix each measured regression
  it records (or record in `docs/explanation/debt.md` the one that waits).
- [ ] Re-run `just perf-report` and confirm the affected figures return to
  their recorded baselines.
- [ ] Delete `1.80-1.82-regression-findings.md` once every finding has its
  fix in, so the file never outlives the findings.

### perf: Cut the coverage share of a warm prove

Files:
- edit `src/core/adacovex-prove_output.ads`
- edit `src/core/adacovex-prove_output.adb`
- edit `src/core/adacovex-prove.ads`
- edit `src/core/adacovex-prove.adb`
- edit `src/core/adacovex-cache.ads`
- edit `src/core/adacovex-cache.adb`
- edit `docs/contributing/perf/prove-timing.md`
- edit `docs/stats/syscalls.md`

Check: just perf-report

- [ ] Measure the coverage step against the full warm run, and record the split
  on `docs/contributing/perf/prove-timing.md`.
- [ ] Serve the coverage summary from the proof cache when the inputs are
  unchanged, so a cache hit does not walk the tree again.
- [ ] Put new I/O helpers in `Adacovex.Prove_Output`, because
  `adacovex-prove.adb` sits just under the 600 cyclomatic cap.
- [ ] Hold `newfstatat` at or below the 19 241 recorded for 1.77.0, and read
  `docs/stats/syscall-detail.md` first: it records the repeated platform probe
  and the per-directory repeats the walkers still make.
- [ ] Prove the new code at 0 unproved and 0 justified VCs, and open no third
  `SPARK_Mode (Off)` package.

### refactor: Review the public contracts

Files:
- edit `src/core/*.ads`
- edit `src/parsers/*.ads`
- edit `src/compliance/*.ads`
- edit `docs/contributing/proving.md`

Check: just prove

- [ ] Review the public subprogram contracts for a redundant precondition, a
  missing postcondition, a weak loop invariant, and an over-wide `Global`.
- [ ] Write the findings and the fixes on `docs/contributing/proving.md`, with
  one example per flaw.
- [ ] Keep the VC count and the proof time in the same change; a contract
  change that adds no VCs is either redundant or untested.

### perf: Fit a cold check into a short wait

Files:
- edit `tools/taskkit/checks.py`
- edit `tools/taskkit/gates.py`
- edit `docs/contributing/perf/check-pipeline.md`

Check: just check

- [ ] Time every gate on a fresh tree, and record the table on
  `docs/contributing/perf/check-pipeline.md`.
- [ ] Remove a repeated full build, a repeated Sphinx run, and any gate that
  walks the tree twice.
- [ ] Keep the warm pipeline under the recorded figure and the stat count flat.

## v1.84.0

### ci: Build an AppImage for the release

Files:
- create `.github/workflows/appimage.yml`
- edit `.github/workflows/release.yml`
- edit `docs/CREDITS.md`
- edit `docs/THIRD_PARTY_NOTICES.md`
- edit `docs/how-to/installation.md`
- edit `docs/reference/cli-reference-emit.md`

Check: just check

- [ ] Add an AppImage job that calls `mgrojo/alr2appimage-action`, not a
  hand-written recipe.
- [ ] Credit the action (MIT) and `alr2appimage` (GPLv3) in `docs/CREDITS.md`
  and `docs/THIRD_PARTY_NOTICES.md`, because the action calls the tool.
- [ ] Publish the AppImage beside the tarballs, with its checksum and its
  attestation.
- [ ] Name the release asset on the installation page.

### docs: Document rewrite and update notes

Files:
- create `docs/reference/documentation-notes.md`
- edit `docs/reference/index.md`
- edit `docs/index.md`
- edit `docs/explanation/llm-usage.md`
- edit `docs/glossary/ste100/index.md`

Check: just check

- [ ] Add `rewrite notes` and `update notes` to the STE100 Technical Names
  glossary before the new pages use them.
- [ ] Write the reference page with its own hidden `Rewrite notes` block and
  `Diataxis kind: reference`.
- [ ] Define the rewrite-notes block: the HTML comment header, one `- ¬`
  bullet per key point, the first bullet naming the Diataxis kind, and the
  rule to delete the block after the rewrite.
- [ ] Document the LLM contract: on a rewrite or summarise request, return the
  page's rewrite notes in the reply, keep every key point in the new prose,
  and delete the block as the header instructs.
- [ ] Document update notes: when a code change makes a docs page stale,
  return update notes in the reply that name each docs file and the key points
  to change, then update the page and its rewrite-notes block in the same
  change.
- [ ] Move the change-to-docs routing table from `AGENTS.md` to this page, so
  one page owns the trigger for every docs update.
- [ ] Link the page from the reference index, the docs index, and the LLM
  usage page.

### docs: Add the working-with-the-codebase guide

Files:
- create `docs/how-to/working-with-the-codebase.md`
- edit `docs/how-to/index.md`
- edit `docs/index.md`
- edit `docs/how-to/developer-guide.md`
- edit `docs/explanation/llm-usage.md`
- edit `README.md`
- edit `CONTRIBUTING.md`

Check: just check

- [ ] Write the guide with a hidden `Rewrite notes` block: one
  `Diataxis kind: how-to` bullet, then one key-point bullet per topic.
- [ ] Make the guide the contributor door for a person or an LLM: start here,
  then load only the docs page the task names.
- [ ] Add a context map table: task, docs page, and when to read it, covering
  setup and gates, layout, proof, patches and diagnostics, architecture,
  performance, commits and changelog, standards, SBOM, dashboard,
  configuration, and CI.
- [ ] Add the two working paths: with an LLM and without one. Both use the
  same docs, the same commands, and `just check`; the LLM path also asks for
  rewrite notes on a rewrite or summarise request and update notes on a code
  change.
- [ ] Collate the contributor routes in one place: setup, layout, proof,
  diagnostics, performance, release, and CI, each with its docs page and its
  gate.
- [ ] Link the guide from the how-to index, the docs index, the developer
  guide, the LLM usage page, the README, and CONTRIBUTING.
- [ ] Keep setup, testing, and tooling detail in the developer guide, and
  remove the working-method prose it repeats from the new guide.

### docs: Point AGENTS.md at the docs pages

Files:
- edit `AGENTS.md`
- edit `docs/how-to/working-with-the-codebase.md`
- edit `docs/how-to/developer-guide.md`
- edit `docs/how-to/proving.md`
- edit `docs/reference/developer-guide-layout.md`
- edit `docs/explanation/perf/index.md`
- edit `docs/explanation/perf/prove-timing.md`

Check: just check

- [ ] Replace the duplicated project, dashboard, SBOM, scan-scope, CLI, VCS,
  pipeline, key-constraint, tool-script, task-target, workflow, parity,
  verification, commit, changelog, test, and documentation prose in
  `AGENTS.md` with one-line pointers to the page that owns each topic.
- [ ] Keep the project blurb with the README tagline, the hard agent rules,
  and the generated source and docs trees; the tagline and tree gates read
  them.
- [ ] Move the warm-run perf check and its baseline reminder from `AGENTS.md`
  to `docs/explanation/perf/index.md`, and leave a pointer in `AGENTS.md`.
- [ ] Point the proof-timing phase rule at
  `docs/explanation/perf/prove-timing.md`; move any rule that page lacks
  before deleting the copy.
- [ ] Move the new-code proof rule to `docs/how-to/proving.md`: new units stay
  `SPARK_Mode On`, reach 0 unproved and 0 justified, and carry contracts.
- [ ] Move the contributor-only tool-script and task-target detail into the
  developer guide or the new guide, so `AGENTS.md` carries only the context
  router and the hard rules.
- [ ] Add the new guide and the notes reference to the `AGENTS.md` context
  map, so an LLM loads only the page a task needs.

### ci: Publish Linux and Windows release archives

Files:
- edit `.github/workflows/release.yml`
- edit `action.yml`
- edit `tools/release.py`
- edit `tools/test_release.py`

Check: just check

- [ ] Build the Linux x86_64 archive
  `adacovex-vX.Y.Z-linux-x86_64.tar.gz` with `adacovex`, the `covex`
  symlink, `README.md`, and `LICENSE` only.
- [ ] Build the Windows x86_64 archive
  `adacovex-vX.Y.Z-windows-x86_64.zip` with `adacovex.exe`, `covex.exe`,
  `README.md`, and `LICENSE` only.
- [ ] Publish `install.sh`, `install.ps1`, and `install.py` as separate
  release assets; keep them out of both binary archives.
- [ ] Add a Windows release build job that runs `tools/build.py --release`
  with `ADACOVEX_VERSION`, checks `bin/adacovex.exe --version`, and uploads
  the zip.
- [ ] Make the release job download the Windows artifact and publish both
  archives, the three installers, and `adacovex-action-vX.Y.Z.tar.gz`.
- [ ] Attest every published asset with `actions/attest`.
- [ ] Update `tools/release.py` to build the host archive shape and copy the
  three installers as separate assets.
- [ ] Update `action.yml` to download the Linux tar.gz or Windows zip by
  `runner.os`, extract it, and verify `adacovex --version`.
- [ ] Update `tools/test_release.py` for both archive shapes and the separate
  installer assets.

### build: Add install.ps1 and the source-build fallback

Files:
- edit `install.sh`
- create `install.ps1`
- create `install.py`
- create `tools/test_install.py`
- edit `tools/tests.py`
- edit `tools/testsupport.py`
- edit `tools/test_docs_gates.py`

Check: just check

- [ ] Keep `install.sh` as the POSIX prebuilt installer, and keep its
  `--python-venv` mode.
- [ ] Add `install.ps1` as the Windows prebuilt installer with `-Version`,
  `-Prefix`, and `-Yes`; install `adacovex.exe` and `covex.exe`.
- [ ] Add `install.py` as the platform-agnostic source-build fallback:
  shallow clone the release tag, run `alr build`, and install the binary and
  alias.
- [ ] Detect the platform before the fallback: `install.sh` accepts Linux
  x86_64, `install.ps1` accepts Windows x86_64, and `install.py` maps the
  tldr platform set and uses `common` when detection is empty.
- [ ] Use the host's standard platform facts, and keep the names identical
  to `Adacovex.Renderers.Tldr.Platform_From_System`; do not add a second Ada
  table.
- [ ] Make all three scripts refuse a piped run unless `--yes` or `-Yes` is
  given, and print the source URL and version.
- [ ] Make `install.py` require `git` and `alr`, and print the exact
  source-build commands when either is missing.
- [ ] Add tests for platform mapping, asset selection, and the source
  fallback in `tools/test_install.py`; load the script in
  `tools/testsupport.py` and register the class in `tools/tests.py`.
- [ ] Add `install.ps1` and `install.py` to the terminology gate roots in
  `tools/test_docs_gates.py`.
- [ ] Run `install.sh` and `install.py` in a temp directory after the release
  assets exist, and check `adacovex --version` and `covex --version`.
- [ ] Run `install.ps1` in a temp directory on Windows, and check
  `adacovex.exe --version` and `covex.exe --version`.

### docs: Document the release installers and platform support

Files:
- edit `README.md`
- edit `docs/how-to/installation.md`
- edit `docs/reference/platforms.md`
- edit `docs/how-to/ci-cd.md`
- edit `docs/reference/ci-cd-release.md`
- edit `docs/reference/ci-cd-workflows.md`
- edit `docs/reference/ci-cd-action.md`
- edit `docs/reference/commits.md`
- edit `AGENTS.md`

Check: just check

- [ ] State the supported platforms clearly: Linux x86_64 and Windows x86_64
  have prebuilt archives; macOS, Android, SunOS, FreeBSD, NetBSD, OpenBSD,
  and other Alire hosts build from source.
- [ ] Replace every `curl | bash` example with download, read, then run for
  `install.sh`; add the PowerShell download, read, then run sequence for
  `install.ps1`.
- [ ] Document `install.py` as the source-build fallback: shallow clone,
  `alr build`, install, and the `git` and `alr` prerequisites.
- [ ] Document the release assets and bundle contents: Linux tar.gz, Windows
  zip, three installers, and the action bundle; binary archives hold only
  the binary, alias, README, and LICENSE.
- [ ] State the attestation and asset names, and remove the checksum claim
  unless the release publishes a checksum.
- [ ] Update the action docs: Linux and Windows download a platform asset;
  macOS builds from source.
- [ ] Update the CI docs and release workflow description for the Windows
  build and the new asset names.
- [ ] Update the commit scope table `build` row to name `install.sh`,
  `install.ps1`, and `install.py`.
- [ ] Update the rewrite-notes blocks on the changed pages to match the new
  install routes and platform matrix.
- [ ] Update `AGENTS.md` install references and point to the installation
  page.

## v1.85.0

### docs: Fact-check the standards claim

Files:
- edit `docs/usage/standards-do-178c.md`
- edit `docs/usage/standards-iso-26262.md`
- edit `docs/usage/standards-iec-62304.md`
- edit `docs/usage/standards-selection.md`
- edit `README.md`
- edit `docs/contributing/debt.md`

Check: just check

- [ ] Check the DAL, ASIL, and class criteria against the published standards
  and the authority guidance, and record the source beside each claim.
- [ ] State the role in the usage pages and the README: adacovex prepares a
  codebase for assessment; it does not certify.
- [ ] State the ceiling before any badge: a self-check cannot establish DAL-A or
  DAL-B, and the pages say so.
- [ ] Open a debt row for a claim the team cannot support yet.

### docs: List the v2.0.0 scope

Files:
- create `docs/contributing/release-2.0.0.md`
- edit `docs/index.md`
- edit `docs/contributing/debt.md`

Check: just docs-check

- [ ] Record the certification-scope change, the compliance verdict wording,
  and every deprecation that needs a major version.
- [ ] Record the standard levels each claim can support, and which one needs an
  external assessor.
- [ ] Name the release that removes each deprecated form, and its replacement.
- [ ] State why the scope waits for a major release: a verdict changes meaning,
  a public assessment output changes, and the ceiling changes what a badge
  states.
- [ ] Link the page from `docs/index.md`, so the toctree gate stays green.
