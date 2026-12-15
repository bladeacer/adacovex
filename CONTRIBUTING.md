# Contributing to adacovex

Welcome! We are excited that you wish to contribute to adacovex. Before you
start, please take a moment to read and understand our
[Code of Conduct](CODE_OF_CONDUCT.md).

By contributing, you **agree to abide by its terms.**

**New to the codebase?** Read the
[Contributor guide: codebase structure and setup](docs/how-to/developer-guide.md)
first -- it tours the source layout, explains how to set up a development
environment, and shows where each kind of change lives.

## Ways to contribute

Code is not the only thing you can contribute. Contributions in the form of
fixing typos, improving docs, triaging issues, reviewing pull requests, and
sharing your opinion on issues are all appreciated.

## Issues

- Before opening a new issue, look for existing issues (even closed ones).
- Do not needlessly bump issues.
- If you are reporting a bug, include as much information as possible:
  the exact `adacovex` command line, the target project layout, the
  OS / Alire / GNAT toolchain versions, and any output. Ideally include a
  minimal test case that reproduces the bug.
- If the bug involves a security issue or sensitive data (PII), do not post
  it in a public issue -- follow the
  [Security Report template](.github/ISSUE_TEMPLATE/security_report.md) and
  contact the maintainer directly.

## Changelog format

Each release gets one file at `docs/changelogs/adacovex-<version>.md`, linked
from [docs/changelogs/index.md](docs/changelogs/index.md) under the
`<!-- CHANGELOG_LIST -->` marker (newest first). The format is enforced by
`just changelog-check` (`tools/check-changelogs.py`) and every release
changelog must pass it:

```
# adacovex <version>
<blank>
Date: _YYYY-MM-DD_
<blank>
Version bumped <old> -> <new>.
<blank>
## Changes          -- `### C#:` numbered subsections, one per change
## Fixes            -- `### H#:` numbered subsections (omit if none)
## Test Suite       -- suite size + what changed
## Proof Results    -- SPARK level, VC totals, invocation
## Traceability     -- new HLRs + tags covering changes
```

Enforced rules:

- Line 1 is exactly `# adacovex X.Y.Z`, line 3 exactly `Date:
  _YYYY-MM-DD_`, and line 5 exactly `Version bumped A.B.C -> X.Y.Z.`; the
  target version in the `Version bumped` line must equal the file's own
  version.
- Only the five sections above are allowed, in this order: `## Test Suite`,
  `## Proof Results`, and `## Traceability` are mandatory, and
  `## Traceability` must be the last section.
- At least one of `## Changes` / `## Fixes` is required.
- `## Changes` and `## Fixes` use sequentially numbered subsections
  (`### C1:`..`### Cn:` / `### H1:`..`### Hn:`), each with a short
  bold-worthy title, then prose -- no bare bullet lists.
- Files are pure ASCII; list items indented under a heading use exactly
  three spaces (never 4+).
- `## Proof Results` states the SPARK level (Stone..Platinum), the exact VC
  totals (e.g. `1237/1237 VCs proved across 83 analyzed units`), and calls out
  whether any proof metrics changed.
- `## Traceability` lists any new HLRs by tag name and package, then the
  existing `-- HLR-*` tags covering the changed packages.
- `just bump-version` (`VERSION=x.y.z`) scaffolds a new changelog in the
  canonical format (with the previous version detected from the existing
  changelogs); fill in the `### C1:` subsection, keep the section headings
  and numbering style identical across releases, and run
  `just changelog-check` before opening a pull request.

## Commit messages

adacovex uses Conventional Commits: `<type>(<scope>): <description>`.
Keep the subject up to 72 characters, start with a verb, end it without
a full stop, and use British English. The scope names the component the
change serves. Never invent a scope, and add its table row first in a
`chore:` commit of its own.

