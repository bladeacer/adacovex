# Explanation

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: explanation.
- ¬ Entry door for background, design, and record pages that explain why.
- ¬ Groups architecture, design notes, quality and debt, proof records, and performance method pages.
-->

Explanation pages give background, design reasoning, and the record behind the
numbers.

## Architecture

- [Architecture](architecture.md) -- the technical design decisions.
- [Dependency management and the toolkit](architecture-dependencies.md) -- how
  a dependency resolves, and how the toolkit is found.
- [Verification and proof patches](architecture-verification.md) -- the proof
  pipeline and the patch system over vendored code.
- [Outputs and formats](architecture-outputs.md) -- the report formats and the
  files each one writes.
- [Pipeline, platforms, and delivery](architecture-pipeline.md) -- the
  execution order, the platforms, and the delivery routes.

## Design notes

- [A gnatprove-friendly IR](ir.md) -- the design exploration for synthesising
  bounded, contract-carrying code.
- [LLM usage](llm-usage.md) -- guidance for AI agents that work on this
  project.

## Quality and debt

- [Technical debt register](debt.md) -- the open debt, the condition that
  closes each entry, and the standing SPARK constraints.
- [The `just check` pipeline](perf/check-pipeline.md) -- the gate order, the
  timings, and the preflight rule.

## Proof records

- [Proof records](proof/index.md) -- the verified-VC history and the skipped
  units audit.
- [gnatprove 16.1.0 ledger](proof/16.1.0-ledger.md) -- the current proof debt
  ledger.

## Performance

- [Performance](perf/index.md) -- the benchmark categories and the method.
- [Benchmarking adacovex](perf/benchmarks.md) -- how to run each measured
  shape.
- [Pipeline and prove timings](perf/benchmarks-timings.md) -- the pipeline and
  prove figures.
- [Binary size and the bundled manual](perf/benchmarks-binary-size.md) -- the
  size of the binary and of the embedded manual.
- [Server throughput and latency](perf/benchmarks-server.md) -- the local
  server figures.
- [Prove timing and the optimisation review](perf/prove-timing.md) -- the
  per-phase proof timing table.
- [The 1.55.0 timing re-baseline](perf/prove-rebaseline.md) -- the re-baseline
  that reset the earlier figures.
