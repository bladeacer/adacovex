# Proof warning: assigned value never read

One call-shape warning with its fixed counterpart. The broken variant calls a
procedure whose `in out` parameter is never read afterwards, so the compiler
reports the assigned value as dead. The fixed variant reads the value and
proves clean.

The pair is driven by `src/tests/e2e/prove/prove_diagnostics.py` and named in
the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
