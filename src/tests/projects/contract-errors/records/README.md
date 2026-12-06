# Discriminants and predicates

Checks on a record discriminant and on a type predicate.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `discriminant` | `discriminant check` | the run fails with a diagnostics block | `records/discriminant/` |
| `predicate` | `predicate check` | the run fails with a diagnostics block | `records/predicate/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
