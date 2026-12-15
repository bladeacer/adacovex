# Diagnostics block examples

<!-- no-covex-docs-loc: one worked example per diagnostic case, the line cap does not apply -->

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Explains --diagnostics finding formats and the diagnostics block that adacovex prove prints for each classified check kind.
- ¬ Autofix covers the two mechanical warnings: statement has no effect and unreachable statement.
- ¬ How to read a block: file:line:col error kind, prover identity, source location, check kind, fix hint, and counterexample when present.
- ¬ Case list is generated from fixture projects under contract-errors; keep it in step with the diagnostics-coverage gate.
- ¬ Links to counterexamples and the contributor proof-reading guide.
-->

`adacovex prove` runs [gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove) and reports every check it cannot prove.
Each finding appears in a [diagnostics block](../glossary/ste100/proof-terms.md#technical-name-diagnostics-block) after the replay.
This page shows that block for every check kind the tool classifies, generated from the fixture projects, so it cannot drift from the output.
The contract rules are on [Proving and writing proofs](../how-to/proving.md), and the fix for each check kind is on [Reading a prove failure](../how-to/proving-diagnostics.md).

## Finding formats

`--diagnostics` selects the shape of the finding detail.
`text` is the default block the rest of this page shows.
`json` prints one object with a findings array, `jsonl` prints one object per finding line, and `md` prints a Markdown table.
Every non-text shape carries the same fields: `file`, `line`, `column`, `kind`, `category`, `message`, `counterexample`, and `fix`.
The category is `proof`, `flow`, `budget`, or `warning`.
The message states the outcome in one sentence, and the fix names the change that removes the check.

The block also reports a proof warning it can classify, such as an `out` parameter that nothing reads.
A warning prints with `warning:` instead of `error:`, the category is `warning`, and the run stays green.

Every finding states its counterexample.
When the prover found none, the field reads `none` and names the reason, for example `none (flow analysis names no failing input)`.
A warning and a flow finding name no single breaking input, and a check the provers gave up on says so.

## Autofix

Two warnings have a mechanical fix: `statement has no effect` and `unreachable statement`.
Run `adacovex prove --fix` to list the files that hold one.
The command exits `1` and changes nothing.

Add `--fix=PATH` to edit one file.
The run removes the statement, proves the target again, and reports the warning gone.
A warning that survives rolls the edit back, unless you add `--keep-fix`.
The flag details are on [CLI flag details](cli-reference-flags.md#autofix-for-two-warnings).

One JSON object:

```json
{"prover":"alr:16.1.0","unproved": 1,"findings":[{"location":"prove_diag_index_broken.adb:7:17","file":"prove_diag_index_broken.adb","line": 7,"column": 17,"kind":"array index check","category":"proof","message":"array index check might fail","solver":"CVC5","counterexample":"when I = 1 and T = (2 => 2)","flow":false,"budget":false,"call_sites": 1,"source":"          return T (I);","fix":"state the bound as a subtype constraint or a precondition, so the check follows from the contracts"}]}
```

One JSON object per line:

```json
{"prover":"alr:16.1.0","unproved": 1,"location":"prove_diag_index_broken.adb:7:17","file":"prove_diag_index_broken.adb","line": 7,"column": 17,"kind":"array index check","category":"proof","message":"array index check might fail","solver":"CVC5","counterexample":"when I = 1 and T = (2 => 2)","flow":false,"budget":false,"call_sites": 1,"source":"          return T (I);","fix":"state the bound as a subtype constraint or a precondition, so the check follows from the contracts"}
```

A Markdown block:

```markdown
### Proof findings

**1 unproved check(s)** (prover alr:16.1.0)

| File | Line | Column | Check | Category | Message | Counterexample | Fix |
|------|------|--------|-------|----------|---------|----------------|-----|
| `prove_diag_index_broken.adb` | 7 | 17 | array index check | proof | array index check might fail | when I = 1 and T = (2 => 2) | state the bound as a subtype constraint or a precondition, so the check follows from the contracts |
```

## What this page covers

The examples target the Ada 2012 / SPARK 2014 contract specification.
A feature from a later language version is out of scope for now.
Each case holds two projects: a broken variant with one contract mistake, and a fixed variant that proves.

Most broken variants stop at one check.
The block names the prover, the source location, the check kind, and one fix hint.
A check that the provers could not decide says that they gave up, and its hint raises the proof budget instead of naming a contract.

The last three cases are proof warnings: the broken variant proves, prints a `warning:` finding, and the fixed variant prints no block.

## How to read a block

A finding line reads `file:line:col: error: <kind>`.
The lines under it name the solver set, the counterexample, the source excerpt with a caret ruler, and the fix hint.
The first line states how many checks are unproved and which prover ran.

The prover value is the toolkit the run resolved, so its version can differ from the one below.
The file names, line numbers, kinds, and hints come from the fixture, and they do not change between runs.

A compile error is not a finding.
The proof never starts, no block appears, and the replay keeps the compiler message with its location.
The two typo cases below show that shape.

> **For contributors:** the fixtures live under `src/tests/projects/contract-errors/<family>/`, and `tools/gen-contract-fixtures.py` writes them from `fixtures.toml`.
> Run `python3 src/tests/e2e/prove/prove_diagnostics.py --write-examples` to regenerate the section below from a real run.
> The end-to-end suite checks each case against this page, so an edit here without a matching fixture fails the suite.

<!-- diagnostics-examples:begin -->
## The cases

### `index` -- index check

The broken variant fails the check. The fixed variant, `prove_diag_index_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_index_broken.adb:7:17: error: array index check
      solver: CVC5
      counterexample: when I = 1 and T = (2 => 2)
            return T (I);
                      ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### `overflow` -- overflow check

The broken variant fails the check. The fixed variant, `prove_diag_overflow_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_overflow_broken.adb:7:16: error: overflow check
      solver: CVC5
      counterexample: when X = 536870912
            return 4 * X;
                     ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### `division` -- divide by zero

The broken variant fails the check. The fixed variant, `prove_diag_division_fixed`, proves every check.

```
  proof:      3 unproved check(s) (prover alr:16.1.0)
    prove_diag_division_broken.adb:7:16: error: divide by zero
      solver: CVC5
      counterexample: when Y = 0
            return X / Y;
                     ^
      fix: state the divisor is non-zero as a precondition, so the division check follows
    prove_diag_division_broken.adb:7:16: error: overflow check
      solver: CVC5
      counterexample: none (the prover supplied none)
            return X / Y;
                     ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
    prove_diag_division_broken.ads:11:36: error: divide by zero
      solver: CVC5
      counterexample: none (the prover supplied none)
                Post => Ratio'Result = X / Y;
                                         ^
      fix: state the divisor is non-zero as a precondition, so the division check follows
```

### `range` -- range check

The broken variant fails the check. The fixed variant, `prove_diag_range_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_range_broken.adb:7:14: error: range check
      counterexample: when X = 101
            return X;
                   ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### `discriminant` -- discriminant check

The broken variant fails the check. The fixed variant, `prove_diag_discriminant_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_discriminant_broken.adb:7:15: error: discriminant check
      counterexample: when R = (K => B, Y => 0)
            return R.X;
                    ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### `precondition` -- precondition

The broken variant fails the check. The fixed variant, `prove_diag_precondition_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_precondition_broken.adb:12:14: error: precondition
      counterexample: when X = -1
            return Non_Neg (X);
                   ^
      fix: establish the caller's precondition at the call site, or relax it to what the body needs
```

### `postcondition` -- postcondition

The broken variant fails the check. The fixed variant, `prove_diag_postcondition_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_postcondition_broken.ads:10:19: error: postcondition
      counterexample: when Magnitude'Result = -1
                Post => Magnitude'Result >= 0;
                        ^
      fix: add the missing fact to the loop invariant or the postcondition it derives from
```

### `assertion` -- assertion

The broken variant fails the check. The fixed variant, `prove_diag_assertion_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_assertion_broken.adb:7:22: error: assertion
      counterexample: when X = 101
            pragma Assert (X <= 100);
                           ^
      fix: add the assertion's fact as a loop invariant, or state it where the body makes it true
```

### `invariant` -- postcondition

The broken variant fails the check. The fixed variant, `prove_diag_invariant_fixed`, proves every check.

```
  proof:      2 unproved check(s) (prover alr:16.1.0)
    prove_diag_invariant_broken.adb:9:25: error: overflow check (provers gave up)
      solver: CVC5
      counterexample: none (the provers gave up before searching)
               Total := Total + I;
                              ^
      fix: the provers gave up before completing the proof; raise the proof budget with --steps=<N> (10000 by default)
    prove_diag_invariant_broken.ads:10:19: error: postcondition
      counterexample: none (the prover supplied none)
                Post => Sum_To'Result = N * (N + 1) / 2;
                        ^
      fix: add the missing fact to the loop invariant or the postcondition it derives from
```

### `invariant_entry` -- loop invariant

The broken variant fails the check. The fixed variant, `prove_diag_invariant_entry_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_invariant_entry_broken.adb:9:33: error: loop invariant
      solver: CVC5
      counterexample: when Left = 1 and N = 1
               pragma Loop_Invariant (Left < N);
                                      ^
      fix: move the fact into the loop invariant, where the loop preserves it
```

### `termination` -- loop variant

The broken variant fails the check. The fixed variant, `prove_diag_termination_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_termination_broken.adb:8:31: error: loop variant (provers gave up)
      counterexample: none (the provers gave up before searching)
               pragma Loop_Variant (Decreases => X);
                                    ^
      fix: the provers gave up before completing the proof; raise the proof budget with --steps=<N> (10000 by default)
```

### `flow` -- initialization

The broken variant fails the check. The fixed variant, `prove_diag_flow_fixed`, proves every check.

```
  proof:      2 unproved check(s) (prover alr:16.1.0)
    prove_diag_flow_broken.adb:8:16: error: overflow check
      counterexample: when Offset = 2147482648 and X = 1000
            return X + Offset;
                     ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
    prove_diag_flow_broken.adb:8:18: error: initialization (flow analysis)
      counterexample: none (flow analysis names no failing input)
            return X + Offset;
                       ^
      fix: initialise the object before its first read, and declare its Global aspect
```

### `access` -- pointer dereference check

The broken variant fails the check. The fixed variant, `prove_diag_access_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_access_broken.adb:7:09: error: pointer dereference check
      counterexample: none (the prover supplied none)
            P.all := V;
              ^
      fix: state that the access value is not null as a precondition, or guard the dereference
```

### `predicate` -- predicate check

The broken variant fails the check. The fixed variant, `prove_diag_predicate_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_predicate_broken.adb:7:12: error: predicate check (provers gave up)
      counterexample: none (the provers gave up before searching)
            X := 100;
                 ^
      fix: the provers gave up before completing the proof; raise the proof budget with --steps=<N> (10000 by default)
```

### `floating_point` -- float overflow check

The broken variant fails the check. The fixed variant, `prove_diag_floating_point_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_floating_point_broken.adb:7:14: error: float overflow check
      counterexample: when X = -3.4028235E+38
            Y := X * 2.0;
                   ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### `subtype_conversion` -- range check

The broken variant fails the check. The fixed variant, `prove_diag_subtype_conversion_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_subtype_conversion_broken.adb:7:18: error: range check
      counterexample: when X = -1
            Y := Byte (X);
                       ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### `modular` -- range check

The broken variant fails the check. The fixed variant, `prove_diag_modular_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_modular_broken.adb:7:20: error: range check
      counterexample: when X = 16
            Y := Mod_16 (X);
                         ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### `ghost_lemma` -- postcondition

The broken variant fails the check. The fixed variant, `prove_diag_ghost_lemma_fixed`, proves every check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_ghost_lemma_broken.ads:10:19: error: postcondition
      counterexample: when X = 1
                Post => X > 1;
                        ^
      fix: add the missing fact to the loop invariant or the postcondition it derives from
```

### `aliasing` -- flow error

The broken variant stops before the proof, so it prints no block. The fixed variant, `prove_diag_aliasing_fixed`, proves every check.

```
 error: writable actual for "X" overlaps with actual for "Y"
--> prove_diag_aliasing_broken.adb:14:13
   14 |          Swap (V, V);
      |                ^
```

### `typo_attribute` -- compile error

The broken variant stops before the proof, so it prints no block. The fixed variant, `prove_diag_typo_attribute_fixed`, proves every check.

```
 error: unrecognized attribute "Resul"
--> prove_diag_typo_attribute_broken.ads:10:27
   10 |              Post => Doubled'Resul = 2 * X;
      |                              ^~~~~
      + possible misspelling of "Result"
```

### `typo_identifier` -- compile error

The broken variant stops before the proof, so it prints no block. The fixed variant, `prove_diag_typo_identifier_fixed`, proves every check.

```
 error: "Max_Value" is undefined
--> prove_diag_typo_identifier_broken.ads:9:29
    9 |         with Pre  => X in 0 .. Max_Value,
      |                                ^~~~~~~~~
```

### `assigned_value` -- assigned value never read

The broken variant proves, but it prints a proof warning. The fixed variant, `prove_diag_assigned_value_fixed`, proves every check.

```
  proof:      0 unproved check(s); 1 warning(s) (prover alr:16.1.0)
    prove_diag_assigned_value_broken.adb:16:18: warning: assigned value never read
      counterexample: none (a proof warning names no failing input)
            Set_Value (Ctx, Result);
                       ^
      fix: read the value the call writes; an out parameter whose result nothing reads is dead, so use it or make the parameter in
```

### `statement_no_effect` -- statement has no effect

The broken variant proves, but it prints a proof warning. The fixed variant, `prove_diag_statement_no_effect_fixed`, proves every check.

```
  proof:      0 unproved check(s); 1 warning(s) (prover alr:16.1.0)
    prove_diag_statement_no_effect_broken.adb:8:07: warning: statement has no effect
      counterexample: none (a proof warning names no failing input)
            if Sig'Length = 4 then
            ^
      fix: remove the statement, or make it change a value the code reads; the compiler inlined it away
```

### `unreachable_statement` -- unreachable statement

The broken variant proves, but it prints a proof warning. The fixed variant, `prove_diag_unreachable_statement_fixed`, proves every check.

```
  proof:      0 unproved check(s); 1 warning(s) (prover alr:16.1.0)
    prove_diag_unreachable_statement_broken.adb:12:25: warning: unreachable statement
      counterexample: none (a proof warning names no failing input)
               when others => return 4;
                              ^
      fix: remove the unreachable statement, or change the condition above it so the branch can run
```

<!-- diagnostics-examples:end -->

## See also

- [Counterexamples](../how-to/prove-counterexamples.md) -- how the breaking-input search
  works, and one block per contract kind
- [Reading a prove failure](../how-to/proving-diagnostics.md) -- the
  output modes, the matrix of check kinds, and the fix for each one
- [CLI reference -- the `prove` subcommand](cli-reference-flags.md#the-prove-subcommand)
  -- every `prove` flag
- [Proving and writing proofs](../how-to/proving.md) -- contracts,
  [VCs](../glossary/ste100/proof-terms.md#technical-name-verification-condition-vc), and proof patches
