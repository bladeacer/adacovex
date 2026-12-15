# adacovex 1.81.0

Date: _2026-12-09_

Version bumped 1.80.0 -> 1.81.0.

## Changes

### C1: The SBOM ecosystem table names its fixture

The language-detection table on [the `sbom` page](../how-to/sbom.md) states
the fixture that backs every manifest row, so a reader sees the committed
evidence for an ecosystem beside the ecosystem itself. Every row of the
support table now names its mini project under
`src/tests/fixtures/ecosystems/`.

`just test-layout-check` reads the table and the fixture tree together. It
fails when a row names a fixture that does not exist, when a fixture appears
in no row, and when a fixture has no README. The parity suite already copies
each mini project into a vendor tree and checks its parsed name, version,
licence, PURL, language, and scope, so the table cannot lose its evidence
without a failing gate.

### C2: Five unused public subprograms are removed

The compiler does not report a library-level entity that nothing calls: a
full `-gnatwu` build of this tree reports none. A sweep with the new gate
found five declarations that no unit, test, or tool script used, and this
release removes them: `Adacovex.Cache.Cache_Expiry`,
`Adacovex.Config.Testing.Parse_Command_Line`,
`Adacovex.Spark_Coverage.Group_Values`,
`Adacovex.Parsers.GNATprove.Parse_Prove_JSON` (an unfinished JSON reader
that its own docstring marked "not yet implemented"), and
`Adacovex.Server.HTTP.Watch_Generation` (a wrapper the `/api/watch` handler
never called; its docstring claimed a native test that did not exist).

`just unused-check` keeps the next one out. It reads every hand-written
package spec under `src/`, skips the generated units, and fails on a
subprogram whose name appears nowhere else in the tree. The definition block
and its `end Name;` line are not uses, and an Ada comment is not a use, so a
docstring that names a deleted subprogram fails the gate instead of hiding
it. A deliberate public entry point goes in the script's `ALLOW` table with
its reason.

The gate runs in `just check` and the CI quality job.

The changelog index gained its missing 1.80.0 and 1.81.0 entries in the same
pass, so the manual's changelog list reaches the current release.

## Test Suite

Native suite: 2711/2711 passing across 30 categories, 0 skips. The removals
added no test because no test named a removed subprogram; the suite proves
the point by passing unchanged.

`just tools-check` passes 279 tests, 4 more than the 275 of 1.80.0: two for
the ecosystem table and fixture agreement, and two for the unused-subprogram
gate (an uncalled subprogram is reported, and a comment is not a use).

## Proof Results

The removals take no proof surface with them: `Parse_Prove_JSON` sat in an
unproved body that no unit called, and the other four were plain helpers. The
gate reads 1237 VCs under gnatprove 16.1.0 with 0 unproved and 0 justified,
the same count as 1.80.0. No `SPARK_Mode (Off)` pragma was added outside the
two exempted packages. The SPARK level stays Gold, and `just run-self` keeps
the DAL-C tier.

## Traceability

HLR-SBOM: the SBOM table that states the supported ecosystems also states the
fixture that proves each row, and the test layout gate keeps the two
together.

HLR-ARCH: the tree carries no public subprogram that nothing uses, and a
cheap gate reports the next one before it reaches a release.
