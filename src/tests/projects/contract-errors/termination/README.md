# Contract error: termination

One contract-writing mistake with its fixed counterpart. The broken
variant carries a loop variant that moves away from the loop exit, so it is
expected to report the `loop variant` termination check; the fixed variant
proves.

The pair is driven by `src/tests/e2e/prove/prove_diagnostics.py` and
named in the diagnostics matrix in
`docs/contributing/proving-diagnostics.md`.
