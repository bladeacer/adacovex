# Thin compatibility shim.
#
# The task logic now lives in tools/tasks.py, which both this Makefile and the
# `justfile` call.  `just <task>` is the primary developer runner; this shim
# keeps every existing `make <task>` reference (CI workflows, docs, muscle
# memory) working.  A target is added here only when it is added to
# tools/tasks.py, so the two front ends never drift.
#
# Environment variables pass through unchanged: `make release VERSION=1.59.0`,
# `make description CHECK=1`, and `make release DRY_RUN=1` behave as before.

.PHONY: help build man test prove fmt doc book docs book-serve docs-serve \
        clean run-self run-ada-crdt ascii-check spark-off-check bump-version \
        docs-watch coverage-gate release publish test-publish agents-tree \
        sbom compliance \
        description proof-status test-count docs-tree docs-tree-check \
        link-check requirements changelog-check action-parity-check \
        config-parity-check docs-coverage-check diagnostics-coverage-check \
        surface-parity-check tools-check test-layout-check portability-check \
        unused-check rewrite-check \
        bench perf-bench perf-report complexity-check csslint-check \
        version-consistency-check version-source-check sync docs-check \
        para-split-check tldr-check tldr-lint book-links-check cli-e2e \
        prove-e2e e2e check check-lite gates

.DEFAULT_GOAL := help

# List the main tasks in groups (tools/tasks.py --list).
help:
	@python3 tools/tasks.py --list

build:
	@python3 tools/tasks.py build

man:
	@python3 tools/tasks.py man

test:
	@python3 tools/tasks.py test

prove:
	@python3 tools/tasks.py prove

fmt:
	@python3 tools/tasks.py fmt

doc:
	@python3 tools/tasks.py doc

book:
	@python3 tools/tasks.py book

docs:
	doc book

docs-watch:
	@python3 tools/tasks.py docs-watch

gates:
	@python3 tools/tasks.py gates

check-lite:
	@python3 tools/tasks.py check-lite

rewrite-check:
	@python3 tools/tasks.py rewrite-check

unused-check:
	@python3 tools/tasks.py unused-check

config-parity-check:
	@python3 tools/tasks.py config-parity-check

docs-tree-check:
	@python3 tools/tasks.py docs-tree-check

version-source-check:
	@python3 tools/tasks.py version-source-check

book-serve:
	@python3 tools/tasks.py book-serve

docs-serve:
	@python3 tools/tasks.py docs-serve

clean:
	@python3 tools/tasks.py clean

run-self:
	@python3 tools/tasks.py run-self

run-ada-crdt:
	@python3 tools/tasks.py run-ada-crdt

ascii-check:
	@python3 tools/tasks.py ascii-check

spark-off-check:
	@python3 tools/tasks.py spark-off-check

bump-version:
	@python3 tools/tasks.py bump-version

coverage-gate:
	@python3 tools/tasks.py coverage-gate

release:
	@python3 tools/tasks.py release

publish:
	@python3 tools/tasks.py publish

test-publish:
	@python3 tools/tasks.py test-publish

agents-tree:
	@python3 tools/tasks.py agents-tree

sbom:
	@python3 tools/tasks.py sbom

compliance:
	@python3 tools/tasks.py compliance

description:
	@python3 tools/tasks.py description

requirements:
	@python3 tools/tasks.py requirements

proof-status:
	@python3 tools/tasks.py proof-status

test-count:
	@python3 tools/tasks.py test-count

docs-tree:
	@python3 tools/tasks.py docs-tree

link-check:
	@python3 tools/tasks.py link-check

changelog-check:
	@python3 tools/tasks.py changelog-check

action-parity-check:
	@python3 tools/tasks.py action-parity-check

docs-coverage-check:
	@python3 tools/tasks.py docs-coverage-check

diagnostics-coverage-check:
	@python3 tools/tasks.py diagnostics-coverage-check

test-layout-check:
	@python3 tools/tasks.py test-layout-check

portability-check:
	@python3 tools/tasks.py portability-check

surface-parity-check:
	@python3 tools/tasks.py surface-parity-check

tools-check:
	@python3 tools/tasks.py tools-check

bench:
	@python3 tools/tasks.py bench

perf-bench:
	@python3 tools/tasks.py perf-bench

perf-report:
	@python3 tools/tasks.py perf-report

complexity-check:
	@python3 tools/tasks.py complexity-check

csslint-check:
	@python3 tools/tasks.py csslint-check

version-consistency-check:
	@python3 tools/tasks.py version-consistency-check

sync:
	@python3 tools/tasks.py sync

docs-check:
	@python3 tools/tasks.py docs-check

para-split-check:
	@python3 tools/tasks.py para-split-check

tldr-check:
	@python3 tools/tasks.py tldr-check

tldr-lint:
	@python3 tools/tasks.py tldr-lint

book-links-check:
	@python3 tools/tasks.py book-links-check

cli-e2e:
	@python3 tools/tasks.py cli-e2e

prove-e2e:
	@python3 tools/tasks.py prove-e2e

e2e:
	@python3 tools/tasks.py e2e

check:
	@python3 tools/tasks.py check
