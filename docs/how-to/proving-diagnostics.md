# Reading a prove failure

<!-- no-covex-docs-loc: diagnostics matrix and mode reference, the line cap does not apply -->

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: how-to.
- ¬ How adacovex prove reports output: concise local replay, --verbose raw stream, --diagnostics=json machine-readable findings, and --diagnostics shorthand.
- ¬ Colour rules, cache replay behaviour, and GitHub ::error annotations in CI.
- ¬ Clean run, coverage summary line, and the shape of a failing run block; --no-coverage hides the summary without changing the proof.
- ¬ Machine-readable finding fields and the fix each finding asks for; contract typos are compile errors and provers may give up.
- ¬ How to see before and after locally and the Ada_CRDT dogfood result; links to fixture cases and counterexamples.
-->

`adacovex prove` runs [gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove) and reports what it found. This page shows
what the output looks like in each mode, and what each unproved check asks you
to change. The contract rules are on
[Proving and writing proofs](proving.md).

## The output modes

| Mode | Selected by | Replay | Finding detail |
|------|-------------|--------|----------------|
| Concise text | default | One framed block, notices and repeats dropped | Compiler-style block after the replay |
| Concise JSON | `--diagnostics=json` | One framed block, notices and repeats dropped | One JSON object after the replay |
| Concise Markdown | `--diagnostics=md` | One framed block, notices and repeats dropped | A Markdown table after the replay |
| Concise JSON Lines | `--diagnostics=jsonl` | One framed block, notices and repeats dropped | One self-contained JSON object per finding line |
| Verbose | `--verbose` | Raw prover stream, live | None |
| Quiet | `--quiet` (already the default) | Concise replay with the default suppression set | Compiler-style block |
| Custom quiet | `--suppress-warnings=SETS` | Concise replay with the named suppression sets | Compiler-style block |

A local run is **concise**. adacovex captures the prover output and replays
one framed block when the run finishes. The replay keeps the check results,
the errors, the warnings, and the summary.

The replay drops the `Phase N of M:` progress lines and the suppressed notice
blocks. It drops the blank lines those drops leave behind, and it reports how
many notices it hid in a `filtered:` footer.

gnatprove prints one warning per inlined call site, so one diagnostic can
arrive many times in a run. The replay keeps the first copy, drops the repeat
with its location and excerpt, and states the count in a `duplicates:` footer.
`--verbose` shows every raw line.

`--verbose` turns the capture off and streams the raw prover output live. CI
passes `--verbose`, so a CI log keeps the unedited prover stream.

