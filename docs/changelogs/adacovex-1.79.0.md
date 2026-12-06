# adacovex 1.79.0

Date: _2026-12-06_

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

### C3: The prover version is a stated choice

A user states how the [gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove) version is chosen, once, instead of
pinning a path by hand. `--gnatprove-version`, the `[prove] gnatprove-version`
key (now read from the project file as well as the global one), and
`ADACOVEX_GNATPROVE_VERSION` accept `auto`, `latest-major`, `latest-minor`,
`latest-patch`, or a pinned version (`16.1.0`, `=16.1.0`, or a constraint such
as `^16.1.0`, whose operator is stripped).

A latest strategy resolves through the Alire index: `Adacovex.Prover_Version`
builds the selector (`gnatprove`, `gnatprove^<baseline>`, or
`gnatprove~<baseline>`), `alr show` reports the release it resolves to, and the
prove subcommand deploys that release with `alr -n get gnatprove=<version>`
and runs it directly. The baseline is the version the target manifest declares,
or the documented floor `15.1.0` when the manifest declares none.

`auto` keeps the previous order, the manifest declaration first. A strategy or
a pinned version is an explicit choice, so it overrides the manifest. It stays
authoritative, as a pin already was: a release that cannot be resolved or
deployed fails the run instead of falling back to a different prover, and the
concrete version stays part of the proof [result-cache](../glossary/ste100/tooling-terms.md#technical-name-result-cache) identity.

An explicit strategy or pin prints the version and the rule that chose it on
the run banner, for example `prover:    gnatprove 16.2.0 (latest minor of
16.1.0)`; `auto` keeps the previous banner so existing output does not move.
The run also records
the pair in `<data>/toolkit/prover-state.txt`, and a later SBOM carries it: a
second CycloneDX tool entry names `gnatprove` with that version, the metadata
property `adacovex:prover-rule` states the rule, and the SPDX creator list
names `gnatprove-<version>`. An unknown token such as `nightly` fails the
command line instead of silently choosing `auto`. The composite action gains a
`gnatprove-version` input.

The version strategy covers gnatprove. A target's other Alire dependencies keep
the constraints its manifest declares, because adacovex never rewrites a
manifest, and another language's ecosystem stays out of scope. Calendar
versioning and an LTS channel remain requests with no definition the tool can
check; the debt register records them as low priority with no release.

### C4: The scan scope is a configuration key, and D17 narrows

`[scan] skip-dir` names the directory list the source walk skips, in addition
to the built-in list, and mirrors the repeatable `--skip-dir` flag. The key is
read from both files, and the project file wins.

`[prove] gnatprove-version` gained its CLI mirror and its project-file row, so
the configuration parity gate now requires the action input and the CI input
table row for it. Both keys appear in the committed sample and in the
`adacovex init` scaffold. D17 shrinks to the assessment selection, the prove
options beyond eight keys, the cache policy, and `--diagnostics`, and the
configuration page states that surface as accepted.

## Test Suite

Native suite: 2701/2701 passing across 30 categories, 0 skips.

The checks from the scan-scope work cover the matcher grammar (a directory-only
rule, a negation, an anchored rule, the wildcards, a double star, and a path
below an ignored directory), the scan scope with and without gitignore support,
an explicit skip name beside those rules, and the `[scan] gitignore` key with
its command-line override.

The prover-version work adds 29 checks. 20 pin the strategy grammar: the
three latest tokens, the automatic choice, a pin and its constraint form, the
bare-version extraction, the baseline rule and its floor, the three index
selectors and the exact one, the rule text, the resolver output parse, and an
unrecognised resolver line. 9 cover the CLI and configuration surface: the
flag's strategy and pin forms, the project key over the global key, the
`[scan] skip-dir` list, an unknown token rejected, `auto` accepted, and the
flag winning over both files. The CLI end-to-end suite adds the reject path for
an unknown strategy and the outside-the-subcommand case. `just tools-check`
passes 274 tests, including the parity cases.

## Proof Results

The gitignore unit keeps its matcher in `SPARK_Mode On` code: the recursive
match proves termination with a `Subprogram_Variant`, and every dependency,
range, overflow, and length check is discharged at the gate's 10 000-step
budget. `Adacovex.Prover_Version` keeps its grammar in `SPARK_Mode On` code
with `Global => null` contracts: the token comparison, the bare-version
extraction, the baseline rule, the selector and rule text, and the resolver
output parse are all pure. Each string contract states the width it reads
(`Max_Version` for a user value, `Max_Resolver_Output` for `alr show` output),
the two scans carry a loop invariant, and the file-state reader and writer
stay outside the proof like every other I/O helper. No `SPARK_Mode (Off)`
pragma was added outside the two exempted packages, and no justified VC was
added.

The gate reads 1198 VCs under gnatprove 16.1.0 with 0 unproved and 0
justified: 57 more checks than the 1141 the scan-scope session recorded, all
from the new unit. The figure comes from `adacovex prove` on this tree, which
refreshed the badges and the proof-metric rows with it. The SPARK level stays
Gold, and `just run-self` reads Gold with the DAL-C tier unchanged.

The warm pipeline read 20 133 `newfstatat` calls, 0.2 percent below the
20 170 recorded for 1.78.0 and far below 2x, so the change widened no stat
gap. The same release-profile session read pipeline warm 384.4 ms +/- 9.4 ms
over 10 runs at load 3.44, within 2 percent of the 1.78.0 figure. One
`.gitignore` read per scan is inside that movement.

The prover-version work adds one unit and one help entry. A paired warm run on
this tree read 20 161 `newfstatat` calls, 0.14 percent above the 20 133 of the
scan-scope session and far below 2x. The wall read 0.75 s on a loaded session
host, which is the governor and load shape the 1.78.0 notes describe, so the
stat count is the figure to compare. No docs or dashboard input changed shape,
and the SBOM walk gained no stat.

## Traceability

HLR-SCAN: the source walk honours the target's root `.gitignore` by default,
`--no-gitignore` scans every directory, an explicit skip name still applies,
and the system-tool scan keeps its own build-system rule.

HLR-CONFIG: every configuration key with a CLI mirror reaches the composite
action and a row in the CI input table, or the flag carries a documented
reason for staying on the command line. `[scan] skip-dir` and
`[prove] gnatprove-version` are mirrored by their flags.

HLR-PROVE: the prover version is a stated choice (`auto`, `latest-major`,
`latest-minor`, `latest-patch`, or a pinned version), resolved through the
Alire index when it is a latest strategy, recorded in the run banner and the
SBOM, and never silently replaced by a different prover.
