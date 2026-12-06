# Floating point

Checks on floating-point arithmetic.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `floating_point` | `float overflow check` | the run fails with a diagnostics block | `floating_point/floating_point/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
