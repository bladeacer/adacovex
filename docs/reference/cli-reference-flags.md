# CLI flag details: assessment flags and subcommands

<!-- no-covex-docs-loc: subcommand reference page, the line cap does not apply -->

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Detailed descriptions of the assessment flags and the status, complexity, and other subcommands.
- ¬ Covers --target, --manifest, compliance selection (--standard, --dal, --asil, --class, tier tokens), and threshold gates.
- ¬ Covers complexity options --excludes and --skip-path, plus status, complexity, init, and help topics.
- ¬ Each flag entry states effect, default, aliases, and related flags; keep the wording aligned with the parser and the man page.
-->

This page details the assessment flags (`--target`, `--dal`, `--standard`, and the rest), the `status` and `complexity` [subcommands](../glossary/ste100/tooling-terms.md#technical-name-subcommand), the `prove` subcommand, and the per-file opt-out markers. The flag summary table, [exit codes](../glossary/ste100/tooling-terms.md#technical-name-exit-code), the `sbom` subcommand, and worked examples are on the [CLI reference](cli-reference.md); the output, serving, differential, and gate flags are on [CLI flag details: output and CI options](cli-reference-options.md).

## Flag details

### `--target=PATH`

Shorthand: `-t PATH` (or `-t=PATH`). Project to analyse. Relative paths
resolve against the current working directory. A leading `~` expands to your
home directory first; the shell never expands a tilde inside `--target=...`
(after `=` or in a quoted argument), and `~user` stays unchanged.

The path roots source scanning, manifest detection, SVG badge output, and
patch file resolution. Default: the current working directory.

adacovex resolves the target once: it folds `.` and `..` segments and a
trailing separator, then prints that one spelling in the banner, the manifest
line, the proof-tree line, and the SBOM line. When the spelling you typed
differs, the banner adds a dim `given as: ...` line, and `/api/info` reports
the typed form as `target_input` beside the resolved `target`.

### `--manifest=PATH`

Shorthand: `-m PATH`. Override the project manifest file. Auto-detected from
`<target>/alire-dev.toml` or `<target>/alire.toml` (dev first). The manifest
path is shown in stderr output and used by `adacovex sbom` to resolve the root
project metadata for the dependency graph.

### `--dal=LEVEL`

[DO-178C](../glossary/ste100/tooling-terms.md#technical-name-do-178c) [DAL](../glossary/ste100/proof-terms.md#technical-name-design-assurance-level-dal) level (and the shared rigour tier): `A`, `B`, `C`, `D`, or `E`
(case-insensitive). It sets the minimum [SPARK](../glossary/ste100/ada-terms.md#technical-name-spark) proof level and the criteria
checked; the tier is shared across standards.
`--dal=C` is DAL-C under DO-178C, [ASIL](../glossary/ste100/proof-terms.md#technical-name-asil) B under [ISO 26262](../glossary/ste100/tooling-terms.md#technical-name-iso-26262), and safety Class A
under [IEC 62304](../glossary/ste100/tooling-terms.md#technical-name-iec-62304). See [DAL levels](../api-docs/adacovex-dal-levels.md) and
[Standards](standards.md).

### `--asil=LEVEL`

ISO 26262 Automotive Safety Integrity Level: `A`, `B`, `C`, `D`, or `QM`
(case-insensitive). It sets the standard to `iso26262` and maps the ASIL level
to the shared rigour tier (ASIL D -> DAL A, ASIL C -> DAL B, ASIL B -> DAL C,
ASIL A -> DAL D, QM -> DAL E). See
[ASIL Levels](../api-docs/adacovex-asil-levels.md).

### `--class=LEVEL`

IEC 62304 software safety class: `A`, `B`, or `C` (case-insensitive). It sets
the standard to `iec62304` and maps the class to the shared rigour tier
(Class C -> DAL A, Class B -> DAL B, Class A -> DAL C). See
[Safety Classes](../api-docs/adacovex-class-levels.md).

### `--standard=NAME`

Select the compliance standard used to label the assessment (default
`do178c`). The evidence checks are identical across standards. Only the
integrity-level names change in the report and badges:

- `do178c` -- DAL A--E (avionics)
- `iso26262` -- ASIL D / C / B / A / QM (automotive)
- `iec62304` -- Class C / B / A / no class (medical-device software)
- `all` -- run one assessment at the shared tier and emit badges/reports for
  every standard (`do178c.svg`, `iso26262.svg`, `iec62304.svg`)

Accepted case-insensitively, with or without the hyphen/space (`ISO-26262`,
`iec62304`, and more). See [Standards](standards.md) for the full tier
mapping.

`--standard` also accepts a **combined standard + [tier token](../glossary/ste100/concepts.md#technical-name-tier-token)**. The token
names the standard together with the rigour tier, so one flag replaces two:

- `dal-A`..`dal-E` -- DO-178C at that DAL tier
- `asil-A`..`asil-D`, `asil-QM` -- ISO 26262 at that ASIL
- `class-A`..`class-C` -- IEC 62304 at that class

The token is case-insensitive, and `-` and `_` are interchangeable
(`--standard=asil-b` == `--standard=ASIL_B` == `--asil=B`). An unknown value
is rejected loudly. `-l` is never a compliance tier: it is the [GNATprove](../glossary/ste100/identifiers.md#technical-name-gnatprove)
proof level, so standard selection always stays on `--standard` and its
level companions.

When both a dedicated level flag (`--asil` / `--class`) and `--standard` are
passed, the dedicated flag sets the standard. `--standard` is ignored for
labelling (last-write-wins per field). The shared tier is always whatever the
level flag (or `--dal`) resolved to.

### `status`

`adacovex status [--target=PATH]` reports [toolkit](../glossary/ste100/tooling-terms.md#technical-name-toolkit) and platform state. It
runs no assessment and downloads or deploys nothing. It reports the following:

- whether [Alire](../glossary/ste100/identifiers.md#technical-name-alire) is installed
- the installation method of the running binary (`source-checkout`,
  `alire-global`, `on-path`) and its path
- how gnatprove is resolved
- the host CPU count and CI status (and the resulting default `-j`
  parallelism)
- a **[VCS](../glossary/ste100/tooling-terms.md#technical-name-version-control-system-vcs) report** (which VCS tools are on `$PATH` and which manages the
  target -- see [VCS support](../how-to/vcs.md))
- mandb availability
- the effective display [timezone](../glossary/ste100/concepts.md#technical-name-timezone), the current date/time in it, and how many
  dated release changelogs the target carries

`adacovex status --tz=ZONE` (or `--timezone=ZONE`) overrides the display
timezone for the report. Exit `0` when a usable gnatprove is detectable
without a download.
Exit `1` otherwise; for full detail see
[Platforms -- `status` subcommand](platforms.md#status-subcommand).

`adacovex status --export` prints the report as machine-readable JSON on
stdout; `status --export=PATH` writes it to `PATH`. Scripts and CI can
consume it without parsing prose. `adacovex status --metrics` prints the
same data as compact `key=value` lines, one per line, for shell scripts.
Both flags only work with the `status` subcommand.

A plain report starts like this (`<version>` and `<path>` are the binary's
version and its install path, and the date, time, and counts are the host's):

```
adacovex v<version> status
  target:             <path>
  adacovex install:   source-checkout (<path>/bin/adacovex)
  timezone:           UTC+00:00
  alire:              installed (/usr/bin/alr)
  gnatprove:
    manifest pin:     ^16.1.0
    on PATH:           not found
    toolkit cache:     <path>/toolkit/gnatprove_16.1.0_<digest>
  platform:
    logical CPUs:      12
    CI environment:    no
    prove -j default:  auto default: 12 - 2 = 10 jobs (reserved 2 cores for system)
  => OK (alr + gnatprove available or dependency-managed)
```

The `=>` line is the verdict: `OK` or the reason a prover is not usable.

### `init`

`adacovex init [-t=PATH] [--force]` writes a sample `<target>/adacovex.toml`.
The file states the default of every supported key and links to the deployed
configuration guide, so a new project starts from a correct file instead of
memory. The default target is the current directory.

An existing file is left untouched and the command exits 1, so a project's own
settings are never lost by accident; `--force` overwrites it. The command
writes to `<target>/adacovex.toml` only, never to the global configuration
directory.

`[init] scaffold = false` in the global configuration file disables the
command for every project on the machine. It then prints the reason and exits
0 without touching the target. See
[Scaffolding a project file](configuration.md#scaffolding-a-project-file).

### `complexity`

`adacovex complexity [--target=PATH] [--excludes=EXT,EXT]` runs a
cyclomatic-complexity and LOC check across the target's source files in many
languages, Markdown and reStructuredText included by default. `--excludes=EXT,EXT`
skips comma-separated file extensions (for example `--excludes=md,rst`) and only
works with the `complexity` subcommand. `--skip-path=PATH` skips any file
whose full path contains the given fragment and is repeatable; it is useful
for generated trees committed next to hand-written source (for example
`--skip-path=docs/api-docs`). It prints
a tokei-style summary (files, lines, code, comments, blanks) plus a per-file
table of `Lines=`, `Code=`, `Comments=`, `Blanks=`, the codebase loc
percentage, and the [cyclomatic complexity](../glossary/ste100/tooling-terms.md#technical-name-cyclomatic-complexity) `cx=`:

```
Language              Files      Lines       Code   Comments      Blanks
Ada                   156   49077   37861   8714   2502
Python                 41   13845   11890       29     1926

Per-file (Lines / Code / Comments / Blanks / loc % / cx):
<path>/src/core/adacovex-config.adb  [Ada]  Lines=4063  Code=3633  Comments=324  Blanks=106  loc=3633 (4%) cx=373
```

The counts above are the self tree, so your project's differ. A failing gate
prints `Complexity/LOC gate FAILED (N violation(s))` and one line per
violating file, and the command exits `1`.

The gate fails when a file or function exceeds the thresholds (defaults:
4 000 LOC, 10% of codebase per file, 120 per function, 600 per file).

Exit `0` when all gates pass, `1` otherwise. Maintainers wire the same gate
into CI as `adacovex complexity --excludes=...`; the workflow is in the
[developer guide](../how-to/developer-guide.md).

### `spark-coverage`

`adacovex spark-coverage [--target=PATH]` reports SPARK [proof coverage](../glossary/ste100/proof-terms.md#technical-name-proof-coverage) for
the target: statement, subprogram, and [VC](../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc) coverage as three separate metrics,
grouped by file, folder, or Ada package (`--group=file|folder|package`),
with the off breakdown (irreducible / I/O-bound / work queue) as separate
rows. It never runs the prover, so run `adacovex prove` first.
`--spark-format=json`
prints the machine-readable report. `--min-coverage=PCT` hides group rows
below a verified percentage from the display.

The text report separates the three metrics (trimmed here to its stable
lines) and shows the off statements as classes:

```
SPARK proof coverage

Statement coverage
proved statements / statements in assessed bodies
  proved / (proved + off)  7246 / 12254 = 59.1%
  proved / total           7246 / 12582 = 57.5%

Subprogram coverage
  proved / (proved + off)  122 / 668 = 18.2%

VC coverage
  proved / (proved + off)  1058 / 1058 = 100.0%
```

Exit `0` when the report is produced. The `--require-coverage` gate exits `1`
when the named metric falls below its threshold and names the metric, its
numerator, its denominator, and the achieved value.

CI gate: `--require-coverage=PCT --gate-metric=statements|subprograms|vcs`
exits `1` when the named metric's proved share falls below the threshold
and names the metric, its numerator, its denominator, and the achieved
value. Exit `0` otherwise. The same gate ships in the GitHub Action as the
`require-coverage` / `gate-metric` inputs. A missing proof artefact set is a
loud `1`, never a silent `0`.

The two files come from a completed proof run: the summary
`obj/gnatprove/gnatprove.out` and its sibling
`obj/gnatprove/gnatprove.sarif`. The [SARIF](../glossary/ste100/identifiers.md#technical-name-sarif) file (Static Analysis Results
Interchange Format, an [OASIS standard](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html))
holds one JSON result per reported check: the file, the line, the check
kind, and the message. Any SARIF consumer opens it without adacovex: an
editor plugin such as the SARIF Viewer extension for VS Code shows every
finding with clickable locations, and GitHub code scanning ingests it
through its `upload-sarif` action. `adacovex prove` writes and caches the
pair together, and the writing side is on
[Proving and writing proofs -- the SARIF report](../how-to/proving.md#the-sarif-report).

### The `prove` subcommand

`adacovex prove --target=PATH` resolves a gnatprove installation and runs it against the target. It then falls through to the normal assessment pipeline, which parses the fresh proof summary, so one command both proves and assesses.

For the full guide to proving and writing SPARK proofs (contracts, VC categories, [proof patches](../glossary/ste100/tooling-terms.md#technical-name-proof-patch) for vendored deps), see [Proving and writing proofs](../how-to/proving.md). gnatprove is resolved in this order when `--gnatprove-version` is left at `auto`: manifest pin > `$PATH` > cached toolkit > download. A latest strategy or a pinned version overrides the manifest pin and resolves through the Alire index. The target does not need to declare gnatprove. Full detail: [Architecture -- GNATprove toolchain resolution](../explanation/architecture-dependencies.md#gnatprove-toolchain-resolution-prove-subcommand).

The summary is written to `<target>/obj/gnatprove/gnatprove.out` and the per-check report to its `gnatprove.sarif` sibling, the same locations the assessment and the `spark-coverage` report discover; the SVG badges are emitted as usual. The [result cache](../glossary/ste100/tooling-terms.md#technical-name-result-cache) stores both artefacts and restores both, so a warm run over a wiped `obj/gnatprove/` leaves the same pair a real run would; `--force` bypasses the cache and forces a full gnatprove reanalysis. When the target carries proof patches (`.adacovex/patches/`), gnatprove runs against a patched tree copy at `<target>/obj/adacovex-proof/`, and both artefacts are copied back to `<target>/obj/gnatprove/`.

Vendored dependencies then participate in the proof without their sources being touched. See [Proving and writing proofs](../how-to/proving-patches.md#proof-patches-proving-vendored-dependencies) for how to write them, and [Architecture -- Proof patches](../explanation/architecture-verification.md#proof-patches-spark-contracts-over-vendored-dependencies) for the design.

| Flag | Default | Description |
|------|---------|-------------|
| `--jobs=N`, `-j N` | auto | GNATprove parallelism: auto-detect (max(1, cores-2), all cores in CI), `0` = all cores, `N` = pin N processes |
| `--level=N`, `-l N` | `4` | GNATprove proof effort, 0-4 (never a compliance tier). The deepest effort is the default, because gnatprove without `--level` runs cvc5 alone with no per-check timeout, which is weaker than every predefined level. The level is part of the option string and therefore of the proof result-cache identity |
| `--timeout=N` | tool default | Per-check prover timeout in seconds |
| `--steps=N` | `10000` | Max proof steps (reproducible budget, an explicit value overrides the default) |
| `--memlimit=N` | tool default | Prover memory limit in MB |
| `--gnatprove-version=RULE` | `auto` | How the prover version is chosen. `auto` keeps the automatic order (the manifest declaration first), `latest-major` asks the Alire index for the newest release, `latest-minor` for the newest release with the baseline's major version, `latest-patch` for the newest release with the baseline's major and minor version, and any other value is a pinned version (`16.1.0`, `=16.1.0`, or `^16.1.0`). The baseline is the manifest-declared version, or `15.1.0` when the manifest declares none. An explicit choice overrides the manifest and never falls back; the run banner and the SBOM state the version and the rule |
| `--force` | off | Force full gnatprove reanalysis (`-f`). Also bypasses the result cache |
| `--no-loop-unrolling` | always on | Disable automatic loop unrolling. Loop unrolling is always disabled, so GNATprove never emits the purely-informational `cannot unroll loop (too many loop iterations) [info-unrolling-inlining]` notice. It is proof-neutral for the dogfood targets (720/720 adacovex, 589/589 Ada_CRDT VCs, 0 unproved). Flag kept for compatibility |
| `--no-inlining` | off | Disable contextual analysis inlining |
| `--counterexamples=on\|off` | `on` | Ask the prover for a breaking input on every failed check. On, the default, means a failed check states the input that breaks it, and the diagnostics block prints that input beside its fix hint. `off` forwards `--counterexamples=off`, so the run skips the search and reports the check alone. The switch is part of the option string and therefore of the proof result-cache identity. Full detail: [Counterexamples](../how-to/prove-counterexamples.md) |
| `--args=FLAGS` | empty | Extra raw GNATprove flags passed through verbatim. The value is space-split into individual gnatprove arguments appended after the options above (for example `--args="--prover=cvc5 --timeout=5"`) |
| `--quiet` | on | Hide GNATprove's benign info messages (the default suppression set, the loop-unrolling/inlining notice blocks) from stdout. It is active by default for local runs. `--verbose` always shows every message and wins over it. CI passes `--verbose`, so CI output stays authoritative. This is the explicit form of the default |
| `--suppress-warnings` | on | Alias of `--quiet` (the default suppression set). Kept for compatibility |
| `--suppress-warnings=SETS` | on | Hide GNATprove info messages whose tags match the comma-separated suppression-set names (for example `--suppress-warnings=unrolling-inlining,xyz`). A set name `S` suppresses blocks tagged `[info-S]` (or bare `[S]`). The reserved name `all` suppresses every tagged notice, so `--suppress-warnings=all` needs no tag list. `--verbose` always shows every message |
| `--coverage` | on | Print the proof-coverage summary line after a successful run. It reports statement, subprogram, and VC coverage, and it wins over a config file that sets `[prove] coverage = false` |
| `--no-coverage` | off | Hide the proof-coverage summary line, for every run shape. `[prove] coverage = false` in the global config file gives the same result without a flag |
| `--diagnostics=text\|json\|md\|jsonl` | `text` | Shape of the finding detail after the replay. `text` prints the compiler-style block, `json` one JSON object, `md` a Markdown table, and `jsonl` one JSON object per finding line. Every non-text shape carries the same fields |
| `--fix` | off | Report the files that hold a fixable proof warning (`statement has no effect` or `unreachable statement`) and exit `1`, without editing anything |
| `--fix=PATH` | off | Edit exactly that file (repeatable): remove the named statement, prove the target again, and report whether the warning is gone. Exit `0` when every fixable warning of the file is gone |
| `--keep-fix` | off | Keep a `--fix` edit even when the warning survives. Without it, a surviving warning rolls the edit back |

A local `prove` run is quiet by default. It captures the gnatprove output
and replays it once the run finishes. The replay keeps every actionable
line: check results, errors, warnings, and the summary. It drops the tool
noise: the `Phase N of M:` progress lines, the suppression-tagged notice
blocks with their `-->` location, code excerpt, and `+` sub-message
lines, and the blank lines those drops leave behind (runs of blank lines
collapse to one).

It also keeps one copy of a diagnostic line that the prover repeated, one
copy per inlined call site. It states the count with
`duplicates: N repeated diagnostic line(s) shown once (--verbose shows
them)`.

The replay opens and closes with one blank line, so it never runs into
the lines adacovex prints around it. When it removes notices, it states
so with `filtered: N informational notice(s) hidden (--verbose shows
them)`. When gnatprove fails, the final `ERROR:` line adds the count of
error and warning lines it saw, for example
`ERROR: gnatprove exited with code 1 (error lines: 2 above)`.

Unproved checks also get a [diagnostics block](../glossary/ste100/proof-terms.md#technical-name-diagnostics-block) after the replay. Each
finding reads like a compiler diagnostic:
`file:line:col: error: <kind>`, then its solver set, counterexample (when
one exists), source excerpt with a caret ruler, and one fix hint. A
finding the prover reported once per inlined call site is one finding,
and the block states the call-site count. A flow finding is marked
`(flow analysis)`, a budget finding `(provers gave up)`, and a larger
count is still reported.

`prove` runs gnatprove with `--counterexamples=on` by default, so a failed
check states the input that breaks it. A finding that carries a
counterexample is never marked `(provers gave up)`; only a check with no
breaking input is a budget finding. `--counterexamples=off` skips the
search and reports the verdict alone. The solver is the prover set the
gnatprove summary attributes to the check's category; gnatprove 16.1
records solvers per summary row, not per SARIF result. `--diagnostics=json`
prints the same facts as one object, `md` as a Markdown table, and `jsonl` as
one object per finding line. `--verbose` streams the raw prover output live
without a block, and CI passes it. Shapes and mode rules:
[Reading a prove failure](../how-to/proving-diagnostics.md).

The concise replay is coloured by severity: errors red, warnings yellow,
notices and locations dim, `Success:` green, and the summary footers bold.
`Adacovex.Ansi` turns colour off under CI, `NO_COLOR`, or `TERM=dumb`, so a
redirected log stays plain text. The cached replay is stored without escape
codes and coloured when it is printed, so a later run never inherits another
terminal's decision.

A successful run prints the proof-coverage summary after the replay (the
numbers are the self tree):

```
  coverage:  statements 57% (7246/12582) subprograms 18% (122/668) VCs 100% (1058/1058)
```

`--no-coverage` removes that line and leaves the proof alone.

### Autofix for two warnings

Two proof warnings have a mechanical fix: `statement has no effect` and
`unreachable statement`. A bare `--fix` reports the files that hold one and
exits `1`; it never edits a file.
Add `--fix=PATH` to opt one file in.

The run then removes the named statement (the `if ... end if` block with a
bare `null;` body, the case alternative, or the whole line), proves the
target again with a full reanalysis, and says whether the warning is gone.
The backup file is removed when the warning is gone. A warning that survives
rolls the edit back, and `--keep-fix` keeps it instead.

```
  fix:       1 fixable warning(s)
    prove_diag_statement_no_effect_broken.adb:8: statement has no effect
  fix:       pass --fix=PATH to apply the edit for one file, or --fix=PATH --keep-fix to keep an edit whose warning survives
```

The pass edits nothing else, so a comment that describes the removed branch
stays. `--fix` runs in the concise replay mode; `--verbose` is an error
beside it.

A warm cache hit is not a silent run. The plain replay text is cached under
the proof input hash and printed again, so a cached run and a fresh run show
the same warnings, diagnostics block, and footers. Inside GitHub Actions,
each distinct unproved finding is also emitted as
`::error file=<path>,line=<line>,col=<column>,title=SPARK proof failed::<kind>`.
The replay also depends on the diagnostics shape, so a text run and a JSON
run are cached apart and each warm hit prints the shape it asks for.

`prove` accepts all assessment flags too (`--dal`, `--standard`, the
`--require-*` gates, `--emit-svg`, and more), so CI gates apply to the proof
run directly. `--force` is shared with `man --force` (see below); the
remaining prove flags validate only in prove mode.

### Per-file opt-out markers

A source, documentation, or data file can opt out of one adacovex analysis
gate with a marker in its **leading comment block** (the run of blank and
comment lines at the top of the file; the first non-comment line ends it):

| Marker | Effect |
|--------|--------|
| `no-covex-complexity-scan` | the file is excluded from the complexity/LOC gate |
| `no-covex-docstrings` | the file is excluded from the docstring-coverage metrics and the `--require-docstrings` gate |
| `no-covex-spark-proof` | the file's unit is excluded from the gnatprove run of `prove` (its checks no longer count against the proof metrics) |
| `no-covex-analysis` | all three above |

A whole directory is excluded with a `.covex-ignore` marker file; the scope of
each form is on [tool options](cli-reference-options.md#excluding-files-and-directories).

The marker sits on a comment line and follows the file's own comment
syntax, so the same marker text works in every language:

```ada
--  no-covex-complexity-scan
package Generated is
   ...
```

Matching is case-insensitive. The `prove` opt-out marker belongs on the
unit's `.ads` spec; the body is excluded with it. The complexity and
prove opt-outs only take effect for files the root project actually scans
or proves, so markers on files outside the project are inert. Use these
sparingly: they are escape hatches for generated or vendored content, not a
substitute for documenting or proving real source.
