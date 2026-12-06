# Arithmetic and ranges

Checks that follow the arithmetic in a body: an overflow, a divisor that can be zero, and a value outside its range.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `division` | `divide by zero` | the run fails with a diagnostics block | `arithmetic/division/` |
| `overflow` | `overflow check` | the run fails with a diagnostics block | `arithmetic/overflow/` |
| `range` | `range check` | the run fails with a diagnostics block | `arithmetic/range/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
