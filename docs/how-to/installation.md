# Installing adacovex

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: how-to.
- ¬ Quick start with Alire and gnatprove, including the PATH setup.
- ¬ Three install routes: project alire-dev.toml declaration (recommended), global alr install, and GitHub release bundle.
- ¬ Building from source with git clone and Alire, with prerequisites.
- ¬ Version source per installation method: ADACOVEX_VERSION, alire-dev.toml, or alire.toml.
- ¬ Keeping the man page and tldr page in sync with adacovex man and adacovex tldr.
- ¬ The contributor note names `just build`, `just test`, and `just help` for the grouped task list.
-->

## Quick start

1. **Install** via [Alire](../glossary/ste100/identifiers.md#technical-name-alire): `alr install covex gnatprove && export PATH="$HOME/.local/bin:$PATH"`
2. **Assess** your project: `adacovex --target=. --dal=C`
3. **Serve** the dashboard: `adacovex --target=. --serve --port=8080`

That is all you need for a local compliance assessment. For CI or release
workflows, see [CI/CD](ci-cd.md).

adacovex is distributed as the `covex` Alire crate, a release bundle on
GitHub, or a source build. All three routes produce the same binary
(`adacovex`, with a `covex` alias on Linux).

## Option 1: declare it in your project's Alire manifest (recommended)

Put `covex` in your project's `alire-dev.toml` (never `alire.toml`, so release
builds stay clean), alongside `gnatprove`:

```toml
# <project>/alire-dev.toml
[[depends-on]]
covex = "*"
gnatprove = "^16.1.0"
```

