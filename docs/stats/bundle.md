# Docs bundle size and cost

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Offline manual is one generated Ada spec carrying every page, stylesheet, script, and badge.
- ¬ Size is the bytes the binary must hold and carry; compares the two build shapes.
- ¬ Table is generated between perf-report markers; link the method to benchmarking and docs generation.
-->

The offline manual is one generated Ada spec that carries every page, stylesheet, script, and badge. Its size is the bytes the binary must hold. The cost is `tools/gen-docs.py` in two shapes: a tree with no Sphinx build directory (the committed spec's fingerprint already records the sources) and a full rebuild.

<!-- perf-report:begin -->
Measured on adacovex `1.82.0` on 2026-12-23.

| Reading | Value |
|---------|-------|
| spec size | 2.8 MiB (2959341 bytes) |
| bundled assets | 310 |
| source fingerprint | `db590ca538f71934d316ac9e4dc30967c503cd49d6f15581869c23713e33dcf6` |
| docs cold tree | 171.8 ms |
| docs fresh | 26.9 s |
<!-- perf-report:end -->

The rebuild decision tree and the encoder rules are on [The bundled offline manual](../reference/dashboard-docs.md). The build-phase timings that run beside it are on [Timings](timings.md).
