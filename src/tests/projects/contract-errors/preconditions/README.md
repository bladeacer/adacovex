# Preconditions

Checks on a precondition: a caller that cannot establish it, and a misspelled name inside one.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `precondition` | `precondition` | the run fails with a diagnostics block | `preconditions/precondition/` |
| `typo_identifier` | `` | the run fails with the compile error and no block | `preconditions/typo_identifier/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
