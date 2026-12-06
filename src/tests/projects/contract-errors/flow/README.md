# Flow analysis

Contracts the flow analysis checks, where an object is read before it is written.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `flow` | `initialization` | the run fails with a diagnostics block | `flow/flow/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
