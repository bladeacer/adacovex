# Technical debt register

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: explanation.
- ¬ Tracks technical debt from the v1.69.0-v1.75.0 releases with state values (open, accepted, closed) and closing conditions.
- ¬ Standing constraints repeat two rules that never expire, including the SPARK_Mode Off exemption for Types.Implementation and Complexity.
- ¬ Register rows carry an owner release, evidence, accepted rationale, and the condition that closes the entry.
- ¬ New debt needs a row in the same change when a measured regression or unsupported claim is accepted.
-->

This page records the technical debt that the v1.69.0-v1.75.0 releases
surfaced. Each entry states the defect, the condition that closes it, and
its state. An entry leaves this page only when the plan that owns it closes
and the changelog records the outcome.

The register is the source of truth for **open** debt. A release that adds
debt adds a row in the same change, so a later reader sees the cost before
the next release is planned.

Item 8c closed or accepted every open row in v1.72.0. D11 (cache identity)
closed in v1.74.0, D7 (help frames) in v1.75.0, D16 (the warm stat
regression) in v1.76.0, and D17 opened in v1.77.0 with the configuration
parity gate. No other defect that v1.69.0-v1.78.0 surfaced is missing from
this table.

## State

- **Open** -- the defect is present in the tree.
- **Closed** -- the defect is removed and a gate or test holds it closed.
- **Accepted** -- the defect stays by decision, with the reason stated.

## Standing constraints

Two rules are not debt and never expire. They are repeated here because a
new entry must not propose work that breaks them.

- `pragma SPARK_Mode (Off)` stays at exactly two packages:
  `Types.Implementation` and `Complexity`. Both instantiate the non-formal
  `Ada.Containers` vectors that [gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove) rejects in `SPARK_Mode On` code.
  `just spark-off-check` fails on a third package.
- Every new executable statement carries contracts, so `just prove` reaches
  0 unproved and 0 justified [VCs](../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc). A change that cannot be proved narrows
  instead of widening the Off set.

## Register

