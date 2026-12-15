# Compliance standards (DO-178C / ISO 26262 / IEC 62304)

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ One safety case is relabelled for DO-178C, ISO 26262, and IEC 62304; pages list each standard's levels and selection rules.
- ¬ Domain-to-standard table: DO-178C --dal A-E, ISO 26262 --asil A-D and QM, IEC 62304 --class A-C.
- ¬ Shared rigour tier table maps Catastrophic, Hazardous, Major, Minor, and No safety effect onto the three standards and the minimum SPARK level.
- ¬ Four shared assessment criteria: requirement traceability, no orphan tags, passing tests, and minimum SPARK level.
- ¬ Compliance artifacts are identical across standards; only the level label changes; --standard=all runs one assessment for all labels.
-->

adacovex assesses one safety case and re-labels the result for three
standards. **[DO-178C](../glossary/ste100/tooling-terms.md#technical-name-do-178c)** is the avionics software standard, **[ISO 26262](../glossary/ste100/tooling-terms.md#technical-name-iso-26262)** is
the automotive functional-safety standard, and **[IEC 62304](../glossary/ste100/tooling-terms.md#technical-name-iec-62304)** is the
medical-device software lifecycle standard.

Each standard ranks its software by the severity of a failure. DO-178C uses
Development Assurance Levels ([DAL](../glossary/ste100/proof-terms.md#technical-name-design-assurance-level-dal) A to DAL E), ISO 26262 uses Automotive
Safety Integrity Levels ([ASIL](../glossary/ste100/proof-terms.md#technical-name-asil) A to ASIL D, plus QM), and IEC 62304 uses
software [safety classes](../glossary/ste100/tooling-terms.md#technical-name-safety-class) (A to C). The level names differ, but the evidence
does not.

All three standards demand the same four pieces of evidence:

1. **Requirement traceability** -- every [high-level requirement](../glossary/ste100/proof-terms.md#technical-name-high-level-requirement-hlr) (HLR) is
   traced by a `-- HLR-XXXX` tag in source.
2. **No orphan tags** -- every tag in source maps to a defined HLR.
3. **Tests passing** -- the suite has zero failures (except at the lowest
   tier).
4. **Minimum [SPARK level](../glossary/ste100/proof-terms.md#technical-name-spark-level)** -- the formal-proof bar for the selected rigour
   tier.

adacovex computes these checks once and re-labels the result per standard.
One assessment therefore satisfies every standard at once.

## The pages in this category

- [DO-178C and the DAL levels](standards-do-178c.md) -- the five DAL levels
  and the criteria at each level.
- [ISO 26262 and the ASIL levels](standards-iso-26262.md) -- the ASIL levels
  and the QM classification.
- [IEC 62304 and the safety classes](standards-iec-62304.md) -- the three
  safety classes.
- [Selecting a standard and reading the reports](../how-to/standards-selection.md) --
  the level flags, `--standard=all`, and the dashboard and [SBOM](../glossary/ste100/tooling-terms.md#technical-name-software-bill-of-materials-sbom) labels.

## When to use which standard

| Domain | Standard | CLI flag | Levels |
|--------|----------|----------|--------|
| Avionics | DO-178C | `--dal=` | A, B, C, D, E |
| Automotive | ISO 26262 | `--asil=` | A, B, C, D, QM |
| Medical | IEC 62304 | `--class=` | A, B, C |

If your project targets several domains, `--standard=all` runs one
assessment and emits badges and reports for every standard without
re-scanning.

## The shared rigour tier

The three standards share one rigour tier. adacovex maps the levels onto
that tier with the default mapping below. The tier placement is a
per-project policy choice, because the standards do not define a one-to-one
correspondence.

| Rigour tier | DO-178C | ISO 26262 | IEC 62304 | Minimum SPARK | Tests | HLRs |
|-------------|---------|-----------|-----------|---------------|-------|------|
| Catastrophic | DAL A | ASIL D | Class C | Gold | Yes | Yes |
| Hazardous | DAL B | ASIL C | Class B | Silver | Yes | Yes |
| Major | DAL C | ASIL B | Class A | Bronze | Yes | Yes |
| Minor | DAL D | ASIL A | -- | Stone | Yes | Yes |
| No safety effect | DAL E | QM | -- | Stone | No | Yes |

Use `--standard=NAME` to select the labelling standard, and `--dal=LEVEL`
to pin the shared rigour tier.

## The shared assessment criteria

The four checks are identical across standards. Only the level names change:

1. **Requirement traceability** -- every HLR defined in
   `docs/compliance/HLR.md` is traced by a `-- HLR-XXXX` tag in source.
2. **No orphan tags** -- every in-source [HLR tag](../glossary/ste100/identifiers.md#technical-name-hlr-tag) maps to a defined HLR.
3. **Tests passing** -- zero failures, and the lowest tier (DAL E / QM) does
   not enforce this check.
4. **Minimum [SPARK](../glossary/ste100/ada-terms.md#technical-name-spark) level** -- the proof bar for the selected rigour tier. The
   lowest tier accepts any Spark subset, so `Stone` is met by every tree.

The compliance artifacts are identical too. ISO 26262 and IEC 62304 require
no different evidence or documents than DO-178C. The same inputs
(`docs/compliance/HLR.md`, source traceability, the proof summary, and the
test summary) feed the same outputs (`VERIFICATION.md`, `TRACE.md`, the
proof-aware SBOM, and the compliance SVG badges). Only the level label
printed inside them changes.

## See also

- [Selecting a standard and reading the reports](../how-to/standards-selection.md) --
  the CLI flags, `--standard=all`, and the report labels.
- [Compliance outputs](../compliance/index.md) -- `VERIFICATION.md`,
  `TRACE.md`, and the HLR and [LLR](../glossary/ste100/proof-terms.md#technical-name-low-level-requirement-llr) indexes.
- [DAL levels](../api-docs/adacovex-dal-levels.md),
  [ASIL levels](../api-docs/adacovex-asil-levels.md), and
  [safety classes](../api-docs/adacovex-class-levels.md) -- the generated
  reference pages.
