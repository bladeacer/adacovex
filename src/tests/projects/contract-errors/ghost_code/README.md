# Ghost code

Checks on a ghost lemma and the proof it carries.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `ghost_lemma` | `postcondition` | the run fails with a diagnostics block | `ghost_code/ghost_lemma/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
