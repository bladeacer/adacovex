# Binary size

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Released binary carries the offline manual as generated Ada string constants.
- ¬ Records raw and stripped size; size is a product decision as much as a build result.
- ¬ Table is generated between perf-report markers; keep prose about causes and links, not hand-adjusted figures.
-->

The released binary carries the offline manual as generated Ada string constants, so its size is a product decision as much as a build result. The size below is the development profile the task built, and a release build is smaller.

<!-- perf-report:begin -->
Measured on adacovex `1.82.0` on 2026-12-23.

| Shape | Size |
|-------|------|
| `bin/adacovex` | 17.3 MiB (18173624 bytes) |
| after `strip` | 7.2 MiB (7552920 bytes) |
| stripped saving | 58.4% |
<!-- perf-report:end -->

The strip figure is a copy in the temporary directory; `bin/adacovex` itself is never modified. The bundled manual's share of the binary is on [Docs bundle size and cost](bundle.md).