The type table, the component scope table, the full rules, and the
suggest-a-message workflow live in the deployed documentation:
[Commit messages](https://adacovex.readthedocs.io/en/latest/reference/commits.html).
One component per commit: split the rest, explain why the change was
needed, and never repeat what the diff shows.

## Pull requests

Pull requests should follow the following conventions.

- Adhere to the existing directory structure under `src/` (see the
  architecture tree in AGENTS.md) and the existing code style.
- Ada 2012 / SPARK 2014 only, and zero-dependency: no library dependencies
  beyond the GNAT runtime.
- Keep the SPARK proof complete: run `just prove` and make sure the VC
  counts match [docs/explanation/proof/16.1.0-ledger.md](docs/explanation/proof/16.1.0-ledger.md)
  (1237 VCs, 0 unproved under gnatprove 16.1.0).
- Keep docstring coverage at 100% (strict mode, cannot be disabled):
  `just run-self` must show Gold, 100% docs, and DAL-C Achieved.
- Platinum is the target, not the current level: it also requires full proof
  coverage (every subprogram the SPARK coverage report assesses proved), and
  the deliberate `SPARK_Mode (Off)` units keep the tree at Gold.
- If you add or change behavior, extend the native test suite in `src/tests/`
  (2711 tests across 30 categories) and run `just test`.
- Keep all source files pure ASCII: `just ascii-check`.
- If a new CLI flag is added, mirror it as a matching GitHub Action input in
  `./action.yml` and document it in `docs/reference/cli-reference.md` and the README
  (see AGENTS.md, "GitHub Action = base-CLI feature parity").
- When adding a release changelog, follow the format above and pass
  `just changelog-check`.
- Only edit the parts of the source code where necessary; do not add
  editor-specific metafiles (put those in your own global `.gitignore`).
- Test if the added features or fixes work as intended, and check for typos.

### Prerequisites

- If the changes are large or breaking, open an issue discussing it first.
- Do not open a pull request if you don't plan to see it through. Maintainers
  waste a lot of time giving feedback on pull requests that eventually go
  stale.
- Do not do unrelated changes.
- Do not be sloppy. I expect you to do your best.
- Double-check your contribution by going over the diff of your changes
  before submitting a pull request. It is a good way to catch bugs/typos and
  find ways to improve the code.

## Submission

- Give the pull request a clear title and description. It is up to you to
  convince the maintainers why your changes should be merged.
- If the pull request fixes an issue, reference it in the pull request
  description using the syntax `Fixes #123`.
- Make sure the "Allow edits from maintainers" checkbox is checked. That way
  I can make certain minor changes myself, allowing your pull request to be
  merged sooner.

## Review

- Push new commits when doing changes to the pull request. Do not squash as
  it makes it hard to see what changed since the last review.
- It is better to present solutions than just asking questions.
- Review the pull request diff after each new commit. It is better that you
  catch mistakes early than the maintainers pointing it out and having to go
  back and forth.
- Be patient. Maintainers often have a lot of pull requests to review. Feel
  free to bump the pull request if you haven't received a reply in a couple
  of weeks. (Hopefully not)
- And most importantly, have fun!

## Unit tests

Native (zero-dependency) framework (`Adacovex.Test_Support`, no AUnit). Source:
`src/tests/`; entry point `test_runner.adb` (builds as `bin/test_runner`).
`just test` builds and runs the suite and writes results to
[docs/test_result.md](docs/test_result.md) in a Markdown table format
adacovex itself parses. The Python end-to-end suites live under
`src/tests/e2e/`, and their fixture projects live under
`src/tests/projects/`. `just test-layout-check` fails when a fixture is not a
real project, a workflow writes one inline, or an SBOM ecosystem fixture and
its support-table row in [docs/how-to/sbom.md](docs/how-to/sbom.md) disagree.
`just unused-check` fails when a subprogram declared in a package spec is
named nowhere else in the tree.

Committed test data lives under `src/tests/fixtures/`. The SBOM ecosystem
suite keeps one **mini project per language** there
(`src/tests/fixtures/ecosystems/<ecosystem>/`): a real manifest, a source
file, and a README that states what the project pins. The suite copies
them into a temporary vendor tree and asserts the parsed name, version,
licence, PURL type, and language, then reads the five projects that
declare root dependencies as root projects. A new ecosystem row needs a
fixture, so the claim "this language is supported" is always backed by a
project a reader can open.

`src/tests/fixtures/lockfiles/` holds one lockfile per resolution dialect.
The suite copies each one beside a temporary manifest and asserts the
transitive components it resolves, so a new lockfile row needs a lockfile
fixture in the same change.

| Category | Tests |
|----------|-------|
| Types conversions | 72 |
| DAL compliance | 23 |
| Source scanner | 104 |
| GNATprove parser | 93 |
| Test-result parser | 55 |
| CLI config | 441 |
| SVG renderer | 161 |
| HTML/Markdown renderers | 58 |
| SBOM generator | 580 |
| Result cache | 56 |
| IR synthesis | 42 |
| Man page renderer | 136 |
| VCS support | 37 |
| Server routing | 184 |
| Proof patches | 35 |
| Timezone + ANSI | 73 |
| Complexity check | 28 |
| Opt-out markers | 20 |
| Dir cache | 29 |
| Diff reports | 36 |
| Prove runner | 156 |
| SPARK coverage | 18 |
| ANSI terminal report | 49 |
| CPU and jobs | 24 |
| HLR/LLR parsing | 33 |
| Completion scripts | 24 |
| Platform paths | 54 |
| Install method | 23 |
| tldr installer | 48 |
| Test support | 19 |
| **Total** | **2711** |