`--diagnostics` changes only the finding detail. It never changes the
replay, the [exit code](../glossary/ste100/tooling-terms.md#technical-name-exit-code), or the proof itself. The proof [result cache](../glossary/ste100/tooling-terms.md#technical-name-result-cache) is shared
between the two shapes, and the cached replay is kept apart, so a warm hit
prints the shape the caller asked for.

## Colour, the cache, and CI

The concise replay is coloured by severity. Errors are red, warnings are
yellow, and notices and their locations are dim. `Success:` is green, and the
summary footers are bold. The same rules apply to a cached replay.

Colour is off when a CI variable is set, when `NO_COLOR` is set, or when
`TERM=dumb`. A redirected log therefore stays plain text.

A warm cache hit is not a silent run. adacovex stores the plain replay text
under the proof input hash and prints it again, so a cached run and a fresh
run report the same warnings, [diagnostics block](../glossary/ste100/proof-terms.md#technical-name-diagnostics-block), and footers. The `cache:`
line says that the proof itself came from disk.

Inside GitHub Actions, each distinct unproved finding is also an inline
annotation. The shape is
`::error file=<path>,line=<line>,col=<column>,title=SPARK proof failed::<kind>`.
A local run prints the text block only.

## A clean run

```
Success: all checks proved (N checks).
Summary logged in obj/gnatprove/gnatprove.out
  coverage:  statements 96% (1448/1508)  subprograms 98% (392/400)  VCs 100% (1054/1054)
```

A line states the number of checks gnatprove proved. Nothing was filtered, so
the replay has no footer, and the run prints no diagnostics block.

## The coverage summary

The last line reports **[proof coverage](../glossary/ste100/proof-terms.md#technical-name-proof-coverage)**: the proved statements, the proved
subprograms, and the proved [VCs](../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc), each with its count and its total. A total of
zero prints `n/a`, never a division by zero and never 100 percent.

The summary is on by default. `--no-coverage` hides it for one run, and
`[prove] coverage = false` in the global configuration file hides it for every
local run. `--coverage` forces it back on, so a CI job can override the config
file. The summary is not a gate: `--require-proof` and `--fail-on` decide pass
or fail.

The summary is one line, and it is deliberately short. Run
`adacovex spark-coverage` for the full report: every file, folder, or package
with its statement, subprogram, and VC coverage, plus `--require-coverage` for
a gate on that report.

## A failing run

The fixture below reads one element of a table. Its precondition states
`I <= T'Length`, which does not prove the index is inside the table, because
an unconstrained array need not start at its length.

```
 high: array index check might fail
--> prove_diag_index_broken.adb:7:17
    7 |          return T (I);
      |                    ^
      + e.g. when I = 1
      and T = (2 => 2)
      + reason for check: value must be a valid index into the array
      + possible fix: add precondition (I in Positive) to subprogram at prove_diag_index_broken.ads:11
      + provers gave up before completing the proof
Summary logged in obj/gnatprove/gnatprove.out

  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_index_broken.adb:7:17: error: array index check
      solver: CVC5
      counterexample: when I = 1 and T = (2 => 2)
            return T (I);
                      ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

The replay holds the prover's own detail: the check kind, the `-->` location,
the source excerpt, and the sub-messages. The diagnostics block adds the
unproved count, the prover identity, and one compiler-style line per finding.

A finding line reads `file:line:col: error: <kind>`, or `warning: <kind>` for
a classified proof warning. The lines under it name the solver set, the
counterexample (or `none` with the reason there is none), the source excerpt
with a caret ruler, and one fix hint.

`prove` asks gnatprove for counterexamples by default
(`--counterexamples=on`), so a failed check states the input that breaks it.
`--counterexamples=off` skips the search, and a failed check then reports the
verdict alone.

A finding that carries a counterexample is never reported as a budget
failure. A `+ provers gave up` line can follow a counterexample inside one
gnatprove message block, because the block also covers the sibling sub-block
that needs the precondition. A check that really ran out of budget has no
counterexample, and its hint raises the budget instead.

The solver is the prover set the gnatprove summary attributes to the check's
category. gnatprove 16.1 records solvers per summary row, not per [SARIF](../glossary/ste100/identifiers.md#technical-name-sarif)
result, so the line names the set (for example `CVC5` or `CVC5, Z3`).

The block names at most eight findings. A longer list still counts every
finding, and it states how many it left out.

The block names each finding once. A check that gnatprove reported once per
inlined call site counts once, because the location and the check kind are
the same. The same finding says `call sites: N` when the prover reported it
for more than one call site.

## Machine-readable findings

`--diagnostics=json` prints the same facts as one JSON object after the
replay. A script reads it without parsing prose:

```json
{"prover":"alr:16.1.0","unproved": 1,"findings":[{"location":"prove_diag_index_broken.adb:7:17","file":"prove_diag_index_broken.adb","line": 7,"column": 17,"kind":"array index check","solver":"CVC5","counterexample":"when I = 1 and T = (2 => 2)","flow":false,"budget":true,"call_sites": 1,"source":"          return T (I);","fix":"the provers gave up before completing the proof; raise the proof budget with --steps=<N> (10000 by default)"}]}
```

The object carries the prover identity and the unproved total. Each finding
has its location, parsed file, line and column, kind, category, message,
solver, counterexample, flow and budget flags, call-site count, source
excerpt, and fix hint. The JSON is one line, so `grep '^{"'` selects it from
a run log.

`--diagnostics=jsonl` prints one such object per line, with the prover
identity and the unproved total repeated on every line so each line is
self-contained:

```json
{"prover":"alr:16.1.0","unproved": 1,"location":"prove_diag_index_broken.adb:7:17","file":"prove_diag_index_broken.adb","line": 7,"column": 17,"kind":"array index check","category":"proof","message":"array index check might fail","solver":"CVC5","counterexample":"when I = 1 and T = (2 => 2)","flow":false,"budget":false,"call_sites": 1,"source":"          return T (I);","fix":"state the bound as a subtype constraint or a precondition, so the check follows from the contracts"}
```

`--diagnostics=md` prints a section a report can embed. The table columns are
the same fields, in the same order:

```markdown
### Proof findings

**1 unproved check(s)** (prover alr:16.1.0)

| File | Line | Column | Check | Category | Message | Counterexample | Fix |
|------|------|--------|-------|----------|---------|----------------|-----|
| `prove_diag_index_broken.adb` | 7 | 17 | array index check | proof | array index check might fail | when I = 1 and T = (2 => 2) | state the bound as a subtype constraint or a precondition, so the check follows from the contracts |
```

The category is `proof`, `flow`, or `budget`. The message states the outcome
in one sentence: `<kind> might fail` for a proof check, the kind itself for a
flow finding, and `<kind> (the provers gave up)` for a budget finding.

## What each finding asks you to change

The matrix below is the contract between the prover, the diagnostics block,
and the fixtures.
It covers the Ada 2012 / SPARK 2014 contract specification, and a feature from
a later language version is out of scope for now.
**Status** means:

- **Supported** -- the check kind is classified, a specific fix hint is
  printed, and a broken/fixed fixture pair proves the block and the hint. A
  **Supported (warning shape)** row is the same contract for a proof warning:
  the broken variant proves, prints a `warning:` finding with the hint, and
  the fixed variant prints no block.
- **Hinted** -- the check kind is classified and gets a specific hint, but no
  fixture pair exists yet. No row uses it today.
- **Fallback** -- the message is reported with its location and the generic
  "add the precondition, loop invariant, or postcondition" hint. The check is
  not classified yet.

**Counterexample** says what the block can show. `yes` means the solver's
`when ...` input is parsed when the prover produced one. `budget` means the
provers gave up, so there is no input and the hint raises the proof budget
instead. `n/a` means the finding has no single violating input, as with flow
analysis, and `none` means the run stopped before any check was analysed.
Every `yes` and `budget` kind also has a block on
[Counterexamples](prove-counterexamples.md), so the page states what
the switch prints for that kind.

<!-- diagnostic-matrix:begin -->
| Case | Check or kind | Hint keywords | Counterexample | Status | Fixture |
|------|---------------|---------------|----------------|--------|---------|
| `index` | array index check | index | yes | Supported | `index` |
| `overflow` | overflow check | overflow | yes | Supported | `overflow` |
| `division` | divide by zero | divide, division | yes | Supported | `division` |
| `range` | range check | range | yes | Supported | `range` |
| `discriminant` | discriminant check | discriminant | yes | Supported | `discriminant` |
| `precondition` | precondition | precondition | yes | Supported | `precondition` |
| `postcondition` | postcondition | postcondition, contract | yes | Supported | `postcondition` |
| `assertion` | assertion | assert | yes | Supported | `assertion` |
| `invariant` | postcondition | postcondition, contract, invariant | yes | Supported | `invariant` |
| `invariant_entry` | loop invariant | invariant | yes | Supported | `invariant_entry` |
| `termination` | loop variant | termination, variant | budget | Supported | `termination` |
| `flow` | initialization (flow) | initializ | n/a | Supported | `flow` |
| `typo_attribute` | compile error | none | none | Supported (compile-error shape) | `typo_attribute` |
| `typo_identifier` | compile error | none | none | Supported (compile-error shape) | `typo_identifier` |
| `access` | pointer dereference check | access, pointer | yes | Supported | `access` |
| `subtype_conversion` | range check (subtype conversion) | subtype, range | yes | Supported | `subtype_conversion` |
| `predicate` | predicate check | predicate | yes | Supported | `predicate` |
| `ghost_lemma` | postcondition (lemma) | ghost, lemma, postcondition | yes | Supported | `ghost_lemma` |
| `modular` | range check (modular narrowing) | modular, range | yes | Supported | `modular` |
| `floating_point` | float overflow check | floating, float | yes | Supported | `floating_point` |
| `aliasing` | flow error (aliasing) | aliasing, ownership | n/a | Supported (flow-error shape) | `aliasing` |
| `assigned_value` | assigned value never read (warning) | assigned | n/a | Supported (warning shape) | `assigned_value` |
| `statement_no_effect` | statement has no effect (warning) | effect | n/a | Supported (warning shape) | `statement_no_effect` |
| `unreachable_statement` | unreachable statement (warning) | unreachable | n/a | Supported (warning shape) | `unreachable_statement` |
<!-- diagnostic-matrix:end -->

A **Fallback** row is not a promise. It is the current boundary: the message
still reaches you with its location and source excerpt, but the block cannot
name the check or a fix for it. Treat a fallback finding as a gap to record,
not as a diagnosis you can act on without reading `--verbose`.

No row is Fallback or Hinted today.
Every classified check has a specific hint and a fixture pair that prints it.
The three warning rows are the shape the Ada_CRDT dogfood run prints: an out
parameter nothing reads, a statement the compiler inlined away, and a
statement the flow analysis proved unreachable. Each now has its own
broken/fixed pair, so the worked-example page prints the warning block too.

The 1.74.0 release added the postcondition, assertion, range, discriminant,
pointer dereference, predicate, float overflow, subtype conversion, modular,
lemma, and aliasing pairs.
The 1.77.0 release added the termination pair, and it classified the `loop
variant` check, so a loop that cannot be shown to end now names its own fix
instead of falling back to the generic hint.

Every row has a worked example as well: [Diagnostics block
examples](../reference/prove-diagnostics.md) prints the block each fixture
produces, and the end-to-end suite compares that page with a fresh run.

### Adding or changing a classification

Do all three in the same change; `just diagnostics-coverage-check` fails when
they drift:

1. add or change the branch in `Fix_Hint` in
   `src/core/adacovex-prove_output.adb`;
2. add one row to
   `src/tests/projects/contract-errors/fixtures.toml`: its family, the check
   kind, its shape flags, its README prose, and the spec and body declarations
   of the broken and fixed variants;
3. run `python3 tools/gen-contract-fixtures.py` to write the pair under
   `src/tests/projects/contract-errors/<family>/<class>/`, with its
   `case.toml` and READMEs;
4. change the row above, including its keyword and counterexample shape;
5. regenerate the worked examples on
   [Diagnostics block examples](../reference/prove-diagnostics.md) and the
   counterexample block on
   [Counterexamples](prove-counterexamples.md) with
   `prove_diagnostics.py --write-examples`.

A check kind absent from this matrix is a fallback by definition, so a new
gnatprove category is never silently presented as supported.

### The most common fixes

| Finding | What it means | What to do |
|---------|---------------|------------|
| `array index check`, `range check`, `overflow check` | A value can leave its subtype bounds | State the bound as a subtype constraint, a precondition, or an invariant that the code establishes |
| `divide by zero` | The divisor can be zero | State `Y /= 0` in the precondition of the subprogram that divides |
| `precondition` | A caller cannot establish the callee's precondition | Establish it at the call site, or relax the precondition to what the body needs |
| `postcondition` | The body may not satisfy its own contract | Add the missing fact to a loop invariant, or state the postcondition the body derives |
| `assertion` | A `pragma Assert` may not hold | Add the fact as a loop invariant, or state it where the body makes it true |
| `loop invariant` | The invariant may fail on entry or after an iteration | Move the fact into the invariant, where the loop preserves it |
| `termination` | The proof cannot show the loop or the recursion ends | Add a `Loop_Variant` that decreases on every iteration |
| `initialization` | An object is read before its first write | Write the object before its first read, and declare its `Global` aspect |

The fix hint follows the first finding's kind. Fix that finding first, then
rerun `prove`. The next block names the next finding.

## Contract typos are compile errors

A misspelled attribute (`Doubled'Resul`) or an unknown name in a contract is
a compile error, not a finding. gnatprove stops before the proof, and the
replay keeps the error with its location:

```
 error: <the compiler message>
--> prove_diag_typo_attribute_broken.ads:10:19
   10 |              Post => Doubled'Resul = 2 * X;
      |                              ^
```

The run then exits non-zero and the final line states the prover exit code,
for example `ERROR: gnatprove exited with code 1 (error lines: 1 above)`. No
diagnostics block appears, because no check was proved or disproved.

Fix the contract and rerun. A typo never needs a larger `--steps`.

## When the provers give up

The sub-message `provers gave up before completing the proof` means the solver
ran out of budget. The solver found no counterexample, so the code may be
correct and the check may need a larger budget.

Rerun with a larger `--steps` before you change the contracts. `--steps`
defaults to 10000, and a larger value costs proof time. Raise it for one run
rather than for the whole project.

The block marks such a finding as `(provers gave up)`, its counterexample line
reads `none (the provers gave up before searching)`, and its fix hint raises
`--steps` instead of naming a contract.

## Seeing the before and after yourself

`src/tests/e2e/prove/prove_diagnostics.py` copies one committed project per
case on this page into a scratch root, each with a broken variant and a fixed
counterpart under `src/tests/projects/contract-errors/<family>/<class>/`. The
script reads the case list from the `case.toml` files under that directory,
so every row above has a pair. One family groups the cases that cover one kind
of contract.

```bash
python3 src/tests/e2e/prove/prove_diagnostics.py --keep
adacovex prove --target=obj/prove-diagnostics/prove_diag_index_broken
adacovex prove --target=obj/prove-diagnostics/prove_diag_index_fixed
```

The first run prints the replay and the diagnostics block. The second prints
`Success: all checks proved`. Run one case with `--case=overflow`, and add
`--debug` to print every full prover output. `just prove-e2e` runs the same
script as a gate, and it skips itself when no gnatprove is resolvable.

## Dogfood: Ada_CRDT

The sibling `../Ada_CRDT` crate is the second target the diagnostics are tested on, and `just run-ada-crdt` runs it in strict mode. The run below is the complete level-4 output of 2026-11-24, and it is a clean prover result: 1107 VCs with none unproved and none justified, over 43 analysed units. The assessment grades the tree Gold and [DAL](../glossary/ste100/proof-terms.md#technical-name-design-assurance-level-dal)-C Achieved, docstring coverage is complete at 273 of 273 subprograms, and all 10 441 native tests pass.

The run is clean, but it is not silent: it still prints a diagnostics block
for the proof warnings. A warning is classified and hinted, it prints with a
`warning:` severity, and it never counts as an unproved check or changes the
exit code. The run counts 11 distinct warnings, one per source location,
names the first 8, and states that 3 more follow. The replay also reports
what it filtered: 4 informational notices hidden, 11 repeated diagnostic
lines shown once, and 6 warning lines over 3 distinct messages.

The three warnings are real contract hints. `"Ctx" is set by "Final" but not
used after the call` at `crdt-security-hmac.adb:54:21` and at
`crdt-security-lms.adb:190:24` is classified as `assigned value never read`,
and its hint is `read the value the call writes; an out parameter whose result
nothing reads is dead, so use it or make the parameter in`. `statement has no
effect` at `crdt-security-lms.adb:155:07` repeats through two inlined call
sites, and its hint is `remove the statement, or make it change a value the
code reads; the compiler inlined it away`. `this statement is never reached`
at `crdt-security-lms.adb:255:10` is classified as `unreachable statement`,
and its hint is `remove the unreachable statement, or change the condition
above it so the branch can run`.

None of the three has a counterexample, because none names a failing input.
The block says so rather than staying silent: `counterexample: none (a proof
warning names no failing input)`.

The first two warnings are also real defects in the audited library, not
tooling noise. An `out` parameter that the caller never reads leaves the
SHA-256 context's final block unused, and a statement with no effect means a
parameter was dropped at the call site.

The 1.80.0 release adds the autofix for the last two classes: `--fix` reports
the files, `--fix=PATH` edits one of them, and the pass proves again with a
full reanalysis before it reports the warning gone or rolls the edit back.
The edit planner lives in `Adacovex.Prove_Fix`, and the two warning fixtures
carry its end-to-end check. A new fixable kind needs a branch in `Fixable`,
an edit rule, and the same three e2e checks.

The dogfood run found one gap, and it is fixed: `--suppress-warnings=all` was matched as a tag name, so it suppressed nothing and said so nowhere. The reserved name `all` now hides every tagged informational block, and a regression test in `adacovex_prove_runner_tests` pins it. `--verbose` still streams the raw output, and the default quiet replay still keeps every actionable line.

The committed fixtures under `src/tests/projects/contract-errors/` cover the finding classes, so CI never needs the sibling checkout. The Ada_CRDT run stays a local regression, and the counts above are the numbers it must keep.

## See also

- [Proving and writing proofs](proving.md) -- contracts, VC categories, and
  [proof patches](../glossary/ste100/tooling-terms.md#technical-name-proof-patch) for vendored code
- [Proof patches over vendored code](proving-patches.md) -- adding contracts
  without touching the originals
- [CLI reference -- the `prove` subcommand](../reference/cli-reference-flags.md#the-prove-subcommand)
  -- every `prove` flag
- [SPARK assurance levels](../api-docs/adacovex-spark-levels.md) -- Stone to
  Platinum
