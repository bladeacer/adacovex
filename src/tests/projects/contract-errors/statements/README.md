# Statements and calls

Call-shape warnings: an assigned value nothing reads, a statement with no effect, and a statement nothing reaches.

| Case | Kind | Expected shape | Fixture |
|------|------|----------------|---------|
| `assigned_value` | `assigned value never read` | the proof stays green and the finding is a warning | `statements/assigned_value/` |
| `statement_no_effect` | `statement has no effect` | the proof stays green and the finding is a warning | `statements/statement_no_effect/` |
| `unreachable_statement` | `unreachable statement` | the proof stays green and the finding is a warning | `statements/unreachable_statement/` |

The pairs are driven by `src/tests/e2e/prove/prove_diagnostics.py` and named
in the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
`tools/gen-contract-fixtures.py` writes them from
`src/tests/projects/contract-errors/fixtures.toml`.
