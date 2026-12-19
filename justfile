# adacovex task runner (just).
#
# Every recipe delegates to tools/tasks.py, which owns the logic that used to
# live inline in the Makefile.  Run `just help` (or just `just`) for the task
# list, or `just <task>`.  The list shows the main tasks in groups; the gate
# and sync recipes that back `just gates`, `just sync`, and `just check` stay
# callable by name but stay out of the list.  Environment variables pass
# through, so `VERSION=1.59.0 just release` and `CHECK=1 just description`
# work.
#
# The Makefile is kept as a thin compatibility shim that calls the same
# Python tasks; `just` is the primary developer runner.

# The docs-bundling virtualenv.  sphinx, myst-parser, and furo are dev-only
# and live in .venv.  Their single source is pyproject.toml
# ([project].dependencies); `just requirements` renders it into the committed
# requirements.txt, and the `requirements sync` gate fails when the two
# drift.  Recipes that build or serve the manual put .venv on PATH first, so
# tools/gen-docs.py finds sphinx-build; every other recipe runs with the
# system interpreter.  The path is absolute: a Python 3.13 interpreter started
# from a relative venv path reports sys.prefix as the relative `.venv` and
# <frozen site> prints a RuntimeWarning about it.
venv-bin := justfile_directory() / (if os() == "windows" { ".venv/Scripts" } else { ".venv/bin" })

# Show the task list with each recipe's description (the default action).
[private]
default:
    @just --list

# Show the task list, grouped by area (mirrors `make help`).
[private]
help:
    @just --list

# Create or refresh the docs-bundling virtualenv.  Bootstrap order when .venv
# is missing: uv when present, else the project's install.sh --python-venv,
# else python3 -m venv; install.sh installs the requirements itself, the
# other two creators leave it to this recipe.  Dependency installation is
# idempotent, so a pre-existing .venv is topped up on every run.
[private]
docs-venv:
    @set -e; SH_DONE=0; \
        if [ ! -d .venv ]; then \
            if command -v uv >/dev/null 2>&1; then \
                echo "docs-venv: creating .venv with uv"; \
                uv venv --python 3.13 .venv; \
            elif [ -f install.sh ]; then \
                echo "docs-venv: creating .venv with install.sh --python-venv"; \
                bash install.sh --python-venv .venv; SH_DONE=1; \
            else \
                echo "docs-venv: creating .venv with python3 -m venv"; \
                PYEXE="$(command -v python3 || command -v python)"; \
                "$PYEXE" -m venv .venv; \
            fi; \
        fi; \
        if [ "$SH_DONE" = 1 ]; then exit 0; fi; \
        PYBIN=.venv/bin/python; [ -x "$PYBIN" ] || PYBIN=.venv/Scripts/python.exe; \
        if command -v uv >/dev/null 2>&1; then \
            uv pip install --python .venv -r requirements.txt; \
        else \
            "$PYBIN" -m pip install --quiet -r requirements.txt; \
        fi

# Regenerate requirements.txt from pyproject.toml (CHECK=1 verifies only).
[private]
requirements:
    @python3 tools/tasks.py requirements

# Build the project (adacovex + test_runner, covex alias).
[group('core')]
build: docs-venv
    @PATH="{{venv-bin}}:$PATH" python3 tools/tasks.py build

# Build and run the native test suite.
[group('core')]
test:
    @python3 tools/tasks.py test

# Run the SPARK proof (Platinum gate) and refresh the SVG badges.
[group('core')]
prove:
    @python3 tools/tasks.py prove

# The single everything-check entry point.
[group('core')]
check: docs-venv
    @PATH="{{venv-bin}}:$PATH" python3 tools/tasks.py check

# Run `check` without the build, test, gnatprove, and SPARK gates.
[group('core')]
check-lite: docs-venv
    @PATH="{{venv-bin}}:$PATH" python3 tools/tasks.py check-lite

# Format the Ada sources with gnatformat.
[group('core')]
fmt:
    @python3 tools/tasks.py fmt

# Run the assessment against adacovex itself.
[group('core')]
run-self:
    @python3 tools/tasks.py run-self

# Run the assessment against ../Ada_CRDT.
[group('core')]
run-ada-crdt:
    @python3 tools/tasks.py run-ada-crdt

# Remove build artifacts.
[group('core')]
clean:
    @python3 tools/tasks.py clean

# Generate the API docs (gnatdoc + rst2md).
[group('docs')]
doc:
    @python3 tools/tasks.py doc

# Build the bundled offline manual (needs the docs venv).
[group('docs')]
book: docs-venv
    @PATH="{{venv-bin}}:$PATH" python3 tools/tasks.py book

# Generate the API docs and the bundled offline manual in one step.
[group('docs')]
docs: doc book

# Install the man page into the local man database.
[group('docs')]
man:
    @python3 tools/tasks.py man

# Build and serve the docs with live rebuilds at http://localhost:8000 (development only).
[group('docs')]
docs-watch: docs-venv
    @PATH="{{venv-bin}}:$PATH" python3 tools/tasks.py docs-watch

# Build and serve the rendered manual at http://localhost:8000.
[group('docs')]
docs-serve: docs-venv
    @PATH="{{venv-bin}}:$PATH" python3 tools/tasks.py docs-serve

# Build and serve the manual at http://localhost:8000.
[group('docs')]
book-serve: docs-venv
    @PATH="{{venv-bin}}:$PATH" python3 tools/tasks.py book-serve

# Run every cheap quality gate in one pass (the static half of `just check`).
[group('quality')]
gates:
    @python3 tools/tasks.py gates

# Run cli-e2e then the Playwright dashboard tests.
[group('quality')]
e2e:
    @python3 tools/tasks.py e2e

