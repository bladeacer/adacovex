# Performance and benchmarks

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Zero-dependency CLI with the assessment pipeline as its hot path.
- ¬ Shapes that matter: cache hits and misses, cold first run, and the 7-day default cache TTL.
- ¬ Reading a number requires host, load, and warm/cold context; a fresh clone is expected to be slow.
- ¬ Where the method lives: benchmarking guide, measured figures, prove timing, and optimisation history.
-->

adacovex is a zero-dependency CLI, and its hot path is the assessment pipeline.
The numbers below are the result a user cares about: how long a run takes and
which cache shape produces it. The method, the benchmark tools, and the
per-phase proof timings live in the contributor guide, so this page reports
results and links to the evidence.

## The shapes that matter

| Shape | Command | What makes it fast or slow |
|-------|---------|----------------------------|
| Pipeline cold | `adacovex --cache-dir=<fresh>` | Scans and renders everything; the current mean is on [timings](../stats/timings.md) |
| Pipeline warm | `adacovex --cache-dir=<populated>` | Serves scan and graph results from the cache |
| Prove warm | `adacovex prove` on an unchanged tree | One content hash, then the stored proof |
| Prove cold | `adacovex prove --no-cache` with `obj/gnatprove/` wiped | The solver dominates; the trend across releases is on [prove timing](../explanation/perf/prove-timing.md) |
| Build no-op | a second build of a built tree | The generators rewrite only changed specs; the mean is on [timings](../stats/timings.md) |

An entry older than its TTL (7 days by default) is a miss, so a cache
restored long after a project changed cannot serve a stale record. The age
comes from the entry header, not the file mtime, which a CI restore rewrites.

The [result cache](../glossary/ste100/tooling-terms.md#technical-name-result-cache) is content-addressed per file, so an edit costs only the file
it touches. The proof cache also records one entry per unit and reports
`N/M unit(s) hit`; a one-unit edit keeps the other unit entries. [gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove)
still receives one invocation for a partial edit, because the project proof is
assembled from one run, and its session store
(`<target>/obj/gnatprove/`) absorbs the solver cost on a warm tree.
`--no-cache` bypasses the adacovex side; wiping the session store as well gives
the true cold shape.

## Reading a number

A slow first run on a fresh clone is expected: there is no result cache, no
gnatprove session, and no `gnatprove.out`. A slow run on a warm tree is not,
and the `--verbose` step banners show where the time went.

> **For contributors:** the full verification run prints a per-gate timing
table after its summary, so a slow gate names itself. The method behind every
figure is in the [contributor guide](../explanation/perf/index.md).

Watch mode does not change these figures. The server rescans through the same
result cache every two seconds, so an unchanged tree costs one content hash per
spec file.

## Where the method lives

The current figures, with the host profile and the command behind each one,
are on [Measured figures](../stats/index.md). The host profile names the
gnatprove version the project proves with, read from the `[[depends-on]]` pin
in `alire-dev.toml`, because adacovex resolves gnatprove through
[Alire](../glossary/ste100/identifiers.md#technical-name-alire). The benchmark categories and
how to reproduce them are on
[Benchmarking adacovex](../explanation/perf/index.md). The per-phase `just
prove` timing table and its representative-version rule are on [Prove timing
and the optimisation review](../explanation/perf/prove-timing.md).
