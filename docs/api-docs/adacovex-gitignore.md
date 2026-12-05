# Adacovex.Gitignore

Reader and matcher for a project's root ``.gitignore``.
A generated or dependency tree that git already ignores is not project
source, so the source walk skips it by default. The walker reads
``<target>/.gitignore`` once and asks ``Ignored`` for every directory and
``.ads`` file it meets, with the path relative to the target root.

The accepted grammar is the gitignore subset a project file uses in
practice:
- a blank line is ignored, and a line whose first character is ``#`` is a
comment;
- a leading ``!`` negates the pattern, so the last matching pattern decides;
- a trailing ``/`` makes the pattern match directories only;
- a leading ``/``, or a ``/`` inside the pattern, anchors it to the target
root; a pattern without a slash matches a base name at any depth;
- ``*`` matches any run of characters except ``/``, ``?`` matches one character
except ``/``, and ``**`` matches any run of characters including ``/``.

A ``!`` negation cannot re-include a file below an ignored directory,
because the walk never descends into that directory. This is the same rule
git applies.

The loader keeps at most Max_Patterns patterns, each at most
Max_Pattern_Len characters wide. A file with more patterns, or a longer
pattern, is not applied in full; the loader prints the rule it dropped on
standard error, so a skipped rule never passes silently.
HLR-SCAN: Source scanning

> **Note:** 6 public item(s) shown below; 3 private internal item(s) are in the `private` section.

## Types

### type Pattern

```ada
type Pattern is record
Text     : String (1 .. Max_Pattern_Len) := (others => ' ');
Len      : Natural range 0 .. Max_Pattern_Len := 0;
Negated  : Boolean := False;
Dir_Only : Boolean := False;
Anchored : Boolean := False;
end record;
```

> One parsed rule: its text, its length, and the three flags that decide how it matches.

### type Pattern_Array

```ada
type Pattern_Array is array (Positive range 1 .. Max_Patterns) of Pattern;
```

> The fixed rule store, one slot per parsed line.

### type Pattern_Set

```ada
type Pattern_Set is record
Items  : Pattern_Array;
Length : Natural range 0 .. Max_Patterns := 0;
end record;
```

> The rules one file supplies, in file order, and how many it supplies.

## Functions

### function Ignored (S : Adacovex.Gitignore.Pattern_Set; Rel_Path : Standard.String; Is_Dir : Standard.Boolean) return Standard.Boolean `[Pre]` `[Global]`

> Whether a path relative to the target root is ignored. Evaluate every pattern in order, so the last one that matches decides: a negated match re-includes the path, and a positive match ignores it.

| Parameter | Description |
|-----------|-------------|
| `Is_Dir` | True when the path names a directory. |
| `Rel_Path` | Path relative to the target root, with '/' separators. |
| `S` | Pattern set. |

**Returns:** True when the path is ignored.

### function Is_Empty (S : Adacovex.Gitignore.Pattern_Set) return Standard.Boolean `[Global]`

> True when the set carries no pattern.

| Parameter | Description |
|-----------|-------------|
| `S` | Pattern set. |

**Returns:** True when no pattern was loaded.

### function Load (Target_Dir : Standard.String) return Adacovex.Gitignore.Pattern_Set `[Pre]`

> Read `<Target_Dir>/.gitignore`. A missing or unreadable file returns `Empty`. Trailing spaces and a CRLF line end are stripped before the pattern is parsed.

| Parameter | Description |
|-----------|-------------|
| `Target_Dir` | Project root that carries the file. |

**Returns:** The patterns the file lists, in file order.

---

## Private Section

- **type** `Pattern`
- **type** `Pattern_Array`
- **type** `Pattern_Set`
