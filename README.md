[![covex Alire crate badge](https://img.shields.io/endpoint?url=https://alire.ada.dev/badges/covex.json)](https://alire.ada.dev/crates/covex) [![SPARK](https://adacovex.readthedocs.io/en/latest/_images/spark.svg)](https://adacovex.readthedocs.io/en/latest/badges/index.html) [![DO-178C](https://adacovex.readthedocs.io/en/latest/_images/do178c.svg)](https://adacovex.readthedocs.io/en/latest/badges/index.html) [![Tests](https://adacovex.readthedocs.io/en/latest/_images/tests.svg)](https://adacovex.readthedocs.io/en/latest/badges/index.html)

# adacovex

<!-- no-covex-docs-loc: page carries rewrite notes, the line cap does not apply -->

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Project tagline, badges, and feature list: scanning, proof analysis, test parsing, compliance, outputs, differential assessment, caching, tooling, and scale.
- ¬ Quick start install line and first command; the full installation routes live on the installation page.
- ¬ Links to the manual, platform support, installed tooling, CLI reference, and examples.
- ¬ Sections for target project requirements, docstrings and patches, compliance levels, and development.
- ¬ Rewrite must keep the badges, link list, tables, and CLI reference fence; the maintainer chooses the new wording and order.
- ¬ Target reading path: branding and the audience first, then the `## What is adacovex` overview (Assess, Differential, Audit, Compliance, Out of the box, Verification, Extension, eXperience), then one short `## Quick start` block, and links into the manual for the detail.
- ¬ Suggested heading structure: `# adacovex`; tagline and badges; `## What is adacovex`; `## Who is this for`; `## Quick start`; `## Documentation`; `## Examples`; `## Branding and lore`; `## Credits`; `## License`.
- ¬ Move pages of detail to the manual and keep only sparse links here: installation, CLI reference, dashboard, SBOM, VCS, standards, proving, architecture, developer guide, API reference, docstring spec, test format, site transparency, changelog, CI/CD, and LLM usage.
-->

<!-- A zero-dependency Ada/SPARK formal verification and compliance toolkit for coverage -->
<!-- analysis, proof verification, test-result parsing, multi-standard safety-compliance -->
<!-- assessment (DO-178C / ISO 26262 / IEC 62304), and interactive dashboards. -->


<!-- Distributed as a single self-contained binary built on the standard GNAT runtime, `adacovex` -->
<!-- requires no external runtime package dependencies. The `prove` subcommand resolves `gnatprove` -->
<!-- at run time to perform formal verification checks. -->

## What is adacovex

If I were to put it succinctly, "adacovex is an Ada/SPARK formal verification and compliance toolkit".

### Deriving the description

Ada is the programming language adacovex is written in. It might be not be the most popular but the language has aged like fine wine. It also helps that the community is rather welcoming and supportive.
> You can look up how other languages (Rust and friends) are only beginning to make their foray into formal verification. As well as similar efforts with C++ 26. 

SPARK is the strict dialect of Ada, that lets you write contracts/proofs for... *formal verification*.

Formal verification is this entire umbrella term used where the consistency and correctness
is formally verified with the use of mathematical solvers. What these solvers specifically do is a rabbit hole I have yet to explore.

> Specifically satisfiability modulo theories (SMT) solvers. 
> The tool used to check proofs for SPARK is known as gnatprove.
> gnatprove uses a combination of Z3, Alt-Ergo and cvc5 under the hood.

If used properly, this lets you "guarantee absence of runtime errors (AoRTE)". This is nice to have for most,
but necessary in mission critical contexts (or core hardware/software infrastructure).
> At the risk of oversimplification, it is a bit like providing mathematical assertions for how the code should behave, then letting the solvers identify if there are possible scenarios where the assertions fail.

The compliance toolkit part is what makes adacovex not just "a gnatprove wrapper". It provides additional context, related features for a more cohesive *Developer Experience* (DX).
> "Developer experience" is a gap within Ada's ecosystem that I believe needs to be addressed, aside from the lack of "marketing" (yes this plays a bigger role than most think) and resources available. 
>
> It might be a chicken and egg problem but less developers (compared to other programming languages) does not mean we cannot improve and build upon existing tooling. One of the main appeals of popular programming languages is that they are a joy to work with.

### Deriving the name

## Branding preferences part?

To be clear, adacovex is not associated nor endorsed by AdaCore.

## Target Audience

I initially started making adacovex because I wanted  


## Resources

If you plan to use the latest version of adacovex, [the documentation is your best friend](https://adacovex.readthedocs.io/en/latest/).

For dated versions of adacovex, the bundled offline manual (documentation tied to that version) is a better source of truth. Prior versions may have less or incomplete versions of features than the latest version,
though rest assured that available versions are tested extensively before release on GitHub and Alire.

## Features

This is a non-exhaustive list of what adacovex can do, 

## FAQ

Q: Why should I trust your code?

A: 
<
go into detail

pointers include,

not unnecessarily reinventing the wheel

testing etc and the non technical stuff where there is effort put in
>

Q: How do you use AI assistance in this codebase?

A: <go into detail here>

API documentation generated from documentation strings (docstrings) as well as changelogs

Q: Why does this README read more like an opinion piece than the typical README? This might come off
as unprofessional to some readers. The prose you use here is also very different from the documentation.

A: I am of the opinion that good software has intent behind it. Opinionated intent most of the time. Intent which LLMs are not very good at conveying. I also took it upon myself to to rewrite the README to the current version you see now, because the former felt too verbose and impersonal. That might work for documentation, but it does not translate well here.

It is also important to me that I trust my own voice, and if I cannot communicate what this piece of software does to another human being then I do not actually understand it. As an end user it would also not feel great to sift through the wall of AI generated text, when a decent human written README is increasingly rare these days.
> This is the basis the Feynman technique is built upon. What one cannot explain (without overcomplicating things), one does not truly understand. 

The documentation is intentionally boring as it should be

<!-- ## Badges -->

<!-- The badges report adacovex's self-assessment: SPARK proof level, test pass -->
<!-- count, and the DO-178C / ISO 26262 / IEC 62304 tiers. Click any badge for the -->
<!-- [set, meanings, and regeneration guide](https://adacovex.readthedocs.io/en/latest/badges/index.html). -->

<!-- ## Features -->

<!-- - **Source scanning** -- walks `.ads` files; extracts subprogram declarations, -->
<!--   [docstring annotations](https://adacovex.readthedocs.io/en/latest/api-docs/adacovex-docstring-spec.html) (Ada -->
<!--   `@param`/`@return`/`@field`/`@formal`/`@brief`/`@summary`, Google -->
<!--   `Args:`/`Returns:`, Sphinx `:param:`/`:returns:`), and HLR traceability tags. -->
<!-- - **Proof analysis** -- parses GNATprove `gnatprove.out` summaries; assesses -->
<!--   [SPARK assurance levels](https://adacovex.readthedocs.io/en/latest/api-docs/adacovex-spark-levels.html) (Stone to -->
<!--   Platinum). -->
<!-- - **Test parsing** -- reads [test-result summaries](https://adacovex.readthedocs.io/en/latest/api-docs/adacovex-test-format.html) -->
<!--   from CI or runner logs: Markdown tables (the native `test_runner` format, with -->
<!--   or without an index column), TAP (`ok`/`not ok`), GNU Automake -->
<!--   (`PASS:`/`FAIL:`), Maven Surefire (`Tests run: N`), Unity (`N Tests`), and -->
<!--   AUnit reports. -->
<!-- - **[Compliance](https://adacovex.readthedocs.io/en/latest/reference/standards.html)** -- assesses DO-178C DAL A-E criteria (HLR -->
<!--   coverage, orphan tags, test status, minimum SPARK proof level), re-labelled -->
<!--   for [ISO 26262](https://adacovex.readthedocs.io/en/latest/api-docs/adacovex-asil-levels.html) (ASIL A to D / QM) and -->
<!--   [IEC 62304](https://adacovex.readthedocs.io/en/latest/api-docs/adacovex-class-levels.html) (Class A to C) with -->
<!--   dedicated `--dal` / `--asil` / `--class` flags. -->
<!-- - **Multiple outputs** -- ANSI report, SVG badges, Markdown reports, web -->
<!--   dashboard + JSON API, and proof-aware SBOM (CycloneDX / SPDX). -->
<!-- - **[Differential assessment](https://adacovex.readthedocs.io/en/latest/how-to/vcs.html)** -- `--compare-base` / -->
<!--   `--coverage-delta` snapshot a base revision on **git, Mercurial, -->
<!--   Subversion, Fossil, or jj** without touching the working tree. -->
<!-- - **Result caching** -- a content-addressed on-disk cache (`<cache>`) -->
<!--   serves unchanged scan, proof, test, HLR/LLR, and dependency-graph results. -->
<!-- - **Tooling** -- `status` reports toolkit and VCS state, `man` and `tldr` -->
<!--   install local pages, and `prove` reports the proof coverage. -->
<!-- - **Scalable** -- package and subprogram collections use -->
<!--   `Ada.Containers.Vectors` (no compile-time count limits); fixed-size buffers -->
<!--   scale with host word size. -->

## Quick start

```bash
# Install (pick one)
alr install covex gnatprove       # Alire: binary on ~/.local/bin
# or the release bundle:
# curl -fsSL https://raw.githubusercontent.com/bladeacer/adacovex/main/install.sh | bash

# Assess a project (strict mode; DAL-C by default)
adacovex --target=.

# Toolkit + platform report
adacovex status --target=.

# Web dashboard at http://localhost:8080
adacovex --target=. --serve
```

Contributors build from source with `just build` (see
[Installation](https://adacovex.readthedocs.io/en/latest/how-to/installation.html)). `just run-self` assesses adacovex itself. `just run-ada-crdt` runs the Ada_CRDT regression.

## Platform support

adacovex runs on **any platform Alire supports** -- Linux (x86-64, ARM64,
and other architectures), Windows, macOS, and the BSDs -- because it uses
only the GNAT runtime. The prebuilt release bundle is Linux x86-64 only.

`man` follows the host reader (man-db on Linux and WSL, mandoc on macOS and the BSDs),
`tldr` the installed client, and the differential modes the host shell (cmd.exe on Windows); full matrix:
[platforms](https://adacovex.readthedocs.io/en/latest/reference/platforms.html),
[GNATprove resolution](https://adacovex.readthedocs.io/en/latest/explanation/architecture-dependencies.html),
[VCS](https://adacovex.readthedocs.io/en/latest/how-to/vcs.html).

## Documentation

The full index lives at
[adacovex.readthedocs.io](https://adacovex.readthedocs.io/en/latest/). Highlights:
The online manual carries no tracker, no cookie, no paid advertisement, and no
flyout menu, and the [site transparency
page](https://adacovex.readthedocs.io/en/latest/site-transparency.html) states
the full position.

<!-- | Reference | Description | -->
<!-- |-----------|-------------| -->
<!-- | [Usage guide](https://adacovex.readthedocs.io/en/latest/how-to/index.html) | Self-contained user guide, grouped by task: install, assess, read results, publish in CI | -->
<!-- | [Installation](https://adacovex.readthedocs.io/en/latest/how-to/installation.html) | Alire / release bundle / source build | -->
<!-- | [CLI Reference](https://adacovex.readthedocs.io/en/latest/reference/cli-reference.html) | Full flag table, `--require-*` gates, exit codes | -->
<!-- | [Web Dashboard + JSON API](https://adacovex.readthedocs.io/en/latest/how-to/dashboard.html) | `--serve` HTML dashboard, `/api/metrics`, themes | -->
<!-- | [SBOM](https://adacovex.readthedocs.io/en/latest/how-to/sbom.html) | Proof-aware CycloneDX / SPDX bill of materials | -->
<!-- | [VCS Support](https://adacovex.readthedocs.io/en/latest/how-to/vcs.html) | Differential modes across git/hg/svn/fossil/jj | -->
<!-- | [Standards](https://adacovex.readthedocs.io/en/latest/reference/standards.html) | DO-178C / ISO 26262 / IEC 62304 abstraction, per-level criteria | -->
<!-- | [HLR Index](https://adacovex.readthedocs.io/en/latest/HLR.html) | High-level requirements traceability index | -->
<!-- | [LLR Mapping](https://adacovex.readthedocs.io/en/latest/LLR.html) | Low-level requirement-to-HLR mapping | -->
<!-- | [Proving and Writing Proofs](https://adacovex.readthedocs.io/en/latest/how-to/proving.html) | How proving works, SPARK contracts, proof patches for vendored deps | -->
<!-- | [Architecture](https://adacovex.readthedocs.io/en/latest/explanation/architecture.html) | Design decisions, patches, toolkit resolution, overflow contract | -->
<!-- | [Developer Guide](https://adacovex.readthedocs.io/en/latest/how-to/developer-guide.html) | Codebase structure and repo setup for contributors | -->
<!-- | [API Reference](https://adacovex.readthedocs.io/en/latest/api-docs/index.html) | Auto-generated package API docs (developers / auditors) | -->
<!-- | [Docstring Spec](https://adacovex.readthedocs.io/en/latest/api-docs/adacovex-docstring-spec.html) | Annotation format, placement, conventions | -->
<!-- | [Test Format](https://adacovex.readthedocs.io/en/latest/api-docs/adacovex-test-format.html) | Supported test-result output format | -->
<!-- | [Site Transparency](https://adacovex.readthedocs.io/en/latest/site-transparency.html) | Search, traffic analytics, advertising, and the flyout menu on the deployed manual | -->
<!-- | [Changelog](https://adacovex.readthedocs.io/en/latest/changelogs/index.html) | Release history | -->
<!-- | [CI/CD](https://adacovex.readthedocs.io/en/latest/how-to/ci-cd.html) | GitHub Action, workflows, release bundling | -->
<!-- | [LLM usage](https://adacovex.readthedocs.io/en/latest/explanation/llm-usage.html) | AI disclosure, trust, how LLM agents work under AGENTS.md | -->

## Installing adacovex

Declare `covex` in your project's `alire-dev.toml`, run `alr install covex`, or
download a release bundle and build from source.
[Installation](https://adacovex.readthedocs.io/en/latest/how-to/installation.html)
covers each route and the man-page sync.

<!-- ## CLI reference -->

<!-- ``` -->
<!-- adacovex [options] -->
<!-- adacovex sbom [--format=cyclonedx-json|spdx-json|md] [--out=PATH] -->
<!--            [--standard=NAME|--dal=LEVEL|--asil=LEVEL|--class=LEVEL] -->
<!-- adacovex prove [-t=PATH] [prove options] -->
<!-- adacovex status [-t=PATH] -->
<!-- adacovex man [--check|--force] [--dir=PATH] -->
<!-- adacovex complexity [-t=PATH] -->
<!-- ``` -->

<!-- Shorthands read well interactively: `-t` (`--target`), `-m` (`--manifest`), -->
<!-- `-s` (`--serve`), `-p` (`--port`), `-c` (`--cache`), `-b` -->
<!-- (`--compare-base`), `-d` (`--coverage-delta`), `-l` (`--level`, the GNATprove -->
<!-- proof level), `-r` (`--require-proof`), and `-j` (`--jobs`). `--standard=` -->
<!-- also takes a combined tier token, so `--standard=asil-b` means `--asil=B`. -->

<!-- The full flag table (defaults, modes, `--require-*` CI gates, strict vs relaxed -->
<!-- mode, exit codes, `help [TOPIC]`, and the `man`/`tldr` subcommands) lives in -->
<!-- [CLI reference](https://adacovex.readthedocs.io/en/latest/reference/cli-reference.html). -->

<!-- ## Examples -->

<!-- ```bash -->
<!-- adacovex --target=.                                 # self-assessment -->
<!-- adacovex --target=. --standard=all                  # badges for every standard -->
<!-- adacovex --target=. --serve                         # web dashboard at :8080 -->
<!-- adacovex --target=. --compare-base=HEAD             # differential assessment -->
<!-- adacovex prove --target=.                           # run gnatprove, then assess -->
<!-- adacovex sbom --format=cyclonedx-json --target=.    # proof-aware SBOM -->
<!-- adacovex status --target=.                          # toolkit + platform report -->
<!-- adacovex complexity --target=.                      # cyclomatic complexity check -->
<!-- ``` -->

<!-- ## Target project requirements -->

<!-- To run adacovex against a project it needs Ada sources, GNATprove output -->
<!-- (`gnatprove.out`), a test-summary file, and (for DAL assessment) an -->
<!-- `docs/compliance/HLR.md` document. Missing data shows `N/A`; DAL checks that -->
<!-- depend on it report `Unmet`. Full requirements and the file-discovery rules are -->
<!-- in [target projects](https://adacovex.readthedocs.io/en/latest/reference/target-projects.html). -->

<!-- ## Docstrings and patches -->

<!-- Subprograms are documented with `--  @param` / `--  @return` annotations -->
<!-- ([full spec](https://adacovex.readthedocs.io/en/latest/api-docs/adacovex-docstring-spec.html)); -->
<!-- strict mode requires 100% coverage. For vendored code you cannot modify, patch -->
<!-- files at `<target>/.adacovex/patches/` overlay docstrings and **SPARK proof -->
<!-- aspects** (`SPARK_Mode`, `Pre`, `Post`, `Global`): the `prove` subcommand -->
<!-- merges them into a patched tree copy and proves the vendored dependencies -->
<!-- against their contracts. See -->
<!-- [Architecture -- Patch System](https://adacovex.readthedocs.io/en/latest/explanation/architecture.html#patch-system). -->

<!-- ## Compliance levels -->

<!-- The same evidence (proof level, passing tests, HLR traceability) is re-labelled -->
<!-- for three functionally-equivalent safety standards. Pick a level with a -->
<!-- standard's own naming, or pass `--standard=all` to run one assessment at the -->
<!-- shared tier and emit badges for all three: -->

<!-- | Standard | Level flag | Levels | Example | -->
<!-- |----------|-----------|--------|---------| -->
<!-- | DO-178C (avionics) | `--dal=` | A, B, C, D, E | `--dal=C` = DAL-C | -->
<!-- | ISO 26262 (automotive) | `--asil=` | A, B, C, D, QM | `--asil=B` = ASIL B | -->
<!-- | IEC 62304 (medical) | `--class=` | A, B, C | `--class=A` = Class A | -->

<!-- The evidence is identical across standards; only the integrity-level label -->
<!-- changes. Full tier mapping and per-level criteria: -->
<!-- [Standards](https://adacovex.readthedocs.io/en/latest/reference/standards.html). -->

<!-- ## Development -->

<!-- `just check` runs the full quality gate (cheap static gates first, then build, -->
<!-- test, prove, doc, sbom, then tree-wide count-sync checks). Other targets -->
<!-- include `build`, `test`, `prove`, `doc`, `sbom`, `fmt`, `run-self`, -->
<!-- `run-ada-crdt`, `bump-version`, `release`, and `clean`. -->

<!-- Run `just help` or see [AGENTS.md](https://github.com/bladeacer/adacovex/blob/main/AGENTS.md) for the full table. AI tools were -->
<!-- used during development; why the code is still trustworthy: -->
<!-- [LLM usage](https://adacovex.readthedocs.io/en/latest/explanation/llm-usage.html). -->

<!-- ## CI/CD -->

<!-- A composite GitHub Action (`./action.yml`) plus `ci.yml`, `pr-check.yml`, and -->
<!-- `release.yml` workflows cover the `--standard=all` self-assessment, the native -->
<!-- test suite, the PR docstring-coverage gate, and releases. -->

<!-- Action inputs/outputs, result caching, and release bundling: -->
<!-- [CI/CD](https://adacovex.readthedocs.io/en/latest/how-to/ci-cd.html). -->

<!-- ## Verification -->

<!-- | Check | Command | Requirement | -->
<!-- |-------|---------|-------------| -->
<!-- | Unit tests | `just test` | 2711/2711 passing | -->
<!-- | Self-assessment | `just run-self` | 100% docs, Gold, DAL-C Achieved | -->
<!-- | SPARK proof | `just prove` | Gold (1237 VCs, 0 unproved under gnatprove 16.1.0) | -->
<!-- | Ada_CRDT regression | `just run-ada-crdt` | 100% docs, DAL-C (strict mode) | -->

<!-- See [changelogs](https://adacovex.readthedocs.io/en/latest/changelogs/index.html) for full release notes. -->

## Requirements

### Prebuilts

- **Alire >= 2.0** or prebuilt release binary.
- **GNAT compiler** (managed by Alire).
- **GNATprove** (dynamically resolved at run time when using `adacovex prove`).

### Build from Source

- **Python 3** (required at **build time only** to bundle the dashboard and offline manual via `tools/gen-dashboard.py` and `tools/gen-docs.py`; release binaries have no Python dependency).
- **gnatdoc_bin** & **gnatformat_bin** (dev dependencies managed by Alire for `just doc` / `just fmt`).

## Swapping the GNAT compiler (LLVM backend)

See [swapping the GNAT compiler](https://adacovex.readthedocs.io/en/latest/explanation/architecture.html#swapping-the-gnat-compiler-llvm-backend)
for Alire-managed and system-installed GNAT LLVM options and caveats.

## Credits

Third-party attributions, licences, and bundled-asset notices: see
[Credits](https://adacovex.readthedocs.io/en/latest/CREDITS.html) and
[third-party notices](https://adacovex.readthedocs.io/en/latest/THIRD_PARTY_NOTICES.html).

## License

Apache-2.0 -- see [LICENSE](https://github.com/bladeacer/adacovex/blob/main/LICENSE) for details.
