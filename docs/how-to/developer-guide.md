# Contributor guide: codebase structure and setup

<!-- no-covex-docs-loc: setup and testing guide, the line cap does not apply -->

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: how-to.
- ¬ Contributor handbook: setting up the repository, prerequisites, and the native zero-dependency test suite.
- ¬ New test category registration must update four places or the count-sync gates fail.
- ¬ Documentation and dashboard tooling: Python gates keep pages and dashboard in step with source; lists generated artifacts and regeneration commands.
- ¬ Rewrite-notes block format: hidden HTML comment, Diataxis kind first, one key point per bullet, delete after rewrite.
- ¬ Prose gates defer a page while it carries the U+00AC marker and check it once the block is deleted; the personal-voice README is outside them permanently, surface parity reads no README prose, and the CLI surfaces are authoritative after the rewrite.
- ¬ SPARK proof discipline: 0 unproved, 0 justified, no third SPARK_Mode Off package; just prove is the sub-gate.
- ¬ Common workflows and the release process; line cap opt-out marker convention.
- ¬ `just help` lists the main tasks in groups (core, docs, quality, performance, release); `rewrite-check` and `complexity-check` stay visible under quality, the other gate and sync recipes stay callable by name but hidden, and `just gates`, `just docs`, `just sync`, and `just check-lite` group their invocations. `just docs-watch` builds and serves the Sphinx manual with live rebuilds for development only. `make help` prints the same grouped list.
- ¬ `just docs-serve` builds and serves the rendered manual once. It stops cleanly on Ctrl+C or Ctrl+D and regenerates no Ada spec.
-->

