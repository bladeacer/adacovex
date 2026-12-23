# Pipeline, prove, build, and docs timings

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Timing values are means with standard deviation; just perf-report uses hyperfine when present.
- ¬ Reading a row: pipeline cold pays scan, SBOM walk, and renderers with an empty cache; prove warm serves the stored proof.
- ¬ Table is generated between perf-report markers with version and host profile beside it.
-->

A timing is a mean of the stated number of runs, with the standard deviation beside it. `just perf-report` uses hyperfine when it is installed and a wall-clock loop otherwise, and the tool that measured each row is stated under the table. The cold shapes wipe only a temporary cache, so the tree's own cache and gnatprove session stay intact. The build profile in the host profile decides the absolute values: a development build carries runtime checks and an optimised release build is faster.

<!-- perf-report:begin -->
Measured on adacovex `1.82.0` on 2026-12-23.

| Scenario | Mean | Std. dev. | Runs | Command |
|----------|------|-----------|------|---------|
| pipeline cold | 839.9 ms | 27.1 ms | 5 | `./bin/adacovex --cache-dir=/tmp/adacovex-perf-report-h7h46neu` |
| pipeline warm | 790.6 ms | 51.3 ms | 10 | `./bin/adacovex --cache-dir=/tmp/adacovex-perf-report-h7h46neu` |
| prove warm | 1.45 s | 39.8 ms | 5 | `./bin/adacovex prove --cache-dir=/tmp/adacovex-perf-report-prove-_yu5pu90` |
| build warm | 1.26 s | 57.5 ms | 3 | `/usr/bin/python3 tools/build.py --release` |
| docs cold tree | 171.8 ms | 43.2 ms | 2 | `/usr/bin/python3 tools/gen-docs.py` |
| docs fresh | 26.9 s | 393.2 ms | 2 | `/usr/bin/python3 tools/gen-docs.py --fresh` |

Measured with: hyperfine.
<!-- perf-report:end -->

## Reading a row

Pipeline cold pays the scan, the SBOM walk, and the renderers with an empty result cache. Prove warm serves the stored proof after one content hash, so it measures startup and the hash, not the solver. A long prove cold run is the solver at work, and the proof timing page explains the phases behind it.

The `docs fresh` row is a clean Sphinx build plus the full re-encode. The `docs cold tree` row is the same command on a fresh clone: the committed spec already records the sources, so Sphinx does not run.

The per-phase proof table is on [Prove timing and the optimisation review](../explanation/perf/prove-timing.md).
