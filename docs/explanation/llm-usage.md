# AI / LLM Usage in this Project

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: explanation.
- ¬ AI assistance disclosure for boilerplate, contract drafts, and docstring formatting.
- ¬ Explains why the code can be trusted: contracts, proofs, native tests, and generated evidence anchor every claim.
- ¬ AGENTS.md is the machine-readable project instructions file; agents must follow its gates and documentation currency rules.
- ¬ How to verify claims instead of trusting them and the safe fork or branch workflow through just check.
-->

This page collects everything about how AI tooling is used in the adacovex
project: the disclosure, why the code is trustworthy despite AI assistance, how
LLM agents are expected to work on the codebase, and the honest limits of
machine-generated code.

## AI Assistance Disclosure

AI tools were used during development for boilerplate generation, contract drafting, and docstring formatting. This is stated plainly rather than hidden. The project's own dogfood target is a zero-dependency, fully documented, [SPARK](../glossary/ste100/ada-terms.md#technical-name-spark)-proven Ada codebase. AI-generated contributions must meet the same bar as hand-written ones.

That bar is 100% docstring coverage, a full proof (zero unproved [VCs](../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc)), zero justified VCs, and the full `just check` gate before they count.

## Why trust this code?

Given the use of AI assistance, healthy skepticism is natural and encouraged.
Reliability is grounded in proof and design, not implicit trust:

- **Formal Verification:** core Ada logic is formally verified. It is Gold
  under `gnatprove` 16.1.0, 1237 VCs, 0 unproved (see
  [docs/explanation/proof/16.1.0-ledger.md](proof/16.1.0-ledger.md)). The proof is re-run by
  `just prove` on every change. It is a hard gate before any release.
- **Read-Only Engine:** adacovex assesses input payloads, build artifacts, and
  reports without modifying your source files in place. An AI-assisted tool that
  cannot write to the tree it audits is a smaller blast radius by design.
- **Open Auditability:** fully open source under Apache-2.0. Every line, human
  or AI-written, is inspectable.

> *Still skeptical?* See Ken Thompson's landmark paper,
> [*Reflections on Trusting Trust*](https://dl.acm.org/doi/epdf/10.1145/358198.358210),
> on the fundamental nature of trust in software toolkits. The point is that no
> software, compiler, or model is trustworthy purely by assertion. It must be
> inspectable and independently verifiable.

## How LLM agents work on this codebase

[`AGENTS.md`](https://github.com/bladeacer/adacovex/blob/main/AGENTS.md) at the repo root is the machine-readable project
brief. It carries the architecture tree, the pipeline, the SPARK discipline,
the Makefile targets, and the verification gates. An agent (or human) working
on the tree must read it first. It must follow it. In particular:

- **Match existing conventions** and prefer editing existing files. Verify
  non-trivial changes with the project's typecheck and tests.
- **Zero library dependency** is a hard constraint. Use only the [GNAT](../glossary/ste100/identifiers.md#technical-name-gnat) runtime.
  Keep `tools/*.py` pure-stdlib, `typing`-annotated Python.
- **SPARK proof discipline** (enforced by `just prove` and the
  `spark-off-check` gate): zero unproved VCs, zero justified VCs, no
  `SPARK_Mode (Off)` outside the `Types.Implementation` and `Complexity`
  container packages (non-formal `Ada.Containers` are illegal in
  SPARK_Mode-On code; see `docs/explanation/proof/16.1.0-ledger.md`).
- **The quality gate is the contract.** `just check` runs the same gates that
  CI enforces before a release. A contribution that fails it is not done.
- **Generated files are regenerated, not hand-edited.** The version constant,
  the dashboard template package, the architecture tree, the count-synced docs,
  and the descriptions all come from `tools/*.py` scripts. Their `--check`
  modes verify they did not drift.

The doc-sync tools (`tools/update-test-count.py` and `tools/update-proof-status.py`) derive their file set from the tree itself (`tools/live_files.py`). They do not use a hardcoded list. A stale metric cannot survive anywhere. Generated outputs and historical records (past-release changelogs, past proof ledgers) are excluded.

They keep their release-time numbers.

## Verifying claims instead of trusting them

Every number in this repository's documentation is anchored to a generated
artifact, not to a human- or AI-written claim:

- VC counts and the [SPARK level](../glossary/ste100/proof-terms.md#technical-name-spark-level) come from `obj/gnatprove/gnatprove.out` (via
  `just proof-status`).
- Test counts come from [docs/test_result.md](../test_result.md) (via
  `just test-count`).
- Crate descriptions come from `alire/description.txt` and
  `alire/long-description.txt` (via `just description`).

The CI badge `docs/badges/*.svg` files are emitted by the assessment itself.
If a document carries a number that does not match the artifact, one of the
`--check` gates in `just check` fails loudly. That is the point.

## Working in a fork or branch (LLM or human)

Because the gates are cheap and deterministic, the safest workflow is to
iterate locally and let `just check` be the arbiter:

```bash
just build && just test      # native suite must stay 2413/2413
just prove                   # 0 unproved, 0 justified
just check                   # full gate: format, build, products, parallel
                             # checks, then tree-wide count-sync checks
```

`just check` runs `fmt` and `build` first, then the serial product gates (manual, API docs, [SBOM](../glossary/ste100/tooling-terms.md#technical-name-software-bill-of-materials-sbom), proof) and the tools suite, then every independent static and test gate in one parallel phase. A formatting problem fails before the expensive SPARK proof. The count-sync checks (`test-count --check`, `proof-status --check`, `description --check`) run last. A stale metric anywhere in the tree fails loudly.

A missing proof summary is a skip, not a failure. The cheap CI gate job only checks out the sources, so `obj/gnatprove/gnatprove.out` does not exist there, and `proof-status --check` prints the reason and exits 0. A summary that exists but cannot be read is still an error.

Regenerated files that are byte-identical when nothing changed (the version constant, the dashboard template) are left untouched. `git status` stays quiet.

## The served dashboard as a trust surface

`adacovex --serve` renders a live HTML dashboard at `/`. It also renders a JSON API at `/api/metrics` and SVG badges at `/badge/*.svg`. The same numbers that an agent or reviewer quotes from the CLI are visible and machine-checkable in the browser. The dashboard shell is a real file (`resources/dashboard.html`).

It is bundled at build time by `tools/gen-dashboard.py`. Page chrome is a plain HTML edit with no Ada knowledge required. The dynamic cards are injected by the Ada renderer. The theme resolution chain (query param, then explicit `--theme`, then saved `localStorage`, then system preference) and the localStorage-only persistence are documented in [dashboard.md](../how-to/dashboard.md).

## Honest limits

AI assistance raises the pace of contribution but does not change the bar:

- An AI-written docstring that is not provably accurate is a liability, not a
  contribution. The 100% docstring-coverage gate measures presence. Review
  measures accuracy.
- Generated code must still pass the SPARK proof. A `pragma Assume` or a
  `SPARK_Mode (Off)` outside the two allowed container packages is rejected
  by the gates.
- The changelog, the traceability tags, and the [HLRs](../glossary/ste100/proof-terms.md#technical-name-high-level-requirement-hlr) are written by people.
  They are also written by agents following AGENTS.md. The `changelog-check`
  validator enforces the canonical format. A machine-generated changelog that
  does not conform is caught before release.
