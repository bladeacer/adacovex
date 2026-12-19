# Contributor guide: repository layout and generated artifacts

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Layout half of the contributor guide: repository tour of src/ and every package directory.
- ¬ Generated artifacts and their generators, including the Ada template specs, API docs, SBOM, and docs bundle.
- ¬ `just docs-serve` builds the Furo site and serves the rendered manual; it leaves the Ada spec alone and stops cleanly on Ctrl+C or Ctrl+D.
- ¬ Test root layout, fixture projects, and the agents-tree map.
- ¬ Keeps the architecture tree in AGENTS.md aligned with the source tree via gen-agents-tree.
- ¬ The U+00AC marker is shared: the prose gates defer a draft page, leave the personal-voice README out for good, and surface parity uses the CLI surfaces, not README prose, as the authoritative description.
-->

This page is the layout half of the [contributor guide](../how-to/developer-guide.md):
the source tree, the execution pipeline, where a change belongs, and which
artifacts are generated rather than edited. Setup, testing, and the proof
discipline are on the [contributor guide](../how-to/developer-guide.md) itself.

## Repository tour

```
src/
|-- adacovex_main.adb              -- CLI entry point: parse -> pipeline -> render -> exit
|-- adacovex.ads                   -- Version constant
|-- core/                          -- config parsing, types, cache, VCS, GNATprove runner, diff
|-- parsers/                       -- input parsing: Ada source, gnatprove.out, tests, manifest, HLR/LLR
|-- renderers/                     -- output: ANSI, HTML dashboard, Markdown, SVG badges, SBOM, man page
|-- compliance/                    -- DO-178C DAL assessment logic
|-- server/                        -- HTTP/1.1 server (4-worker task pool) for --serve
|-- ir/                            -- bounded IR types + future-use synthesiser
`-- tests/                         -- the one test root: native suite, e2e/ suites, projects/ fixtures
resources/dashboard.html           -- the served dashboard's page shell (plain HTML, bundled at build time)
resources/js/book-nav.js           -- the offline manual's shared-sidebar injector (bundled as _static/adacovex-nav.js)
tools/*.py                         -- pure-stdlib Python: doc sync, count sync, generators, validators
tools/taskkit/                     -- task-runner package: common, build, gates, e2e, release, checks
tools/test_*.py                    -- stdlib-unittest domains; tools/tests.py is the runner
docs/                              -- all documentation (this guide, CLI reference, standards, and more)
```

The **execution pipeline** (`adacovex_main.adb`) is the spine of the tool:

```
parse CLI -> scan .ads sources -> apply docstring patches -> compute doc metrics
-> parse gnatprove.out -> parse test results -> assess DAL -> render ANSI report
-> emit SVG badges -> emit Markdown reports -> emit SBOM -> serve dashboard (if --serve)
-> exit code (0 = Achieved)
```

A handful of modes exit before the pipeline: `--help`, `--version`, `man`,
`status`, the differential modes (`--compare-base` / `--coverage-delta`), and
`sbom`.

### Where things live

| You want to... | Look at |
|----------------|---------|
| Understand the CLI flags | `src/core/adacovex-config.ads/.adb` (parser + `help` topics) |
| Add a new flag | Parse it in `adacovex-config.adb`, store it in `CLI_Config`, add a contextual `help` topic |
| Change source scanning | `src/parsers/adacovex-parsers-source.ads/.adb` |
| Add a parser for a new input | New file under `src/parsers/`, wired into the pipeline in `adacovex_main.adb` |
| Add an output format | New renderer under `src/renderers/`, called from the pipeline |
| Change the dashboard page | Edit `resources/dashboard.html` (plain HTML/CSS/JS), then run `tools/gen-dashboard.py` to regenerate `src/adacovex-dashboard_template.ads` |
| Change the offline manual's sidebar | Edit `resources/js/book-nav.js`, then run `just book` to bundle it as `_static/adacovex-nav.js` |
| Change assessment criteria | `src/compliance/adacovex-compliance-dal.adb` (+ the DAL levels doc) |
| Add tests | `src/tests/` -- the native suite, or a category under `src/tests/e2e/`; see the [contributor guide](../how-to/developer-guide.md#testing) |
| Add a fixture project | `src/tests/projects/<name>/` with `alire.toml`, a `.gpr`, `src/`, and a README |
| Regenerate API docs | `just doc` (gnatdoc -> `tools/rst2md.py` -> `docs/api-docs/`) |
| Regenerate the offline manual | `just book` (Sphinx -> `tools/gen-docs.py` -> `src/adacovex-docs_template.ads`) |
| Sync test counts | `just test-count` (reads `docs/test_result.md`, rewrites every anchored count) |
| Sync proof metrics | `just proof-status` |
| Regenerate AGENTS.md blocks | `just agents-tree` (src tree) and `just docs-tree` (docs tree) |
| Defer prose rules on a rewrite draft | `tools/check-rewrite-status.py` owns the U+00AC marker that `check-docs.py` and `para-split.py --check` use; both leave the personal-voice README permanently out of scope, and `check-surface-parity.py` reads no README prose |
| Verify markdown links | `just link-check` |

### API docs and cross-links

`just doc` regenerates `docs/api-docs/` from the `.ads` docstrings via [gnatdoc](../glossary/ste100/identifiers.md#technical-name-gnatdoc) + `tools/rst2md.py`. It produces one page per package plus `index.md`. The six hand-written reference pages are never regenerated. They are the docstring spec, the test formats, the [SPARK levels](../glossary/ste100/proof-terms.md#technical-name-spark-level), and the [DAL](../glossary/ste100/proof-terms.md#technical-name-design-assurance-level-dal), [ASIL](../glossary/ste100/proof-terms.md#technical-name-asil), and Class level pages.

gnatdoc does not copy a subprogram or type description into its RST directives, so `tools/rst2md.py` reads the prose of each `.ads` docstring itself and renders it as the item description. The tool fails the run when a rendered item has no description, an empty parameter row, or an empty Returns line. A new public type or subprogram therefore needs a one-line description in its docstring, or `just doc` reports it and exits non-zero.

Cross-links between the generated package pages and the reference pages live in `tools/rst2md.py`. `GUIDE_PAGES` builds the index's "Guides" section. `PACKAGE_GUIDES` builds the per-package "See also" lines. They do **not** live in the `.ads` comments: gnatdoc parses comment text as RST and drops markdown link URLs. To add a package cross-link, extend `PACKAGE_GUIDES` in `tools/rst2md.py`. Then run `just doc` and `just link-check`.

### Offline manual and Read the Docs

`docs/` is a Sphinx project (`docs/conf.py` with the Furo theme, using the MyST parser so every page stays Markdown). Read the Docs builds the public site from it (`.readthedocs.yaml`, `sphinx.configuration: docs/conf.py`); the same docs are bundled into the binary as the offline manual. When you add, move, or rename a doc page, update the relevant `{toctree}` in `docs/index.md` in the same change. Then run `just book` (regenerates `src/adacovex-docs_template.ads`), `just link-check`, and `just docs-check`. `just book-serve` builds with Sphinx and serves the built site locally. `just docs-serve` also serves the rendered site, but it leaves the embedded Ada spec alone and stops cleanly when you press Ctrl+C or Ctrl+D.

`just docs-watch` builds the Sphinx site, rebuilds it when a page changes, and serves it on a local port, without regenerating the embedded Ada spec. It is a development task only.

### Building the manual

- `just book` runs `tools/gen-docs.py`, which first runs `sphinx-build -b
  html docs docs/_build/html` (when sphinx-build is on PATH) and then bundles
  the built site into `src/adacovex-docs_template.ads` (keeping Sphinx's own
  search machinery -- searchindex.js, searchtools.js, the stemmers -- so the
  bundled manual is searchable offline and the committed spec never churns
  its asset names). The docs build dependencies (sphinx + myst-parser +
  furo) are single-sourced in `pyproject.toml` and rendered into
  `requirements.txt`, the Read the Docs installation requirements. The
  pages are never converted to reStructuredText.
- Sphinx runs only when the docs sources changed, and a changed tree
  rebuilds incrementally. Only the changed pages are re-read (their mtimes
  are refreshed first, so a stale doctree can never be served), the outputs
  of a removed page are deleted, and a navigation change (a page added or
  removed, or a `{toctree}` edit) rewrites every page so no sidebar keeps a
  stale entry. The page set is checked against the sources afterwards, and a
  failure falls back to a clean rebuild; `python3 tools/gen-docs.py --fresh`
  forces one.
- The incremental build is a pure speed-up: a one-page prose edit costs about
  1.2 s of Sphinx time instead of about 7 s, and the emitted spec is
  byte-identical to a clean build of the same sources.
- Every asset body is gzip-compressed, then [base85](../glossary/ste100/identifiers.md#technical-name-base85)-encoded (the quote-free
  Z85 alphabet, which packs 4 bytes into 5 characters where base64 needs
  5.33) into one or more Ada string constants. The server sends the gzip
  bytes with `Content-Encoding: gzip`, so the browser inflates them and the
  binary needs no inflate routine.
- The Furo sidebar is stored once per branch under `_nav/` and every page
  keeps a stub that `resources/js/book-nav.js` fills in, so the same 8 kB
  toctree is not repeated in all 191 pages. The stored asset is the
  container's inner markup, so the injected tree lands inside one
  `.sidebar-container` and the sticky sidebar keeps its own scrollbar. The
  injector also scrolls the open entry into the drawer (instantly, so a
  heavy page cannot delay the reveal), and it never scrolls the page.
- The bundled manual is served by `--serve` at `/docs`.
- `just book-links-check` fails when a link in the bundled manual does not
  resolve (checked against a fresh `sphinx-build`, so a stale local
  `docs/_build/html` cannot mask a broken link);
  `python3 tools/gen-docs.py --check` (also in `just check`) fails when the
  committed spec is stale.

### Generated outputs

- `docs/compliance/VERIFICATION.md`, `docs/compliance/TRACE.md`,
  `docs/compliance/HLR.md`, and `docs/compliance/LLR.md` are generated per
  target. Run `just compliance` to refresh the first two for the self tree
  after a metric change; the target stays out of `just prove` so the
  bundled report cannot invalidate the cached proof.
- `docs/badges/*.svg` are regenerated by `just run-self` and `just prove`.
- `docs/api-docs/` is regenerated by `just doc`.
- `docs/_build/` is the Sphinx build output and is **not** committed (it is
  gitignored, so the generated `_sources/` copies and `.doctrees/` side-car
  files never pollute git); regenerate it locally with `just book` whenever
  `docs/` changes. The committed artifact is the generated spec
  `src/adacovex-docs_template.ads`.

Do not edit generated files by hand; regenerate them instead.
