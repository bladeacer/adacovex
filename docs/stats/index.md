# Measured figures

This section is the record of measured adacovex figures.
Measurements are runned on the developer's machine, and are purely for informational purposes.

For methodology, see [on benchmarking adacovex](../explanation/perf/benchmarks.md).

The initial run of `perf-report` will be slow, without the relevant cache(s).

> Note for contributors: `just perf-report` writes the performance report here. Please do not stage changes to this file when running this on your own machine. However, do let me know if performance is noticeably worse on your end. If such a case arises, do attach the output of running `perf-report` on your end.

## At a glance

<!-- perf-report:begin -->
Measured on adacovex `1.82.0` on 2026-12-23.

| Metric family | Current value | Detail |
|---------------|---------------|--------|
| Pipeline warm | 790.6 ms | [Timings](timings.md) |
| Pipeline cold | 839.9 ms | [Timings](timings.md) |
| Prove warm | 1.45 s | [Timings](timings.md) |
| Build warm (no-op) | 1.26 s | [Timings](timings.md) |
| Binary size | 11.2 MiB (11773200 bytes) | [Binary size](binary-size.md) |
| Bundled manual spec | 2.8 MiB (2959341 bytes) | [Docs bundle](bundle.md) |
| Cache hits (warm run) | 54 | [Cache](cache.md) |
| Native tests | 2711 passed | [Tests](tests.md) |

## Host profile

| Item | Value |
|------|-------|
| CPU | `12th Gen Intel(R) Core(TM) i7-1255U` |
| Cores | `12` |
| Kernel | `7.3.9-arch1-1` |
| Platform | `Linux x86_64` |
| Filesystem | `ext4` |
| Compiler | `unknown` |
| gnatprove | `unknown` |
| Build profile | `release (-O2 -gnatn; tools/build.py --release)` |
| hyperfine | `hyperfine 2.0.0` |
| strace | `strace -- version 7.3` |
| Load average (1 min) | `2.67` |
<!-- perf-report:end -->

## See Also

- [On Pipeline, prove, build, and docs timings](timings.md)
- [On Binary size](binary-size.md)
- [On Syscall profile](syscalls.md)
- [On Result-cache hit rate](cache.md)
- [On Docs bundle size and cost](bundle.md)
- [On Native test counts](tests.md)
