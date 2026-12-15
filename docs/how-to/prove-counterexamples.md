# Counterexamples

<!-- no-covex-docs-loc: one worked block per contract kind, the line cap does not apply -->

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: how-to.
- ¬ Counterexample search asks the prover for a breaking input on every failed check; enabled by default with --counterexamples=on|off.
- ¬ States the proof-time cost of the search on a failed check.
- ¬ How to read a counterexample line naming the input that breaks the check.
- ¬ Worked diagnostics block per contract kind; keep examples tied to real prover output.
-->

`adacovex prove` asks the prover for a breaking input on every failed check.
That input is the counterexample.
The [diagnostics block](../glossary/ste100/proof-terms.md#technical-name-diagnostics-block) prints the input beside its fix hint.
This page states how to enable or disable the search, and it shows the block for each contract kind.

## Enabling the search

The search is on by default, so a plain `adacovex prove` reports a breaking input when the prover finds one.
Five forms select the same behaviour:

- the default, with no flag;
- `--counterexamples=on`;
- a bare `--counterexamples`, which keeps the default on;
- `--args="--counterexamples=on"`, the raw [gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove) passthrough;
- `prove-counterexamples: on` on the CI [action](../reference/ci-cd-action.md).

`--counterexamples=off` is the only form that skips the search.
A run that skips it reports the verdict alone, with no breaking input.
Every form reaches the same gnatprove switch.

## What the switch costs

The search costs proof time on a failed check.
The prover looks for one input that breaks the check.
It prints that input when it finds one.
A run that only needs the verdict can turn the search off and save that time.

The switch is part of the [gnatprove](../glossary/ste100/identifiers.md#technical-name-gnatprove) option string.
The option string is part of the proof [result cache](../glossary/ste100/tooling-terms.md#technical-name-result-cache) identity.
A run with `on` and a run with `off` therefore keep separate cache entries.
A later run reuses the entry that matches its own switch, and `--force` bypasses the cache for one run.

## Reading the counterexample line

The counterexample line names the input that breaks the check, for example `when I = 1 and T = (2 => 2)`.
A check with no single breaking input says `none` and names the reason.
A flow finding has no input to name.
A check the provers gave up on says so, and names the reason.

A finding that carries a counterexample is never a budget finding.
A `(provers gave up)` marker on such a finding covers a sibling sub-check that needs a larger `--steps`.
A check that really ran out of budget has no counterexample, and its fix hint raises `--steps` instead.

## One block per contract kind

Each block below is the [diagnostics block](../glossary/ste100/proof-terms.md#technical-name-diagnostics-block) of one fixture project.
The fixture fails the named check, so the block shows the counterexample shape for that contract kind.
The full set of cases, including the compile-error and warning shapes, is on [Diagnostics block examples](../reference/prove-diagnostics.md).

<!-- counterexample-examples:begin -->
### array index check

The `index` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_index_broken.adb:7:17: error: array index check
      solver: CVC5
      counterexample: when I = 1 and T = (2 => 2)
            return T (I);
                      ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### overflow check

The `overflow` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_overflow_broken.adb:7:16: error: overflow check
      solver: CVC5
      counterexample: when X = 536870912
            return 4 * X;
                     ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### divide by zero

The `division` fixture fails this check.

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

### range check

The `range` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_range_broken.adb:7:14: error: range check
      counterexample: when X = 101
            return X;
                   ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### discriminant check

The `discriminant` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_discriminant_broken.adb:7:15: error: discriminant check
      counterexample: when R = (K => B, Y => 0)
            return R.X;
                    ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### precondition

The `precondition` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_precondition_broken.adb:12:14: error: precondition
      counterexample: when X = -1
            return Non_Neg (X);
                   ^
      fix: establish the caller's precondition at the call site, or relax it to what the body needs
```

### postcondition

The `postcondition` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_postcondition_broken.ads:10:19: error: postcondition
      counterexample: when Magnitude'Result = -1
                Post => Magnitude'Result >= 0;
                        ^
      fix: add the missing fact to the loop invariant or the postcondition it derives from
```

### assertion

The `assertion` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_assertion_broken.adb:7:22: error: assertion
      counterexample: when X = 101
            pragma Assert (X <= 100);
                           ^
      fix: add the assertion's fact as a loop invariant, or state it where the body makes it true
```

### loop invariant

The `invariant_entry` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_invariant_entry_broken.adb:9:33: error: loop invariant
      solver: CVC5
      counterexample: when Left = 1 and N = 1
               pragma Loop_Invariant (Left < N);
                                      ^
      fix: move the fact into the loop invariant, where the loop preserves it
```

### loop variant

The `termination` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_termination_broken.adb:8:31: error: loop variant (provers gave up)
      counterexample: none (the provers gave up before searching)
               pragma Loop_Variant (Decreases => X);
                                    ^
      fix: the provers gave up before completing the proof; raise the proof budget with --steps=<N> (10000 by default)
```

### pointer dereference check

The `access` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_access_broken.adb:7:09: error: pointer dereference check
      counterexample: none (the prover supplied none)
            P.all := V;
              ^
      fix: state that the access value is not null as a precondition, or guard the dereference
```

### range check (subtype conversion)

The `subtype_conversion` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_subtype_conversion_broken.adb:7:18: error: range check
      counterexample: when X = -1
            Y := Byte (X);
                       ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### predicate check

The `predicate` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_predicate_broken.adb:7:12: error: predicate check (provers gave up)
      counterexample: none (the provers gave up before searching)
            X := 100;
                 ^
      fix: the provers gave up before completing the proof; raise the proof budget with --steps=<N> (10000 by default)
```

### postcondition (lemma)

The `ghost_lemma` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_ghost_lemma_broken.ads:10:19: error: postcondition
      counterexample: when X = 1
                Post => X > 1;
                        ^
      fix: add the missing fact to the loop invariant or the postcondition it derives from
```

### range check (modular narrowing)

The `modular` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_modular_broken.adb:7:20: error: range check
      counterexample: when X = 16
            Y := Mod_16 (X);
                         ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

### float overflow check

The `floating_point` fixture fails this check.

```
  proof:      1 unproved check(s) (prover alr:16.1.0)
    prove_diag_floating_point_broken.adb:7:14: error: float overflow check
      counterexample: when X = -3.4028235E+38
            Y := X * 2.0;
                   ^
      fix: state the bound as a subtype constraint or a precondition, so the check follows from the contracts
```

<!-- counterexample-examples:end -->

## See also

- [Diagnostics block examples](../reference/prove-diagnostics.md) -- the block for every
  case, generated from the fixture projects
- [Reading a prove failure](proving-diagnostics.md) -- the
  matrix of check kinds and the fix for each one
- [CLI reference -- the `prove` subcommand](../reference/cli-reference-flags.md#the-prove-subcommand)
  -- every `prove` flag
