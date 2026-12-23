# Native test counts

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Native suite is the evidence behind the test badge and the --require-tests gate.
- ¬ Counts come from docs/test_result.md, which just test writes.
- ¬ Table is generated between perf-report markers; keep the prose short and do not hand-edit numbers.
-->

The native suite is the evidence behind the test badge and the `--require-tests` gate. The counts below come from `test_result.md`, which `just test` writes.

<!-- perf-report:begin -->
Measured on adacovex `1.82.0` on 2026-12-23.

| Reading | Count |
|---------|-------|
| native tests passed | 2711 |
| native tests failed | 0 |
<!-- perf-report:end -->

A category's own count is on the [test result record](../test_result.md), and the count-sync rule is on [The `just check` pipeline](../explanation/perf/check-pipeline.md).
