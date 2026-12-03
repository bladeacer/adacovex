# Adacovex.Progress

One-line ASCII progress for a long run.

A run that scans, proves, and renders spends its time in a few phases.
This unit shows how far the run has got in one line:

..  code-block:: ada

    [####------] 3/8 compliance

A terminal redraws that line in place. A pipe, a CI log, and a run with
``--no-progress``, ``--verbose``, ``CI``, or ``NO_COLOR`` instead print one line
per phase, so a captured log stays readable and diffable. The glyphs are
ASCII in every case, so a screen reader and a plain text file read the
same text. Colour decorates the filled cells only, and a run that opted
out of colour prints the bar unchanged.

SPARK split: the width clamp and the fill arithmetic are proved
(``SPARK_Mode On``). The writer reads the terminal state and writes to
standard output, so it is a default-off I/O body, the same shape as
Adacovex.Ansi. The package carries no explicit ``pragma SPARK_Mode (Off)``.
HLR-PROGRESS: Terminal progress display

> **Note:** All items in this package are public.

## Functions

### function Allowed (No_Progress : Standard.Boolean; Plain_Output : Standard.Boolean; CI_Set : Standard.Boolean; No_Color_Set : Standard.Boolean; Is_Terminal : Standard.Boolean) return Standard.Boolean `[Post]` `[Global]` `[SPARK]`

> Decide whether a bar may animate for a run. This is the pure, testable core of Init; it never touches the environment.

| Parameter | Description |
|-----------|-------------|
| `CI_Set` | True when a CI variable is present. |
| `Is_Terminal` | True when standard output is a terminal. |
| `No_Color_Set` | True when NO_COLOR is present. |
| `No_Progress` | True when --no-progress is given. |
| `Plain_Output` | True when --verbose asks for one line per phase. |

**Returns:** True when the bar may redraw in place.

### function Clamp_Width (Columns : Standard.Natural) return Standard.Natural `[Post]` `[Global]` `[SPARK]`

> Clamp a terminal width to the bar's own range.

| Parameter | Description |
|-----------|-------------|
| `Columns` | Terminal columns, from $COLUMNS or the default. |

**Returns:** Columns clamped to Min_Width .. Max_Width.

### function Filled (Done : Standard.Natural; Total : Standard.Natural; Width : Standard.Natural) return Standard.Natural `[Pre]` `[Global]` `[SPARK]`

> Number of filled bar cells for a phase that has finished Done of Total.

| Parameter | Description |
|-----------|-------------|
| `Done` | Phases finished. |
| `Total` | Phases in the run, greater than zero. |
| `Width` | Bar width in cells. |

**Returns:** Filled cells, at most Width.

### function Render (Done : Standard.Natural; Total : Standard.Natural; Label : Standard.String; Width : Standard.Natural) return Standard.String `[Pre]`

> Render one phase line without writing it.

| Parameter | Description |
|-----------|-------------|
| `Done` | Phases finished, at most Total. |
| `Label` | Phase name; cut to Max_Label characters. |
| `Total` | Phases in the run, greater than zero. |
| `Width` | Bar width in cells. |

**Returns:** The line, ASCII only, at most Max_Line characters.

## Procedures

### procedure Draw (Done : Standard.Natural; Total : Standard.Natural; Label : Standard.String)

> Show how far the run has got. On a terminal this redraws one line in place; otherwise it prints one line for this phase.

| Parameter | Description |
|-----------|-------------|
| `Done` | Phases finished, at most Total. |
| `Label` | Phase name. |
| `Total` | Phases in the run, greater than zero. |

### procedure Finish

> End the progress line, so the summary starts on its own line. Does nothing when no bar was drawn.

### procedure Init (No_Progress : Standard.Boolean; Plain_Output : Standard.Boolean)

> Resolve progress support once from the environment and the terminal: enabled unless --no-progress, --verbose, `CI`, or `NO_COLOR` is set, or standard output is not a terminal. Idempotent.

| Parameter | Description |
|-----------|-------------|
| `No_Progress` | True when --no-progress is given. |
| `Plain_Output` | True when --verbose asks for one line per phase. |