| ID | Area | Defect | Done when | State |
|----|------|--------|-----------|-------|
| D1 | Diagnostics | The same unproved finding could print more than once, and the text, JSON, and annotation paths each grouped findings their own way. | One deduplicated finding list feeds every renderer, and `just prove-e2e` asserts the shape. | Closed (v1.69.0) |
| D2 | Manifest parsing | The system-tool scan descended into generated build trees, so a Meson or CMake log that recorded `PATH` registered tools the project never used. A C project listed `cargo` and `go`. | A generated tree contributes no tool reference, by conventional name and by build-system state; a C-project fixture proves it. | Closed (v1.70.0) |
| D3 | Manifest parsing | A whole-word match in a build file still registers a tool that a comment or a variable name mentions, never a command that the file runs. | A reference counts only in command position, or the page states the wider rule as accepted. | Closed (v1.71.0, item 8b): `Scan_File` reads command text only, so a comment never registers a tool, and [SBOM system dependencies](../reference/sbom-system.md) states the whole-word rule for a variable name as accepted. |
| D4 | Manifest parsing | The scan and the cache key kept two copies of the directory-exclusion list, so the two could disagree about which files the tool set covers. | One predicate (`Skip_Scan_Dir`) owns the decision for the scan and for `Source_Tree_Hash`. | Closed (v1.70.0) |
| D5 | Bounded strings | Fixed-width copies of artefact names in `Adacovex.Prove`, and `Max_*` constants without one shared bound, can overflow or silently truncate. | Every bounded copy has a checked bound, the overflow contract names each `Max_*`, and a test covers the limit. | Closed (v1.71.0, item 8b): `Copy_Artefact` checks each unconstrained artefact name against `Max_Path`, the overflow contract tabulates all five constants with their tier, and the types suite pins every field width. |
| D6 | Time | Timestamp formatting had more than one path, so a surface could disagree with another about the zone. | `Adacovex.Timezones` is the only formatter, and every surface honours `--tz`. | Closed (v1.68.0) |
| D7 | Help | The main usage and the contextual topics rendered different frames, so one tool read as several. | Every topic renders the `prove` frame, and `help <topic>` is byte-identical to `<subcommand> --help`. | Closed (v1.75.0, item 19): twelve frames share the usage, summary, example, see-also, and exit-code shape, and the CLI e2e suite asserts the frame for each. |
| D8 | Cache | A warm cache hit printed less than the cold run it served, so the two told different stories. | The replay is cached as plain text and reprinted, and warm and cold output agree. | Closed (v1.69.0) |
| D9 | Colour | Escape codes could reach the cache, and one report path built its own codes. | Every coloured surface goes through `Adacovex.Ansi`, and the cache stores plain text only. | Closed (v1.69.0) |
| D10 | CI output | Annotations were emitted outside GitHub Actions, where no reader consumes them. | An annotation prints only when `GITHUB_ACTIONS` is set, and a local run keeps the text block. | Closed (v1.69.0) |
| D11 | Cache identity | A proof-cache key folds the caller's target string into the digest, so two working directories produce two keys for one project. | The key uses the resolved absolute path, and per-unit entries miss only a changed unit and its dependents. | Closed (v1.75.0): the key hashes the resolved absolute target, so a relative and an absolute `-t` for one fixture share one entry (measured at 2/2 unit hits in 17 ms). A second key now follows only a different option string, which is a different proof. |
| D12 | Pipeline | The warm `just check` took 453 s on 2026-11-14, against a 60 s budget, and the per-gate table names the costly gates. | A warm run finishes under a minute with no gate weakened and no check dropped, and the table records it. | Closed (v1.72.0, item 15c): the warm run passes every gate under the 60 s budget. The v1.74.0 reference run passes all 34 gates in 37 s. The metric-sync scans prune build trees, `fmt` and gnatdoc skip unchanged inputs, and the independent gates run in one parallel phase. The complete table is on [the check pipeline page](perf/check-pipeline.md). |
| D13 | Docstrings | gnatdoc left every subprogram description out of its RST directives, and about forty public types carried no docstring at all, so the API reference named items without describing them. | `just doc` emits no empty description, parameter, or return, and docstring coverage stays 100%. | Closed (v1.72.0, item 9): `tools/rst2md.py` renders the docstring prose as the item description and fails the run on an incomplete item, the two parser defects that dropped annotation blocks are fixed, and every public type carries a one-line description. |
| D14 | SBOM accuracy | The scanner recognises only a curated tool list, so a project's real build tool that is absent from that list (for example `meson`) never appears. | The list covers the build tools of the fixture projects, or the page states the closed list as accepted. | Closed (v1.71.0, item 8b): `meson` joined the table, every build tool the fixture projects name is covered, and the page states the closed list as accepted. |
| D15 | SBOM output | A licence the manifest states as an SPDX **expression** (`Apache-2.0 OR MIT`, `MIT + file LICENSE`, `Apache-2.0 WITH LLVM-exception`) is written into CycloneDX `license.id`, which permits only a single licence id. The document is then invalid where the project uses an expression. | An expression is emitted as `license.expression` (or as `name`), a single id stays `id`, and a test pins both shapes. | Closed (v1.71.0, item 6b): `Is_SPDX_Id` sends an expression to `license.expression`, and the SBOM suite pins an id, an `OR` expression, and a `WITH` expression. |
| D16 | Performance | A warm 1.75.0 run read 282 020 `newfstatat`, against 7 924 in the 1.63.0 column, because the walkers did not share one directory snapshot. The SPARK coverage walk kept a private skip list that entered `.venv`, the coverage rollup ran twice per assessment, and the vendor-hash walk re-enumerated the tree. | A paired warm run reads the one-pass shape again, and `docs/stats/` records it. | Closed (v1.76.0): the coverage walk uses the shared skip predicate and the directory memo, the coverage line reuses the measured rollup, and the vendor-hash discovery walk takes the memo. A warm run reads 18 904 stats and 378 ms at load 0.7, against 282 020 stats for the 1.75.0 binary on the same tree. |
| D17 | Configuration | The configuration file carries fourteen keys, so a project cannot state its assessment selection (standard, DAL/ASIL/class, `--relaxed`, the `--require-*` gates, `--fail-on`), most of its prove options, its cache policy, or `--diagnostics`; those flags read "(no key yet)" in `FLAG_ONLY`. | Every flag whose `FLAG_ONLY` reason reads "(no key yet)" has a key with a docs row, or the configuration page states the command-line-only surface as accepted. | Open (v2.0.0). `[scan] skip-dir` closed the scan-scope entry in v1.79.0, and `[prove] gnatprove-version` gained a CLI flag and a project-file row, so 13 of the 14 keys are mirrored by a flag. The remaining surface is the assessment selection, the prove options beyond eight keys, the cache policy, and `--diagnostics`, stated as accepted on [the configuration page](../reference/configuration.md#flags-without-a-key). |
| D18 | Toolchain | A user can state a version policy for gnatprove, but not for the target's other Alire dependencies, and the tool has no calendar-versioning or LTS channel to offer. | A dependency version strategy exists with a documented resolution rule, or the plan states why neither needs one. | Accepted (low priority, no release): adacovex never rewrites a target manifest, so an Alire dependency keeps the constraint the project declares and Alire resolves it. Calendar versioning and an LTS channel stay requests with no definition the tool can check. |
