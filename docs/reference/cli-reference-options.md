# CLI flag details: serving, CI, and tool options
<!-- no-covex-docs-loc: page carries rewrite notes, the line cap does not apply -->

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Detailed serving options: --serve, --theme, --port, --serve-workers, and --watch / --no-watch.
- ¬ Time zone selection with --tz and --timezone, plus file and directory exclusion behaviour.
- ¬ Tool and result commands: --version, completion, man, tldr, --verbose, and --help.
- ¬ CI threshold gates --require-*, result cache flags (--cache, --no-cache, --cache-dir, --cache-max, --cache-expiry, --cache-clear), and their defaults.
-->

This page details the serving flags (`--serve`, `--theme`, `--port`,
`--serve-workers`, `--watch`/`--no-watch`, `--tz`), the [subcommands](../glossary/ste100/tooling-terms.md#technical-name-subcommand) with flags of their own
(`completion`, `man`), the CI threshold gates (`--require-*`), result caching,
`--verbose`, and `--help`. The flag summary table and worked examples are on
the [CLI reference](cli-reference.md); the assessment flags and subcommands
are on [CLI flag details: assessment flags and
subcommands](cli-reference-flags.md); the emitted reports, the scan-scope
flags, and the differential modes are on [CLI flag details: emitted reports
and differential modes](cli-reference-emit.md).

### `--serve`

Shorthands: `-s` and the bare word `serve`.

A **switch**: when given, adacovex scans and assesses the target, then starts the built-in HTTP/1.1 web dashboard on `--port` (default `8080`) and blocks until interrupted. Passing `--serve` is the only way to start the server; omitting it (the default, `off`) renders and exits without serving. There is no `--no-serve`, because the flag already controls it. It serves an HTML dashboard at `/`, a JSON API at `/api/metrics`, the SVG badges at `/badge/*.svg`, and the bundled offline manual at `/docs`.

The dashboard is standard-aware (it defaults to all standards) and supports light, dark, and system themes.

Full detail, the JSON schema, the theme-resolution order, and embedding tips are in [Web dashboard and JSON API](../how-to/dashboard.md). Related flags: `--port`, `--serve-workers`, `--theme`.

### `--theme=NAME`

Dashboard colour theme for `--serve`: `system` (default, follows `prefers-color-scheme`), `light`, or `dark` (case-insensitive). It sets the initial dropdown selection in the served page. The header dropdown can switch live afterwards, and **Save settings** persists the choice in `localStorage` (no [cookies](../glossary/ste100/web-terms.md#technical-name-cookie)). Only relevant with `--serve`.

See [dashboard themes](dashboard-api.md#themes).

### `--port=N`

Shorthand: `-p N` (or `-pN`). HTTP server port when `--serve` is used. Must be
a valid `Positive` integer. Only relevant with `--serve`.

### `--serve-workers=N`

Alias: `--workers=N`.

HTTP server task-pool worker count when `--serve` is used. The default scales
with the host's logical CPU count and stays within `2`..`8`, so a small
machine is not over-subscribed and a large one does not spawn an excessive
pool. Raise it to handle more concurrent dashboard requests, or lower it to
use less memory. It must be a valid `Positive` integer and only works with
`--serve`.

### `--watch` / `--no-watch`

Watch mode for `--serve`, **on by default**. The server rescans the target
every two seconds through the [result cache](../glossary/ste100/tooling-terms.md#technical-name-result-cache) and publishes fresh document and
package metrics. The dashboard polls `GET /api/watch` and reloads when the
generation changes, so an edit shows on the next refresh.

`--no-watch` turns the polling off and serves the metrics of the starting run.
Either form is rejected without `--serve`, like `--serve-workers`.

Watch refreshes document and package metrics only. Proof, test, and compliance
results keep the values the server started with, because those artefacts
change only on a real `adacovex prove` or test run. The `prove` subcommand
never watches.

See [Web dashboard](../how-to/dashboard.md).

### `--tz=ZONE` / `--timezone=ZONE`

Display [timezone](../glossary/ste100/concepts.md#technical-name-timezone) for the status report. adacovex stores timestamps as
`UTC+00:00` by default. Without the flag, or with `--tz=UTC` / `--tz=GMT+0`,
the report shows `UTC+00:00`. Use `--tz=local` to opt into the operating
system's wall-clock timezone for this invocation. Other accepted forms are a
well-known [IANA](../glossary/ste100/concepts.md#technical-name-iana) name (for example `Asia/Singapore`) or a fixed [UTC](../glossary/ste100/concepts.md#technical-name-utc)/[GMT](../glossary/ste100/concepts.md#technical-name-gmt) offset
(`UTC+8`, `GMT+8`, `UTC+08`, `GMT+08`, `UTC+08:30`).

A named zone resolves from a built-in table of common IANA names. A zone
that may observe daylight saving time, or one the table lacks, is probed
against the platform tzdata (`zdump` + `date +%z`) for the DST-correct
current offset, with the table as the fallback when the probe is
unavailable. Values are matched case-insensitively, and a bad value fails
loudly.

All timezone behaviour (default `UTC+0`, the `--tz=local` opt-in, named
zones, and fixed offsets) is described in this section.

### Excluding files and directories

Three mechanisms exclude source, and each has a different scope. A header
marker (`no-covex-*`) opts one file out of one gate, or out of all gates with
`no-covex-analysis`; the per-file markers are on [CLI flag details: assessment
flags and subcommands](cli-reference-flags.md#per-file-opt-out-markers). A file
named `.covex-ignore` in a directory excludes that directory and every
directory below it from the source scan (docstrings, [HLR tags](../glossary/ste100/identifiers.md#technical-name-hlr-tag), and the [DAL](../glossary/ste100/proof-terms.md#technical-name-design-assurance-level-dal)
assessment) and from the complexity walk; an empty file is enough.

The forms stay separate: a marker file cannot opt one gate out, and a header
marker cannot exclude a directory. Neither form stops `gnatprove`, which
analyses the project, so a unit leaves the proof through
`no-covex-spark-proof` or a proof patch. `--skip-dir` (relaxed mode) and
`--skip-path` and `--excludes` (complexity) stay the command-line forms, with
their narrower scopes.

```ada
--  no-covex-analysis
```

```markdown
<!-- no-covex-analysis -->
```

### `--version`

Print the bundled version (`adacovex vX.Y.Z`) and exit, without scanning or assessing. The version source depends on the **installation method** (`ADACOVEX_VERSION` for release builds, `alire-dev.toml` for source checkouts, `alire.toml` for dependency-managed installs).

The same constant drives the [man page](../glossary/ste100/tooling-terms.md#technical-name-man-page), the [SBOM](../glossary/ste100/tooling-terms.md#technical-name-software-bill-of-materials-sbom) tool version, and the result-cache namespace. As a result, they cannot drift. Full detail: [Installation -- version source](../how-to/installation.md#version-source-per-installation-method).

### `completion`

`adacovex completion [SHELL]` (also `adacovex --completion[=SHELL]`) prints
a static shell-completion script to stdout and exits. `SHELL` is one of
`bash`, `fish`, `zsh`, `pwsh`, when omitted it is auto-detected from
`$SHELL`, falling back to bash for unknown or empty shells. Typical setup:

```bash
eval "$(adacovex completion)"        # bash (default)
source <(adacovex completion zsh)    # zsh
adacovex completion fish | source    # fish
adacovex completion pwsh | Invoke-Expression   # PowerShell
```

The scripts complete the subcommands and every long flag from the binary's
own flag table, so the completion set cannot drift from the CLI. The flag
list embeds at generation time. Re-run `adacovex completion` after upgrading
adacovex (a shell prompt hook that regenerates on version change works well).

### `man`

The `man` subcommand installs the adacovex man page into the **local man
database** (no root required) and refreshes the index with `mandb` (man-db) or
`makewhatis` (mandoc). The default root is the first home-owned `$MANPATH`
entry, otherwise the platform data root. The command warns when the reader
does not search that root. `adacovex man --check` exits 0 when the installed
page matches the binary. It exits 1 otherwise (a shell prompt hook can
auto-update as a result). `--dir=PATH` overrides the install root.

Full
detail, the platform matrix, [exit codes](../glossary/ste100/tooling-terms.md#technical-name-exit-code), and the prompt-hook recipe are in
[Installation -- keeping the man page in sync](../how-to/installation.md#keeping-the-man-page-in-sync)
and [Platforms -- local man page](platforms.md#local-man-page).

### `tldr`

`adacovex tldr` installs the bundled [tldr page](../glossary/ste100/tooling-terms.md#technical-name-tldr-page) into the local tldr client, so
`tldr adacovex` works offline. The page is `docs/tldr/adacovex.md`, embedded
in the binary at build time. The command detects the client first.

[tealdeer](../glossary/ste100/identifiers.md#technical-name-tealdeer) receives the page in its flat custom pages directory
(`adacovex.page.md`), which sits outside the cache, so `tldr --update` cannot
remove it. A client that follows the [tldr](../glossary/ste100/identifiers.md#technical-name-tldr) CLIENT-SPECIFICATION receives the
page in its cache pages tree: the common page, plus the platform page when
the system is known.

`tldr --check` exits 0 when the installed page matches the bundled one. It
exits 1 when the page is missing or stale, so a shell prompt hook can refresh
it after `tldr --update`. `--force` always rewrites the page. With no
supported client, the command prints the page to stdout, so it is never
useless. The page directory follows each platform's conventions; the client
and platform matrix is in
[Platforms -- local tldr page](platforms.md#local-tldr-page).

### CI threshold gates (`--require-*`)

The four `--require-*` flags add explicit minimum-bar checks on top of the DAL
criteria. They are off by default. When set, the assessment fails loudly
(exit code `1`, with an explicit `CI GATE:` reason printed to the report) if the
target does not meet the required level:

```bash
adacovex --target=. --spark=Gold --docstrs=100 --require-tests=2711 -r 100
```

- `require-spark` (alias `--spark`) compares the honest assessed [SPARK level](../glossary/ste100/proof-terms.md#technical-name-spark-level)
  (Stone..Platinum).
- `require-docstrings` (alias `--docstrs`) and `require-proof` (shorthand
  `-r`) take a percentage (0-100).
- `require-tests` (alias `--tests`) takes a count of passing tests.

CI that pins a [gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove) version (manifest or global `adacovex.toml` pin)
must set these to the values that version actually achieves. A stricter
prover can legitimately leave more [VCs](../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc) unproved. As a result, gate on the
results of the prover you pin. The global pin is documented on
[Global configuration and state](configuration.md); the other environment
variables on [Configuration state and environment](configuration-state.md).

### Result caching (`--cache` / `--no-cache` / `--cache-dir` / `--cache-max` / `--cache-expiry` / `--cache-clear`)

Shorthands: `-c` and the bare word `cache`. adacovex persists parsed
analysis results on disk, so unchanged inputs are not re-scanned, re-parsed, or re-proved. Every entry is keyed by a namespace prefix plus the SHA-256 of the artifact(s) it was derived from. An unchanged manifest/lockfile/[.gpr](../glossary/ste100/identifiers.md#technical-name-gnat-project-file-gpr) set serves the cached dependency graph, and unchanged `compliance/HLR.md` and `compliance/LLR.md` files serve the cached requirement parses.

`--no-cache` bypasses the cache entirely. `--cache-dir` relocates it. `--cache-max` (default `4096`) caps entries before oldest-first eviction.

Every entry carries a fixed 24-byte header: a format tag and the entry's own write time in OS seconds. `Load` strips the header, so a caller still sees exactly the bytes it stored. The header time, not the file mtime, decides the entry's age, because a CI cache restore or a file copy rewrites mtime.

`--cache-expiry=DAYS` sets the entry lifetime (default `7`). A load older than the lifetime is a miss, and that entry is removed. Zero means entries never expire. The key `[cache] expiry-days` sets the same value, and an explicit flag wins.

`--cache-clear` removes every entry under the resolved cache root, prints the path and the entry count, and exits 0. It refuses a file-system root, the user's home directory, and an empty path, so a bad `--cache-dir` can never empty an unrelated tree.

Every run reads the cache through one resolved project identity. A relative `--target`, an absolute `--target`, and a run started in the project directory share the same entries, from `prove`, `sbom`, and a plain assessment alike, so long as the resolved project path is the same. The proof cache also records one entry per unit under the `proveunit:` namespace; a one-unit edit keeps the other unit entries and reports the split (`N/M unit(s) hit`). The whole-run proof entry is still the gate that restores the proof artefacts.

The [ANSI](../glossary/ste100/identifiers.md#technical-name-ansi) report shows a `result cache: X hit(s), Y miss(es), Z evicted` line per run. Full design (schema namespace, [per-unit proof entries](../glossary/ste100/tooling-terms.md#technical-name-per-unit-proof-entry), eviction, overflow safety, `--target` normalization) is in [Architecture -- Result caching](../explanation/architecture.md#result-caching).

### `--verbose`

Print pipeline step diagnostics to stderr, grouped under their phase, and one progress line per phase.

### `--help` and contextual `help`

`--help` prints all options, defaults, and examples to stdout, then exits. No
scanning or assessment is performed.

**Contextual help**: the `help` keyword prints flag/subcommand-specific text
instead of the full usage. The topic can be given in either order, with or
without the leading `--`:

```
adacovex help serve        # or: help --serve, --serve help
adacovex help standard     # standard / dal / asil / class
adacovex help sbom         # subcommands: sbom, prove, status, man
adacovex help theme        # every flag has a topic (port, target, ...)
adacovex help              # no topic: full usage
```

Contextual help uses the same frame as `--help`: the version line, a `Usage:`
fence that names the topic's subcommand or flag form, an `Options:` heading,
the topic body, and a pointer to the full option list. `adacovex prove help`
and `adacovex prove --help` both select the prove topic, and `adacovex --serve
help` equals `adacovex help serve`. `--help` and `help` with no topic stay
byte-identical, and `-h` works wherever `--help` does.

The base `--help` is a summary: one phrase per flag, grouped by task (`Assess`,
`Report`, `Prove`, `Cache and scope`, `CI gates`, `Differential and SBOM`,
`More detail`) in about fifty lines, ending with `adacovex help TOPIC` and
`adacovex man`. The man page prints those groups from the same table.

Every topic closes the same way. An `Examples:` block gives one runnable
command, a `See also:` line names the related topics and the page that
explains them, and an `Exit codes:` block appears only where a code other
than 0 for success and 1 for failure exists (`man --check`, `tldr --check`,
`init`, `prove`, `spark-coverage`, and the `--require-*` gates). The frame
names no developer-only command, so it pipes cleanly into a file or a pager.

The topic is case-insensitive and an `=value` suffix is ignored
(`help --standard=all` == `help standard`). Unknown topics print the full
usage with an "Unknown topic" notice. Contextual help exits `0` and never
scans or assesses.
