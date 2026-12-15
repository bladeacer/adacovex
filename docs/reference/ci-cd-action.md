# The composite action

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Details ./action.yml: installs Alire and GNAT, resolves gnatprove at run time, and obtains the version-matched binary or builds from source.
- ¬ Optionally runs prove and run-tests, always runs the assessment, generates a proof-aware SBOM by default, and publishes summaries, outputs, and badge artifacts.
- ¬ run-tests builds the target's native suite first; build: true builds adacovex in a scratch checkout and leaves the target untouched.
- ¬ Version and ref resolution: exact tag, latest, vMAJOR, and vMAJOR.MINOR, always version-sorted.
- ¬ Inputs table and defaults (target, compliance flags, gates, cache, scan scope, prove options); outputs, step summary, and result caching.
-->

This page details the composite action at `./action.yml`: what it does, its
inputs and outputs, and its result caching. The quick start, the GitLab
mapping, other CI systems, and the parity gate are on the [CI/CD home
page](../how-to/ci-cd.md). The workflow files, Markdown summaries, release bundling,
and floating tags are on [CI/CD workflows, summaries, and release
bundling](ci-cd-workflows.md).

## Composite action (`./action.yml`)

The composite action installs [Alire](../glossary/ste100/identifiers.md#technical-name-alire) via
[`alire-project/setup-alire`](https://github.com/alire-project/setup-alire).
[GNAT](../glossary/ste100/identifiers.md#technical-name-gnat) comes from `gnat-version` plus `gprbuild`. `gnatprove` is NOT an
`alr toolchain` component. The `prove` [subcommand](../glossary/ste100/tooling-terms.md#technical-name-subcommand) resolves it through the
target project's manifest, `$PATH`, cached [toolkit](../glossary/ste100/tooling-terms.md#technical-name-toolkit), or download.

The action obtains the version-matched adacovex binary. It downloads the
release bundle by default. You can set `build: true` to build from source.

Optionally, the action runs [GNATprove](../glossary/ste100/identifiers.md#technical-name-gnatprove) (`prove`) and the native tests
(`run-tests`). Then it runs the assessment. It generates a proof-aware [SBOM](../glossary/ste100/tooling-terms.md#technical-name-software-bill-of-materials-sbom)
(`generate-sbom`, default `true`). It publishes a Markdown step summary,
machine-readable outputs, and SVG badge artifacts.

`run-tests` **builds the target's native test suite first**. In a consumer
workspace, the `build: true` step builds adacovex in a scratch checkout. It
leaves the target untouched.

The action runs `alr build` in the target root before executing
`test-command`. The target root is a subdirectory when `target` points at one.
In the self-assessment case, the build is an incremental no-op.

This design keeps `test-command: ./test_crdt`-style usage working in consumer
repositories such as Ada_CRDT's release workflow.

The action is version-matched to the adacovex binary. The release workflow
bundles `adacovex-vX.Y.Z.tar.gz` for every `vX.Y.Z` tag, and the action
downloads the binary for the tag it is referenced by. A floating ref pulls the
highest published release that matches it: `@latest` is the highest version of
all, `@v1` the highest `1.x.y`, and `@v1.4` the highest `1.4.y`.

You can pin to an exact release for reproducibility:

```yaml
steps:
  - uses: actions/checkout@v7
  - uses: bladeacer/adacovex@v1
    with:
      target: .
      standard: all   # badges/reports for DO-178C + ISO 26262 + IEC 62304
```

### Inputs

| Input | Default | Description |
|-------|---------|-------------|
| `target` | `.` | Target project root (relative to workspace root) |
| `dal` | `C` | DO-178C DAL level to assess (A-E); also the shared rigour tier |
| `standard` | `''` | Compliance standard: `do178c`, `iso26262`, `iec62304`, or `all` (badges/reports for every standard) |
| `asil` | `''` | ISO 26262 ASIL level (A-D, QM); sets the standard and tier |
| `class` | `''` | IEC 62304 safety class (A-C); sets the standard and tier |
| `gnat-version` | `16.1.0` | GNAT toolchain version to select via `alr` |
| `version` | `''` | adacovex version; defaults to the tag the action is referenced by |
| `build` | `false` | Build adacovex from source instead of downloading the version-matched binary |
| `prove` | `false` | Run GNATprove before assessing, for repos that don't commit `gnatprove.out` |
| `require-spark` | `''` | Minimum SPARK level (Stone..Platinum); CI threshold gate |
| `require-docstrings` | `''` | Minimum docstring coverage % (0-100); CI threshold gate |
| `require-tests` | `''` | Minimum passing test count; CI threshold gate |
| `require-proof` | `''` | Minimum proved-VC coverage % (0-100); CI threshold gate |
| `require-coverage` | `''` | Minimum verified % for the `spark-coverage` gate; CI threshold gate |
| `gate-metric` | `statements` | Metric the `require-coverage` gate applies to (statements/subprograms/vcs) |
| `run-tests` | `false` | Build the target's native test suite and run it (requires `build: true`; the action runs `alr build` in the target root first) |
| `test-command` | `./bin/test_runner` | Command (relative to workspace root) that runs the target's test suite |
| `release-build` | `false` | Pass `--release` to `alr build` |
| `assess` | `true` | Run the assessment and publish outputs/badges (`false` for build/test-only jobs) |
| `compare-base` | `''` | Git ref to run `--compare-base` against (fails on regression) |
| `coverage-delta` | `''` | Git ref to run `--coverage-delta` against (fails if coverage dropped) |
| `emit-markdown` | `''` | Write `VERIFICATION.md` + `TRACE.md` into this directory |
| `emit-metrics` | `''` | Write a JSON export of assessment metrics + the dependency graph to this file |
| `generate-sbom` | `true` | Generate a proof-aware SBOM after the assessment and upload it |
| `sbom-format` | `cyclonedx-json` | SBOM format: `cyclonedx-json`, `spdx-json`, or `md` |
| `cache` | `true` | Cache Alire toolchain/deps with `actions/cache` |
| `result-cache` | `true` | Persist adacovex's on-disk result cache across runs; keyed by a content-addressed hash of the target tree's proof-relevant sources (shared across PR and main for the same commit). For a plain directory with no git history the key falls back to a per-run nonce, and the step normalises that value so the job no longer aborts before the cache restore. |
| `manifest` | `''` | Override the target project manifest path |
| `no-svg` | `false` | Suppress SVG badge generation |
| `no-progress` | `false` | Print one progress line per phase instead of redrawing a bar in place |
| `no-gitignore` | `false` | Scan directories the target root `.gitignore` lists |
| `relaxed` | `false` | Disable strict mode (skip dirs, no patches) |
| `skip-dir` | `''` | Directory name to skip in relaxed mode (repeatable, comma-separated) |
| `verbose` | `false` | Verbose diagnostics on stderr |
| `no-cache` | `false` | Disable adacovex on-disk result caching |
| `cache-dir` | `''` | Override adacovex result cache directory |
| `cache-max` | `''` | Max adacovex result-cache entries before eviction |
| `cache-expiry` | `''` | Result-cache entry lifetime in days (`0` = never expire) |
| `prove-jobs` | `''` | GNATprove parallelism for the `prove` subcommand |
| `prove-level` | `''` | GNATprove proof effort 0-4. Empty leaves the binary's default of `4`, the deepest effort |
| `prove-timeout` | `''` | GNATprove per-check prover timeout in seconds |
| `prove-steps` | `''` | GNATprove max proof steps |
| `prove-memlimit` | `''` | GNATprove prover memory limit in MB |
| `gnatprove-version` | `''` | How the `prove` subcommand chooses the prover version: `auto` (the default), `latest-major`, `latest-minor`, `latest-patch`, or a pinned version. Empty leaves the automatic order |
| `prove-force` | `false` | Force full GNATprove reanalysis (`-f`) |
| `prove-no-loop-unrolling` | `false` | Disable GNATprove automatic loop unrolling |
| `prove-no-inlining` | `false` | Disable GNATprove contextual-analysis inlining |
| `prove-counterexamples` | `on` | Ask the prover for a breaking input on every failed check. Set `off` to skip the search, so a failed check reports the verdict alone |
| `prove-args` | `''` | Extra raw GNATprove flags passed through verbatim to the `prove` subcommand (`--args=...`, for example `--prover=cvc5 --timeout=5`); the value is space-split into gnatprove arguments |
| `prove-quiet` | `false` | Suppress GNATprove benign info messages (the default set) from prove output. Quiet is already the default for local runs; this is the explicit prove-mode form. `--verbose` wins |
| `prove-suppress-warnings` | `''` | Comma-separated GNATprove info tags to suppress from prove output (for example `unrolling-inlining,xyz`); a tag `S` suppresses blocks tagged `[info-S]` (or `[S]`). `--verbose` wins |
| `coverage` | `false` | Force the proof-coverage summary after `prove`, overriding a config file that sets `[prove] coverage = false`; the summary is on by default |
| `no-coverage` | `false` | Hide the proof-coverage summary after `prove` (the summary is on by default) |
| `diagnostics` | `''` | Shape of the prove finding detail: `text` (default), `json`, `md`, or `jsonl` (`--diagnostics`); `json` prints one object, `md` a table, and `jsonl` one object per finding line, all with the same fields |
| `fail-on` | `''` | CI policy gate over comma-separated dimensions `spark=LVL`, `docstrings=PCT`, `proof=PCT`, `tests=N`, `coverage=PCT`; a bare dimension reuses its `require-*` threshold (`--fail-on`) |

### Project configuration

The action always passes the target through `--target`, so the binary reads
`<target>/adacovex.toml` exactly as a local run does. A project file wins over
the global file, and an explicit action input (which becomes a flag) wins over
both.

A target that sets `[prove] coverage = false` hides the coverage line in the
action's prove step. A target that sets `[prove] level = 1` runs gnatprove at
that effort even when the workflow passes no `prove-level` input. The action's
prove log is teed to `$RUNNER_TEMP/adacovex-prove.out`, so a later step can
assert the effect.

```toml
# <target>/adacovex.toml
[prove]
coverage = false
level = 1
```

The composite action's `action-project-config` release job runs the real
action against a fixture that carries this file. It asserts `--level 1` in the
proof options and the absence of the `coverage:` line.

### Outputs

| Output | Description |
|--------|-------------|
| `dal-status` | `Achieved` or `Unmet` |
| `spark-level` | SPARK level detected (Stone..Platinum) |
| `test-count` | Number of passing tests |
| `coverage-pct` | Current docstring coverage (in `--coverage-delta` mode) |

### Result caching

The action restores `<cache>` before running adacovex. It saves the
cache when the job finishes (`result-cache`, default `true`).

Every entry is keyed by its artifact's SHA-256 content hash. Restoring a cache
from an earlier run or commit is always safe. Only files that are byte-for-byte
unchanged are served from it. The remaining files are rescanned and re-parsed
automatically.

#### Result-cache key

The [result-cache](../glossary/ste100/tooling-terms.md#technical-name-result-cache) key is content-addressed on the target tree's
proof-relevant sources: a SHA-256 hash of every tracked `*.ads`, `*.adb`,
and `*.gpr` under the target, excluding the two generated bundle specs
(`adacovex-docs_template.ads`, `adacovex-dashboard_template.ads`) which are
data-only string constants with no proof surface. This is the same exclusion
the gnatprove session store uses and the same rule the prove result cache's
input hash uses (`Is_Proof_Input` in `adacovex-prove.adb`).

Because the key is content-addressed rather than per-run, a PR run and the
post-merge main run for the same tree state share one cache entry: the main
self-assessment hits the cache the PR run populated instead of re-proving
everything from scratch. The safety property is preserved by construction --
a content-addressed key is an exact match or absent, never a partial match
that could mask a regression.

#### Alire home cache (gnatprove install)

When `cache` is `true` and the action would install the Alire [toolchain](../glossary/ste100/tooling-terms.md#technical-name-toolchain)
(`build: true` or `prove: true`), the action also caches the Alire home
directory (`~/.alire` / `$ALIRE_HOME`) with `actions/cache`. This covers
the gnatprove binary that the `prove` subcommand fetches at run time --
gnatprove is not an `alr toolchain` component, so `setup-alire`'s own
cache (compiler + gprbuild) does not reliably cache it.

The cache key is `gnat-version` plus a hash of the target's dev-manifest
`[[depends-on]]` section (the `gnatprove`, `gnatdoc_bin`, and
`gnatformat_bin` pins from `alire-dev.toml`, falling back to `alire.toml`
when no dev manifest is present). A restored cache is either an exact match
for the same toolchain pins or absent -- it cannot mask a regression from a
different gnatprove version. Because the step lives in the composite action,
every action consumer gets it automatically; the existing `cache` input
controls it.

The Alire crate index and downloaded crates that `setup-alire`'s `cache: true`
already covers are also persisted by this step, making the toolkit
installation predictable across CI runs on the same toolchain.

## See also

- [CI/CD](../how-to/ci-cd.md) -- the CI/CD home page.
- [CI/CD workflows, summaries, and release bundling](ci-cd-workflows.md) --
  the workflow files, Markdown summaries, and release bundling.
