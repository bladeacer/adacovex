# Arrays and access types

Checks on an index, an access value, and two names that alias one object.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `access` | `pointer dereference check` | the run fails with a diagnostics block | `arrays/access/` |
| `aliasing` | `` | the run fails with the compile error and no block | `arrays/aliasing/` |
| `index` | `index check` | the run fails with a diagnostics block | `arrays/index/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
