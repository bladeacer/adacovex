# Pipeline, prove, build, and docs timings

A timing is a mean of the stated number of runs, with the standard deviation beside it. `just perf-report` uses hyperfine when it is installed and a wall-clock loop otherwise, and the tool that measured each row is stated under the table. The cold shapes wipe only a temporary cache, so the tree's own cache and gnatprove session stay intact. The build profile in the host profile decides the absolute values: a development build carries runtime checks and an optimised release build is faster.

<!-- perf-report:begin -->
Measured on adacovex `1.77.0` on 2026-11-30.

| Scenario | Mean | Std. dev. | Runs | Command |
|----------|------|-----------|------|---------|
| pipeline cold | 413.3 ms | 12.8 ms | 5 | `./bin/adacovex --cache-dir=/tmp/adacovex-perf-report-c5dx69jb` |
| pipeline warm | 378.9 ms | 18.6 ms | 10 | `./bin/adacovex --cache-dir=/tmp/adacovex-perf-report-c5dx69jb` |
| prove warm | 667.8 ms | 6.9 ms | 5 | `./bin/adacovex prove --cache-dir=/tmp/adacovex-perf-report-prove-yvwz23po` |
| build warm | 633.4 ms | 55.6 ms | 3 | `/usr/bin/python3 tools/build.py --release` |
| docs cold tree | 75.6 ms | 3.2 ms | 2 | `/usr/bin/python3 tools/gen-docs.py` |
| docs fresh | 13.1 s | 434.2 ms | 2 | `/usr/bin/python3 tools/gen-docs.py --fresh` |

Measured with: hyperfine.
<!-- perf-report:end -->

## Reading a row

Pipeline cold pays the scan, the SBOM walk, and the renderers with an empty result cache. Prove warm serves the stored proof after one content hash, so it measures startup and the hash, not the solver. A long prove cold run is the solver at work, and the proof timing page explains the phases behind it.

The `docs fresh` row is a clean Sphinx build plus the full re-encode. The `docs cold tree` row is the same command on a fresh clone: the committed spec already records the sources, so Sphinx does not run.

The per-phase proof table is on [Prove timing and the optimisation review](../contributing/perf/prove-timing.md).
