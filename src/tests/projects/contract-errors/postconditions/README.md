# Postconditions and assertions

Checks on a postcondition, an assertion in a body, and a misspelled attribute inside one.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `assertion` | `assertion` | the run fails with a diagnostics block | `postconditions/assertion/` |
| `postcondition` | `postcondition` | the run fails with a diagnostics block | `postconditions/postcondition/` |
| `typo_attribute` | `` | the run fails with the compile error and no block | `postconditions/typo_attribute/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