This page is a human-readable tour of the adacovex codebase for people who want
to build, test, or modify it. It supplements
[CONTRIBUTING.md](https://github.com/bladeacer/adacovex/blob/main/CONTRIBUTING.md) (process, changelog format, PR rules).
This page is about **how the code is organised and how to get a working
development environment**. `AGENTS.md` is the machine-facing version of the
same information.

## Setting up the repository

Prerequisites:

- **[Alire](../glossary/ste100/identifiers.md#technical-name-alire)** >= 2.0 (`alr`) -- the Ada package manager. It downloads and manages
  the [GNAT](../glossary/ste100/identifiers.md#technical-name-gnat) [toolchain](../glossary/ste100/tooling-terms.md#technical-name-toolchain) for you.
- **GNAT** Ada compiler -- managed by Alire (`alr` pulls `gnat_native`).
- **Python 3** -- required at **build time** to bundle the dashboard and the
  offline manual into the binary (`tools/gen-dashboard.py` and
  `tools/gen-docs.py`). The docs bundle additionally needs `sphinx` +
  `myst-parser`; their single source is `pyproject.toml`
  (`[project].dependencies`), which `just requirements` renders into the
  committed `requirements.txt`. The shipped binary itself has no Python or
  other runtime dependency.
- **[gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove)** -- optional for *using* adacovex, required for `just prove`.
  It is resolved at run time (manifest pin, `$PATH`, cached [toolkit](../glossary/ste100/tooling-terms.md#technical-name-toolkit), or
  download). It lives in the dev manifest, never the published one.

```bash
git clone https://github.com/bladeacer/adacovex.git
cd adacovex
just build        # compiles bin/adacovex + bin/test_runner (covex alias)
just test         # builds + runs the native test suite (2711 tests)
just run-self     # assess adacovex itself: 100% docs, Gold, DAL-C
just prove        # SPARK proof (full-proof gate) + regenerates docs/badges/
just check        # the whole quality gate CI runs before a release
```

`just` is the task runner (`just help` lists the main tasks in groups). The
individual gate and sync recipes stay callable by name but stay out of the
list; `just gates` runs every cheap static gate, `just docs` runs `doc` and
`book`, and `just sync` runs every sync task. `just check-lite` runs `check`
without the build, test, gnatprove, and SPARK gates. The `Makefile` is a thin
shim that delegates to the same Python tasks and prints the same grouped list
from `make help`, so an existing `make <task>` reference still works. The tasks live in `tools/taskkit/`:
`common` owns paths and process helpers, `build` owns products, `gates` owns
the cheap checks, `e2e` owns the suites, `release` owns versioning, and
`checks` owns `CHECK_GATES`. `tools/tasks.py` is only the entry point and the
`TASKS` registry.

### Host-side toolkit caches

A cold host pays for its toolkit once, outside the tree. The first
`alr build` fetches the Alire toolchain into
`~/.local/share/alire/toolchains/`: `gnat_native` (990 MB unpacked) and
`gprbuild` (278 MB). The dev-manifest commands fetch their binary crates
into `~/.local/share/alire/releases/`: `gnatdoc_bin` (139 MB) for
`just doc`, `gnatformat_bin` (53 MB) for `just fmt`, and `gnatprove`
(1.3 GB) for the proof tools. The `prove` [subcommand](../glossary/ste100/tooling-terms.md#technical-name-subcommand)'s own download keeps
a second copy under `~/.local/share/adacovex/toolkit/`.

Nothing in that list is a build dependency of the crate itself. The
published `alire.toml` declares no dependencies, and the committed
`alire/alire.lock` carries an empty solution, so a cold `just build`
fetches nothing once the Alire toolchain exists. Its whole workspace sync
measures 301 ms inside a 0.3 s no-op `alr build`. The measured cold-build
phases are on [Pipeline and prove timings](../explanation/perf/benchmarks-timings.md).

### The Python tooling environment

The docs toolchain (Sphinx, MyST, Furo) lives in `.venv`. Its dependency
list has one source: `pyproject.toml` (`[project].dependencies`).
`requirements.txt` is generated from that table by
`python3 tools/update-requirements.py` and stays committed, because
`.readthedocs.yaml` (`python.install`) and `pip install -r` read it.

Edit `pyproject.toml`, then run `just requirements` to regenerate the
rendered file. The `requirements sync` gate in `just check` runs the
same generator in `--check` mode and fails when the two drift, so a hand
edit of `requirements.txt` never survives a gate run.

When `.venv` is missing, `just docs-venv` bootstraps it in a fixed
order:

1. `uv`, when it is on `PATH` (`uv venv --python 3.13`, then
   `uv pip install`);
2. the project's `install.sh --python-venv`, which creates the venv and
   installs `requirements.txt` into it;
3. `python3 -m venv`, then `pip install -r requirements.txt`.

The venv path stays absolute in every recipe: a Python 3.13 interpreter
started from a relative `.venv` reports a relative `sys.prefix`, and
`<frozen site>` then prints a `RuntimeWarning` about it. On Windows the
recipes pick `.venv/Scripts` instead of `.venv/bin`.

`just check` is the pre-commit gate. `fmt` and `build` run first and alone,
because gnatprove, the API docs, and the tests all read the formatted,
compiled tree. The manual, API-docs, [SBOM](../glossary/ste100/tooling-terms.md#technical-name-software-bill-of-materials-sbom), proof, and tools-test gates run next as short
serial steps, then every independent gate (the static checks, native tests,
CLI end-to-end checks, and prove diagnostics) runs in one parallel phase. The run finishes with the tree-wide count-sync checks. A warm
tree finishes in about 39 s; the stamps for `fmt` and [gnatdoc](../glossary/ste100/identifiers.md#technical-name-gnatdoc) and the build,
docs-bundle, and proof memos keep a warm run from repeating work.

Every gate runs a preflight before it runs. A gate whose tool is missing on
the host is skipped with the reason instead of failing: no `alr` on `PATH`,
no `gnatformat` on the developer path, a `gnatdoc` that cannot document a
one-package probe project, no `sphinx` in the interpreter. The run continues
past a failed gate. It prints a PASS/FAIL/SKIP summary and exits non-zero
only when a gate failed.

**`gnatformat` has no Windows binary.** The `fmt` gate resolves
`gnatformat_bin` through the dev manifest, and the Alire community index
carries no Windows build of it, so `just fmt` and the `fmt` step of
`just check` SKIP on a Windows host with the reason "[gnatformat](../glossary/ste100/identifiers.md#technical-name-gnatformat) is not
available in the dev toolchain". The formatting itself is unchanged: the
gate still runs on Linux and on the CI Linux runners, and a Windows
developer runs `just check` with `fmt` skipped and the rest of the gate
still verifies the tree. If a Windows binary of `gnatformat` ships in a
later Alire index, the gate picks it up automatically.

Everything must pass. The sync checks fail loudly when a count in any documentation file is stale.

The repository layout, the execution pipeline, where a change belongs, and
the generated artifacts are on [Contributor guide: repository layout and
generated artifacts](../reference/developer-guide-layout.md).

## Testing

The test suite is native and zero-dependency. `src/tests/` is the one [test root](../glossary/ste100/tooling-terms.md#technical-name-test-root). It holds one file per native category (scanner, config, types, renderers, SBOM, [VCS](../glossary/ste100/tooling-terms.md#technical-name-version-control-system-vcs), and more), and each file exposes a `Run (R : in out Runner'Class)` procedure wired into `src/tests/test_runner.adb`. A test is a `R. Check (Condition, "Description")` call.

The Python end-to-end suites live under `src/tests/e2e/` in a category directory: `cli/`, `prove/`, `dashboard/`, `action/`, and the shared `lib/`. A fixture is a real project under `src/tests/projects/`, never an Ada heredoc in a workflow. `just test-layout-check` gates that shape. The CLI suite keeps `cli_flags.py` as its registry; `cli_support.py` owns the shared helpers, and `checks_basic`, `checks_sbom`, `checks_serve`, `checks_config`, and `checks_prove` own the check groups.

The runner counts them, prints a per-category table, and writes `docs/test_result.md`.

```ada
-- src/tests/adacovex_scanner_tests.adb (pattern to follow)
Adacovex.Parsers.Source.Scan_Ads_File (Tmp_File, Pkg, Success);
R.Check (Success, "Test 1: parse succeeded");
```

After adding or removing tests:

```bash
just test          # rebuild + run; rewrites docs/test_result.md
just test-count    # sync every anchored count across the repo (AGENTS.md,
                   # README, Makefile, CI workflows, manifests, agents-tree.map)
```

The count-sync is enforced by `just check`. A test change that skips the sync fails the gate. Tests create scratch directories under the host temp directory through `Adacovex.Test_Support.Temp_Dir` and remove them with `Remove_Tree`. The default on-disk [result cache](../glossary/ste100/tooling-terms.md#technical-name-result-cache) (`<cache>`) is shared.

Tests that exercise caching use content-hashed keys. They never depend on each other's state.

The CLI end-to-end suite (`just cli-e2e`, `src/tests/e2e/cli/cli_flags.py`) runs the
real binary and checks the shorthands, the long aliases, the `--standard`
[tier tokens](../glossary/ste100/concepts.md#technical-name-tier-token), the reject paths, the `complexity` subcommand (its pass and
fail gates, `--excludes`, and `--skip-path`), the VCS differential modes
(`--compare-base` / `--coverage-delta`, every alias, a docstring-coverage
regression, and the not-a-repository failure), the `prove` subcommand (its
`-t`/`-l`/`-j` shorthands, the accepted option set, and the range and
subcommand reject paths), and the serve `--theme` values and `-p` port
forms. It needs no browser and runs inside `just check`.

A check whose prerequisite is absent reports `SKIP` with the reason and is
counted separately, never as a pass: the differential checks skip when `git`
is missing, and the prove-side checks skip when no prover is resolvable.
The SBOM dogfood checks read the
[developer manifest](../glossary/ste100/tooling-terms.md#technical-name-developer-manifest) `adacovex-dev.toml`, which is empty by default, and an
entry whose checkout is absent prints
`adacovex-dev.toml lists '../polars' for 'polars', but that directory does
not exist`. The browser suite (`just e2e`) adds the Playwright dashboard
layout tests on top and SKIPs when `pnpm` is absent or the Chromium download
fails, so a clean clone and a locked-down CI runner still finish with a
verdict about the tree.

The prove diagnostics suite (`just prove-e2e`,
`src/tests/e2e/prove/prove_diagnostics.py`) proves one committed [SPARK](../glossary/ste100/ada-terms.md#technical-name-spark) project
per contract-writing mistake, each with a broken variant and a fixed
counterpart under `src/tests/projects/contract-errors/<family>/`, grouped by
the kind of contract they cover: `index`, `overflow`, `division`,
`precondition`, `invariant`, `invariant_entry`, `flow`, `typo_attribute`, and
`typo_identifier`, among others. `tools/gen-contract-fixtures.py` writes every
tree from `src/tests/projects/contract-errors/fixtures.toml`.
It runs the real `prove` command over each pair and checks the quiet replay,
the [diagnostics block](../glossary/ste100/proof-terms.md#technical-name-diagnostics-block), the compile-error shape for a typo, and the `--verbose`
mode. Add `--case=NAME` to run one case and `--debug` to print every prover
output. The suite skips itself when no gnatprove is resolvable.

### The developer manifest

`adacovex-dev.toml` at the repository root is a developer configuration:
the released tool never reads it, and `just cli-e2e` is its only reader. The
committed file names the six known projects, and each one whose checkout is
absent is skipped, so no contributor needs a sibling; the fixture projects
under `src/tests/projects/` are the evidence CI reads. Add or remove a table
to match your checkouts, and the SBOM sibling group runs over each one:

```toml
[[siblings]]
name = "polars"
path = "../polars"
ecosystem = ["cargo", "pypi", "github"]
```

`name` labels the checks, `path` is relative to the repository root, and
`ecosystem` lists the package ecosystems the project may register (the purl
type after `pkg:`). `tools/dev_siblings.py` parses the file, and the tools
suite covers the parser, the shipped entries, and the missing-path reason. A
path that does not exist is never a failure: the group records a `SKIP` with
the reason above.

### Platform matrix and skips

A pull request runs the native suite on Linux, macOS, and Windows. A push to
main adds the CLI and prove-diagnostics suites, and the Playwright dashboard
suite stays on Linux because it needs a browser.

The skip rule is one rule everywhere: a test that needs a host, a tool, or a
sibling checkout reports `SKIP` with the reason and never counts as a pass.
`Adacovex.Test_Support` owns that policy through `Skip`, `Skip_On`, and
`Skip_Without`, so a prerequisite is checked once instead of in every test.
The two conditional helpers return True when they record a skip, so the test
body returns at once. The run summary prints a `Skips` column and an
`Skipped:` total, and a suite with skips still passes only when nothing
failed.

Use `Temp_Dir` and `Remove_Tree` for scratch space, `Join` and `To_Native`
for path construction, `Run_Command` for an argument vector, and
`Executable_On_Path` for a tool probe. A Windows path may carry a drive
letter or a UNC prefix, and both `/` and `\` separate its components, so
`Adacovex.Paths` makes every such decision. `just portability-check` fails on
a `/tmp` path, a hard-coded shell, a `chmod`, or a `uname` that reaches the
test sources without a documented allow-list entry.

## Documentation and dashboard tooling

The pure-stdlib Python gates keep the docs and the dashboard in step with
the code. They are the drop-in replacements for the npm tools (stylelint,
and more) that a JavaScript toolkit would use; adacovex keeps its dev
tooling Python-only by convention:

- `tools/csslint.py` (`just csslint-check`) enforces the 4px spacing rule:
  every `margin`, `padding`, and `gap` pixel length is a multiple of 4px.
  It runs inside `just build` and `just check`.
- `tools/check-rewrite-status.py` (`just rewrite-check`) prints each
  hand-written docs page that still carries a hidden U+00AC key-point block,
  with the due and done counts. It skips generated pages and never fails on a
  page that is still due.
- `tools/check-docs.py` (`just docs-check`) fails when any paragraph in the
  user docs or human changelogs exceeds four sentences, and it rejects em
  dashes and Latin abbreviations (`i.e.`, `e.g.`, `etc.`). It also enforces
  one space after a sentence in the docs, the changelogs, the root
  `AGENTS.md` and `CONTRIBUTING.md`, and the Ada comment text under `src/`
  (a `.`, `!`, or `?` followed by two or more spaces and more text);
  `python3 tools/check-docs.py --fix` collapses the gap in exactly those
  places and never touches Ada code.
  `tools/para-split.py` rewraps over-long paragraphs to comply. Pages are
  also kept under 250 lines; a page that is a reference dictionary or a
  historical record may opt out of the line cap (never the paragraph rule)
  with a `no-covex-docs-loc` HTML comment near the top of the file.
- `tools/check-test-layout.py` (`just test-layout-check`) fails when a test
  sits outside `src/tests`, a fixture lacks its manifest, project file, or
  README, an SBOM ecosystem fixture has no README or no row in the
  `docs/how-to/sbom.md` support table, or a workflow writes a project inline
  with a heredoc.
- `tools/check-test-portability.py` (`just portability-check`) fails when a
  test source carries a POSIX path, shell invocation, or permission bit that
  the allow-list does not explain.
- `tools/check-unused-subprograms.py` (`just unused-check`) fails when a
  subprogram declared in a hand-written spec is named nowhere else in the
  tree. The compiler reports no such entity, and this gate catches the one a
  refactor leaves behind; a deliberate public entry point goes in the
  script's `ALLOW` table with its reason.
- `tools/gen-dashboard.py` bundles the dashboard resources into
  `src/adacovex-dashboard_template.ads` and minifies the authored CSS and
  JavaScript (comments stripped, whitespace collapsed) before inlining.

The rewrite-notes block is a hidden HTML comment at the top of a hand-written
page. Its first bullet names the Diataxis kind, and each later bullet states
one key point. The maintainer rewrites the prose from those points, then
deletes the block.

> **For contributors:** While a page carries the U+00AC rewrite marker,
> `check-docs.py` and `para-split.py --check` defer its prose rules, and
> `check-rewrite-status.py` reports it as due. Delete the block and the rules
> apply again, so a draft never blocks the other gates and no rule is lost.
> The root `README.md` is outside both prose gates for good: it is a
> personal-voice landing page and an exception to the Simplified Technical
> English rules. `check-surface-parity.py` reads no prose from `README.md`
> either; the manual, tldr page, man page, and `--help` are the authoritative
> CLI surfaces after the rewrite.

Edit the dashboard under `resources/`, never the generated template. After
any docs or resource change, run `just docs-check` and `just csslint-check`
before committing.

## SPARK proof discipline

`just prove` runs gnatprove through the `prove` subcommand and enforces the
full-proof gate: **0 unproved [VCs](../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc) and 0 justified VCs**. The rules that keep
the proof tractable:

- Every user assertion and every runtime check must be proved.
- No `pragma Assume` / `pragma Annotate` justifications.
- No `pragma SPARK_Mode (Off)` anywhere except `Types.Implementation` and
  `Complexity` (the two non-formal-`Ada.Containers` packages. Non-formal
  `Ada.Containers` are illegal in SPARK_Mode-On code -- gnatprove rejects
  them; the evidence is in `docs/explanation/proof/16.1.0-ledger.md`. `just
  spark-off-check` enforces this.
- I/O- and container-heavy units are default-off bodies or carry per-subprogram
  `SPARK_Mode => On` aspects. They never carry an explicit Off [pragma](../glossary/ste100/ada-terms.md#technical-name-pragma).

The proof result is anchored in `docs/explanation/proof/` (the per-version VC ledger).
`just proof-status` syncs the VC count and [SPARK level](../glossary/ste100/proof-terms.md#technical-name-spark-level) into the docs.

## Common workflows

- **Assess another project**: `adacovex --target=PATH --dal=C` (see
  [Target projects](../reference/target-projects.md)).
- **Dogfood**: `just run-self` (adacovex against itself) and `just
  run-ada-crdt` (against the sibling `../Ada_CRDT` checkout, strict mode). Both
  must stay green.
- **Coverage gate between releases**: `just coverage-gate` compares docstring
  coverage between the latest two release tags.
- **Prepare a release**: `VERSION=x.y.z just bump-version`, write the changelog
  (`docs/changelogs/adacovex-x.y.z.md`, canonical format enforced by `just
  changelog-check`), then `VERSION=x.y.z just release`. Run it from `main`:
  the recipe refuses any other branch before it builds or changes a file,
  and the release workflow refuses a tag whose commit is not on `main`. The
  release builds the release binary and checks that it reports the tag
  before it proves anything, so the proof pass, the result cache, and every
  committed artifact come from the binary being released. Run `just check`
  first: its `version-consistency-check` gate fails when a manifest, the
  version spec, the binary, or the committed SBOM names a different version.
- **Keep docs current**: every code change updates the relevant user docs,
  the Ada docstrings that feed `docs/api-docs`, and the changelog, then
  re-runs the sync gates (`just docs-check`, `just action-parity-check`,
  `just config-parity-check`, `just surface-parity-check`,
  `just agents-tree`, `just docs-tree`, `just link-check`). Stale docs are a
  release blocker.
- **Debug**: `adacovex --verbose` prints pipeline step diagnostics. `adacovex
  status` reports toolkit + platform state. `--no-cache` bypasses the
  on-disk result cache when inputs changed without content changing.

## Related pages

- [CLI reference](../reference/cli-reference.md) -- every flag and its defaults
- [Architecture](../explanation/architecture.md) -- design decisions, the overflow contract,
  the patch system, result caching
- [Standards](../reference/standards.md) -- the [DO-178C](../glossary/ste100/tooling-terms.md#technical-name-do-178c), [ISO 26262](../glossary/ste100/tooling-terms.md#technical-name-iso-26262), and [IEC 62304](../glossary/ste100/tooling-terms.md#technical-name-iec-62304)
  compliance model
- [API reference](../api-docs/index.md) -- generated package docs and the
  reference pages (docstring spec, test formats, SPARK/[DAL](../glossary/ste100/proof-terms.md#technical-name-design-assurance-level-dal)/[ASIL](../glossary/ste100/proof-terms.md#technical-name-asil)/Class levels)
- [CONTRIBUTING.md](https://github.com/bladeacer/adacovex/blob/main/CONTRIBUTING.md) -- contribution process and changelog format
