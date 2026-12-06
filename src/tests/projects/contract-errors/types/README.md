# Type conversions

Checks on a conversion between two subtypes.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `subtype_conversion` | `range check` | the run fails with a diagnostics block | `types/subtype_conversion/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
