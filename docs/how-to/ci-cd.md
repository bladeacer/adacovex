# adacovex CI/CD

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: how-to.
- ¬ Home page for CI/CD: composite action mirrors the base CLI option set; quick-start workflow examples for GitHub Actions and GitLab CI.
- ¬ Maps action inputs to GitLab CI variables and explains portability to other CI systems.
- ¬ Proof annotations: unproved findings print inline GitHub ::error file=... annotations inside Actions.
- ¬ Links to the composite action, workflow internals, release bundling, and the action-parity gate.
-->

## GitHub Actions

The composite action at `./action.yml` mirrors the base CLI. CI can drive every
assessment feature the same way the binary does.

### Quick start

```yaml
# .github/workflows/adacovex.yml
on:
  push:
    branches: [main]
  pull_request:

jobs:
  adacovex:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: bladeacer/adacovex@v1
        with:
          target: .
          standard: all          # DO-178C + ISO 26262 + IEC 62304
          require-spark: Gold
          require-docstrings: 100
          require-tests: 2711
          run-tests: true
          generate-sbom: true
```

This job builds adacovex. It runs the target's native tests and the full
assessment. It gates on Gold [SPARK](../glossary/ste100/ada-terms.md#technical-name-spark), 100% docstring coverage, and the test
count the target declares. On failure, the job publishes
`adacovex-assessment` artifacts and Markdown summaries.

### Coverage delta gate

Use `--coverage-delta` to fail changes that drop docstring coverage, on a pull
request against its base branch and on a release against the previous release
tag:

```yaml
# .github/workflows/pr-coverage.yml
on:
  pull_request:

jobs:
  coverage-delta:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
      - uses: bladeacer/adacovex@v1
        with:
          target: .
          coverage-delta: ${{ github.event.pull_request.base.sha }}
```

The bundled `release.yml` runs the same check against the previous release tag
before it publishes, so a release cannot ship a docstring-coverage regression.

### Release workflow

Tag a release. The bundled workflow (`release.yml`) builds the binary, runs
GNATprove, validates the self-assessment, and publishes
`adacovex-vX.Y.Z.tar.gz` plus the composite action bundle. A floating ref
pulls the highest published release that matches it: `@latest` is the highest
version of all, `@v1` the highest `1.x.y`, and `@v1.4` the highest `1.4.y`. Pin
`@vX.Y.Z` to run that exact version.

## GitLab CI

The same inputs map to GitLab CI variables:

```yaml
# .gitlab-ci.yml
adacovex:
  image: ubuntu:latest
  before_script:
    - apt-get update -qq && apt-get install -y -qq curl
    - curl -fsSL https://raw.githubusercontent.com/bladeacer/adacovex/main/install.sh | bash
  script:
    - adacovex --target=. --standard=all --dal=C --require-spark=Gold --require-docstrings=100
  artifacts:
    when: always
    paths:
      - sbom.json
      - docs/badges/*.svg
```

If your runner already has [Alire](../glossary/ste100/identifiers.md#technical-name-alire), replace the `install.sh` step with
`alr install covex gnatprove`.

## Other CI systems

The action is a pure composite of shell steps. It works on any runner that can
run `bash` and install Alire:

1. Install Alire + [GNAT](../glossary/ste100/identifiers.md#technical-name-gnat) (`alr toolchain --install gnat_native`).
2. Download the release bundle or build from source.
3. Run `adacovex --target=.` with the same flags as the GitHub Action
   inputs.

The JSON API (`/api/metrics` when using `--serve`, or `--emit-metrics`) lets
you parse results in any language.

**Action/CLI/docs parity is a feature gate.** CI runs the action-parity
check (`tools/check-action-parity.py`), which fails when the action's inputs
stop mirroring the base CLI option set, and also fails when the `### Inputs`
table below drifts from `action.yml`. See `tools/check-action-parity.py` for
the mapping rules (maintainers run the same check locally via
`just action-parity-check`; see the [developer guide](developer-guide.md)).
A sibling check, `tools/check-config-parity.py`, holds the configuration
keys, the flags, and the [configuration key table](../reference/configuration.md#key-reference)
together.

The `### Inputs` table lives on the [composite action
page](../reference/ci-cd-action.md#inputs), next to the rest of the action detail.

## Proof annotations

When `GITHUB_ACTIONS` is set, each distinct unproved finding is also a GitHub
Actions workflow command:

```
::error file=<path>,line=<line>,col=<column>,title=SPARK proof failed::<kind>
```

The runner marks that line inline in the pull request diff. A location
without a column omits the `col` field. A location the tool cannot split
prints no annotation, so a malformed finding never becomes an empty-file
error.

The composite action runs the binary as a child process and does not clear
the runner environment, so `GITHUB_ACTIONS` reaches it. A local run prints
the text block only. The `prove` end-to-end checks run a broken fixture with
`GITHUB_ACTIONS=true` and assert one annotation per distinct finding.

## Composite action

The action's design, the full `### Inputs` table, the `### Outputs` table, and
its result caching are on [the composite action](../reference/ci-cd-action.md).

The workflows themselves -- the `.github` workflow files, the Markdown
summaries and loud failures, the debugging guide, release version bundling,
floating tags, and the consumer-manifest prerequisites -- are covered on
[CI/CD workflows, summaries, and release bundling](../reference/ci-cd-workflows.md).
`ci-scenario.md` in the repository root records which job runs for each
trigger (pull request, `main` push, version bump, release tag) and which
caching rule applies.
