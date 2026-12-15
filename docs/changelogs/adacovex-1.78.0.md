# adacovex 1.78.0

Date: _2026-12-04_

Version bumped 1.77.0 -> 1.78.0.

## Changes

### C1: A long run draws one ASCII progress line

`Adacovex.Progress` draws one line that moves while the work runs:
`[####------] 3/8 compliance`. The glyphs are ASCII only, so a pipe, a screen
reader, and a plain log file read the same text. A terminal redraws the line in
place, and the filled cells take colour through `Adacovex.Ansi`; colour is
decoration, never information.

The width comes from `COLUMNS` (default 80, clamped to 40--120), and a shorter
line pads with spaces so a stale tail never remains. A piped run, `CI`,
`NO_COLOR`, `--verbose`, or `--no-progress` prints one line per phase instead.
`[output] progress = false` turns the bar off for a project, and the action
gains a `no-progress` input.

The `prove` subcommand streams gnatprove through a pipe and draws
`Phase N of M` as `N/M prove`. A per-unit bar was rejected after the spike:
gnatprove reports phases, not units, and one one-unit run costs 1083 ms on the
smallest fixture, so an 84-file project would pay about 91 s of startup first.

### C2: One calm output rhythm

The run prints the version banner, one labelled line per phase (`scan`,
`proof`, `tests`, `compliance`, `render`), then the summary block. The cache
and option lines sit under the phase they belong to instead of in one flat list
before the work starts. The `filtered:` and `duplicates:` footers share one
phrasing: what was hidden and how to see it.

### C3: Paths resolve before they print

`..` segments and a trailing slash are resolved once, when the target is read.
The manifest, project, proof-tree, and SBOM lines print the resolved path, so a
reader sees `/projects/Ada_CRDT/alire.toml`, never
`/projects/adacovex/../Ada_CRDT/alire.toml`. The option summary keeps the input
the reader typed, under `given as:`, and the JSON API carries the canonical
form beside it.

### C4: The man page reads in the order a reader asks

An alias entry renders immediately after the canonical option, so `--workers`
follows `--serve-workers` and `--timezone` follows `--tz`. SEE ALSO drops
`alr(1)` and `gnatprove(1)`, because neither ships a manual page; it points at
`adacovex help prove` and `adacovex status` instead. The ordering rule is
stated in the CLI reference and the man renderer docstring.

### C5: Diagnostics as Markdown and JSON Lines

`--diagnostics` accepts `md` and `jsonl`. Plain `json` stays the pretty-printed
array, and `jsonl` prints one self-contained object per finding line. Every
format carries the same fields: check kind, file, line, column, message,
counterexample, fix hint, and category.

The schema and one example per format are on
[Diagnostics block examples](../reference/prove-diagnostics.md). The accepted value
appears in `--help`, the man page, the completion scripts, and the action
input. A prove-e2e check runs each format over one broken fixture, and a schema
check requires every field.

### C6: Counterexamples and fix hints reach every warning

A proof warning is now a finding. `Collect_Failures` classifies `assigned value
never read`, `statement has no effect`, and `unreachable statement`, prints
each with a `warning:` severity and its own fix hint, and never counts one as
unproved. A warning leaves the exit code at 0 and never becomes an error
annotation.

Every finding now states its counterexample. When the prover supplied none, the
line reads `counterexample: none (<reason>)`: flow analysis names no failing
input, the provers gave up before searching, a warning names no failing input,
or the prover supplied none.

The classifier audit added a broken/fixed fixture pair for each warning: an
`in out` value nothing reads, a statement the compiler inlined away, and a
`case` branch that can never run. Each pair proves in both variants, the
broken one prints a `warning:` block, and the fixed one prints no block. The
diagnostics matrix and the worked-example page carry all three rows.

The `../Ada_CRDT` dogfood run now reports 11 distinct warnings, names the
first 8, and prints all three hints.

### C7: The supported gnatprove range is documented

