![SPARK level badge](badges/spark.svg)
![Test badge](badges/tests.svg)
![DO-178C badge](badges/do178c.svg)
![ISO 26262 badge](badges/iso26262.svg)
![IEC 62304 badge](badges/iec62304.svg)
![Documentation coverage badge](badges/docs.svg)

# adacovex Documentation

<!-- no-covex-docs-loc: landing page with the full navigation map, the line cap does not apply -->

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Landing page and navigation map with four doors: tutorial, how-to, reference, and explanation.
- ¬ Reader path: start with site transparency, then tutorial, how-to, reference, explanation, and changelog.
- ¬ Contributor entry points live in how-to, explanation, and reference; generated records stay at their paths.
- ¬ All links here are the manual's navigation; the toctree entries must keep every hand-written page in the four sections reachable.
- ¬ The four doors are one click from this page, and every target page is at most two clicks from here.
-->

This is the index page 

[The repository README](https://github.com/bladeacer/adacovex) covers who the project is for and how it came about.
> If you have never used GitHub before, you would have to scroll down below the project file tree on desktop
to view the README text.

You can find the section on [site transparency here](./site-transparency.md) here.

It details the analytics used in the documentation site.
> See [web terms](glossary/ste100/web-terms.md#technical-name-analytics) for relevant terminology.

Each version of the adacovex binary has an equivalent offline manual bundled, though do note that screenshot images are excluded.
> Note that the offline manual is tied to that specific version of adacovex. The deployed documentation at readthedocs.io
is the most up to date for stable releases, there is no self updating mechanism. 

<!-- This page is the index for all adacovex documentation. Pick a section -->
<!-- relevant to you, or read the pages in the order below. -->

## Documentation map

The manual has four doors. The four doors are one click from this page, and
every target page is at most two clicks from here.

- [Tutorial](tutorial/index.md) -- learn adacovex by doing the first run.
- [How-to guides](how-to/index.md) -- task guides: install, run, read results,
  publish in CI, and prove.
- [Reference](reference/index.md) -- commands, flags, keys, levels, formats,
  and limits to look up.
- [Explanation](explanation/index.md) -- architecture, design notes, proof
  records, and the performance method.

The generated and record directories stay at their paths:
`glossary/`, `api-docs/`, `changelogs/`, `stats/`, `compliance/`, `badges/`,
and `tldr/`.

All documentation uses British English and ASD-STE100 Simplified Technical
English. The controlled Technical Names glossary lives in
[STE100 Technical Names](glossary/ste100/index.md); use it before you use
a technical word in any doc, docstring, or changelog.

## Getting started

- [Installation](how-to/installation.md) -- install the binary or the action.
- [Target projects](reference/target-projects.md) -- what a target needs.

## Using adacovex

- [Usage guide](how-to/index.md) -- the self-contained user guide, grouped by
  task: install and run, assess a project, read the results, publish in CI,
  and manage the [toolkit](glossary/ste100/tooling-terms.md#technical-name-toolkit). Start at
  [installation](how-to/installation.md).
- [CLI reference](reference/cli-reference.md) -- every command, flag, and exit
  code. The detailed flag pages are
  [assessment flags and subcommands](reference/cli-reference-flags.md),
  [serving, CI, and tool options](reference/cli-reference-options.md), and
  [emitted reports and differential modes](reference/cli-reference-emit.md).
- [Diagnostics block examples](reference/prove-diagnostics.md) -- the
  [diagnostics block](glossary/ste100/proof-terms.md#technical-name-diagnostics-block) that `adacovex prove` prints for every check
  kind it classifies, generated from the fixture projects.
- [Counterexamples](how-to/prove-counterexamples.md) -- how to enable or
  disable the counterexample search, what it costs, and one worked block per
  contract kind.
- [Web dashboard](how-to/dashboard.md) -- the HTML report, the JSON API, the
  dependency views, the metric charts, the themes, and the bundled offline
  manual.
- [SBOM](how-to/sbom.md) -- the bill-of-materials generator, with
  [dependency resolution](reference/sbom-resolution.md) for licences and versions,
  [transitive lockfile and workflow dependencies](reference/sbom-transitive.md),
  [system dependencies](reference/sbom-system.md), and the
  [syft comparison](reference/sbom-syft.md).
- [Global configuration and state](reference/configuration.md) -- the optional
  project and global configuration files, every key, and the sample
  configuration. The [state directories, environment variables, and
  reset](reference/configuration-state.md) are on the next page.
- [Standards](reference/standards.md) -- [DO-178C](glossary/ste100/tooling-terms.md#technical-name-do-178c), [ISO 26262](glossary/ste100/tooling-terms.md#technical-name-iso-26262), and [IEC 62304](glossary/ste100/tooling-terms.md#technical-name-iec-62304)
  levels. The per-standard detail is on
  [DO-178C and the DAL levels](reference/standards-do-178c.md),
  [ISO 26262 and the ASIL levels](reference/standards-iso-26262.md),
  [IEC 62304 and the safety classes](reference/standards-iec-62304.md), and
  [Selecting a standard](how-to/standards-selection.md).
- [Performance and benchmarks](reference/performance.md) -- run times and the
  cache shapes behind them. The current measured figures are on
  [Measured figures](stats/index.md).
- [Platforms](reference/platforms.md) -- supported platforms and toolkit
  state.
- [VCS support](how-to/vcs.md) -- [differential assessment](glossary/ste100/tooling-terms.md#technical-name-differential-assessment) across git, hg,
  svn, fossil, and jj.
- [CI/CD](how-to/ci-cd.md) -- the GitHub Action and the workflow summary.
  The workflow internals are on
  [CI/CD workflows, summaries, and release bundling](reference/ci-cd-workflows.md),
  the action's inputs and outputs are on
  [the composite action](reference/ci-cd-action.md), and the release bundling,
  floating tags, and consumer manifests are on
  [Release bundling, tags, and consumer manifests](reference/ci-cd-release.md).
- [Changelog](changelogs/index.md) -- release history.

## Glossary

- [STE100 Technical Names](glossary/ste100/index.md) -- the controlled
  dictionary of rules and entries, split into seven lexicons: the Ada
  language, proof and compliance, tooling, hardware, the tools and files, the
  reports and concepts, and the web site terms. Link the first mention of a
  distinctive term on a page to its glossary heading.

## Contributing to adacovex

- [Developer guide](how-to/developer-guide.md) -- the contributor
  handbook: setup, gates, and release workflow. The source layout, the
  pipeline, and the generated artifacts are on the
  [repository layout](reference/developer-guide-layout.md).
- [Proving and writing proofs](how-to/proving.md) -- how to run and
  write [SPARK](glossary/ste100/ada-terms.md#technical-name-spark) proofs, [proof patches](how-to/proving-patches.md), and
  [reading a prove failure](how-to/proving-diagnostics.md).
- [Architecture](explanation/architecture.md) -- the full technical
  design. The deeper pages are
  [dependency management and the toolkit](explanation/architecture-dependencies.md),
  [verification and proof patches](explanation/architecture-verification.md),
  [outputs and formats](explanation/architecture-outputs.md), and
  [pipeline, platforms, and delivery](explanation/architecture-pipeline.md).
- [Technical debt register](explanation/debt.md) -- the open debt, the
  condition that closes each entry, and the standing SPARK constraints.
- [Requirements](reference/requirements.md) -- the dependency
  categorisation.
- [Performance](explanation/perf/index.md) -- the benchmark categories and
  the method, with [how to run them](explanation/perf/benchmarks.md),
  the [measured figures](stats/index.md),
  the [per-phase prove timings](explanation/perf/prove-timing.md) and its
  [1.55.0 re-baseline](explanation/perf/prove-rebaseline.md).
- [gnatprove-friendly IR](explanation/ir.md) -- the design exploration for
  synthesising bounded, contract-carrying code.
- [LLM usage](explanation/llm-usage.md) -- guidance for AI agents.

## Maintainer references

- [Proof ledger](explanation/proof/index.md) -- the verified-[VC](glossary/ste100/proof-terms.md#technical-name-verification-condition-vc) history and the skipped
  units audit.
- [Compliance outputs](compliance/index.md) -- VERIFICATION.md, TRACE.md,
  and the [HLR](glossary/ste100/proof-terms.md#technical-name-high-level-requirement-hlr)/[LLR](glossary/ste100/proof-terms.md#technical-name-low-level-requirement-llr) indexes.
- [HLR index](compliance/HLR.md) and [LLR mapping](compliance/LLR.md).
- [Badges](badges/index.md) -- the badge set the self-assessment emits.
- [Measured figures](stats/index.md) -- the current timings, binary size,
  syscall profile, cache hit rate, bundle size, and test counts, each with
  its host profile and the command that produced it.
- [API reference](api-docs/index.md) -- the generated package
  documentation.
- [tldr page](tldr/adacovex.md) -- the cheat sheet for the CLI, which `adacovex tldr` installs into the local tldr client.

The docs live under `docs/` as a **Sphinx** project (`docs/conf.py` with MyST,
plus a root `docs/index.md` holding the toctree). The four sections serve the
four question shapes; the generated trees and records keep their own paths.
Build and sync instructions live in the [developer guide](how-to/developer-guide.md).

```{toctree}
:caption: Read this first
:maxdepth: 1
:hidden:

site-transparency
```

```{toctree}
:caption: Tutorial
:maxdepth: 1
:hidden:

tutorial/index
```

```{toctree}
:caption: How-to guides
:maxdepth: 1
:hidden:

how-to/index
how-to/installation
how-to/dashboard
how-to/sbom
how-to/ci-cd
how-to/vcs
how-to/prove-counterexamples
how-to/standards-selection
how-to/proving
how-to/proving-patches
how-to/proving-diagnostics
how-to/developer-guide
```

```{toctree}
:caption: Reference
:maxdepth: 1
:hidden:

reference/index
reference/cli-reference
reference/cli-reference-flags
reference/cli-reference-options
reference/cli-reference-emit
reference/configuration
reference/configuration-state
reference/target-projects
reference/platforms
reference/standards
reference/standards-do-178c
reference/standards-iso-26262
reference/standards-iec-62304
reference/prove-diagnostics
reference/dashboard-html
reference/dashboard-charts
reference/dashboard-api
reference/dashboard-docs
reference/performance
reference/sbom-resolution
reference/sbom-transitive
reference/sbom-system
reference/sbom-syft
reference/ci-cd-action
reference/ci-cd-workflows
reference/ci-cd-release
reference/commits
reference/requirements
reference/developer-guide-layout
```

```{toctree}
:caption: Explanation
:maxdepth: 1
:hidden:

explanation/index
explanation/architecture
explanation/architecture-dependencies
explanation/architecture-verification
explanation/architecture-outputs
explanation/architecture-pipeline
explanation/ir
explanation/llm-usage
explanation/debt
explanation/proof/index
explanation/proof/16.1.0-ledger
explanation/perf/index
explanation/perf/benchmarks
explanation/perf/benchmarks-timings
explanation/perf/benchmarks-binary-size
explanation/perf/benchmarks-server
explanation/perf/prove-timing
explanation/perf/prove-rebaseline
explanation/perf/check-pipeline
```

```{toctree}
:caption: Glossary
:maxdepth: 1
:hidden:

glossary/ste100/index
glossary/ste100/ada-terms
glossary/ste100/proof-terms
glossary/ste100/tooling-terms
glossary/ste100/entities
glossary/ste100/identifiers
glossary/ste100/concepts
glossary/ste100/web-terms
```

```{toctree}
:caption: Measured figures
:maxdepth: 1
:hidden:

stats/index
stats/timings
stats/binary-size
stats/syscalls
stats/syscall-detail
stats/cache
stats/bundle
stats/tests
```

```{toctree}
:caption: Others
:maxdepth: 1
:hidden:

tldr/adacovex
changelogs/index
compliance/HLR
compliance/LLR
compliance/index
badges/index
api-docs/index
CREDITS
THIRD_PARTY_NOTICES
```

