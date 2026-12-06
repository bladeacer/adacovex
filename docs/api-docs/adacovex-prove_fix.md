# Adacovex.Prove_Fix

Autofix for the two mechanical proof warnings.

Two warning classes have a fix that is a source edit and nothing else:
- ``statement has no effect`` names an ``if`` statement the compiler inlined
away, or a statement whose result nothing reads;
- ``unreachable statement`` names a statement the flow analysis proved
cannot run, most often a ``when others`` branch every value already
covers.

The edit removes the named statement: the whole ``if ... end if`` block when
the body is a bare ``null;``, the case alternative when the column sits
after ``=>``, and the single line otherwise. Nothing else changes.

A file is edited only when the caller opts in with ``--fix=PATH``. A bare
``--fix`` reports the files and exits non-zero. After an edit the prove
subcommand runs again, so the report states whether the warning is gone.
An edit whose warning survives is rolled back unless ``--keep-fix`` is
given.

HLR-PROVE: Proof diagnostics

> **Note:** All items in this package are public.

## Types

### type Fix_Array

```ada
type Fix_Array is array (1 .. Max_Requests) of Fix_Request;
```

> The fixed request array one collection fills.

### type Fix_Kind

```ada
type Fix_Kind is
(No_Effect,
Unreachable);
```

> The statement cannot run and is safe to remove.

### type Fix_List

```ada
type Fix_List is record
Count : Natural := 0;
Items : Fix_Array;
end record;
```

> The fixable warnings of one prove run.

### type Fix_Request

```ada
type Fix_Request is record
File   : Ada.Strings.Unbounded.Unbounded_String :=
Ada.Strings.Unbounded.Null_Unbounded_String;
Line   : Natural := 0;
Column : Natural := 0;
Kind   : Fix_Kind := No_Effect;
end record;
```

> One fixable warning: the file as the prover named it, the location, and the class that selects the edit.

## Functions

### function Block_Statement (Line : Standard.String) return Standard.Boolean `[Global]` `[SPARK]`

> True when a source line opens an `if` block.

| Parameter | Description |
|-----------|-------------|
| `Line` | One source line, indentation included. |

**Returns:** True when the first token is `if`.

### function Case_Alternative (Line : Standard.String; Column : Standard.Natural) return Standard.Boolean `[Global]` `[SPARK]`

> True when a column sits after a case alternative arrow (`=>`), so the statement shares its line with the alternative.

| Parameter | Description |
|-----------|-------------|
| `Column` | One-based column, or 0 when the prover gave none. |
| `Line` | One source line. |

**Returns:** True when `=>` precedes the column.

### function Collect (Stats : Adacovex.Prove_Output.Failure_Stats) return Adacovex.Prove_Fix.Fix_List

> Collect the fixable warnings from the findings of a prove run.

| Parameter | Description |
|-----------|-------------|
| `Stats` | Findings gathered by the concise pass. |

**Returns:** The fixable warnings, in stream order.

### function Fixable (Kind : Standard.String) return Standard.Boolean `[Global]` `[SPARK]`

> True when a check kind has a mechanical fix.

| Parameter | Description |
|-----------|-------------|
| `Kind` | The check kind the diagnostics block names. |

**Returns:** True for the two fixable warning classes.

### function Kind_Of (Kind : Standard.String) return Adacovex.Prove_Fix.Fix_Kind `[Pre]` `[Global]` `[SPARK]`

> Map a fixable kind to its class.

| Parameter | Description |
|-----------|-------------|
| `Kind` | A kind for which Fixable is True. |

**Returns:** The edit class.

### function Sole_Statement (Line : Standard.String; Column : Standard.Natural) return Standard.Boolean `[Global]` `[SPARK]`

> True when the column is the first code on the line and the line ends with a semicolon, so removing the line removes exactly the statement.

| Parameter | Description |
|-----------|-------------|
| `Column` | One-based column, or 0 when the prover gave none. |
| `Line` | One source line. |

**Returns:** True when the line holds one statement and no other code.

## Procedures

### procedure Report (List : Adacovex.Prove_Fix.Fix_List; Target : Standard.String)

> Report the fixable warnings and the opt-in rule, without editing.

| Parameter | Description |
|-----------|-------------|
| `List` | Fixable warnings of the run. |
| `Target` | Project root the report names. |

### procedure Run (Target : Standard.String; List : Adacovex.Prove_Fix.Fix_List; Opted : Standard.String; Keep : Standard.Boolean; Opts : Adacovex.Prove.Prove_Options; All_Fixed : Standard.Boolean)

> Apply the opted-in edits, prove the target again, and report which warnings are gone. An edit whose warning survives is rolled back unless Keep is True.

| Parameter | Description |
|-----------|-------------|
| `All_Fixed` | True when every fixable warning is gone. |
| `Keep` | True when a surviving warning keeps its edit. |
| `List` | Fixable warnings of the first run. |
| `Opted` | Comma-separated opt-in paths (`--fix=PATH`). |
| `Opts` | The prove options the first run used. |
| `Target` | Project root directory. |