# Docstring-coverage gate between the latest two release tags.
[group('quality')]
coverage-gate:
    @python3 tools/tasks.py coverage-gate

# Cyclomatic-complexity and LOC gate.
[group('quality')]
complexity-check:
    @python3 tools/tasks.py complexity-check

# Report the hand-written pages that still need a rewrite.
[group('quality')]
rewrite-check:
    @python3 tools/tasks.py rewrite-check

# Benchmark the pipeline and the prove subcommand.
[group('performance')]
bench:
    @python3 tools/tasks.py bench

# Profile the binary with perf and strace.
[group('performance')]
perf-bench:
    @python3 tools/tasks.py perf-bench

# Measure the release shapes and refresh the generated docs/stats tables.
[group('performance')]
perf-report:
    @python3 tools/tasks.py perf-report

# Run every sync task.
[group('release')]
sync:
    @python3 tools/tasks.py sync

# Generate the proof-aware SBOM (sbom.json).
[group('release')]
sbom:
    @python3 tools/tasks.py sbom

# Regenerate the committed compliance reports.
[group('release')]
compliance:
    @python3 tools/tasks.py compliance

# Bump the version across the manifests and changelog (VERSION=x.y.z as an
# environment variable: `VERSION=x.y.z just bump-version`).
[group('release')]
bump-version:
    @python3 tools/tasks.py bump-version

# Build, verify, prove, tag, and push a release (VERSION=x.y.z as an
# environment variable: `VERSION=x.y.z just release`, DRY_RUN=1).
[group('release')]
release:
    @python3 tools/tasks.py release

# Publish to the Alire community index.
[group('release')]
publish:
    @python3 tools/tasks.py publish

# Dry-run of the publish step.
[group('release')]
test-publish:
    @python3 tools/tasks.py test-publish

# --- Individual gate and sync recipes -------------------------------------
# These stay callable by name but are hidden from the task list.  Run
# `just gates` for every cheap gate, `just sync` for every sync task, and
# `just check` for the complete CI gate.

# Fail when the config keys, the CLI flags, and the configuration page drift.
[private]
config-parity-check:
    @python3 tools/tasks.py config-parity-check

# Fail when the GitHub Action drifts from the base CLI option set.
[private]
action-parity-check:
    @python3 tools/tasks.py action-parity-check

# Fail when a CLI flag, server route, or page is missing from the user docs.
[private]
docs-coverage-check:
    @python3 tools/tasks.py docs-coverage-check

# Fail when the help/man/tldr/cli-reference/completion surfaces drift.
[private]
surface-parity-check:
    @python3 tools/tasks.py surface-parity-check

# Regenerate the AGENTS.md source tree.
[private]
agents-tree:
    @python3 tools/tasks.py agents-tree

# Sync the VC count and SPARK level from gnatprove.out.
[private]
proof-status:
    @python3 tools/tasks.py proof-status

# Sync the test counts from docs/test_result.md.
[private]
test-count:
    @python3 tools/tasks.py test-count

# Fail when the diagnostics matrix, Fix_Hint, and fixtures drift.
[private]
diagnostics-coverage-check:
    @python3 tools/tasks.py diagnostics-coverage-check

# Regenerate the AGENTS.md documentation tree from the docs pages.
[private]
docs-tree:
    @python3 tools/tasks.py docs-tree

# Validate the changelog format.
[private]
changelog-check:
    @python3 tools/tasks.py changelog-check

# Dashboard CSS 4px spacing gate.
[private]
csslint-check:
    @python3 tools/tasks.py csslint-check

# Verify all source files are pure ASCII.
[private]
ascii-check:
    @python3 tools/tasks.py ascii-check

# Check the user documentation rules.
[private]
docs-check:
    @python3 tools/tasks.py docs-check

# Paragraph-splitter gate.
[private]
para-split-check:
    @python3 tools/tasks.py para-split-check

# Structural check of the in-repo tldr page.
[private]
tldr-check:
    @python3 tools/tasks.py tldr-check

# Run the upstream tldr-lint when it is installed.
[private]
tldr-lint:
    @python3 tools/tasks.py tldr-lint

# Verify every link in the bundled offline manual resolves.
[private]
book-links-check: docs-venv
    @PATH="{{venv-bin}}:$PATH" python3 tools/tasks.py book-links-check

# Verify every markdown link resolves.
[private]
link-check:
    @python3 tools/tasks.py link-check

# Run the tools unit tests.
[private]
tools-check:
    @python3 tools/tasks.py tools-check

# Fail on any SPARK_Mode (Off) outside the two exempt packages.
[private]
spark-off-check:
    @python3 tools/tasks.py spark-off-check

# Fail when a manifest, spec, binary, or SBOM names a different version.
[private]
version-consistency-check:
    @python3 tools/tasks.py version-consistency-check

# Sync the crate description into every manifest (CHECK=1 verifies only).
[private]
description:
    @python3 tools/tasks.py description

# Check the test layout: one test root, real fixture projects, no inline
# project heredocs in a workflow.
[private]
test-layout-check:
    @python3 tools/tasks.py test-layout-check

# Fail when a test carries a POSIX-only literal or shell idiom.
[private]
portability-check:
    @python3 tools/tasks.py portability-check

# Fail when a public spec subprogram nothing in the tree uses.
[private]
unused-check:
    @python3 tools/tasks.py unused-check

# Run the CLI end-to-end checks.
[private]
cli-e2e:
    @python3 tools/tasks.py cli-e2e

# Prove the generated broken/fixed fixture projects and check the diagnostics.
[private]
prove-e2e:
    @python3 tools/tasks.py prove-e2e
