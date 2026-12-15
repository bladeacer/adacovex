# Badges

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Directory holds the SVG badges that adacovex renders for a target.
- ¬ Badge set table maps each file to its meaning: SPARK level, tests, DO-178C, ISO 26262, IEC 62304, and docs coverage.
- ¬ Previews render each badge so a reader can inspect it before download.
- ¬ Regenerate with just prove for the proof and compliance badges, or just run-self for the full self-assessment set.
-->

This directory holds the SVG badges that adacovex renders for a target.
`just run-self` and `just prove` regenerate them from the current
assessment.

## Badge set

| File | Badge | Meaning |
|------|-------|---------|
| [spark.svg](spark.svg) | SPARK level | the target's proof level (Gold for adacovex itself) |
| [tests.svg](tests.svg) | tests | native test pass count |
| [do178c.svg](do178c.svg) | DO-178C | the DAL assessment badge |
| [iso26262.svg](iso26262.svg) | ISO 26262 | the ASIL assessment badge |
| [iec62304.svg](iec62304.svg) | IEC 62304 | the safety-class assessment badge |
| [docs.svg](docs.svg) | docstring coverage | the percentage of documented subprograms |

## Previews

Each badge renders below, so you can check it before you download the file.

![SPARK level badge](spark.svg)
![Test badge](tests.svg)
![DO-178C badge](do178c.svg)
![ISO 26262 badge](iso26262.svg)
![IEC 62304 badge](iec62304.svg)
![Documentation coverage badge](docs.svg)

## How to regenerate

```bash
just prove     # SPARK proof + badges for adacovex itself
just run-self   # full self-assessment + badges
```

The SVG renderer is documented in the
[API reference](../api-docs/adacovex-renderers-svg.md). Badge fields,
colours, and shapes are part of the renderer contract; see the
[renderer tests](../api-docs/adacovex_renderer_svg_tests.md) for the
exact expectations.

Badge text uses British English and ASD-STE100 Simplified Technical
English. Technical terms follow the [STE100 Technical Names
dictionary](../glossary/ste100/index.md).
