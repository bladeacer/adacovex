with Ada.Strings.Unbounded;
with Adacovex.Prove;
with Adacovex.Prove_Output;

--  Autofix for the two mechanical proof warnings.
--
--  Two warning classes have a fix that is a source edit and nothing else:
--
--  - `statement has no effect` names an `if` statement the compiler inlined
--    away, or a statement whose result nothing reads;
--  - `unreachable statement` names a statement the flow analysis proved
--    cannot run, most often a `when others` branch every value already
--    covers.
--
--  The edit removes the named statement: the whole `if ... end if` block when
--  the body is a bare `null;`, the case alternative when the column sits
--  after `=>`, and the single line otherwise. Nothing else changes.
--
--  A file is edited only when the caller opts in with `--fix=PATH`. A bare
--  `--fix` reports the files and exits non-zero. After an edit the prove
--  subcommand runs again, so the report states whether the warning is gone.
--  An edit whose warning survives is rolled back unless `--keep-fix` is
--  given.
--
--  HLR-PROVE: Proof diagnostics

package Adacovex.Prove_Fix is

   --  How many fixable warnings one run acts on. A target with more reports
   --  the first set and the count.
   Max_Requests : constant := 16;

   --  The warning class an edit targets.
   type Fix_Kind is
     (No_Effect,
      --  The statement does nothing and is safe to remove.
      Unreachable);
   --  The statement cannot run and is safe to remove.

   --  One fixable warning: the file as the prover named it, the location, and
   --  the class that selects the edit.
   type Fix_Request is record
      --  The source file name the prover reported.
      File   : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      --  One-based line number of the statement.
      Line   : Natural := 0;
      --  One-based column of the statement, or 0 when the prover gave none.
      Column : Natural := 0;
      --  The warning class.
      Kind   : Fix_Kind := No_Effect;
   end record;

   --  The fixed request array one collection fills.
   type Fix_Array is array (1 .. Max_Requests) of Fix_Request;

   --  The fixable warnings of one prove run.
   type Fix_List is record
      --  Entries filled in Items (<= Max_Requests).
      Count : Natural := 0;
      --  The collected warnings, in stream order.
      Items : Fix_Array;
   end record;

   --  True when a check kind has a mechanical fix.
   --  @param Kind  The check kind the diagnostics block names.
   --  @return True for the two fixable warning classes.
   function Fixable (Kind : String) return Boolean
   with SPARK_Mode => On, Global => null;

   --  Map a fixable kind to its class.
   --  @param Kind  A kind for which Fixable is True.
   --  @return The edit class.
   function Kind_Of (Kind : String) return Fix_Kind
   with SPARK_Mode => On, Global => null, Pre => Fixable (Kind);

   --  True when a source line opens an `if` block.
   --  @param Line  One source line, indentation included.
   --  @return True when the first token is `if`.
   function Block_Statement (Line : String) return Boolean
   with SPARK_Mode => On, Global => null;

   --  True when a column sits after a case alternative arrow (`=>`), so the
   --  statement shares its line with the alternative.
   --  @param Line  One source line.
   --  @param Column  One-based column, or 0 when the prover gave none.
   --  @return True when `=>` precedes the column.
   function Case_Alternative (Line : String; Column : Natural) return Boolean
   with SPARK_Mode => On, Global => null;

   --  True when the column is the first code on the line and the line ends
   --  with a semicolon, so removing the line removes exactly the statement.
   --  @param Line  One source line.
   --  @param Column  One-based column, or 0 when the prover gave none.
   --  @return True when the line holds one statement and no other code.
   function Sole_Statement (Line : String; Column : Natural) return Boolean
   with SPARK_Mode => On, Global => null;

   --  Collect the fixable warnings from the findings of a prove run.
   --  @param Stats  Findings gathered by the concise pass.
   --  @return The fixable warnings, in stream order.
   function Collect
     (Stats : Adacovex.Prove_Output.Failure_Stats) return Fix_List;

   --  Report the fixable warnings and the opt-in rule, without editing.
   --  @param List  Fixable warnings of the run.
   --  @param Target  Project root the report names.
   procedure Report (List : Fix_List; Target : String);

   --  Apply the opted-in edits, prove the target again, and report which
   --  warnings are gone. An edit whose warning survives is rolled back unless
   --  Keep is True.
   --  @param Target  Project root directory.
   --  @param List  Fixable warnings of the first run.
   --  @param Opted  Comma-separated opt-in paths (`--fix=PATH`).
   --  @param Keep  True when a surviving warning keeps its edit.
   --  @param Opts  The prove options the first run used.
   --  @param All_Fixed  True when every fixable warning is gone.
   procedure Run
     (Target    : String;
      List      : Fix_List;
      Opted     : String;
      Keep      : Boolean;
      Opts      : Adacovex.Prove.Prove_Options;
      All_Fixed : out Boolean);

end Adacovex.Prove_Fix;
