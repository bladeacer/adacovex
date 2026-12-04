# Proof warning: unreachable statement

One call-shape warning with its fixed counterpart. The broken variant lists
every value of an enumeration and then adds an `others` branch, which the
compiler proves can never run. The fixed variant removes the redundant branch
and proves clean.

The pair is driven by `src/tests/e2e/prove/prove_diagnostics.py` and named in
the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
