# Prove timing and the optimisation review

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: explanation.
- ¬ Measures prove subcommand performance and keeps one column per methodology phase, never per release.
- ¬ Phase rule: one representative version per phase, complete metric set, open phase re-measured each version, and unmeasured rows read 'not measured'.
- ¬ Phase list from 1.55.0 to 1.81.0 with the open phase representative and closed phases; pipeline, prove, and warm-run syscall tables.
- ¬ Reading notes explain the release profile, loaded samples set aside, warm syscall floor, and the reason figures moved; keep the three most recent closed phases plus the open one.
-->

The `prove` [subcommand](../../glossary/ste100/tooling-terms.md#technical-name-subcommand) sets the proof performance, so this page measures that
subcommand at the binary level (`./bin/covex prove`). The method is on
[Benchmarking adacovex](benchmarks.md), the work behind each figure is on
[Performance optimisation history](optimisation-history.md), the 1.55.0 detail
is on [The 1.55.0 timing re-baseline](prove-rebaseline.md), and the latest
figures are on [Measured figures](../../stats/index.md). Every figure is a
release-profile sample with its load average, and the host profile is on the
measured-figures page.

## How the phase table works

A phase is a range of versions with one implementation methodology. Each phase
has exactly one representative version, and that version supplies the complete
metric set for its column. The page never picks the best value of each row from
different versions.

The table holds the three most recent closed phases and the open one, and a
retired phase is deleted. Anything that still explains a surviving number moves
to "Across every phase" first.

A version folds into the open phase while the methodology holds, and a
methodology shift closes the phase. From 1.75.0 the open column is re-measured
at each version, so its representative is the latest measured version.

A row that the measuring session did not take reads "not measured". A number
from an older version never fills the gap.

## The phases

- **1.55.0-1.56.0** (closed, representative 1.55.0): the load average joined
  every figure, and the fully cold prove shape was recorded for the first time.
- **1.57.0-1.60.0** (closed, representative 1.58.0): the tree gained a
  development profile and a release profile, so only figures from one profile
  are comparable.
- **1.61.0-1.62.0** (closed, representative 1.62.0): every figure records
  `/proc/loadavg`, because this shared box moves the cold rows by more than 50
  percent on one binary.
- **1.63.0-1.81.0** (open, representative 1.80.0): the packed [directory memo](../../glossary/ste100/tooling-terms.md#technical-name-directory-memo),
  the concurrent pre-build bundle, and the `just bench` step breakdown opened
  the phase. 1.69.0-1.75.0 fold in: the campaign grew to 1060 [VCs](../../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc) and the
  tooling moved, but the prove path and the measurement did not. 1.76.0 folds
  in with the D16 fix and a quiet-host re-measure, 1.77.0 with a documentation
  and configuration release, 1.78.0 with the terminal-voice release, 1.79.0
  with the scan-scope release, 1.80.0 with the proof-diagnostics release, and
  1.81.0 with the SBOM-parity and housekeeping release.
  The 1.79.0 walk gains one `.gitignore` read, 1.80.0 adds one docs page to the
  bundled manual, and no release moves the prove path.
  1.81.0 does not move it either: its stat count read 20 539 at load 4.63-5.21,
  23 fewer than the representative, so the representative stays 1.80.0 until a
  quiet release-profile session re-measures the complete set.

## Pipeline timing by phase

| Phase | Representative | Pipeline warm | Pipeline cold |
|-------|----------------|---------------|---------------|
| 1.55.0-1.56.0 | 1.55.0 | 41 ms | 66 ms |
| 1.57.0-1.60.0 | 1.58.0 | 35.5 ms +/- 1.8 ms | 62.3 ms +/- 0.8 ms |
| 1.61.0-1.62.0 | 1.62.0 | 41.7 ms | about 72 ms |
| 1.63.0-1.81.0 | 1.80.0 | 417.8 ms +/- 50.6 ms | 417.0 ms +/- 14.8 ms |

## Prove timing by phase

| Phase | Representative | Prove warm (cache hit) | Prove cold (cache and session wiped) |
|-------|----------------|------------------------|--------------------------------------|
| 1.55.0-1.56.0 | 1.55.0 | 50 ms | 72-82 s / 878 VCs |
| 1.57.0-1.60.0 | 1.58.0 | 45.8 ms +/- 3.9 ms | 63.8 s / 1047 VCs |
| 1.61.0-1.62.0 | 1.62.0 | 54.1 ms +/- 3.2 ms | 64.5 s +/- 4.2 s / 1054 VCs |
| 1.63.0-1.81.0 | 1.80.0 | 718.5 ms +/- 11.2 ms | not measured |

## Warm-run syscalls by phase

| Phase | Representative | Warm-run `newfstatat` (strace) |
|-------|----------------|--------------------------------|
| 1.55.0-1.56.0 | 1.55.0 | ~7.3k |
| 1.57.0-1.60.0 | 1.58.0 | 7 508 |
| 1.61.0-1.62.0 | 1.62.0 | 14 106 |
| 1.63.0-1.81.0 | 1.80.0 | 20 562 |

## Reading the numbers

### 1.80.0 (open phase)

- The column is one session on 2026-12-08 on the release profile and the same
  12-core i7-1255U. The measurement started at a 1-minute load of 0.77, and
  its own release build raised the recorded reading to 1.90. Pipeline warm
  reads 417.8 ms (10 runs), pipeline cold 417.0 ms (5 runs), and prove warm
  718.5 ms (5 runs). Prove cold was not measured in this session, so its cell
  reads "not measured" rather than carrying the 1.79.0 gap forward.
- **A loaded sample was set aside.** The release dry run measured the same
  binary at load 2.94 and read 418.6 ms pipeline warm, so the two sessions
  agree within 1 percent. The earlier 786.4 ms sample at load 3.13 was the
  `powersave` governor holding the cores at 400-960 MHz, the shape the 1.79.0
  notes describe, and it is not the column.
- **The stat count is flat.** The warm run makes 20 562 `newfstatat` calls,
  2.1 percent above the 20 133 of 1.79.0 for a tree with one more docs page and
  an unchanged source walk. That is far below 2x, so no stat gap opened and no
  debt row is needed.
- The release adds the proof-diagnostics page and its gate, which touch the
  bundled manual and the test suite only. No warm-path shape moves, so the
  column stays inside the phase and the representative moves to 1.80.0.

### 1.79.0 (the scan-scope column)

- The column is one session on 2026-12-05 on the release profile and the same
  12-core i7-1255U, with a 1-minute load of 3.44. Pipeline warm reads 384.4 ms
  (10 runs), pipeline cold 442.8 ms (5 runs), and prove warm 721.9 ms (5 runs),
  within 2 percent of the 1.78.0 column.
- **The stat count is flat.** The warm run makes 20 133 `newfstatat` calls,
  0.2 percent below the 20 170 for 1.78.0, for a tree with one more source
  file. One `.gitignore` read per scan is within that movement, and the count
  is far below 2x, so no stat gap opened.
- Prove cold was not measured in this session, so its cell reads "not
  measured" rather than carrying the 1.76.0 time forward. The paired solver
  comparison on `PLAN.md` reads 16.1.0 at 139.5-153.1 s and 16.2.0 at
  119.7-127.4 s with the cache and session wiped.

### 1.76.0 (the quiet re-measure)

- The column is one session on 2026-11-27 on the release profile and the same
  12-core i7-1255U. The 1-minute load was 0.5 when the session started, and the
  report's own release build raised its recorded reading to 2.23. Pipeline warm
  reads 354.6 ms (10 runs), pipeline cold 378.3 ms (5 runs), and prove warm
  655.5 ms (5 runs). The tree is 1060 VCs with 0 unproved, the warm run makes
  19 014 `newfstatat` calls, and the suite is 2606 tests.
- **The earlier 1.76.0 session was host-bound.** It read pipeline warm at
  682.5 ms and prove warm at 1.27 s at load 2.85, while the no-op release build
  read 1.22 s and a fresh Sphinx build 21.8 s. This quiet session reads
  354.6 ms, 655.5 ms, 556.0 ms, and 11.9 s: every shape returns to its idle
  value, so the code did not regress and no debt row is needed.
- **The stat count is the fixed shape.** D16's shared snapshot holds: the walk
  reads 19 014 calls, 0.6 percent above the 18 904 post-fix reading and 15
  times below the 282 020 in the 1.75.0 column.
- Prove cold reads 129.7 s +/- 4.6 s over 3 runs (124.7 s to 133.9 s) at
  1060 VCs, from a session that started at load 0.97 before the solver filled
  the cores. The 1.62.0 row is not a peer: the `prove` subcommand has sent
  `--level=4` since 1.75.0 and the proof surface grew, so compare cold rows
  inside a phase, never across the level change.
- The phase opened at 1.63.0 with the packed memo, which cut one tree from
  13 428 to 7 924 stats and read 5 ms faster warm against the v1.62.0 binary.
  The 1.75.0 column recorded the D16 regression (282 020 stats) and the fix
  closed it before this column.

### 1.55.0-1.62.0 (the three closed phases)

- **1.55.0 removed failed work.** A stale tool fingerprint re-probed on every
  run, so a corrupted blob cost 11 spawns and 976 ms against one spawn and
  57 ms. One shared Sphinx build also took the manual link check from 18.6 s to
  0.44 s warm.
- **1.58.0 is the release-profile phase.** The development build is
  `-O1 -gnatn -g` and the release build is `-O2 -gnatn`, so an `-O1` figure
  is not comparable with an `-O2` one. The campaign grew from 878 to 1047 VCs
  and the cold row still improved, because the solver's time on the checks that
  were always there sets that row.
- **1.62.0 is the load-recorded phase.** Pipeline warm 41.7 ms, prove warm
  54.1 ms, and 14 106 warm stats, each read beside its load. One binary read 36
  percent apart in two sessions, so compare two versions with a paired run on
  one box.

### Across every phase

- The prove-cold row is [gnatprove](../../glossary/ste100/identifiers.md#technical-name-gnatprove)'s own cost and tracks the VC count. It is paid
  once per session: with the [result cache](../../glossary/ste100/tooling-terms.md#technical-name-result-cache) wiped but the session intact, a run
  takes about 1.1 s.
- The warm syscall floor is the directory walk. The 1.63.0 memo took it from
  14 597 to 7 924 by memoising the directories the old 64-entry cap rejected.
  The 1.75.0 column lost that benefit (282 020), and the   D16 fix in 1.76.0
  returned the floor to the tree's own size (about 19 000, and 20 133 for the
  larger 1.79.0 tree).
- A session is not a measurement. Treat an absolute figure as the shape of its
  session, and prove a difference with a paired run.
- The self tree has no vendored component, so a change that only touches
  vendored code is invisible here. Measure it on a fixture with that shape,
  paired against the base commit.
- `just prove` on an unchanged tree costs about 1.1 s, because the target also
  regenerates the manual and the dashboard. The measured shape is
  `./bin/covex prove` alone.
- Proof effort is a solver-time dial: `--level=1` cold doubles the wall at the
  same VC count, and `--level=0` cold is about 35 s. The default job count is
  `cores - 2`, and all cores inside CI.
