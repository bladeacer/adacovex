# Docs bundle size and cost

The offline manual is one generated Ada spec that carries every page, stylesheet, script, and badge. Its size is the bytes the binary must hold. The cost is `tools/gen-docs.py` in two shapes: a tree with no Sphinx build directory (the committed spec's fingerprint already records the sources) and a full rebuild.

<!-- perf-report:begin -->
Measured on adacovex `1.78.0` on 2026-12-04.

| Reading | Value |
|---------|-------|
| spec size | 2.7 MiB (2855992 bytes) |
| bundled assets | 303 |
| source fingerprint | `661e6e725aabd83b2ea4cf25646be8cd6f052f5d83dc54185e4edab3a79443b5` |
| docs cold tree | 71.4 ms |
| docs fresh | 13.9 s |
<!-- perf-report:end -->

The rebuild decision tree and the encoder rules are on [The bundled offline manual](../usage/dashboard-docs.md). The build-phase timings that run beside it are on [Timings](timings.md).
