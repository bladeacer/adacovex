# How-to guides

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: how-to.
- ¬ Section entry page for the task guides; each page stands alone and links to the reference for exact subprograms and flags.
- ¬ States the style rules: British English, ASD-STE100, four-sentence paragraphs, and the Technical Names glossary.
- ¬ Explains the task-first layout and the For contributors blockquote convention for build and CI detail.
- ¬ Groups links into Install and set up, Assess a project, Prove and diagnose, Read the results, Publish in CI, and Contribute, then Where to look next.
-->

This section holds the how-to guides for adacovex. Each page states one task
and stands on its own. You can read one page without the others, and every
page links to the [reference](../reference/index.md) for exact subprograms
and flags.

All pages use British English and ASD-STE100 Simplified Technical English.
Paragraphs hold at most four sentences. The controlled Technical Names
glossary lives in
[STE100 Technical Names](../glossary/ste100/index.md), and the web-site
terms used on the [site transparency](../site-transparency.md) page live in
[web site terms](../glossary/ste100/web-terms.md).

## How to read these pages

Each page states the task first: install, run, and read a result. A blockquote
that starts with **For contributors** holds detail you need only to build
adacovex from source, change it, or work on its CI. Skip those blockquotes when
you use the released tool. Every command in the main text is an `adacovex`
[subcommand](../glossary/ste100/tooling-terms.md#technical-name-subcommand) or flag, so you can paste it as written.

## Install and set up

- [Installing adacovex](installation.md) -- the [Alire](../glossary/ste100/identifiers.md#technical-name-alire) crate, the release
  bundle, and the source build, with the version source for each route.
- [Target project requirements](../reference/target-projects.md) -- what a target project
  must contain before adacovex can assess it.
- [Global configuration and state](../reference/configuration.md) -- the optional project
  and global configuration files, every key, and the sample configuration.
- [Configuration state and environment](../reference/configuration-state.md) -- the state
  directories, the environment variables, and how to reset state.
- [Platform support](../reference/platforms.md) -- supported platforms and the [toolkit](../glossary/ste100/tooling-terms.md#technical-name-toolkit)
  state of each.

## Assess a project

- [CLI reference](../reference/cli-reference.md) -- every command, flag, and [exit code](../glossary/ste100/tooling-terms.md#technical-name-exit-code). The
  detailed flag pages are
  [assessment flags and subcommands](../reference/cli-reference-flags.md),
  [serving, CI, and tool options](../reference/cli-reference-options.md), and
  [emitted reports and differential modes](../reference/cli-reference-emit.md).
- [Compliance standards](../reference/standards.md) -- [DO-178C](../glossary/ste100/tooling-terms.md#technical-name-do-178c), [ISO 26262](../glossary/ste100/tooling-terms.md#technical-name-iso-26262), and [IEC 62304](../glossary/ste100/tooling-terms.md#technical-name-iec-62304).
  The per-standard detail is on
  [DO-178C and the DAL levels](../reference/standards-do-178c.md),
  [ISO 26262 and the ASIL levels](../reference/standards-iso-26262.md),
  [IEC 62304 and the safety classes](../reference/standards-iec-62304.md), and
  [selecting a standard](standards-selection.md).
- [VCS support and differential assessment](vcs.md) -- the differential modes
  across git, hg, svn, fossil, and jj.

## Prove and diagnose

- [Proving and writing SPARK proofs](proving.md) -- how to run a proof and how
  to write the contracts it checks.
- [Reading a prove failure](proving-diagnostics.md) -- how to read the
  diagnostics block and choose the next change.
- [Counterexamples](prove-counterexamples.md) -- how to enable or disable the
  counterexample search, what it costs, and one worked block per contract kind.
- [Proof patches: SPARK contracts over vendored code](proving-patches.md) -- how
  to prove a vendored dependency without editing it.
- [Diagnostics block examples](../reference/prove-diagnostics.md) -- the block that
  `adacovex prove` prints for every check kind it classifies, generated from
  the fixture projects.

## Read the results

- [Web dashboard and JSON API](dashboard.md) -- `--serve`, the HTML report at
  `/`, the JSON API at `/api/metrics`, and the served badges.
- [Dashboard document and dependency views](../reference/dashboard-html.md) -- the layout
  of the report and every dependency view it draws.
- [Dashboard metric charts and robustness tier](../reference/dashboard-charts.md) -- the
  charts, the sparklines, and the robustness tier.
- [Dashboard JSON API, playground, and themes](../reference/dashboard-api.md) -- the API
  schema, the theme resolution order, and the `localStorage` theme key.
- [Bundled offline manual](../reference/dashboard-docs.md) -- the manual that `--serve`
  exposes at `/docs`, and how it is embedded in the binary.
- [SBOM](sbom.md) -- the proof-aware [CycloneDX](../glossary/ste100/identifiers.md#technical-name-cyclonedx) and [SPDX](../glossary/ste100/identifiers.md#technical-name-spdx) bill of materials.
  [SBOM dependency resolution](../reference/sbom-resolution.md) holds the licence and
  dependency lookup.
- [HLR index](../compliance/HLR.md) and
  [LLR mapping](../compliance/LLR.md) -- the requirement traceability, and
  [verification results](../compliance/VERIFICATION.md) for a full run.

## Publish in CI

- [CI/CD](ci-cd.md) -- the GitHub Action and the workflow summary. The
  internals are on
  [CI/CD workflows, summaries, and release bundling](../reference/ci-cd-workflows.md) and
  [the composite action](../reference/ci-cd-action.md), and the release path is on
  [release bundling, tags, and consumer manifests](../reference/ci-cd-release.md).

## Contribute

- The [contributor guide](developer-guide.md) covers setup,
  gates, and the release workflow for people who change adacovex itself.
  The source layout, the pipeline, and the generated artifacts are on the
  [repository layout](../reference/developer-guide-layout.md).

## Where to look next

- The [API reference](../api-docs/index.md) lists every package, type, and
  subprogram with its contracts.
- The [site transparency page](../site-transparency.md) states what the
  online manual records when you read it.
- The [changelogs](../changelogs/index.md) hold the release history.