The proving guide and the platforms page state the floor: gnatprove 15.1.0,
whose summary layout, SARIF report, and proof options the parser and the
runner already carry. The 1.8.0 record proved the tree with that release, so
newer 15.x and 16.x releases need no adacovex change.

The dev pin moves from a caret to `~16.1.0`. A caret range resolved the
latest 16.x release, so the local proof ran 16.2.0 even though the manifest
named 16.1.0. A paired cold comparison on this tree reads 16.2.0 at
119.7--127.4 s and 16.1.0 at 139.5--153.1 s, but 16.2.0 waits for a stable
`gnat_native` 16.2.0 before adoption.

## Fixes

### H1: A floating action ref pulls the version it names

The action download step read `/releases/latest` order and could resolve a
floating ref to an older release. It now lists every published release,
version-sorts the tags, and selects the highest match. An exact `vX.Y.Z` is
used as given, `v1.4` selects the highest `1.4.y`, `v1` the highest `1.x.y`,
and `latest` the highest version of all.

`release.yml` moves the floating tags only forward. A maintenance release or a
re-run on an older tag cannot pull `latest`, `vMAJOR`, or `vMAJOR.MINOR` back
to an older version.

### H2: The installer accepts the refs the README documents

`install.sh` accepts `latest`, `vMAJOR`, `vMAJOR.MINOR`, and an exact `vX.Y.Z`
through one version-sorted release list. It builds the asset name from the
resolved tag, `adacovex-vX.Y.Z.tar.gz`, so a floating ref names the asset it
actually downloads. The installation page states the accepted forms.

### H3: A lost manual URL keeps a home

`docs/_extra/404.html` is copied into the Sphinx build root through
`html_extra_path`, bundled into the offline manual, and returned with a 404
status for a missing `/docs/...` page. Its script cuts the address back to the
manual root, so the home link works at any address depth, online and offline.

## Test Suite

Native suite: 2652/2652 passing across 30 categories, 0 skips.

`just cli-e2e` passes 239 checks. `just prove-e2e` passes 388 checks over 24
committed fixture projects, including the three warning pairs. `just
tools-check` passes 271 tests.

## Proof Results

The product changes touch the progress renderer, the diagnostics finding
model, the man renderer, the server, and the configuration parser. No
`SPARK_Mode (Off)` pragma was added outside the two exempted packages.

The tree proves at the default budget (gnatprove 16.1.0: 1060 VCs, 0 unproved,
0 justified). Self-assessment: Gold, 100% docstrings, DAL-C Achieved, ASIL B
and Class A Achieved under `--standard=all`.

The warm pipeline read 20 170 `newfstatat` calls, 4.8 percent above the
19 241 count recorded for 1.77.0. Three fixture projects and their release
records explain the walk; the count is far below 2x, so this change widened
no stat gap.

The first 1.78.0 session read pipeline warm 377.8 ms and prove warm 724.1 ms
at load 4.88, in step with 1.77.0's 378.9 ms. Later sessions read about 2x
while the `powersave` governor held the cores at 400--960 MHz and the stat
count stayed put. A paired run on one box read 717--729 ms for the 1.77.0
binary and 715--734 ms for the current one, so no v1.78.0 regression opened
and the debt register has no new row.

## Traceability

HLR-PROGRESS: one ASCII line states how far a long run has got, a non-terminal
stream prints one line per phase, and colour never carries information.

HLR-DIAG: every finding states its counterexample or the reason there is none,
and a proof warning is classified, hinted, and never counted as unproved.

HLR-PATHS: every printed path is resolved once, and the typed input stays
visible beside it.

HLR-RELEASE: a floating version ref resolves from the version-sorted release
list, and a floating tag moves only forward.

HLR-DOCS: a missing manual URL returns the bundled 404 page with a link to the
manual root at any address depth.

HLR-PERF: the 1.78.0 session records 20 170 `newfstatat` calls, and a paired
run shows the current binary and the 1.77.0 binary at the same warm wall.
HLR-PROVE: the proving guide and the platforms page name gnatprove 15.1.0 as
the floor, and the dev manifest pins `~16.1.0` for reproducible runs.
