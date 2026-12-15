# The dashboard document and its dependency views

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Dashboard is one self-contained HTML document with no external assets.
- ¬ Tabs: Overview, Proof, Tests, Compliance, Dependencies, Charts, API, and Credits, with a live badge preview.
- ¬ Dependency view has collapsible tree and nomnoml diagram, with scope badges for base, dev, transitive, vendored, and system entries.
- ¬ Client-side filter hides non-matching nodes; clicking a dependency opens the split-view detail panel docked beside the view.
-->

This page covers the dashboard document itself: the tab structure, the dependencies tab and alternative diagram, the split-view detail panel, the global search, and the tree filter. The at-a-glance charts, robustness tier, JSON API, playground, and themes are on the [Web dashboard home page](../how-to/dashboard.md) and [The dashboard JSON API and playground](dashboard-api.md).

## The HTML dashboard

The dashboard is one self-contained document: it has no external asset
references, so it works offline inside the released binary. The styles,
scripts, and navigation modules are authored separately and inlined at build
time.

> **For contributors:** `resources/dashboard.html` is the page skeleton, and
the author modules sit under `resources/css/` (`dashboard.css`, which also
styles the hand-rolled donut rings and bar charts) and `resources/js/`
(`theme.js`, `tabs.js`, `deps.js`, `details.js`, `nomnoml.js`, `search.js`,
`api.js`). The vendored libraries (`graphre.js`, `nomnoml.js`,
`flexsearch.js`, `yace.js`) sit at `resources/` apart from the author
modules, so a tree scan tells dependency JavaScript from dashboard
JavaScript. `tools/gen-dashboard.py` inlines them byte-for-byte, which keeps
their tokenizer regexes intact, and minifies the author CSS and JS. The
`book-nav.js` module is the manual's sidebar injector, not a dashboard
module: `tools/gen-docs.py` bundles it as `_static/adacovex-nav.js`.

Edit the individual `resources/` files, never the
generated `src/adacovex-dashboard_template.ads` -- the template is regenerated
from them at build time and a drift-check fails when it is stale (the
[developer guide](../how-to/developer-guide.md) documents that contributor workflow).
Content is organised into **clickable tabs** (hash-routed,
keyboard-accessible, persisted in `localStorage`):

