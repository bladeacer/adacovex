# Architecture: pipeline, platforms, and delivery

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: explanation.
- ¬ Supported platforms match Alire, with binary distribution for Linux, Windows, and macOS x86-64 and source builds elsewhere.
- ¬ Delivery and versioning from one version source; CI and release attestation follow the same version.
- ¬ Build-time linker output note (SFrame) and the pipeline execution order.
- ¬ Progress reporting format with phase count and the in-place bar or one-line mode.
- ¬ Swapping the GNAT compiler to the LLVM backend.
-->

This page covers the exact pipeline execution order, the supported platforms,
the delivery and versioning channels, the build-time linker output, and how to
swap the [GNAT](../glossary/ste100/identifiers.md#technical-name-gnat) compiler for an LLVM-backend GNAT. The output formats, the
build and documentation gates, and the reading contract are on [Architecture:
outputs and formats](architecture-outputs.md).

## Supported Platforms

adacovex supports the same platforms [Alire](../glossary/ste100/identifiers.md#technical-name-alire) itself supports. Because Alire is
the packaging and delivery mechanism, adacovex inherits Alire's
supported-platform matrix. The crate builds via `alr build`. It is distributed
through the Alire community index (`alr install covex`). The release workflow
builds it with the Alire [toolchain](../glossary/ste100/tooling-terms.md#technical-name-toolchain):

- **Binary distribution**: Linux x86-64, Windows x86-64, and macOS x86-64
  (the platforms for which Alire publishes binary releases and GNAT FSF
  toolchains, including cross compilers for ARM, RISC-V, and AVR).
- **From source**: any platform with a GNAT FSF 9.2+ compiler on which Alire
  can be built (Alire lists FreeBSD and OpenBSD among buildable hosts).
- **GitHub release bundles**: built on GitHub's Linux runners and distributed
  as `adacovex-vX.Y.Z.tar.gz` for every tag.

The GitHub Actions composite action pins `gnat-version` (default `16.1.0`) via
`alire-project/setup-alire`, and CI runs on `ubuntu-latest`, so the CI-verified
platform is Linux x86-64. The tool itself is written in portable Ada 2012
and later using only the GNAT runtime, so no adacovex code is
platform-specific beyond what the GNAT runtime and Alire toolchain provide.

## Delivery and Versioning

adacovex follows one version across every delivery channel, and each channel is
version-locked to the same release:

- **Single source of truth**: the `version` field in `alire.toml` /
`alire-dev.toml` is the single source, resolved by installation method. `tools/gen-version.py` regenerates `src/adacovex_version_info.ads` at build time (and `just bump-version`). It reads the first available of `ADACOVEX_VERSION` (release builds), `alire-dev.toml` (source checkouts), or `alire.toml` (dependency-managed installs). For dependency-managed installs, the published crate builds from its release manifest, so the toml associated with the [covex](../glossary/ste100/identifiers.md#technical-name-covex) binary for dependency management carries the version. `Adacovex. Version` in `src/adacovex.ads` re-exports the version.

As a result, `--version`, the [man page](../glossary/ste100/tooling-terms.md#technical-name-man-page), the [SBOM](../glossary/ste100/tooling-terms.md#technical-name-software-bill-of-materials-sbom) tool version, and the [result-cache](../glossary/ste100/tooling-terms.md#technical-name-result-cache) namespace all derive from the manifest and can never drift. Release builds bundle the release tag instead via the `ADACOVEX_VERSION` environment variable (release workflow / `just release`).

A version reaches four places -- the two manifests, the generated Ada constant the binary compiles, the built binary itself, and the committed `sbom.json` -- and each one derives from a different source, so they can drift apart. The SBOM shows the split most clearly: its `metadata.tools` version comes from the binary that wrote the file, while its root component version is read from the manifest.

`just release` therefore builds the release binary first and checks that `bin/adacovex --version` reports the tag before it proves anything, because every later step shells out to that binary. Proving first would prove the previous release's build, and every artifact that pass writes would carry the old version. The tree-wide backstop is `just version-consistency-check` (`tools/check-version-consistency.py`), wired into `just check`: it fails when a manifest, the version spec, the binary, or the committed SBOM names a different version. A check that needs a build product is skipped when that product is absent, so the gate is meaningful in a fresh checkout.

- **CI is tied to the release version**: the composite action (`action.yml`)
  is version-matched to the binary. The release workflow bundles
  `adacovex-vX.Y.Z.tar.gz` and `adacovex-action-vX.Y.Z.tar.gz` for every
  `vX.Y.Z` tag, and the action downloads the binary for the tag it is
  referenced by. Floating tags (`vMAJOR`, `vMAJOR.MINOR`, `latest`) are
  force-pushed at release time and only move forward, and the action resolves
  a floating ref from the published releases in version order: `@latest` is
  the highest version of all, `@v1` the highest `1.x.y`, and `@v1.3` the
  highest `1.3.y`.

- **CI platform/compiler**: CI validates the self-assessment (build, prove,
  tests) with the pinned `gnat-version` on `ubuntu-latest`, so the CI-proven
  combination is the released binary built against that exact [toolkit](../glossary/ste100/tooling-terms.md#technical-name-toolkit).
- **Attestation**: every release bundle is attested with
  `actions/attest` (OIDC), and the release notes link the
  signed attestation.

## Build-time linker output (SFrame)

The Alire GNAT toolchain's bundled `ld` (2.44) emits a benign message
(`error in ...(.sframe); no .sframe will be created`) when it reads the
`.sframe` section that newer system binutils wrote into the glibc startup
objects. The link still succeeds. `just build` filters only this one message;
all compiler and [gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove) warnings remain fully visible, so nothing real is
ever suppressed.

## Pipeline (execution order)

When adacovex runs, it executes these steps in sequence:

 ```
0. Parse CLI args           -> CLI_Config record (prove / sbom / diff / man / complexity / normal)
0a. Early-exit modes        -> --help / --version / man / status / complexity exit before the pipeline
1. Determine ANSI color     -> NO_COLOR check
2. (prove mode) Run GNATprove -> fresh obj/gnatprove/gnatprove.out
3. Scan source files        -> Package_Vectors.Vector (subprograms, HLR tags, docstrings)
4. Apply docstring patches  -> Merge .adacovex/patches/ (strict mode only)
5. Compute doc metrics      -> Docstring_Metrics (coverage %)
6. Parse GNATprove output   -> Proof_Summary (VC counts, SPARK level)
7. Parse test results       -> Test_Summary (pass/fail counts)
8. Assess DAL compliance    -> DAL_Assessment (Achieved / Unmet + reasons)
9. Render ANSI summary      -> stdout (terminal report)
10. Emit SVG badges          -> <svg-dir>/*.svg (if enabled)
11. Emit Markdown reports    -> <md-dir>/VERIFICATION.md + TRACE.md (if enabled)
12. Emit automatic SBOM      -> <target>/sbom.json | sbom.spdx.json | docs/compliance/SBOM.md (unless --no-sbom)
13. Start HTTP server        -> :<port> (if --serve; serves the dashboard,
                               the JSON API, the SVG badges, and the bundled
                               offline manual at /docs)
14. Set exit code            -> 0 if Achieved, 1 if Unmet
```

Differential modes (`--compare-base` / `--coverage-delta`) run before the
pipeline and snapshot a base revision via `Adacovex.VCS` (git `worktree add`,
hg `archive`, svn `export`, fossil `open` on a copied DB, or a git worktree
against the jj store), assess base and current tree, report the delta, and
exit. `man` installs the generated man page (`Adacovex.Renderers.Man`) into
the man root the host reader searches (the first home-owned `$MANPATH` entry,
otherwise the platform data root) and refreshes it with `mandb` or
`makewhatis`. `tldr` installs the bundled [tldr page](../glossary/ste100/tooling-terms.md#technical-name-tldr-page)
(`Adacovex.Renderers.Tldr`, from `docs/tldr/adacovex.md`) into the detected
local client, either as a [tealdeer](../glossary/ste100/identifiers.md#technical-name-tealdeer) custom page or as a page in a base
client's cache pages tree.

## Progress reporting

`Adacovex.Progress` draws one line per phase: `[####------] 3/8 compliance`.
The glyphs are ASCII in every case, so a pipe, a screen reader, and a plain
log file read the same text. A terminal redraws the line in place, and each
redraw pads to the full line width, so a shorter line never leaves a stale
tail.

A pipe, `CI`, `NO_COLOR`, `--no-progress`, or `--verbose` prints one line per
phase instead, so a captured log stays readable and diffable. The bar width
comes from `COLUMNS` (default 80, clamped to 40..120), and the filled cells
are coloured through `Adacovex.Ansi` when the run allows colour. Colour is
decoration: the glyphs carry the information.

**The x/y source.** gnatprove reports `Phase N of M`, not a unit count. The
spike for R12.1 compared two routes: run gnatprove once per unit (`-u`), which
gives a true unit count, or keep its phase bar. The per-unit route was
rejected with the measured floor: on `src/tests/projects/action-project-config`
a single one-unit gnatprove run at `--level=1 -j1` takes 1083 ms for four
checks, and `../Ada_CRDT` carries 84 Ada source files, so a per-unit loop
would pay about 91 s of toolchain start-up on one core before the proof work
begins. The fixture is already the smallest possible unit, so that figure is
a floor, not an estimate of solver time.

The prove run instead streams gnatprove's combined output through a pipe,
copies it byte for byte into the capture file, and renders `Phase N of M` as
`N/M prove`; the per-unit result cache still reports its `N/M unit(s) hit`
split. A true unit bar waits until gnatprove's stream exposes units.

The assessment totals are dynamic: only the SVG, Markdown, SBOM, and server
phases the run will actually reach are counted, so the bar never stops short
of its own total.

## Swapping the GNAT compiler (LLVM backend)

adacovex and Alire both default to the GCC-based **GNAT** (`gnat_native`)
compiler. No action is needed. Only swap if you specifically want an
LLVM-backend GNAT (for example GNAT LLVM) for your target project -- for
example to exercise dissimilar redundancy via diverse code generation.

GNAT LLVM is maintained by AdaCore at
[github.com/AdaCore/gnat-llvm](https://github.com/AdaCore/gnat-llvm). It is **not**
available as a standard Alire toolchain crate, and there is no reason to expect one
for the foreseeable future, so the only supported path today is a system-installed
GNAT LLVM on `$PATH`:

1. **GNAT LLVM (system-installed).** Install GNAT LLVM on `$PATH`, then force the
   Ada toolkit in the root `.gpr` so `gprbuild` does not fall back to the
   GCC GNAT:

   ```gpr
   for Toolkit_Name ("Ada") use "GNAT_LLVM";
   ```

   You can confirm which compiler built a given `.ali` file by its first line
   (`GNAT` vs `GNAT-LLVM`).

Notes:

- GNAT LLVM and GCC GNAT are not guaranteed ABI-compatible. Compile all Ada in
   a project with the same compiler.
- GNAT LLVM's `-fstack-check` support is partial and some features
  (`Scalar_Storage_Order`, `Convention C++`) differ from GCC GNAT.
- [SPARK](../glossary/ste100/ada-terms.md#technical-name-spark) proof results are compiler-independent, so `covex prove` and the
  [DAL](../glossary/ste100/proof-terms.md#technical-name-design-assurance-level-dal) assessment are unaffected by the choice.
