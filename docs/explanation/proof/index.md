# Proof Records

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: explanation.
- ¬ Entry page for the proof records directory.
- ¬ The current gnatprove ledger is the 16.1.0 ledger, which documents proof results, skipped units, and SPARK_Mode Off evidence.
- ¬ How to verify the numbers: run just prove at any time through the prove subcommand.
- ¬ Points to the ledger page and the SPARK level documentation.
-->

This directory holds the record of every [SPARK](../../glossary/ste100/ada-terms.md#technical-name-spark) proof run for adacovex.

## Reading the ledger

The [gnatprove 16.1.0 ledger](16.1.0-ledger.md) documents the current
verified surface: the [VC](../../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc) counts (currently 1237 VCs, 0 unproved, 0
justified) and the per-package fixes that reach them. The assessed SPARK
level is Gold: Platinum also requires full [proof coverage](../../glossary/ste100/proof-terms.md#technical-name-proof-coverage), and the SPARK
coverage report shows subprograms outside the proof. The earlier proof-debt audit has been retired; its conclusions were stale and superseded by the per-package classification below:

- the audit of the skipped units and the reason each stays SPARK_Mode Off;
- the empirical evidence that the non-formal `Ada.Containers`
  instantiations in `Adacovex.Types.Implementation` and
  `Adacovex.Complexity` are the only irreducible SPARK_Mode (Off)
  packages;
- the `[assumed-global-null]` warnings that the SPARK_Mode On
  `Adacovex.CPUs.Get_Temp_Directory` carries.

## How to verify the numbers

Run `just prove` at any time. It runs [gnatprove](../../glossary/ste100/identifiers.md#technical-name-gnatprove) through the `prove`
[subcommand](../../glossary/ste100/tooling-terms.md#technical-name-subcommand) and enforces the full-proof gate: 0 unproved VCs and 0 justified
VCs. `just proof-status` then syncs the measured counts into the docs.

The full proving workflow, including [proof patches](../../glossary/ste100/tooling-terms.md#technical-name-proof-patch) over vendored
dependencies, lives in [Proving and writing proofs](../../how-to/proving.md).

Documentation in this directory uses British English and ASD-STE100
Simplified Technical English. See the [STE100 Technical Names
dictionary](../../glossary/ste100/index.md) for the approved terms about
proof, verification condition, and SPARK.