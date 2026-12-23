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
| spec size | 2.8 MiB (2959262 bytes) |
| bundled assets | 310 |
| source fingerprint | `e9463c250bd6e4bc2e192e777fe3fad47e7eb202dd8a429acb8cc3f9b6a2e329` |
| docs cold tree | 165.3 ms |
| docs fresh | 26.4 s |
<!-- perf-report:end -->

The rebuild decision tree and the encoder rules are on [The bundled offline manual](../reference/dashboard-docs.md). The build-phase timings that run beside it are on [Timings](timings.md).