Then `alr build` produces `bin/adacovex` inside the project. `covex prove`
deploys the pinned [gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove) crate standalone via `alr -n get` and runs it
directly. Each project pins its own [toolchain](../glossary/ste100/tooling-terms.md#technical-name-toolchain) version. No global install
is needed:

```bash
alr build
./bin/adacovex --target=. --dal=C
./bin/adacovex prove --target=.   # deploys gnatprove via alr get, then runs it
```

### How `prove` resolves gnatprove (Option 1)

The manifest pin is **authoritative**: when `alire-dev.toml` or `alire.toml`
declares `gnatprove`, `covex prove` always runs that version and never falls
back to another prover (a prover-version drift can change which [VCs](../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc) are
discharged, so results must always come from the pinned toolchain). The
resolution works like this:

1. The version constraint is read from the manifest (`^16.1.0` -> `16.1.0`;
   the leading operator is stripped because `alr -n get` accepts a bare
   version only).
2. adacovex looks for an already-deployed `gnatprove_<version>_<hash>/`
   crate under `<data>/toolkit/`. One found, it is reused directly
   -- no download, no `alr exec`, and no composition of your project's
   whole dependency set (flaky third-party downloads can never fail a
   proof run).
3. Not deployed yet: adacovex runs `alr -n get gnatprove=<version>`
   **into `<data>/toolkit/`** (not into your project's workspace)
   and prints a progress line -- the first deployment downloads a ~130 MB
   bundle and may take a minute on a slow link. It is one-time per
   version: every later run (and every other project pinning the same
   version) reuses the deployed binary. A deployment that fails is a
   failed run, never a silent fallback.
4. The deployed gnatprove is run with its `bin/` prepended to `PATH` so
   the solvers it ships (Z3, CVC5, Alt-Ergo) resolve.

The manifest constraint is a caret range: `^16.1.0` accepts any 16.x at or
above 16.1.0, so the pin is a **minimum**, not an exact match. adacovex strips
the operator and deploys the bare version the constraint names, so every run
of one release proves with the same prover.

The deployment is keyed by the exact version, so two projects pinning
different gnatprove versions keep both toolchains side by side under
`<data>/toolkit/` without interfering. A manifest that declares
gnatprove with an unparseable version expression fails loudly rather than
guessing.

A version strategy states the choice once, instead of a manifest pin per
project. `--gnatprove-version` (or the `[prove] gnatprove-version` key, or
`ADACOVEX_GNATPROVE_VERSION`) accepts `auto`, `latest-major`, `latest-minor`,
`latest-patch`, or a pinned version. A latest strategy resolves through the
Alire index from the manifest-declared version, or from `15.1.0` when the
manifest declares none. An explicit choice overrides the manifest and deploys
through the same `alr -n get` path.

Projects whose choice is `auto` and that do not declare gnatprove fall back
to (in order): a gnatprove on `$PATH`, a cached [toolkit](../glossary/ste100/tooling-terms.md#technical-name-toolkit) in
`<data>/toolkit/`, and finally the platform toolkit download. `adacovex
status` reports which tier applies without deploying anything. The prover
version keys are documented on
[Global configuration and state](../reference/configuration.md), and the environment
variables and state directories on
[Configuration state and environment](../reference/configuration-state.md).

## Option 2: `alr install` (global, to `$PATH`)

```bash
alr install covex gnatprove
export PATH="$HOME/.local/bin:$PATH"
```

`covex` is the Alire crate name for adacovex
([crate page](https://alire.ada.dev/crates/covex)). Once it is on `$PATH`, give
it a target: `adacovex --target=.`. A `gnatprove` installed this way is picked
up from `$PATH` by `covex prove` when the target project declares no manifest
dependency of its own.

## Option 3: download a release bundle from GitHub

Every `vX.Y.Z` tag publishes `adacovex-vX.Y.Z.tar.gz` on the [GitHub Releases page](https://github.com/bladeacer/adacovex/releases).

```bash
curl -fsSL https://raw.githubusercontent.com/bladeacer/adacovex/main/install.sh | bash
```

Add `-s` and a version to install a different release. `v1` installs the
highest `1.x.y` release, `v1.4` the highest `1.4.y`, and an exact `vX.Y.Z` that
version; no argument installs the latest release.

```bash
curl -fsSL https://raw.githubusercontent.com/bladeacer/adacovex/main/install.sh | bash -s v1.4
```

Bundles are attested with [`actions/attest`](https://github.com/actions/attest).

> Release binaries are **Linux x86-64 only**. Other platforms build from source
> via Alire (see [Platforms](../reference/platforms.md)).

## Building from source

```bash
git clone --depth 1 https://github.com/bladeacer/adacovex.git
cd adacovex
alr build && ./bin/adacovex --version
```

Either route produces `bin/adacovex` (with a `bin/covex` alias). Add
`--branch vX.Y.Z` to the clone for a released tag. A stock Alire toolchain
(`gnat_native` + `gprbuild`) plus the standard [GNAT](../glossary/ste100/identifiers.md#technical-name-gnat) runtime is all that is
needed. No other dependencies.

> **For contributors:** `just build` regenerates the version, dashboard, and
offline-manual specs before it runs `alr build`, and `just test` runs the
native suite. `just help` lists the main tasks in groups. The
[developer guide](developer-guide.md) covers the rest.

## Version source per installation method

`adacovex --version` (and the [man page](../glossary/ste100/tooling-terms.md#technical-name-man-page), the [SBOM](../glossary/ste100/tooling-terms.md#technical-name-software-bill-of-materials-sbom) tool version, and the result
cache namespace) resolve the version from `tools/gen-version.py`. The version
depends on the installation method:

1. `ADACOVEX_VERSION` -- release builds (the shipped binary always reports the
   tag it was built from). See
   [Configuration state and environment](../reference/configuration-state.md) for every
   environment variable adacovex reads.
2. `alire/alire-dev.toml` -- source checkouts (`version = "x.y.z"`).
3. `alire.toml` -- dependency-managed installs: the toml associated with the
   `covex` binary for dependency management carries the release version.

`adacovex status` also reports how the running binary was installed. It
prints `source-checkout` for a binary built inside an adacovex source
tree, `alire-global` for a binary under a global `alr install` prefix,
and `on-path` for every other binary, with the path beside it. The same
three values reach the JSON and the metrics output as `install_method`.

## Keeping the man page in sync

`adacovex man` installs the man page (which embeds the version) into a man
root that the host reader searches. It prefers the first home-owned `$MANPATH`
entry, otherwise the platform data root: `~/.local/share/man` on Linux and the
BSDs, `~/Library/Application Support/man` on macOS, and `%APPDATA%\man` on
Windows. It refreshes the index with `mandb` (man-db) or `makewhatis` (mandoc).
`adacovex man --check` exits 0 when the installed page matches the binary, so a
shell prompt hook can update a stale page. `adacovex man --force` rewrites an
up-to-date page.

When neither indexer is available, the page still installs. Read it with
`man -l <root>/man1/adacovex.1`. The command warns when the root is not on
the reader's man path. See [Platforms -- local man page](../reference/platforms.md#local-man-page)
for the platform matrix, the root selection, and the reader behaviour.

## Keeping the tldr page in sync

`adacovex tldr` installs the bundled tldr cheat sheet into the local tldr
client, so `tldr adacovex` works offline. The command detects the client and
writes to that client's own page location. [tealdeer](../glossary/ste100/identifiers.md#technical-name-tealdeer) gets the page in the
custom pages directory that `tldr --show-paths` reports, for example
`~/.local/share/tealdeer/pages/adacovex.page.md` on Linux. A base client gets
the page in its cache pages tree (for example
`~/.cache/tldr/pages/common/adacovex.md`), plus the host platform directory
(`linux`, `osx`, `windows`, `android`, `sunos`, or a BSD name). The path
follows the platform rules in
[Platforms -- local tldr page](../reference/platforms.md#local-tldr-page).

`adacovex tldr --check` exits 0 when the installed page matches the bundled
one, and 1 when it is missing or stale. A shell prompt hook can auto-update.
`adacovex tldr --force` rewrites an up-to-date page.

The page contains no version, so the check compares content, and an install
after an upgrade always refreshes it. With no supported client, the command prints the page to stdout. `adacovex
tldr --check` then exits 1 because there is no installed page.
