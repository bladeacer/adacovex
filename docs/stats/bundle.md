# Docs bundle size and cost

The offline manual is one generated Ada spec that carries every page, stylesheet, script, and badge. Its size is the bytes the binary must hold. The cost is `tools/gen-docs.py` in two shapes: a tree with no Sphinx build directory (the committed spec's fingerprint already records the sources) and a full rebuild.

<!-- perf-report:begin -->
Measured on adacovex `1.79.0` on 2026-12-05.

| Reading | Value |
|---------|-------|
| spec size | 2.7 MiB (2876084 bytes) |
| bundled assets | 305 |
| source fingerprint | `bca25a7ba9014403ecad29b70546ea8d53e8f2d1e64738f23045499953f31083` |
| docs cold tree | 75.8 ms |
| docs fresh | 13.6 s |
<!-- perf-report:end -->

The rebuild decision tree and the encoder rules are on [The bundled offline manual](../usage/dashboard-docs.md). The build-phase timings that run beside it are on [Timings](timings.md).
