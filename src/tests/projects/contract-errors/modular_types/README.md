# Modular types

Checks on a modular type and its wraparound arithmetic.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `modular` | `range check` | the run fails with a diagnostics block | `modular_types/modular/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
