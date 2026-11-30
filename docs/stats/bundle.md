# Docs bundle size and cost

The offline manual is one generated Ada spec that carries every page, stylesheet, script, and badge. Its size is the bytes the binary must hold. The cost is `tools/gen-docs.py` in two shapes: a tree with no Sphinx build directory (the committed spec's fingerprint already records the sources) and a full rebuild.

<!-- perf-report:begin -->
Measured on adacovex `1.77.0` on 2026-11-30.

| Reading | Value |
|---------|-------|
| spec size | 2.7 MiB (2808821 bytes) |
| bundled assets | 299 |
| source fingerprint | `7bb95aa2725cd350c3d9ea750bb6f00f646e5a5d277e95604c84f85253a7461b` |
| docs cold tree | 75.6 ms |
| docs fresh | 13.1 s |
<!-- perf-report:end -->

The rebuild decision tree and the encoder rules are on [The bundled offline manual](../usage/dashboard-docs.md). The build-phase timings that run beside it are on [Timings](timings.md).
