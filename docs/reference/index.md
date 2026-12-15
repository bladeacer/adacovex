# Reference

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Entry door for lookup pages: commands, flags, keys, levels, formats, and limits.
- ¬ Groups CLI reference, configuration, standards, platform, SBOM resolution, diagnostic examples, CI reference, and contributor lookup pages.
-->

Reference pages state facts a reader looks up: commands, flags, keys, levels,
formats, and limits.

## Command line

- [CLI reference](cli-reference.md)
- [Assessment flags and subcommands](cli-reference-flags.md)
- [Serving, CI, and tool options](cli-reference-options.md)
- [Emitted reports, scan scope, and differential modes](cli-reference-emit.md)

## Configuration and targets

- [Global configuration and state](configuration.md)
- [Configuration state and environment](configuration-state.md)
- [Target project requirements](target-projects.md)
- [Platforms and the status subcommand](platforms.md)

## Standards

- [Compliance standards](standards.md)
- [DO-178C and the DAL levels](standards-do-178c.md)
- [ISO 26262 and the ASIL levels](standards-iso-26262.md)
- [IEC 62304 and the safety classes](standards-iec-62304.md)

## Reports and diagnostics

- [Diagnostics block examples](prove-diagnostics.md)
- [Dashboard document and its dependency views](dashboard-html.md)
- [Dashboard metric charts and the robustness tier](dashboard-charts.md)
- [Dashboard JSON API, playground, and themes](dashboard-api.md)
- [Bundled offline manual](dashboard-docs.md)
- [Performance and benchmarks](performance.md)

## SBOM

- [SBOM dependency resolution](sbom-resolution.md)
- [SBOM transitive dependencies](sbom-transitive.md)
- [SBOM system dependencies](sbom-system.md)
- [SBOM comparison with syft](sbom-syft.md)

## CI reference

- [The composite action](ci-cd-action.md)
- [CI/CD workflows, summaries, and release bundling](ci-cd-workflows.md)
- [Release bundling, tags, and consumer manifests](ci-cd-release.md)

## Contributor lookup

- [Commit messages](commits.md)
- [Dependencies](requirements.md)
- [Repository layout and generated artifacts](developer-guide-layout.md)