- **Overview** -- status badges (live `/badge/*.svg` preview), source overview
  (packages scanned, subprograms, docstring %), and quick stats ([SPARK level](../glossary/ste100/proof-terms.md#technical-name-spark-level),
  [VCs](../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc) proved, tests, compliance, dependency count), plus the at-a-glance
  collation charts below the stats: a **Robustness radar with a tier rating**
  (S/A/B/C/D from the average of five quality axes), the per-check-type
  **[SPARK](../glossary/ste100/ada-terms.md#technical-name-spark) radar**, a tests **donut** and a doc-coverage **radial gauge**. The
  badge row doubles as a preview for the generated `docs/badges/*.svg` files.
  See [Robustness tier](dashboard-charts.md#robustness-tier) for how the rating is
  derived.
- **Proof** -- the SPARK level (Stone..Platinum) and, per check category
  (flow, initialization, runtime, assertions, functional), total and proved
  counts plus a mini **VCs proved/total** column at the top of the tab,
  followed by the **SPARK [proof coverage](../glossary/ste100/proof-terms.md#technical-name-proof-coverage)** card: statement/subprogram/VC
  coverage as three separate metrics, the off-class breakdown
  (irreducible / I/O-bound / work queue / not covered), and a per-file
  table sortable by clicking its column headers.
- **Tests** -- every test category with count and Pass/Fail plus a mini
  **pass/fail donut** at the top of the tab.
- **Compliance** -- a mini **achievement radial gauge** at the top, then the
  target integrity level and overall `Achieved` / `Unmet`
  status, [HLRs](../glossary/ste100/proof-terms.md#technical-name-high-level-requirement-hlr) traced, orphan-tag state, whether tests pass, each unmet
  criterion, and the HLR traceability table (package -> tags).
- **Dependencies** -- a scope-distribution **stacked bar** at the top, then
  an interactive dependency tree/graph (see below).
- **Charts** -- hand-rolled metrics charts, a strict superset of the
  Overview charts (it includes the Robustness tier radar and the SPARK
  proof-by-check-type radar, see below).
- **API** -- an interactive REST API playground: every endpoint the server
  dispatches on as a clickable, searchable button grouped by purpose, with
  a pretty-printed, yace-syntax-highlighted JSON preview plus Copy and
  Download actions (see below).
- **Credits** -- third-party libraries used by the dashboard (nomnoml,
  graphre, FlexSearch, yace, Charts.css) with versions, licences, links and
  the THIRD_PARTY_NOTICES pointer. The Playwright row is labelled `test`
  because test-named npm packages (such as `@playwright/test`) classify as
  test dependencies, and Charts.css is credited as inspiration -- the
  dashboard charts are adacovex's own patched version, not the vendored
  framework.

Tabs are linkable: `http://localhost:8080/#deps` opens the Dependencies tab
directly (also `?theme=light#proof` composes with the theme pin). The active
tab is saved as `adacovex-tab` in `localStorage`.

The page **footer** carries a "Generated by adacovex" line with two obvious
links: **Documentation (offline manual)** at `/docs` (the bundled Sphinx
manual) and **Explore the API** (jumps to the API playground tab). The raw
`/api/*` URIs are deliberately not listed in the footer -- the API playground
is the single place to discover and exercise every endpoint (see
[The API playground](dashboard-api.md#api-playground)).

### Dependencies tab and alternative diagram

The **Dependencies** tab visualises the resolved `alire.toml` / `alire.lock`
graph that also powers the [SBOM](../glossary/ste100/tooling-terms.md#technical-name-software-bill-of-materials-sbom) (`/api/deps` JSON, `sbom.json`). The server
resolves the graph at `--serve` start (best-effort, an unresolvable graph
shows an empty state with a link to `/api/deps`).

**Tree view** (default):

- Collapsible tree via `<details>` (root open, children closed) with clear
  text spacing. **Expand all / Collapse all** buttons.
- **Filter** input (client-side, case-insensitive by name) hides non-matching
  nodes. Six **scope checkboxes** (`base`, `dev`, `transitive`, `vendored`,
  `system`, `test` -- all checked by default) hide whole scopes, so vendored,
  dev, system, and test deps can be distinguished and filtered where required.
- Scope badges: `base` (alire.toml), `dev` (alire-dev.toml only),
  `transitive`, `vendored`, `system` (a tool on `PATH` the project
  references, for example `git` or `python3`), and `test` (declared under a
  `[[test-depends-on]]` section, with-claused only from test project
  files, declared in a test-labelled section of a supported-language
  manifest -- for example Cargo's `[dev-dependencies]` or a pyproject `test`
  extra -- or an npm package whose name starts or ends with "test", such as
  `@playwright/test`). `root` badge for the project
  itself. Child count badge.
  `data-scope` attribute on each `<li>` for JS filtering. Scope badge
  colours come from `--scope-base/-dev/-trans/-vend/-system/-test` CSS
  variables so they stay readable in both themes.
- Each node shows `name`, `version`, `license`, `purl` when available. The
  licence and PURL text are colour-coded (`--lic` amber, `--purl` muted
  monospace) so vendored/uncommon licences stand out at a glance.
- **Click a dependency name** to open a **detail panel** in a split view: the
tree or diagram stays on the left and the panel docks on the right (it stacks below on narrow screens). The panel is the single source of detail for every dependency and serves both the Tree and the Diagram views. It shows the name, version, scope, licence, language, PURL, parent, and a **registry link** derived from the PURL (`pkg:github` -> GitHub, `pkg:gitlab` -> GitLab, `pkg:bitbucket` -> Bitbucket, `pkg:npm` -> npmjs, `pkg:cargo` -> crates.io, `pkg:pypi` -> PyPI, `pkg:golang` -> pkg.go.dev, `pkg:alire` -> alire.ada.dev). Ecosystems without a reliable registry get no link rather than a search URL.

A **system** scope badge marks system-tool dependencies (`pkg:generic/*` with `scope: "system"`); their panel adds a note that no external link or licence is provisioned and only the resolved version is shown. Vendored npm/pnpm/cargo packages resolve their licence from the local manifest, or from the package registry (`npm view` / `pnpm show` / `cargo search`) when the manifest is silent. Close the panel via the `close` chip or by clicking another dependency; closing returns the view to full width.

**Diagram view** (alternative, toggle **Tree / Diagram**):

-  Rendered with vendored [nomnoml 1.7.0](https://github.com/skanaa/nomnoml)
(MIT, `resources/nomnoml.js`, 71 KB, inlined) inside a `nomnoml-wrap` card. `ADACOVEX_GRAPH` (`__GRAPH_JSON__` injected by the Ada renderer) is converted to nomnoml source (`[parent]-->[child]` edges, `#direction: down` top-to-bottom so deep graphs stay within the page width) and laid out with nomnoml's internal layout engine, then the graph is serialised to an **SVG** (`<svg id="nomnoml-svg">`). Every node is a real `<g data-name=...>` group with a matching `<rect>` hitbox, so boxes are clickable with exact hit areas -- no canvas hit-testing, nothing upside down, and no text overflow: node text is clipped to the box width and long labels ellipsise. Diagram colours (fill, background, stroke, line, font) are derived from the page's CSS custom properties at render time, and the theme select re-renders the diagram, so box/arrow colours always match the active theme. The SVG fills the width allocated to the diagram and is centred horizontally inside `.nomnoml-wrap`; deep graphs scroll inside the card.

Scope checkboxes filter the diagram too (re-render on change). Buttons **Re-render** and **Download SVG** are provided. The view choice is persisted in `localStorage` (`adacovex-dep-view`). **Click a box** to open the same split-view detail panel as the Tree view.

**Two separate searches, similar styling**:

- **Global search** (header, `#global-search`) is a site-wide **section
  index**: at page load it walks the rendered DOM and indexes each section --
  every metric card (labelled by its heading), every compliance-table row,
  every dependency node, and every HLR-tagged element -- plus one catch-all  entry per tab. Queries are tokenised and every token must appear in a
  section's lowercased text (AND semantics), so multi-word page text such
  as "orphan tags" resolves regardless of case. Selecting a hit switches to
  that tab and scrolls to (briefly flashing) the exact section, rather than only switching tabs.
  Dependency names, versions, scopes, licences and PURLs are indexed too, so
  the box still filters the dependency tree and seeds `dep-filter`.
- **Tree filter** (`#dep-filter`, inside the Dependencies tab) is a plain
  client-side name filter over the rendered tree only -- it never touches the
  global index. The two inputs share the same styling class but stay
  functionally independent: typing in one affects nothing until a global
  hit is clicked.

The same data is available headlessly at `/api/deps` and via
`--emit-metrics=PATH` (`{"metrics":..., "dependencies":...}`).
