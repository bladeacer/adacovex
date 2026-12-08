# Docs bundle size and cost

The offline manual is one generated Ada spec that carries every page, stylesheet, script, and badge. Its size is the bytes the binary must hold. The cost is `tools/gen-docs.py` in two shapes: a tree with no Sphinx build directory (the committed spec's fingerprint already records the sources) and a full rebuild.

<!-- perf-report:begin -->
Measured on adacovex `1.80.0` on 2026-12-08.

| Reading | Value |
|---------|-------|
| spec size | 2.8 MiB (2927139 bytes) |
| bundled assets | 309 |
| source fingerprint | `5cace189afc8fe6a54e627f17b51831e173839f19d6fd51b36f35fe2a776fe8e` |
| docs cold tree | 172.9 ms |
| docs fresh | 26.2 s |
<!-- perf-report:end -->

The rebuild decision tree and the encoder rules are on [The bundled offline manual](../usage/dashboard-docs.md). The build-phase timings that run beside it are on [Timings](timings.md).
