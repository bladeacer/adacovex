# Proof warning: statement has no effect

One call-shape warning with its fixed counterpart. The broken variant keeps an
`if` statement whose condition is statically true and whose only statement is
`null`, so the compiler reports the statement as having no effect. The fixed
variant reads the signature instead, and proves clean.

The pair is driven by `src/tests/e2e/prove/prove_diagnostics.py` and named in
the diagnostics matrix in `docs/contributing/proving-diagnostics.md`.
