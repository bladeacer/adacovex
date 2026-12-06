# Loops

Checks that a loop carries: the invariant a postcondition needs, the invariant the first iteration must hold, and the variant that proves termination.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `invariant` | `postcondition` | the run fails with a diagnostics block | `loops/invariant/` |
| `invariant_entry` | `loop invariant` | the run fails with a diagnostics block | `loops/invariant_entry/` |
| `termination` | `loop variant` | the run fails with a diagnostics block | `loops/termination/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
