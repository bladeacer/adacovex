--  One-line ASCII progress for a long run.
--
--  A run that scans, proves, and renders spends its time in a few phases.
--  This unit shows how far the run has got in one line:
--
--     [####------] 3/8 compliance
--
--  A terminal redraws that line in place. A pipe, a CI log, and a run with
--  `--no-progress`, `--verbose`, `CI`, or `NO_COLOR` instead print one line
--  per phase, so a captured log stays readable and diffable. The glyphs are
--  ASCII in every case, so a screen reader and a plain text file read the
--  same text. Colour decorates the filled cells only, and a run that opted
--  out of colour prints the bar unchanged.
--
--  SPARK split: the width clamp and the fill arithmetic are proved
--  (`SPARK_Mode On`). The writer reads the terminal state and writes to
--  standard output, so it is a default-off I/O body, the same shape as
--  Adacovex.Ansi. The package carries no explicit `pragma SPARK_Mode (Off)`.
--  HLR-PROGRESS: Terminal progress display

package Adacovex.Progress is

   --  Narrowest and widest bar, in cells. A terminal narrower than 40
   --  columns keeps a 40-cell bar, and a wider one stops growing at 120.
   Min_Width : constant := 40;
   Max_Width : constant := 120;

   --  Longest phase label the bar shows. A longer label is cut to this many
   --  characters instead of pushing the line past its cap.
   Max_Label : constant := 24;

   --  Largest line the renderer returns: the widest bar, both brackets, the
   --  counter, and the longest label.
   Max_Line : constant := 192;

   --  Clamp a terminal width to the bar's own range.
   --  @param Columns  Terminal columns, from $COLUMNS or the default.
   --  @return Columns clamped to Min_Width .. Max_Width.
   function Clamp_Width (Columns : Natural) return Natural
   with
     SPARK_Mode => On,
     Global     => null,
     Post       => Clamp_Width'Result in Min_Width .. Max_Width;

   --  Number of filled bar cells for a phase that has finished Done of Total.
   --  @param Done  Phases finished.
   --  @param Total  Phases in the run, greater than zero.
   --  @param Width  Bar width in cells.
   --  @return Filled cells, at most Width.
   function Filled (Done, Total, Width : Natural) return Natural
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        =>
       Width <= Max_Width
       and then Total > 0
       and then Done <= Total
       and then Done <= Natural'Last / Max_Width;

   --  True when a bar may animate in place. Set by Init from the terminal
   --  state and the environment. When False, Draw prints one line per
   --  phase instead.
   Enabled : Boolean := False;

   --  Decide whether a bar may animate for a run. This is the pure,
   --  testable core of Init; it never touches the environment.
   --  @param No_Progress  True when --no-progress is given.
   --  @param Plain_Output  True when --verbose asks for one line per phase.
   --  @param CI_Set  True when a CI variable is present.
   --  @param No_Color_Set  True when NO_COLOR is present.
   --  @param Is_Terminal  True when standard output is a terminal.
   --  @return True when the bar may redraw in place.
   function Allowed
     (No_Progress  : Boolean;
      Plain_Output : Boolean;
      CI_Set       : Boolean;
      No_Color_Set : Boolean;
      Is_Terminal  : Boolean) return Boolean
   with
     SPARK_Mode => On,
     Global     => null,
     Post       =>
       Allowed'Result
       = (not No_Progress
          and then not Plain_Output
          and then not CI_Set
          and then not No_Color_Set
          and then Is_Terminal);

   --  Resolve progress support once from the environment and the terminal:
   --  enabled unless --no-progress, --verbose, `CI`, or `NO_COLOR` is set,
   --  or standard output is not a terminal. Idempotent.
   --  @param No_Progress  True when --no-progress is given.
   --  @param Plain_Output  True when --verbose asks for one line per phase.
   procedure Init (No_Progress : Boolean; Plain_Output : Boolean := False);

   --  Render one phase line without writing it.
   --  @param Done  Phases finished, at most Total.
   --  @param Total  Phases in the run, greater than zero.
   --  @param Label  Phase name; cut to Max_Label characters.
   --  @param Width  Bar width in cells.
   --  @return The line, ASCII only, at most Max_Line characters.
   function Render
     (Done, Total : Natural; Label : String; Width : Natural) return String
   with
     Pre =>
       Width in Min_Width .. Max_Width
       and then Total > 0
       and then Done <= Total
       and then Done <= Natural'Last / Max_Width;

   --  Show how far the run has got. On a terminal this redraws one line in
   --  place; otherwise it prints one line for this phase.
   --  @param Done  Phases finished, at most Total.
   --  @param Total  Phases in the run, greater than zero.
   --  @param Label  Phase name.
   procedure Draw (Done, Total : Natural; Label : String);

   --  End the progress line, so the summary starts on its own line. Does
   --  nothing when no bar was drawn.
   procedure Finish;

end Adacovex.Progress;
