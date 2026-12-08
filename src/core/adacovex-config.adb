with Ada.Command_Line;
with Ada.Directories;
with Ada.Strings.Fixed;
with Ada.Text_IO;
with Adacovex.CPUs;
with Adacovex.Paths;
with Adacovex.Prover_Version;
with Adacovex.Timezones;

package body Adacovex.Config is

   use type Types.SBOM_Format_Kind;
   use type Types.Spark_Metric_Kind;
   use type Types.Spark_Group_Kind;
   use type Types.Spark_Report_Kind;

   --  Subcommands that can precede --help and select their own topic. The
   --  bare words only: a flag before --help must not narrow the full usage.
   Subcommands_With_Help : constant String :=
     "|sbom|prove|status|man|tldr|init|complexity|spark-coverage|completion|";

   function Has_Prefix (S : String; Prefix : String) return Boolean
   with
     SPARK_Mode => On,
     Post       =>
       Has_Prefix'Result
       = (S'Length >= Prefix'Length
          and then (for all I in Prefix'Range =>
                      S (S'First + (I - Prefix'First)) = Prefix (I))),
     Global     => null
   is
   begin
      if S'Length < Prefix'Length then
         return False;
      end if;
      for I in Prefix'Range loop
         pragma
           Loop_Invariant
             (for all J in Prefix'First .. I - 1 =>
                S (S'First + (J - Prefix'First)) = Prefix (J));
         if S (S'First + (I - Prefix'First)) /= Prefix (I) then
            return False;
         end if;
      end loop;
      return True;
   end Has_Prefix;

   --  True when S looks like a help-topic token: a --flag or a bare
   --  word (letters/hyphens only). Used by the `help` keyword to decide
   --  whether the neighboring argument names the topic (help --serve,
   --  help serve, --serve help). Unknown words are still accepted and
   --  Print_Topic_Help reports them as unknown rather than crashing.
   function Is_Help_Topic (S : String) return Boolean
   with
     SPARK_Mode => On,
     Post       =>
       Is_Help_Topic'Result
       = (S'Length > 0
          and then (S (S'First) = '-'
                    or else (for all I in S'Range =>
                               S (I) in 'a' .. 'z' | 'A' .. 'Z' | '-'))),
     Global     => null
   is
   begin
      if S'Length = 0 then
         return False;
      end if;
      if S (S'First) = '-' then
         return True;
      end if;
      for I in S'Range loop
         pragma
           Loop_Invariant
             (for all J in S'First .. I - 1 =>
                S (J) in 'a' .. 'z' | 'A' .. 'Z' | '-');
         if S (I) in 'a' .. 'z' | 'A' .. 'Z' | '-' then
            null;
         else
            return False;
         end if;
      end loop;
      return True;
   end Is_Help_Topic;

   --  Expand a leading ~ in Path to the user's home directory. The work is
   --  delegated to Adacovex.Paths.Expand_User, which expands "~" and
   --  "~/rest" (also "~\rest" on Windows), leaves a "~user" form unchanged
   --  (only the shell can resolve another user's home), and resolves the
   --  home from HOME, then USERPROFILE (Windows), then the system temp
   --  directory -- so a home-less environment still produces a usable path
   --  instead of a literal "~/".
   function Expand_User_Path (Path : String) return String is
   begin
      return Adacovex.Paths.Expand_User (Path);
   end Expand_User_Path;

   --  Case-insensitive test for the literal "all" (the --standard=all value).
   --  The upper-cased-buffer comparison collapses to three exact
   --  case-insensitive character tests, so the postcondition characterizes
   --  the result directly -- no quantified Post over the uppercased buffer
   --  is needed (the forms that were attempted blew the prover's step
   --  budget; see the 1.15.0 changelog).
   function Is_All (S : String) return Boolean
   with
     SPARK_Mode => On,
     Post       =>
       Is_All'Result
       = (S'Length = 3
          and then S (S'First) in 'a' | 'A'
          and then S (S'First + 1) in 'l' | 'L'
          and then S (S'First + 2) in 'l' | 'L'),
     Global     => null
   is
   begin
      return
        S'Length = 3
        and then S (S'First) in 'a' | 'A'
        and then S (S'First + 1) in 'l' | 'L'
        and then S (S'First + 2) in 'l' | 'L';
   end Is_All;

   --  True when S is not a flag token (does not start with '-'). Used to
   --  decide whether a bare value following a flag is that flag's argument
   --  (e.g. `status --export out.json`).
   function Is_Dash_Arg (S : String) return Boolean is
   begin
      return S'Length >= 1 and then S (S'First) = '-';
   end Is_Dash_Arg;

   --  True when S names one of the four supported completion shells.
   function Is_Completion_Shell (S : String) return Boolean is
      Lower : String (1 .. 4) := (others => ' ');
      Len   : Natural := 0;
   begin
      for I in S'Range loop
         if Len < 4 then
            Len := Len + 1;
            if S (I) in 'A' .. 'Z' then
               Lower (Len) := Character'Val (Character'Pos (S (I)) + 32);
            else
               Lower (Len) := S (I);
            end if;
         end if;
      end loop;
      return
        (Len = 4 and then Lower (1 .. 4) = "bash")
        or else (Len = 4 and then Lower (1 .. 4) = "fish")
        or else (Len = 3 and then Lower (1 .. 3) = "zsh")
        or else (Len = 4 and then Lower (1 .. 4) = "pwsh");
   end Is_Completion_Shell;

   procedure Set_String (Dst : out String; Dst_Len : out Natural; Src : String)
   with SPARK_Mode => On
   is
   begin
      --  Clamp to the fixed destination buffer so an overlong CLI argument
      --  never raises Constraint_Error; Dst_Len reflects the clamped length.
      --  The whole buffer is initialised first: SPARK requires an out
      --  parameter to be fully initialised on exit, and every caller reads
      --  only the Dst_Len prefix it is given back.
      Dst := (others => ' ');
      Dst_Len := Natural'Min (Src'Length, Dst'Length);
      for J in Src'First .. Src'First + Dst_Len - 1 loop
         pragma Loop_Invariant (J - Src'First + 1 in 1 .. Dst_Len);
         Dst (J - Src'First + 1) := Src (J);
      end loop;
   end Set_String;

   --  Append Name to a comma-separated list in a fixed buffer, inserting a
   --  ',' separator before it when the list is already non-empty. Overlong
   --  names are clamped to the destination buffer.
   procedure Add_Comma_Item
     (Dst : in out String; Dst_Len : in out Natural; Name : String) is
   begin
      if Dst_Len > 0 and then Dst_Len < Dst'Length then
         Dst_Len := Dst_Len + 1;
         Dst (Dst_Len) := ',';
      end if;
      for I in Name'Range loop
         exit when Dst_Len >= Dst'Length;
         Dst_Len := Dst_Len + 1;
         Dst (Dst_Len) := Name (I);
      end loop;
   end Add_Comma_Item;

   --  Append a raw gnatprove argument string to the prove --args list.
   --  Repeats accumulate with a single-space separator, so
   --  --args="--level=2" --args="--prover=cvc5" stays two distinct
   --  option groups on the gnatprove command line.
   procedure Append_Args (Cfg : in out CLI_Config; S : String) is
   begin
      if Ada.Strings.Unbounded.Length (Cfg.Prove_Args) > 0 then
         Ada.Strings.Unbounded.Append (Cfg.Prove_Args, ' ');
      end if;
      Ada.Strings.Unbounded.Append (Cfg.Prove_Args, S);
   end Append_Args;

   procedure Add_Skip_Dir (Cfg : in out CLI_Config; Name : String) is
   begin
      if Cfg.Skip_Dir_Ct > 0 then
         if Cfg.Skip_Dir_Ct < Types.Max_Filename then
            Cfg.Skip_Dir_Ct := Cfg.Skip_Dir_Ct + 1;
            Cfg.Skip_Dirs (Cfg.Skip_Dir_Ct) := ',';
         end if;
      end if;
      if Cfg.Skip_Dir_Ct < Types.Max_Filename then
         for I in Name'Range loop
            exit when Cfg.Skip_Dir_Ct >= Types.Max_Filename;
            Cfg.Skip_Dir_Ct := Cfg.Skip_Dir_Ct + 1;
            Cfg.Skip_Dirs (Cfg.Skip_Dir_Ct) := Name (I);
         end loop;
      end if;
   end Add_Skip_Dir;

   --  Append one `--fix=PATH` opt-in path, comma-separated. The prove
   --  subcommand edits a file only when this list names it, so a repeated
   --  flag accumulates and a bare `--fix` keeps the list empty.
   procedure Add_Fix_Path (Cfg : in out CLI_Config; Path : String) is
   begin
      if Path'Length = 0 then
         return;
      end if;
      if Cfg.Fix_Paths_Len > 0 and then Cfg.Fix_Paths_Len < Types.Max_Path then
         Cfg.Fix_Paths_Len := Cfg.Fix_Paths_Len + 1;
         Cfg.Fix_Paths (Cfg.Fix_Paths_Len) := ',';
      end if;
      if Cfg.Fix_Paths_Len < Types.Max_Path then
         for I in Path'Range loop
            exit when Cfg.Fix_Paths_Len >= Types.Max_Path;
            Cfg.Fix_Paths_Len := Cfg.Fix_Paths_Len + 1;
            Cfg.Fix_Paths (Cfg.Fix_Paths_Len) := Path (I);
         end loop;
      end if;
   end Add_Fix_Path;

   procedure Set_Error (Cfg : in out CLI_Config; Msg : String) is
   begin
      Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Error: " & Msg);
      Cfg.CLI_Error := True;
   end Set_Error;

   --  Record the prover version choice. An unknown strategy token is
   --  rejected here, so a typo fails the command line instead of silently
   --  falling back to the automatic resolution.
   procedure Set_Prover_Version (Cfg : in out CLI_Config; Value : String) is
   begin
      if not Adacovex.Prover_Version.Is_Valid (Value) then
         Set_Error
           (Cfg,
            "unknown gnatprove version or strategy '"
            & Value
            & "' (use auto, latest-major, latest-minor, latest-patch, or a"
            & " version such as 16.1.0)");
         return;
      end if;
      Set_String (Cfg.GNATprove_Version, Cfg.GNATprove_Version_Len, Value);
   end Set_Prover_Version;

   --  Parse a SPARK level name into a Types.SPARK_Level. Accepts the exact
   --  names returned by Types.To_String (case matters) or ignores case for
   --  convenience. Sets Valid False and Result to Stone on parse failure.
   procedure To_SPARK_Level
     (S : String; Result : out Types.SPARK_Level; Valid : out Boolean)
   with SPARK_Mode => On
   is
      Up : String (1 .. S'Length) := (others => ' ');
   begin
      for I in S'Range loop
         if S (I) in 'a' .. 'z' then
            Up (I - S'First + 1) := Character'Val (Character'Pos (S (I)) - 32);
         else
            Up (I - S'First + 1) := S (I);
         end if;
      end loop;
      Valid := True;
      if Up = "STONE" then
         Result := Types.Stone;
      elsif Up = "BRONZE" then
         Result := Types.Bronze;
      elsif Up = "SILVER" then
         Result := Types.Silver;
      elsif Up = "GOLD" then
         Result := Types.Gold;
      elsif Up = "PLATINUM" then
         Result := Types.Platinum;
      else
         Result := Types.Stone;
         Valid := False;
      end if;
   end To_SPARK_Level;

   --  Forward declaration: the numeric gate setter lives further down the
   --  body, and Set_Fail_On (below) applies its thresholds.
   procedure Set_Prove_Int
     (Cfg   : in out CLI_Config;
      Field : out Integer;
      Val   : String;
      Min   : Integer;
      Max   : Integer;
      Flag  : String);

   --  Apply one --fail-on dimension. A dimension maps onto the CI-gate field
   --  of the matching --require-* flag, so a --fail-on policy and an explicit
   --  --require-* gate fail the same way: exit 1 and one `CI GATE:` line per
   --  unmet dimension. `name=value` sets the threshold; a bare `name` keeps
   --  the threshold its --require-* flag already set, and fails loudly when
   --  that flag is absent, because a gate with no threshold would pass
   --  silently. The value may hold several comma-separated dimensions.
   procedure Set_Fail_On (Cfg : in out CLI_Config; Spec : String) is

      procedure Apply (Item : String) is
         Eq : Natural := 0;
      begin
         for I in Item'Range loop
            if Item (I) = '=' then
               Eq := I;
               exit;
            end if;
         end loop;
         declare
            Name : constant String :=
              (if Eq > 0 then Item (Item'First .. Eq - 1) else Item);
            Val  : constant String :=
              (if Eq > 0 and then Eq < Item'Last
               then Item (Eq + 1 .. Item'Last)
               else "");

            --  Set one percentage-or-count gate from Val. A bare dimension
            --  reuses the matching --require-* threshold; with no threshold
            --  it is an error, never a silent pass.
            --
            --  Field is `in out`, never `out`: a bare dimension must leave the
            --  threshold its --require-* flag already set untouched, and an
            --  `out` scalar parameter would clear it on entry.
            procedure Number
              (Field  : in out Integer;
               Is_Set : in out Boolean;
               Dim    : String;
               Max    : Integer) is
            begin
               if Val'Length = 0 then
                  if not Is_Set then
                     Set_Error
                       (Cfg,
                        "--fail-on="
                        & Dim
                        & " needs a value, for example --fail-on="
                        & Dim
                        & "=100 (or set --require-"
                        & Dim
                        & ")");
                  end if;
               else
                  Set_Prove_Int (Cfg, Field, Val, 0, Max, "--fail-on=" & Dim);
                  if not Cfg.CLI_Error then
                     Is_Set := True;
                  end if;
               end if;
            end Number;
         begin
            if Name = "spark" then
               if Val'Length = 0 then
                  if not Cfg.Require_SPARK_Set then
                     Set_Error
                       (Cfg,
                        "--fail-on=spark needs a level, for example"
                        & " --fail-on=spark=Gold (or set --require-spark)");
                  end if;
               else
                  declare
                     Lvl : Types.SPARK_Level := Types.Stone;
                     OK  : Boolean := False;
                  begin
                     To_SPARK_Level (Val, Lvl, OK);
                     if OK then
                        Cfg.Require_SPARK := Lvl;
                        Cfg.Require_SPARK_Set := True;
                     else
                        Set_Error
                          (Cfg,
                           "--fail-on=spark must be Stone, Bronze, Silver,"
                           & " Gold, or Platinum (got: "
                           & Val
                           & ")");
                     end if;
                  end;
               end if;
            elsif Name = "docstrings" then
               Number
                 (Cfg.Require_Docstrings,
                  Cfg.Require_Docstrings_Set,
                  "docstrings",
                  100);
            elsif Name = "proof" then
               Number (Cfg.Require_Proof, Cfg.Require_Proof_Set, "proof", 100);
            elsif Name = "tests" then
               Number
                 (Cfg.Require_Tests,
                  Cfg.Require_Tests_Set,
                  "tests",
                  1_000_000_000);
            elsif Name = "coverage" then
               Number
                 (Cfg.Spark_Require, Cfg.Spark_Require_Set, "coverage", 100);
            elsif Name'Length = 0 then
               Set_Error
                 (Cfg,
                  "--fail-on must name spark, docstrings, proof, tests, or"
                  & " coverage");
            else
               Set_Error
                 (Cfg,
                  "--fail-on must name spark, docstrings, proof, tests, or"
                  & " coverage (got: "
                  & Name
                  & ")");
            end if;
         end;
      end Apply;

      Start : Natural := Spec'First;
   begin
      if Spec'Length = 0 then
         Set_Error
           (Cfg,
            "--fail-on must name spark, docstrings, proof, tests, or coverage");
         return;
      end if;
      for I in Spec'Range loop
         if Spec (I) = ',' then
            if I > Start then
               Apply (Spec (Start .. I - 1));
            end if;
            Start := I + 1;
         end if;
      end loop;
      if Start <= Spec'Last then
         Apply (Spec (Start .. Spec'Last));
      end if;
   end Set_Fail_On;

   --  Map a CLI word to a spark-coverage metric, row grouping, or
   --  report format. Valid is set False on an unrecognised word so
   --  the caller can fail loudly with the accepted set.
   procedure Spark_Metric_From
     (S : String; Result : out Types.Spark_Metric_Kind; Valid : out Boolean) is
   begin
      Valid := True;
      if S = "statements" then
         Result := Types.Metric_Statements;
      elsif S = "subprograms" then
         Result := Types.Metric_Subprograms;
      elsif S = "vcs" then
         Result := Types.Metric_Checks;
      else
         Result := Types.Metric_Statements;
         Valid := False;
      end if;
   end Spark_Metric_From;

   procedure Spark_Group_From
     (S : String; Result : out Types.Spark_Group_Kind; Valid : out Boolean) is
   begin
      Valid := True;
      if S = "file" then
         Result := Types.Group_File;
      elsif S = "folder" then
         Result := Types.Group_Folder;
      elsif S = "package" then
         Result := Types.Group_Package;
      else
         Result := Types.Group_File;
         Valid := False;
      end if;
   end Spark_Group_From;

   procedure Spark_Report_From
     (S : String; Result : out Types.Spark_Report_Kind; Valid : out Boolean) is
   begin
      Valid := True;
      if S = "text" then
         Result := Types.Spark_Text;
      elsif S = "json" then
         Result := Types.Spark_JSON;
      else
         Result := Types.Spark_Text;
         Valid := False;
      end if;
   end Spark_Report_From;

   function Is_Valid_DAL (S : String) return Boolean
   with
     SPARK_Mode => On,
     Post       =>
       Is_Valid_DAL'Result
       = (S'Length = 1 and then S (S'First) in 'A' .. 'E' | 'a' .. 'e'),
     Global     => null
   is
   begin
      return S'Length = 1 and then (S (S'First) in 'A' .. 'E' | 'a' .. 'e');
   end Is_Valid_DAL;

   --  Apply a --standard value. Three forms are accepted
   --  (case-insensitive):
   --    * a standard name -- do178c, iso26262, or iec62304;
   --    * a combined tier token -- dal-A..dal-E, asil-A..asil-D, asil-QM,
   --      class-A..class-C -- which selects the standard together with the
   --      rigour tier (so --standard=asil-b is the same as --asil=B);
   --    * all -- every standard at the shared tier.
   --  '-' and '_' are interchangeable inside a tier token. An unknown
   --  value is rejected loudly: a silent fall back to DO-178C would hide a
   --  typo. Standard selection stays on --standard (the -l shorthand is
   --  the GNATprove proof level). Default-off helper (the package body is
   --  not in SPARK), like Set_Error / Set_Prove_Int.
   procedure Set_Standard_Value (Cfg : in out CLI_Config; Val : String) is
      Up : String (1 .. Val'Length) := (others => ' ');
   begin
      for I in Val'Range loop
         if Val (I) in 'a' .. 'z' then
            Up (I - Val'First + 1) :=
              Character'Val (Character'Pos (Val (I)) - 32);
         elsif Val (I) = '-' then
            Up (I - Val'First + 1) := '_';
         else
            Up (I - Val'First + 1) := Val (I);
         end if;
      end loop;

      if Is_All (Val) then
         Cfg.Standard_All := True;
         Cfg.Standard_Target := Types.DO_178C;
         Cfg.Standard_Explicit := True;
      elsif Up'Length = 5
        and then Has_Prefix (Up, "DAL_")
        and then Up (5) in 'A' .. 'E'
      then
         Cfg.Standard_All := False;
         Cfg.Standard_Target := Types.DO_178C;
         Cfg.DAL_Target := Types.To_DAL (Up (5 .. 5));
         Cfg.Standard_Explicit := True;
      elsif (Up'Length = 6
             and then Has_Prefix (Up, "ASIL_")
             and then Types.Is_Valid_ASIL (Up (6 .. 6)))
        or else (Up'Length = 7 and then Has_Prefix (Up, "ASIL_QM"))
      then
         Cfg.Standard_All := False;
         Cfg.Standard_Target := Types.ISO_26262;
         Cfg.DAL_Target := Types.To_ASIL (Up (6 .. Up'Last));
         Cfg.Standard_Explicit := True;
      elsif Up'Length = 7
        and then Has_Prefix (Up, "CLASS_")
        and then Types.Is_Valid_Class (Up (7 .. 7))
      then
         Cfg.Standard_All := False;
         Cfg.Standard_Target := Types.IEC_62304;
         Cfg.DAL_Target := Types.To_Class (Up (7 .. 7));
         Cfg.Standard_Explicit := True;
      elsif Up = "DO_178C" or else Up = "DO178C" then
         Cfg.Standard_All := False;
         Cfg.Standard_Target := Types.DO_178C;
         Cfg.Standard_Explicit := True;
      elsif Up = "ISO_26262" or else Up = "ISO26262" then
         Cfg.Standard_All := False;
         Cfg.Standard_Target := Types.ISO_26262;
         Cfg.Standard_Explicit := True;
      elsif Up = "IEC_62304" or else Up = "IEC62304" then
         Cfg.Standard_All := False;
         Cfg.Standard_Target := Types.IEC_62304;
         Cfg.Standard_Explicit := True;
      else
         Set_Error
           (Cfg,
            "--standard must be do178c, iso26262, iec62304, all, or a tier "
            & "token (dal-A..dal-E, asil-A..asil-D, asil-QM, class-A..class-C) "
            & "(got: "
            & Val
            & ")");
      end if;
   end Set_Standard_Value;

   --  Parse an integer prove option into a config field, validating its
   --  range. On a bad value or out-of-range value the config is flagged as
   --  an error and Field is left untouched.
   procedure Set_Prove_Int
     (Cfg   : in out CLI_Config;
      Field : out Integer;
      Val   : String;
      Min   : Integer;
      Max   : Integer;
      Flag  : String) is
   begin
      begin
         Field := Integer'Value (Val);
      exception
         when Constraint_Error =>
            Set_Error (Cfg, Flag & " must be an integer (got: " & Val & ")");
            return;
      end;
      if Field < Min or Field > Max then
         Set_Error
           (Cfg,
            Flag
            & " must be in"
            & Integer'Image (Min)
            & ".."
            & Integer'Image (Max)
            & " (got: "
            & Val
            & ")");
      end if;
   end Set_Prove_Int;

   --  Known CLI flags (without leading dashes), space-separated, used for
   --  the "did you mean" suggestion when the user typos a flag name. Kept
   --  in sync with the Parse_Args branches below.
   Known_Flags : constant String :=
     "target manifest dal asil class standard serve theme port "
     & "emit-svg no-svg emit-markdown emit-metrics verbose relaxed cache no-cache "
     & "cache-dir cache-max cache-expiry cache-clear skip-dir compare-base coverage-delta sbom "
     & "prove status completion man tldr check dir version no-sbom sbom-format format out "
     & "jobs level timeout steps memlimit force no-loop-unrolling "
     & "no-inlining counterexamples args suppress-warnings quiet "
     & "require-spark require-docstrings "
     & "require-tests require-proof complexity export metrics help "
     & "serve-workers watch no-watch no-progress no-gitignore tz timezone "
     & "excludes skip-path "
     & "workers svg-path md-path emit-md no-md strict diff base delta spark "
     & "gnatprove-version fix keep-fix "
     & "docstrs tests spark-coverage group metric spark-format "
     & "min-coverage require-coverage gate-metric "
     & "coverage no-coverage diagnostics fail-on";

   --  Every contextual help topic Print_Topic_Help dispatches on. The
   --  unknown-topic path lists this set, so a reader sees the real topics
   --  instead of guessing one.
   Known_Topics : constant String :=
     "prove serve status sbom complexity spark-coverage man tldr init "
     & "completion cache";

   --  Expose the flag list for the shell-completion generator (see spec).
   function Flag_List return String is
   begin
      return Known_Flags;
   end Flag_List;

   --  Levenshtein edit distance between two strings, capped at 9 so the
   --  suggestion scan stays cheap (anything farther away is "not similar").
   --
   --  Global => null pins a standalone analysis: this helper has a single
   --  caller, so without a contract gnatprove only ever analyses it inlined
   --  into that caller (an info message, and no separate VC set). The 'First
   --  precondition is the price of the standalone analysis: the body indexes
   --  A (A'First + I - 1) up to I = 64, so it needs the caller to rule out a
   --  'First that would overflow that offset. Both call sites pass slices
   --  starting at index 1, so it holds trivially.
   function Edit_Distance (A, B : String) return Natural
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        =>
       A'First <= Natural'Last - 64 and then B'First <= Natural'Last - 64
   is
      subtype Row_Idx is Natural range 0 .. 64;
      --  Every cell holds a partial edit distance between a prefix of A
      --  and a prefix of B, and after the early return above neither
      --  prefix can exceed 64 characters, so no cell ever exceeds 64.
      --  Carrying that bound in the subtype makes each "+ 1" of the
      --  recurrence arithmetically safe without a loop invariant over
      --  every cell.
      subtype Cell is Natural range 0 .. 64;
      type Row_Arr is array (Row_Idx) of Cell;
      ALen      : constant Natural := A'Length;
      BLen      : constant Natural := B'Length;
      Row       : Row_Arr := (others => 0);
      --  Single-row recurrence: Prev_Diag carries Row (J - 1) of the previous
      --  row across the inner loop, so no second row array and no whole-array
      --  copy are needed. A whole-array copy puts a quantified array equality
      --  into every verification condition that follows it, which is what made
      --  this routine's inlined checks expensive to prove.
      --
      --  Prev_Diag is re-primed at the END of each row rather than at its
      --  start. Row (0) holds I - 1 on entry to row I either way, so the two
      --  orderings compute the same value. Priming at the end leaves the
      --  declaration's initial value in place until the inner loop reads it,
      --  where priming at the start overwrites that initial value on every
      --  path that reaches a read.
      Prev_Diag : Cell := 0;
   begin
      if ALen > 64 or BLen > 64 then
         return 99;
      end if;
      for J in 0 .. BLen loop
         Row (J) := J;
      end loop;
      for I in 1 .. ALen loop
         Row (0) := I;
         for J in 1 .. BLen loop
            --  Old_J and Diag are constants whose initialisers are live: each
            --  is read by the statements below.
            declare
               Old_J : constant Cell := Row (J);
               Diag  : constant Cell := Prev_Diag;
            begin
               if A (A'First + I - 1) = B (B'First + J - 1) then
                  Row (J) := Diag;
               else
                  --  The 64 clamp cannot change a result the caller observes:
                  --  distances at or below the cap are exact either way, and
                  --  the caller only asks whether the distance is at most 2.
                  Row (J) :=
                    Natural'Min
                      (64,
                       Natural'Min
                         (Natural'Min (Old_J + 1, Row (J - 1) + 1), Diag + 1));
               end if;
               Prev_Diag := Old_J;
               exit when Row (J) > 9 and J = BLen;
            end;
         end loop;
         Prev_Diag := Row (0);
      end loop;
      return Natural'Min (Row (BLen), 99);
   end Edit_Distance;

   --  Normalise an unknown argument into a comparable flag name: strip a
   --  leading "--", drop any "=value" suffix, lowercase it. The scan walks
   --  S'Range rather than advancing a cursor, so an empty argument and an
   --  index at the end of the string need no cursor arithmetic at all: no
   --  overflow, range, or index VC on a cursor, and the discrete loop
   --  terminates by construction.
   --
   --  The result is one record rather than an "out" buffer plus an "out"
   --  length. A caller that owns "out" buffers must give them initial values,
   --  and gnatprove then reports those initial values as dead because this
   --  subprogram overwrites them; drop them and the caller carries an
   --  initialisation check instead. Returning a record lets the caller bind one
   --  constant, which has a live initial value and so costs neither. The 64
   --  character bound is this type's, and Len carries the subtype 0 .. 64, so
   --  the caller needs no postcondition to index "Text (1 .. Len)".
   type Normalized_Flag is record
      Text : String (1 .. 64);
      Len  : Natural range 0 .. 64;
   end record;

   --  Global => null pins a standalone analysis for the same reason as
   --  Edit_Distance below: a single caller would otherwise mean an inlined
   --  only-in-context analysis (and an info message) rather than its own
   --  verification conditions.
   function Normalized (S : String) return Normalized_Flag
   with SPARK_Mode => On, Global => null
   is
      Buf     : String (1 .. 64) := (others => ' ');
      Len     : Natural range 0 .. 64 := 0;
      Lead    : Natural range 0 .. 2 := 0;
      Leading : Boolean := True;
      Stopped : Boolean := False;
   begin
      for I in S'Range loop
         pragma Loop_Invariant (Len <= Buf'Length);
         exit when Stopped;
         if Leading and then S (I) = '-' and then Lead < 2 then
            Lead := Lead + 1;
         elsif S (I) = '=' then
            Stopped := True;
         else
            Leading := False;
            --  Len is read here before any assignment to it, so its
            --  initial value is live rather than a dead write.
            if Len < Buf'Last then
               Len := Len + 1;
               if S (I) in 'A' .. 'Z' then
                  Buf (Len) := Character'Val (Character'Pos (S (I)) + 32);
               else
                  Buf (Len) := S (I);
               end if;
            end if;
         end if;
      end loop;
      return (Text => Buf, Len => Len);
   end Normalized;

   --  The bounded result of Suggest_Flags, shaped like Normalized_Flag: a
   --  constrained return type lets gnatprove analyse the single call in
   --  context (an unconstrained String return emitted three "info:
   --  no contextual analysis" messages at the call site), and the caller
   --  slices Text (1 .. Len).
   type Flag_Suggestion is record
      Text : String (1 .. 128);
      Len  : Natural range 0 .. 128;
   end record;

   --  Return " (did you mean --xxx?)" (or " --xxx or --yyy") for an
   --  unknown token, or "" when no known flag is close enough. The caller
   --  appends this to the "unknown option/argument" error message.
   --
   --  The explicit Global contract is load-bearing, not decoration: the
   --  only call site lives in the non-SPARK Testing code, so without a
   --  contract gnatprove demotes this body to contextual-only analysis
   --  (inlined at that call site, which is never translated for proof) and
   --  its ~118 verification conditions disappear from the proof surface.
   --  The contract pins a standalone analysis instead.
   function Suggest_Flags (S : String) return Flag_Suggestion
   with SPARK_Mode => On, Global => null
   is
      Buf     : String (1 .. 128) := (others => ' ');
      Len     : Natural range 0 .. 128 := 0;
      --  Norm is a constant, so it carries no initial value that this body
      --  overwrites and needs no initialisation check.
      Norm    : constant Normalized_Flag := Normalized (S);
      Matches : array (1 .. 3) of String (1 .. 32) :=
        (others => (others => ' '));
      MLen    : array (1 .. 3) of Natural range 0 .. 32 := (others => 0);
      MCt     : Natural range 0 .. 3 := 0;
      Best    : Natural := 99;
      Start   : Natural := Known_Flags'First;
      Fin     : Natural;
   begin
      if Norm.Len = 0 then
         return (Text => Buf, Len => 0);
      end if;
      --  Walk the space-separated Known_Flags list.
      while Start <= Known_Flags'Last loop
         pragma
           Loop_Invariant (Start in Known_Flags'First .. Known_Flags'Last + 1);
         pragma Loop_Variant (Decreases => Known_Flags'Last + 1 - Start);
         Fin := Start;
         while Fin <= Known_Flags'Last and then Known_Flags (Fin) /= ' ' loop
            pragma Loop_Invariant (Fin in Start .. Known_Flags'Last + 1);
            pragma Loop_Variant (Increases => Fin);
            Fin := Fin + 1;
         end loop;
         declare
            D : Natural;
         begin
            --  An empty segment (a stray double space) has no comparable
            --  word; it is never within edit distance 2 of a real flag, so
            --  it scores the same "far away" constant Edit_Distance would
            --  return, and the slice below is never null.
            if Fin = Start then
               D := 99;
            else
               D :=
                 Edit_Distance
                   (Norm.Text (1 .. Norm.Len), Known_Flags (Start .. Fin - 1));
            end if;
            --  The 32-character bound keeps the Matches write below in
            --  range; no Known_Flags word reaches it, so a longer word is
            --  simply never suggested.
            if D <= 2 and then D <= Best and then Fin - Start <= 32 then
               if D < Best then
                  MCt := 0;
                  Best := D;
               end if;
               if MCt < 3 then
                  MCt := MCt + 1;
                  MLen (MCt) := Fin - Start;
                  Matches (MCt) (1 .. MLen (MCt)) :=
                    Known_Flags (Start .. Fin - 1);
               end if;
            end if;
         end;
         exit when Fin > Known_Flags'Last;
         Start := Fin + 1;
      end loop;
      if MCt = 0 then
         return (Text => Buf, Len => 0);
      end if;
      --  " (did you mean --standard?)" or " (did you mean --jobs or --job?)"
      if Len < Buf'Last then
         Len := Len + 1;
         Buf (Len) := ' ';
      end if;
      if Len + 13 <= Buf'Last then
         Buf (Len + 1 .. Len + 13) := "(did you mean";
         Len := Len + 13;
      end if;
      for I in 1 .. MCt loop
         pragma Loop_Invariant (Len in 0 .. Buf'Last);
         pragma Loop_Invariant (MCt in 0 .. 3);
         pragma Loop_Invariant (I in 1 .. MCt);
         if Len < Buf'Last then
            Len := Len + 1;
            Buf (Len) := ' ';
         end if;
         if I > 1 and then Len + 3 <= Buf'Last then
            --  Name the first index once: the slice write then needs only
            --  `First + 2 <= Buf'Last` and a three-character length, both
            --  direct consequences of the guard. The expression form makes
            --  the length check independent of how Len was reached.
            declare
               First : constant Positive := Len + 1;
            begin
               Buf (First .. First + 2) := "or ";
            end;
            Len := Len + 3;
         end if;
         if Len + 2 + MLen (I) <= Buf'Last then
            --  The same first-index form the "or " clause uses: the slice
            --  length is then a constant the prover reads directly.
            pragma Assert (Len < Buf'Last);
            declare
               First : constant Positive := Len + 1;
            begin
               Buf (First .. First + 1) := "--";
            end;
            Len := Len + 2;
            pragma Assert (Len + MLen (I) <= Buf'Last);
            Buf (Len + 1 .. Len + MLen (I)) := Matches (I) (1 .. MLen (I));
            Len := Len + MLen (I);
         end if;
      end loop;
      if Len < Buf'Last then
         Len := Len + 1;
         Buf (Len) := '?';
      end if;
      --  Close the parenthesis the clause opened, so the hint reads
      --  `(did you mean --standard?)` in every caller.
      if Len < Buf'Last then
         Len := Len + 1;
         Buf (Len) := ')';
      end if;
      return (Text => Buf, Len => Len);
   end Suggest_Flags;

   package body Testing is

      --  Canonical long flag for a short flag or long alias. Returns ""
      --  when S is not an alias. Alias_Len is the length of the matched
      --  alias text; Takes_Val reports whether the canonical flag takes a
      --  value (so the caller folds a following argument into the
      --  --flag=VALUE form); Numeric flags also accept the glued form
      --  (-p8080, -l2, -r100). Default-off helper.
      function Alias_Canonical
        (S         : String;
         Alias_Len : out Natural;
         Takes_Val : out Boolean;
         Numeric   : out Boolean) return String is
      begin
         Alias_Len := 0;
         Takes_Val := False;
         Numeric := False;

         if S = "-t" or else Has_Prefix (S, "-t=") then
            Alias_Len := 2;
            Takes_Val := True;
            return "--target";
         elsif S = "-m" or else Has_Prefix (S, "-m=") then
            Alias_Len := 2;
            Takes_Val := True;
            return "--manifest";
         elsif S = "-p"
           or else Has_Prefix (S, "-p=")
           or else (Has_Prefix (S, "-p")
                    and then S (S'First + 2) in '0' .. '9')
         then
            Alias_Len := 2;
            Takes_Val := True;
            Numeric := True;
            return "--port";
         elsif S = "-l"
           or else Has_Prefix (S, "-l=")
           or else (Has_Prefix (S, "-l")
                    and then S (S'First + 2) in '0' .. '9')
         then
            Alias_Len := 2;
            Takes_Val := True;
            Numeric := True;
            return "--level";
         elsif S = "-r"
           or else Has_Prefix (S, "-r=")
           or else (Has_Prefix (S, "-r")
                    and then S (S'First + 2) in '0' .. '9')
         then
            Alias_Len := 2;
            Takes_Val := True;
            Numeric := True;
            return "--require-proof";
         elsif S = "-j"
           or else Has_Prefix (S, "-j=")
           or else (Has_Prefix (S, "-j")
                    and then S (S'First + 2) in '0' .. '9')
         then
            Alias_Len := 2;
            Takes_Val := True;
            Numeric := True;
            return "--jobs";
         elsif S = "-b" or else Has_Prefix (S, "-b=") then
            Alias_Len := 2;
            Takes_Val := True;
            return "--compare-base";
         elsif S = "-d" or else Has_Prefix (S, "-d=") then
            Alias_Len := 2;
            Takes_Val := True;
            return "--coverage-delta";
         elsif S = "-s" then
            Alias_Len := 2;
            return "--serve";
         elsif S = "-c" then
            Alias_Len := 2;
            return "--cache";
         elsif S = "serve" then
            Alias_Len := 5;
            return "--serve";
         elsif S = "cache" then
            Alias_Len := 5;
            return "--cache";
         elsif S = "relaxed" then
            Alias_Len := 7;
            return "--relaxed";
         elsif S = "--workers" or else Has_Prefix (S, "--workers=") then
            Alias_Len := 9;
            Takes_Val := True;
            return "--serve-workers";
         elsif S = "--svg-path" or else Has_Prefix (S, "--svg-path=") then
            Alias_Len := 10;
            Takes_Val := True;
            return "--emit-svg";
         elsif S = "--md-path" or else Has_Prefix (S, "--md-path=") then
            Alias_Len := 9;
            Takes_Val := True;
            return "--emit-markdown";
         elsif S = "--emit-md" or else Has_Prefix (S, "--emit-md=") then
            Alias_Len := 9;
            Takes_Val := True;
            return "--emit-markdown";
         elsif S = "--diff" or else Has_Prefix (S, "--diff=") then
            Alias_Len := 6;
            Takes_Val := True;
            return "--compare-base";
         elsif S = "--base" or else Has_Prefix (S, "--base=") then
            Alias_Len := 6;
            Takes_Val := True;
            return "--compare-base";
         elsif S = "--delta" or else Has_Prefix (S, "--delta=") then
            Alias_Len := 7;
            Takes_Val := True;
            return "--coverage-delta";
         elsif S = "--spark" or else Has_Prefix (S, "--spark=") then
            Alias_Len := 7;
            Takes_Val := True;
            return "--require-spark";
         elsif S = "--docstrs" or else Has_Prefix (S, "--docstrs=") then
            Alias_Len := 9;
            Takes_Val := True;
            return "--require-docstrings";
         elsif S = "--tests" or else Has_Prefix (S, "--tests=") then
            Alias_Len := 7;
            Takes_Val := True;
            return "--require-tests";
         else
            return "";
         end if;
      end Alias_Canonical;

      --  Expand short flags and long aliases into their canonical long forms
      --  before the token loop, so Parse_Tokens keeps one spelling per
      --  option. A value-taking alias (for example `-t PATH` or
      --  `--workers=4`) folds its value into the canonical `--flag=VALUE`
      --  form; a value-less alias (`-s`, `serve`, `cache`, `relaxed`)
      --  becomes the canonical flag. A following token that starts with
      --  '-' is never consumed, so an optional-value alias such as
      --  `--emit-md` works bare. Unknown tokens pass through unchanged (the
      --  token loop rejects them with a suggestion).
      procedure Normalize_Aliases
        (Args : Arg_Vectors.Vector; NArgs : in out Arg_Vectors.Vector)
      is
         N         : constant Natural := Natural (Args.Length);
         I         : Positive := 1;
         Prev_Help : Boolean := False;
      begin
         while I <= N loop
            declare
               S     : constant String := Args (I);
               ALen  : Natural;
               Has_V : Boolean;
               Num   : Boolean;
               Canon : constant String :=
                 Alias_Canonical (S, ALen, Has_V, Num);
            begin
               --  A token right after `help` names a help topic, not a flag
               --  (`help serve`), so it is never rewritten into an alias.
               if Prev_Help then
                  NArgs.Append (S);
               elsif Canon = "" then
                  NArgs.Append (S);
               elsif not Has_V then
                  NArgs.Append (Canon);
               elsif S'Length = ALen then
                  if I < N and then not Is_Dash_Arg (Args (I + 1)) then
                     I := I + 1;
                     NArgs.Append (Canon & "=" & Args (I));
                  else
                     NArgs.Append (Canon);
                  end if;
               elsif S (S'First + ALen) = '=' then
                  NArgs.Append (Canon & S (S'First + ALen .. S'Last));
               elsif Num then
                  NArgs.Append (Canon & "=" & S (S'First + ALen .. S'Last));
               else
                  NArgs.Append (S);
               end if;
               Prev_Help := S = "help";
            end;
            I := I + 1;
         end loop;
      end Normalize_Aliases;

      --  Expand the aliases, then run the raw token loop over the rewritten
      --  argument list. The loop lives in a nested procedure so the alias
      --  rewrite stays out of the per-function cyclomatic-complexity budget.
      procedure Parse_Args (Args : Arg_Vectors.Vector; Cfg : in out CLI_Config)
      is
         NA : Arg_Vectors.Vector;

         procedure Parse_Tokens
           (Args : Arg_Vectors.Vector; Cfg : in out CLI_Config)
         is
            Count : constant Natural := Natural (Args.Length);
            I     : Positive := 1;
         begin
            Cfg.Target_Len := 0;
            Cfg.Manifest_Len := 0;
            Cfg.SVG_Path_Len := 0;
            Cfg.MD_Path_Len := 0;
            Cfg.Skip_Dir_Ct := 0;
            Cfg.Compare_Base_Len := 0;
            Cfg.Coverage_Delta_Len := 0;
            Cfg.SBOM_Out_Len := 0;
            Cfg.Cache_Dir_Len := 0;
            Cfg.Man_Dir_Len := 0;
            Cfg.Time_Zone_Len := 0;
            Cfg.Excludes_Len := 0;
            Cfg.Skip_Paths_Len := 0;
            Cfg.Prove_Args := Ada.Strings.Unbounded.Null_Unbounded_String;

            while I <= Count loop
               declare
                  A : constant String := Args (I);
               begin
                  if A = "--target" then
                     I := I + 1;
                     if I <= Count then
                        Set_String (Cfg.Target_Path, Cfg.Target_Len, Args (I));
                     else
                        Set_Error (Cfg, "--target requires a path argument");
                     end if;
                  elsif Has_Prefix (A, "--target=") then
                     Set_String
                       (Cfg.Target_Path,
                        Cfg.Target_Len,
                        A (A'First + 9 .. A'Last));
                  elsif A = "--manifest" then
                     I := I + 1;
                     if I <= Count then
                        Set_String
                          (Cfg.Manifest_Path, Cfg.Manifest_Len, Args (I));
                     else
                        Set_Error (Cfg, "--manifest requires a path argument");
                     end if;
                  elsif Has_Prefix (A, "--manifest=") then
                     Set_String
                       (Cfg.Manifest_Path,
                        Cfg.Manifest_Len,
                        A (A'First + 11 .. A'Last));
                  elsif A = "--dal" then
                     I := I + 1;
                     if I <= Count then
                        declare
                           Val : constant String := Args (I);
                        begin
                           if Is_Valid_DAL (Val) then
                              Cfg.DAL_Target := Types.To_DAL (Val);
                           else
                              Set_Error
                                (Cfg,
                                 "--dal must be A, B, C, D, or E (got: "
                                 & Val
                                 & ")");
                           end if;
                        end;
                     else
                        Set_Error
                          (Cfg, "--dal requires a level argument (A-E)");
                     end if;
                  elsif Has_Prefix (A, "--dal=") then
                     declare
                        Val : constant String := A (A'First + 6 .. A'Last);
                     begin
                        if Is_Valid_DAL (Val) then
                           Cfg.DAL_Target := Types.To_DAL (Val);
                        else
                           Set_Error
                             (Cfg,
                              "--dal must be A, B, C, D, or E (got: "
                              & Val
                              & ")");
                        end if;
                     end;
                  elsif A = "--asil" then
                     I := I + 1;
                     if I <= Count then
                        declare
                           Val : constant String := Args (I);
                        begin
                           if Types.Is_Valid_ASIL (Val) then
                              Cfg.Standard_Target := Types.ISO_26262;
                              Cfg.DAL_Target := Types.To_ASIL (Val);
                              Cfg.Standard_All := False;
                              Cfg.Standard_Explicit := True;
                           else
                              Set_Error
                                (Cfg,
                                 "--asil must be A, B, C, D, or QM (got: "
                                 & Val
                                 & ")");
                           end if;
                        end;
                     else
                        Set_Error
                          (Cfg,
                           "--asil requires a level argument (A-D or QM)");
                     end if;
                  elsif Has_Prefix (A, "--asil=") then
                     declare
                        Val : constant String := A (A'First + 7 .. A'Last);
                     begin
                        if Types.Is_Valid_ASIL (Val) then
                           Cfg.Standard_Target := Types.ISO_26262;
                           Cfg.DAL_Target := Types.To_ASIL (Val);
                           Cfg.Standard_All := False;
                           Cfg.Standard_Explicit := True;
                        else
                           Set_Error
                             (Cfg,
                              "--asil must be A, B, C, D, or QM (got: "
                              & Val
                              & ")");
                        end if;
                     end;
                  elsif A = "--class" then
                     I := I + 1;
                     if I <= Count then
                        declare
                           Val : constant String := Args (I);
                        begin
                           if Types.Is_Valid_Class (Val) then
                              Cfg.Standard_Target := Types.IEC_62304;
                              Cfg.DAL_Target := Types.To_Class (Val);
                              Cfg.Standard_All := False;
                              Cfg.Standard_Explicit := True;
                           else
                              Set_Error
                                (Cfg,
                                 "--class must be A, B, or C (got: "
                                 & Val
                                 & ")");
                           end if;
                        end;
                     else
                        Set_Error
                          (Cfg, "--class requires a level argument (A-C)");
                     end if;
                  elsif Has_Prefix (A, "--class=") then
                     declare
                        Val : constant String := A (A'First + 8 .. A'Last);
                     begin
                        if Types.Is_Valid_Class (Val) then
                           Cfg.Standard_Target := Types.IEC_62304;
                           Cfg.DAL_Target := Types.To_Class (Val);
                           Cfg.Standard_All := False;
                           Cfg.Standard_Explicit := True;
                        else
                           Set_Error
                             (Cfg,
                              "--class must be A, B, or C (got: " & Val & ")");
                        end if;
                     end;
                  elsif A = "--standard" then
                     I := I + 1;
                     if I <= Count then
                        Set_Standard_Value (Cfg, Args (I));
                     else
                        Set_Error
                          (Cfg,
                           "--standard requires a name (do178c, iso26262, iec62304, "
                           & "all) or a tier token (dal-A, asil-B, class-C)");
                     end if;
                  elsif Has_Prefix (A, "--standard=") then
                     Set_Standard_Value (Cfg, A (A'First + 11 .. A'Last));
                  elsif A = "--serve" then
                     Cfg.Serve_Mode := True;
                  elsif A = "--theme" then
                     I := I + 1;
                     if I <= Count then
                        declare
                           Val : constant String := Args (I);
                        begin
                           if Types.Is_Valid_Theme (Val) then
                              Cfg.Theme := Types.To_Theme (Val);
                           else
                              Set_Error
                                (Cfg,
                                 "--theme must be light, dark, or system (got: "
                                 & Val
                                 & ")");
                           end if;
                        end;
                     else
                        Set_Error
                          (Cfg,
                           "--theme requires a value (light | dark | system)");
                     end if;
                  elsif Has_Prefix (A, "--theme=") then
                     declare
                        Val : constant String := A (A'First + 8 .. A'Last);
                     begin
                        if Types.Is_Valid_Theme (Val) then
                           Cfg.Theme := Types.To_Theme (Val);
                        else
                           Set_Error
                             (Cfg,
                              "--theme must be light, dark, or system (got: "
                              & Val
                              & ")");
                        end if;
                     end;
                  elsif A = "--port" then
                     I := I + 1;
                     if I <= Count then
                        begin
                           Cfg.Port := Positive'Value (Args (I));
                        exception
                           when Constraint_Error =>
                              Set_Error
                                (Cfg,
                                 "--port must be a positive integer (got: "
                                 & Args (I)
                                 & ")");
                        end;
                     else
                        Set_Error (Cfg, "--port requires an integer argument");
                     end if;
                  elsif Has_Prefix (A, "--port=") then
                     begin
                        Cfg.Port := Positive'Value (A (A'First + 7 .. A'Last));
                     exception
                        when Constraint_Error =>
                           Set_Error
                             (Cfg,
                              "--port must be a positive integer (got: "
                              & A (A'First + 7 .. A'Last)
                              & ")");
                     end;
                  elsif A = "--serve-workers" then
                     I := I + 1;
                     if I <= Count then
                        begin
                           Cfg.Serve_Workers := Positive'Value (Args (I));
                        exception
                           when Constraint_Error =>
                              Set_Error
                                (Cfg,
                                 "--serve-workers must be a positive integer "
                                 & "(got: "
                                 & Args (I)
                                 & ")");
                        end;
                     else
                        Set_Error
                          (Cfg,
                           "--serve-workers requires an integer argument");
                     end if;
                     Cfg.Serve_Workers_Set := True;
                  elsif Has_Prefix (A, "--serve-workers=") then
                     begin
                        Cfg.Serve_Workers :=
                          Positive'Value (A (A'First + 16 .. A'Last));
                     exception
                        when Constraint_Error =>
                           Set_Error
                             (Cfg,
                              "--serve-workers must be a positive integer (got: "
                              & A (A'First + 16 .. A'Last)
                              & ")");
                     end;
                     Cfg.Serve_Workers_Set := True;
                  elsif A = "--watch" then
                     Cfg.Serve_Watch := True;
                     Cfg.Serve_Watch_Set := True;
                  elsif A = "--no-watch" then
                     Cfg.Serve_Watch := False;
                     Cfg.Serve_Watch_Set := True;
                  elsif A = "--tz" or else A = "--timezone" then
                     I := I + 1;
                     if I <= Count then
                        Set_String
                          (Cfg.Time_Zone, Cfg.Time_Zone_Len, Args (I));
                     else
                        Set_Error
                          (Cfg,
                           (if A = "--tz" then "--tz" else "--timezone")
                           & " requires a timezone argument");
                     end if;
                  elsif Has_Prefix (A, "--tz=") then
                     Set_String
                       (Cfg.Time_Zone,
                        Cfg.Time_Zone_Len,
                        A (A'First + 5 .. A'Last));
                  elsif Has_Prefix (A, "--timezone=") then
                     Set_String
                       (Cfg.Time_Zone,
                        Cfg.Time_Zone_Len,
                        A (A'First + 11 .. A'Last));
                  elsif A = "--excludes" then
                     I := I + 1;
                     if I <= Count then
                        Set_String
                          (Cfg.Complexity_Excludes,
                           Cfg.Excludes_Len,
                           Args (I));
                     else
                        Set_Error
                          (Cfg,
                           "--excludes requires a comma-separated extension list");
                     end if;
                  elsif Has_Prefix (A, "--excludes=") then
                     Set_String
                       (Cfg.Complexity_Excludes,
                        Cfg.Excludes_Len,
                        A (A'First + 11 .. A'Last));
                  elsif A = "--skip-path" then
                     I := I + 1;
                     if I <= Count then
                        Add_Comma_Item
                          (Cfg.Complexity_Skip_Paths,
                           Cfg.Skip_Paths_Len,
                           Args (I));
                     else
                        Set_Error
                          (Cfg,
                           "--skip-path requires a path fragment argument");
                     end if;
                  elsif Has_Prefix (A, "--skip-path=") then
                     Add_Comma_Item
                       (Cfg.Complexity_Skip_Paths,
                        Cfg.Skip_Paths_Len,
                        A (A'First + 12 .. A'Last));
                  elsif A = "--group" then
                     I := I + 1;
                     if I <= Count then
                        declare
                           G  : Types.Spark_Group_Kind;
                           OK : Boolean;
                        begin
                           Spark_Group_From (Args (I), G, OK);
                           if OK then
                              Cfg.Spark_Group := G;
                           else
                              Set_Error
                                (Cfg,
                                 "--group must be file, folder, or package "
                                 & "(got: "
                                 & Args (I)
                                 & ")");
                           end if;
                        end;
                     else
                        Set_Error
                          (Cfg,
                           "--group requires a value (file | folder | package)");
                     end if;
                  elsif Has_Prefix (A, "--group=") then
                     declare
                        G  : Types.Spark_Group_Kind;
                        OK : Boolean;
                     begin
                        Spark_Group_From (A (A'First + 8 .. A'Last), G, OK);
                        if OK then
                           Cfg.Spark_Group := G;
                        else
                           Set_Error
                             (Cfg,
                              "--group must be file, folder, or package (got: "
                              & A (A'First + 8 .. A'Last)
                              & ")");
                        end if;
                     end;
                  elsif A = "--metric" then
                     I := I + 1;
                     if I <= Count then
                        declare
                           M  : Types.Spark_Metric_Kind;
                           OK : Boolean;
                        begin
                           Spark_Metric_From (Args (I), M, OK);
                           if OK then
                              Cfg.Spark_Metric := M;
                           else
                              Set_Error
                                (Cfg,
                                 "--metric must be statements, subprograms, or "
                                 & "vcs (got: "
                                 & Args (I)
                                 & ")");
                           end if;
                        end;
                     else
                        Set_Error
                          (Cfg,
                           "--metric requires a value "
                           & "(statements | subprograms | vcs)");
                     end if;
                  elsif Has_Prefix (A, "--metric=") then
                     declare
                        M  : Types.Spark_Metric_Kind;
                        OK : Boolean;
                     begin
                        Spark_Metric_From (A (A'First + 9 .. A'Last), M, OK);
                        if OK then
                           Cfg.Spark_Metric := M;
                        else
                           Set_Error
                             (Cfg,
                              "--metric must be statements, subprograms, or "
                              & "vcs (got: "
                              & A (A'First + 9 .. A'Last)
                              & ")");
                        end if;
                     end;
                  elsif A = "--gate-metric" then
                     I := I + 1;
                     if I <= Count then
                        declare
                           M  : Types.Spark_Metric_Kind;
                           OK : Boolean;
                        begin
                           Spark_Metric_From (Args (I), M, OK);
                           if OK then
                              Cfg.Spark_Gate_Metric := M;
                           else
                              Set_Error
                                (Cfg,
                                 "--gate-metric must be statements, subprograms, "
                                 & "or vcs (got: "
                                 & Args (I)
                                 & ")");
                           end if;
                        end;
                     else
                        Set_Error
                          (Cfg,
                           "--gate-metric requires a value "
                           & "(statements | subprograms | vcs)");
                     end if;
                  elsif Has_Prefix (A, "--gate-metric=") then
                     declare
                        M  : Types.Spark_Metric_Kind;
                        OK : Boolean;
                     begin
                        Spark_Metric_From (A (A'First + 14 .. A'Last), M, OK);
                        if OK then
                           Cfg.Spark_Gate_Metric := M;
                        else
                           Set_Error
                             (Cfg,
                              "--gate-metric must be statements, subprograms, "
                              & "or vcs (got: "
                              & A (A'First + 14 .. A'Last)
                              & ")");
                        end if;
                     end;
                  elsif A = "--spark-format" then
                     I := I + 1;
                     if I <= Count then
                        declare
                           R  : Types.Spark_Report_Kind;
                           OK : Boolean;
                        begin
                           Spark_Report_From (Args (I), R, OK);
                           if OK then
                              Cfg.Spark_Report := R;
                           else
                              Set_Error
                                (Cfg,
                                 "--spark-format must be text or json (got: "
                                 & Args (I)
                                 & ")");
                           end if;
                        end;
                     else
                        Set_Error
                          (Cfg,
                           "--spark-format requires a value (text | json)");
                     end if;
                  elsif Has_Prefix (A, "--spark-format=") then
                     declare
                        R  : Types.Spark_Report_Kind;
                        OK : Boolean;
                     begin
                        Spark_Report_From (A (A'First + 15 .. A'Last), R, OK);
                        if OK then
                           Cfg.Spark_Report := R;
                        else
                           Set_Error
                             (Cfg,
                              "--spark-format must be text or json (got: "
                              & A (A'First + 15 .. A'Last)
                              & ")");
                        end if;
                     end;
                  elsif A = "--min-coverage" then
                     I := I + 1;
                     if I <= Count then
                        begin
                           Cfg.Spark_Min := Natural'Value (Args (I));
                           if Cfg.Spark_Min > 100 then
                              Set_Error (Cfg, "--min-coverage must be 0..100");
                              Cfg.Spark_Min := 0;
                           end if;
                        exception
                           when Constraint_Error =>
                              Set_Error
                                (Cfg,
                                 "--min-coverage must be a number 0..100 (got: "
                                 & Args (I)
                                 & ")");
                        end;
                     else
                        Set_Error (Cfg, "--min-coverage requires a value");
                     end if;
                  elsif Has_Prefix (A, "--min-coverage=") then
                     begin
                        Cfg.Spark_Min :=
                          Natural'Value (A (A'First + 15 .. A'Last));
                        if Cfg.Spark_Min > 100 then
                           Set_Error (Cfg, "--min-coverage must be 0..100");
                           Cfg.Spark_Min := 0;
                        end if;
                     exception
                        when Constraint_Error =>
                           Set_Error
                             (Cfg,
                              "--min-coverage must be a number 0..100 (got: "
                              & A (A'First + 15 .. A'Last)
                              & ")");
                     end;
                  elsif A = "--require-coverage" then
                     I := I + 1;
                     if I <= Count then
                        begin
                           Cfg.Spark_Require := Natural'Value (Args (I));
                           if Cfg.Spark_Require > 100 then
                              Set_Error
                                (Cfg, "--require-coverage must be 0..100");
                              Cfg.Spark_Require := 0;
                           else
                              Cfg.Spark_Require_Set := True;
                           end if;
                        exception
                           when Constraint_Error =>
                              Set_Error
                                (Cfg,
                                 "--require-coverage must be a number 0..100 "
                                 & "(got: "
                                 & Args (I)
                                 & ")");
                        end;
                     else
                        Set_Error (Cfg, "--require-coverage requires a value");
                     end if;
                  elsif Has_Prefix (A, "--require-coverage=") then
                     begin
                        Cfg.Spark_Require :=
                          Natural'Value (A (A'First + 19 .. A'Last));
                        if Cfg.Spark_Require > 100 then
                           Set_Error
                             (Cfg, "--require-coverage must be 0..100");
                           Cfg.Spark_Require := 0;
                        else
                           Cfg.Spark_Require_Set := True;
                        end if;
                     exception
                        when Constraint_Error =>
                           Set_Error
                             (Cfg,
                              "--require-coverage must be a number 0..100 "
                              & "(got: "
                              & A (A'First + 19 .. A'Last)
                              & ")");
                     end;
                  elsif A = "--emit-svg" then
                     --  Optional value: bare --emit-svg (and the --svg-path
                     --  alias) write to the default <target>/docs/badges
                     --  directory resolved in Parse_All.
                     Cfg.Emit_SVG := True;
                     if I < Count and then not Is_Dash_Arg (Args (I + 1)) then
                        I := I + 1;
                        Set_String (Cfg.SVG_Path, Cfg.SVG_Path_Len, Args (I));
                     end if;
                  elsif Has_Prefix (A, "--emit-svg=") then
                     Cfg.Emit_SVG := True;
                     Set_String
                       (Cfg.SVG_Path,
                        Cfg.SVG_Path_Len,
                        A (A'First + 11 .. A'Last));
                  elsif A = "--emit-markdown" then
                     --  Optional value: bare --emit-markdown (and the
                     --  --emit-md / --md-path aliases) write to the default
                     --  <target>/docs directory resolved in Parse_All.
                     Cfg.Emit_Markdown := True;
                     if I < Count and then not Is_Dash_Arg (Args (I + 1)) then
                        I := I + 1;
                        Set_String (Cfg.MD_Path, Cfg.MD_Path_Len, Args (I));
                     end if;
                  elsif Has_Prefix (A, "--emit-markdown=") then
                     Cfg.Emit_Markdown := True;
                     Set_String
                       (Cfg.MD_Path,
                        Cfg.MD_Path_Len,
                        A (A'First + 16 .. A'Last));
                  elsif A = "--emit-metrics" then
                     I := I + 1;
                     if I <= Count then
                        Cfg.Emit_Metrics := True;
                        Set_String
                          (Cfg.Metrics_Path, Cfg.Metrics_Path_Len, Args (I));
                     else
                        Set_Error
                          (Cfg,
                           "--emit-metrics requires a file path argument");
                     end if;
                  elsif Has_Prefix (A, "--emit-metrics=") then
                     Cfg.Emit_Metrics := True;
                     Set_String
                       (Cfg.Metrics_Path,
                        Cfg.Metrics_Path_Len,
                        A (A'First + 15 .. A'Last));
                  elsif A = "--no-svg" then
                     Cfg.No_SVG := True;
                  elsif A = "--no-progress" then
                     Cfg.No_Progress := True;
                     Cfg.No_Progress_Set := True;
                  elsif A = "--no-gitignore" then
                     Cfg.Gitignore := False;
                     Cfg.Gitignore_Set := True;
                  elsif A = "--no-md" then
                     Cfg.No_Markdown := True;
                  elsif A = "--verbose" then
                     Cfg.Verbose := True;
                  elsif A = "--relaxed" then
                     Cfg.Strict_Mode := False;
                  elsif A = "--strict" then
                     Cfg.Strict_Mode := True;
                  elsif A = "--cache" then
                     Cfg.Cache_Enabled := True;
                  elsif A = "--no-cache" then
                     Cfg.Cache_Enabled := False;
                  elsif A = "--cache-dir" then
                     I := I + 1;
                     if I <= Count then
                        Set_String
                          (Cfg.Cache_Dir, Cfg.Cache_Dir_Len, Args (I));
                     else
                        Set_Error
                          (Cfg, "--cache-dir requires a directory argument");
                     end if;
                  elsif Has_Prefix (A, "--cache-dir=") then
                     Set_String
                       (Cfg.Cache_Dir,
                        Cfg.Cache_Dir_Len,
                        A (A'First + 12 .. A'Last));
                  elsif A = "--cache-max" then
                     I := I + 1;
                     if I <= Count then
                        begin
                           Cfg.Cache_Max_Entries := Natural'Value (Args (I));
                        exception
                           when Constraint_Error =>
                              Set_Error
                                (Cfg,
                                 "--cache-max must be a positive integer (got: "
                                 & Args (I)
                                 & ")");
                        end;
                     else
                        Set_Error
                          (Cfg, "--cache-max requires an integer argument");
                     end if;
                  elsif Has_Prefix (A, "--cache-max=") then
                     begin
                        Cfg.Cache_Max_Entries :=
                          Natural'Value (A (A'First + 12 .. A'Last));
                     exception
                        when Constraint_Error =>
                           Set_Error
                             (Cfg,
                              "--cache-max must be a positive integer (got: "
                              & A (A'First + 12 .. A'Last)
                              & ")");
                     end;
                  elsif A = "--cache-expiry" then
                     I := I + 1;
                     if I <= Count then
                        begin
                           Cfg.Cache_Expiry_Days := Natural'Value (Args (I));
                           Cfg.Cache_Expiry_Set := True;
                        exception
                           when Constraint_Error =>
                              Set_Error
                                (Cfg,
                                 "--cache-expiry must be a non-negative"
                                 & " integer (got: "
                                 & Args (I)
                                 & ")");
                        end;
                     else
                        Set_Error
                          (Cfg, "--cache-expiry requires an integer argument");
                     end if;
                  elsif Has_Prefix (A, "--cache-expiry=") then
                     begin
                        Cfg.Cache_Expiry_Days :=
                          Natural'Value (A (A'First + 15 .. A'Last));
                        Cfg.Cache_Expiry_Set := True;
                     exception
                        when Constraint_Error =>
                           Set_Error
                             (Cfg,
                              "--cache-expiry must be a non-negative"
                              & " integer (got: "
                              & A (A'First + 15 .. A'Last)
                              & ")");
                     end;
                  elsif A = "--cache-clear" then
                     Cfg.Cache_Clear := True;
                  elsif A = "--skip-dir" then
                     I := I + 1;
                     if I <= Count then
                        Add_Skip_Dir (Cfg, Args (I));
                     else
                        Set_Error
                          (Cfg, "--skip-dir requires a directory name");
                     end if;
                  elsif Has_Prefix (A, "--skip-dir=") then
                     Add_Skip_Dir (Cfg, A (A'First + 10 .. A'Last));
                  elsif A = "--compare-base" then
                     I := I + 1;
                     if I <= Count then
                        Set_String
                          (Cfg.Compare_Base, Cfg.Compare_Base_Len, Args (I));
                     else
                        Set_Error
                          (Cfg,
                           "--compare-base requires a branch/commit argument");
                     end if;
                  elsif Has_Prefix (A, "--compare-base=") then
                     Set_String
                       (Cfg.Compare_Base,
                        Cfg.Compare_Base_Len,
                        A (A'First + 15 .. A'Last));
                  elsif A = "--coverage-delta" then
                     I := I + 1;
                     if I <= Count then
                        Set_String
                          (Cfg.Coverage_Delta,
                           Cfg.Coverage_Delta_Len,
                           Args (I));
                     else
                        Set_Error
                          (Cfg,
                           "--coverage-delta requires a branch/commit argument");
                     end if;
                  elsif Has_Prefix (A, "--coverage-delta=") then
                     Set_String
                       (Cfg.Coverage_Delta,
                        Cfg.Coverage_Delta_Len,
                        A (A'First + 17 .. A'Last));
                  elsif A = "sbom" then
                     Cfg.SBOM_Mode := True;
                  elsif A = "prove" then
                     Cfg.Prove_Mode := True;
                  elsif A = "complexity" then
                     Cfg.Complexity_Mode := True;
                  elsif A = "spark-coverage" then
                     Cfg.Spark_Coverage_Mode := True;
                  elsif A = "status" then
                     Cfg.Status_Mode := True;
                  elsif A = "--export" then
                     --  `status --export` prints the status report as JSON on
                     --  stdout; `status --export=PATH` writes it to PATH.
                     Cfg.Status_Export := True;
                     if I < Count and then not Is_Dash_Arg (Args (I + 1)) then
                        Set_String
                          (Cfg.Status_Export_Path,
                           Cfg.Status_Export_Path_Len,
                           Args (I + 1));
                        I := I + 1;
                     end if;
                  elsif Has_Prefix (A, "--export=") then
                     Cfg.Status_Export := True;
                     Set_String
                       (Cfg.Status_Export_Path,
                        Cfg.Status_Export_Path_Len,
                        A (A'First + 9 .. A'Last));
                  elsif A = "--metrics" then
                     Cfg.Status_Metrics := True;
                  elsif A = "completion" then
                     --  `completion [bash|fish|zsh|pwsh]`: the shell name is
                     --  the next argument when it is one of the four known
                     --  shells; without one, the default (bash) is used.
                     Cfg.Completion_Mode := True;
                     if I < Count and then Is_Completion_Shell (Args (I + 1))
                     then
                        Set_String
                          (Cfg.Completion_Shell,
                           Cfg.Completion_Shell_Len,
                           Args (I + 1));
                        I := I + 1;
                     end if;
                  elsif Has_Prefix (A, "--completion=") then
                     Cfg.Completion_Mode := True;
                     Set_String
                       (Cfg.Completion_Shell,
                        Cfg.Completion_Shell_Len,
                        A (A'First + 13 .. A'Last));
                  elsif A = "--completion" then
                     Cfg.Completion_Mode := True;
                     if I < Count and then Is_Completion_Shell (Args (I + 1))
                     then
                        Set_String
                          (Cfg.Completion_Shell,
                           Cfg.Completion_Shell_Len,
                           Args (I + 1));
                        I := I + 1;
                     end if;
                  elsif A = "man" then
                     Cfg.Man_Mode := True;
                  elsif A = "tldr" then
                     Cfg.Tldr_Mode := True;
                  elsif A = "init" then
                     Cfg.Init_Mode := True;
                  elsif A = "help" then
                     --  Contextual help: `help --serve`, `help serve`, or
                     --  `--serve help` all print flag-specific help. The topic
                     --  is the next argument when it looks like one, else the
                     --  previous argument when it was a flag (--serve help).
                     Cfg.Help_Requested := True;
                     if I < Count and then Is_Help_Topic (Args (I + 1)) then
                        Set_String
                          (Cfg.Help_Topic, Cfg.Help_Topic_Len, Args (I + 1));
                        I := I + 1;
                     elsif I > 1 and then Is_Help_Topic (Args (I - 1)) then
                        Set_String
                          (Cfg.Help_Topic, Cfg.Help_Topic_Len, Args (I - 1));
                     end if;
                  elsif A = "--check" then
                     Cfg.Man_Check := True;
                  elsif A = "--dir" then
                     I := I + 1;
                     if I <= Count then
                        Set_String (Cfg.Man_Dir, Cfg.Man_Dir_Len, Args (I));
                     else
                        Set_Error (Cfg, "--dir requires a directory argument");
                     end if;
                  elsif Has_Prefix (A, "--dir=") then
                     Set_String
                       (Cfg.Man_Dir,
                        Cfg.Man_Dir_Len,
                        A (A'First + 6 .. A'Last));
                  elsif A = "--version" then
                     Cfg.Version_Requested := True;
                  elsif A = "--no-sbom" then
                     Cfg.No_SBOM := True;
                  elsif A = "--sbom-format" then
                     I := I + 1;
                     if I <= Count then
                        declare
                           Val : constant String := Args (I);
                        begin
                           if Val = "cyclonedx-json" then
                              Cfg.SBOM_Format := Types.CycloneDX_JSON;
                           elsif Val = "spdx-json" then
                              Cfg.SBOM_Format := Types.SPDX_JSON;
                           elsif Val = "md" then
                              Cfg.SBOM_Format := Types.Markdown;
                           else
                              Set_Error
                                (Cfg,
                                 "--sbom-format must be cyclonedx-json, spdx-json, "
                                 & "or md (got: "
                                 & Val
                                 & ")");
                           end if;
                        end;
                     else
                        Set_Error
                          (Cfg, "--sbom-format requires a format argument");
                     end if;
                  elsif Has_Prefix (A, "--sbom-format=") then
                     declare
                        Val : constant String := A (A'First + 14 .. A'Last);
                     begin
                        if Val = "cyclonedx-json" then
                           Cfg.SBOM_Format := Types.CycloneDX_JSON;
                        elsif Val = "spdx-json" then
                           Cfg.SBOM_Format := Types.SPDX_JSON;
                        elsif Val = "md" then
                           Cfg.SBOM_Format := Types.Markdown;
                        else
                           Set_Error
                             (Cfg,
                              "--sbom-format must be cyclonedx-json, spdx-json, "
                              & "or md (got: "
                              & Val
                              & ")");
                        end if;
                     end;
                  elsif A = "--format" then
                     I := I + 1;
                     if I <= Count then
                        declare
                           Val : constant String := Args (I);
                        begin
                           if Val = "cyclonedx-json" then
                              Cfg.SBOM_Format := Types.CycloneDX_JSON;
                           elsif Val = "spdx-json" then
                              Cfg.SBOM_Format := Types.SPDX_JSON;
                           elsif Val = "md" then
                              Cfg.SBOM_Format := Types.Markdown;
                           else
                              Set_Error
                                (Cfg,
                                 "--format must be cyclonedx-json, spdx-json, or "
                                 & "md (got: "
                                 & Val
                                 & ")");
                           end if;
                        end;
                     else
                        Set_Error (Cfg, "--format requires a format argument");
                     end if;
                  elsif Has_Prefix (A, "--format=") then
                     declare
                        Val : constant String := A (A'First + 9 .. A'Last);
                     begin
                        if Val = "cyclonedx-json" then
                           Cfg.SBOM_Format := Types.CycloneDX_JSON;
                        elsif Val = "spdx-json" then
                           Cfg.SBOM_Format := Types.SPDX_JSON;
                        elsif Val = "md" then
                           Cfg.SBOM_Format := Types.Markdown;
                        else
                           Set_Error
                             (Cfg,
                              "--format must be cyclonedx-json, spdx-json, or "
                              & "md (got: "
                              & Val
                              & ")");
                        end if;
                     end;
                  elsif A = "--out" then
                     I := I + 1;
                     if I <= Count then
                        Set_String (Cfg.SBOM_Out, Cfg.SBOM_Out_Len, Args (I));
                     else
                        Set_Error (Cfg, "--out requires a path argument");
                     end if;
                  elsif Has_Prefix (A, "--out=") then
                     Set_String
                       (Cfg.SBOM_Out,
                        Cfg.SBOM_Out_Len,
                        A (A'First + 6 .. A'Last));
                  elsif A = "--jobs" then
                     I := I + 1;
                     if I <= Count then
                        Set_Prove_Int
                          (Cfg, Cfg.Prove_Jobs, Args (I), -1, 1024, "--jobs");
                     else
                        Set_Error (Cfg, "--jobs requires an integer argument");
                     end if;
                  elsif Has_Prefix (A, "--jobs=") then
                     Set_Prove_Int
                       (Cfg,
                        Cfg.Prove_Jobs,
                        A (A'First + 7 .. A'Last),
                        -1,
                        1024,
                        "--jobs");
                  elsif A = "--level" then
                     I := I + 1;
                     if I <= Count then
                        Set_Prove_Int
                          (Cfg, Cfg.Prove_Level, Args (I), 0, 4, "--level");
                     else
                        Set_Error
                          (Cfg, "--level requires an integer argument");
                     end if;
                  elsif Has_Prefix (A, "--level=") then
                     Set_Prove_Int
                       (Cfg,
                        Cfg.Prove_Level,
                        A (A'First + 8 .. A'Last),
                        0,
                        4,
                        "--level");
                  elsif A = "--timeout" then
                     I := I + 1;
                     if I <= Count then
                        Set_Prove_Int
                          (Cfg,
                           Cfg.Prove_Timeout,
                           Args (I),
                           1,
                           3600,
                           "--timeout");
                     else
                        Set_Error
                          (Cfg, "--timeout requires an integer argument");
                     end if;
                  elsif Has_Prefix (A, "--timeout=") then
                     Set_Prove_Int
                       (Cfg,
                        Cfg.Prove_Timeout,
                        A (A'First + 10 .. A'Last),
                        1,
                        3600,
                        "--timeout");
                  elsif A = "--steps" then
                     I := I + 1;
                     if I <= Count then
                        Set_Prove_Int
                          (Cfg,
                           Cfg.Prove_Steps,
                           Args (I),
                           1,
                           100_000_000,
                           "--steps");
                     else
                        Set_Error
                          (Cfg, "--steps requires an integer argument");
                     end if;
                  elsif Has_Prefix (A, "--steps=") then
                     Set_Prove_Int
                       (Cfg,
                        Cfg.Prove_Steps,
                        A (A'First + 8 .. A'Last),
                        1,
                        100_000_000,
                        "--steps");
                  elsif A = "--memlimit" then
                     I := I + 1;
                     if I <= Count then
                        Set_Prove_Int
                          (Cfg,
                           Cfg.Prove_Memlimit,
                           Args (I),
                           1,
                           1_000_000,
                           "--memlimit");
                     else
                        Set_Error
                          (Cfg, "--memlimit requires an integer argument");
                     end if;
                  elsif Has_Prefix (A, "--memlimit=") then
                     Set_Prove_Int
                       (Cfg,
                        Cfg.Prove_Memlimit,
                        A (A'First + 11 .. A'Last),
                        1,
                        1_000_000,
                        "--memlimit");
                  elsif A = "--gnatprove-version" then
                     I := I + 1;
                     if I <= Count then
                        Set_Prover_Version (Cfg, Args (I));
                     else
                        Set_Error
                          (Cfg,
                           "--gnatprove-version requires a version or"
                           & " strategy");
                     end if;
                  elsif Has_Prefix (A, "--gnatprove-version=") then
                     Set_Prover_Version (Cfg, A (A'First + 20 .. A'Last));
                  elsif A = "--fix" then
                     Cfg.Prove_Fix := True;
                  elsif Has_Prefix (A, "--fix=") then
                     Cfg.Prove_Fix := True;
                     Add_Fix_Path (Cfg, A (A'First + 6 .. A'Last));
                  elsif A = "--keep-fix" then
                     Cfg.Prove_Fix := True;
                     Cfg.Prove_Keep_Fix := True;
                  elsif A = "--force" then
                     --  --force is shared between prove (bypass the result cache)
                     --  and man (override an existing/up-to-date man page).
                     Cfg.Prove_Force := True;
                     Cfg.Man_Force := True;
                  elsif A = "--no-loop-unrolling" then
                     --  Loop unrolling is always disabled by the prove
                     --  subcommand (see Adacovex.Prove.Build_Option_String);
                     --  the flag is accepted for compatibility.
                     Cfg.Prove_No_Loop_Unroll := True;
                  elsif A = "--no-inlining" then
                     Cfg.Prove_No_Inlining := True;
                  elsif A = "--counterexamples" then
                     --  Counterexamples are on by default; the bare word is
                     --  the explicit opt-in form.
                     Cfg.Prove_Counterexamples := True;
                     Cfg.Prove_Counterexamples_Explicit := True;
                  elsif Has_Prefix (A, "--counterexamples=") then
                     declare
                        Val : constant String := A (A'First + 18 .. A'Last);
                     begin
                        if Val = "on" then
                           Cfg.Prove_Counterexamples := True;
                        elsif Val = "off" then
                           Cfg.Prove_Counterexamples := False;
                        else
                           Set_Error
                             (Cfg,
                              "--counterexamples must be on or off (got: "
                              & Val
                              & ")");
                        end if;
                        Cfg.Prove_Counterexamples_Explicit := True;
                     end;
                  elsif A = "--args" then
                     I := I + 1;
                     if I <= Count then
                        Append_Args (Cfg, Args (I));
                     else
                        Set_Error
                          (Cfg, "--args requires a gnatprove option string");
                     end if;
                  elsif Has_Prefix (A, "--args=") then
                     Append_Args (Cfg, A (A'First + 7 .. A'Last));
                  elsif A = "--quiet" or else A = "--suppress-warnings" then
                     --  --quiet and bare --suppress-warnings select the
                     --  default suppression set (unrolling-inlining). Quiet
                     --  is already the default for local runs, so this is an
                     --  explicit request (and a prove-mode flag).
                     Cfg.Prove_Suppress_Warnings := True;
                     Cfg.Prove_Suppress_Sets :=
                       Ada.Strings.Unbounded.Null_Unbounded_String;
                     Cfg.Prove_Suppress_Explicit := True;
                  elsif Has_Prefix (A, "--suppress-warnings=") then
                     Cfg.Prove_Suppress_Warnings := True;
                     Cfg.Prove_Suppress_Sets :=
                       Ada.Strings.Unbounded.To_Unbounded_String
                         (A (A'First + 20 .. A'Last));
                     Cfg.Prove_Suppress_Explicit := True;
                  elsif A = "--coverage" then
                     --  The proof-coverage summary is on by default; this is
                     --  the explicit form, and it wins over the config file.
                     Cfg.Prove_Show_Coverage := True;
                     Cfg.Prove_Coverage_Explicit := True;
                  elsif A = "--no-coverage" then
                     Cfg.Prove_Show_Coverage := False;
                     Cfg.Prove_Coverage_Explicit := True;
                  elsif A = "--diagnostics" then
                     Set_Error
                       (Cfg,
                        "--diagnostics requires a value: text, json, md,"
                        & " or jsonl");
                  elsif Has_Prefix (A, "--diagnostics=") then
                     declare
                        Val : constant String := A (A'First + 14 .. A'Last);
                     begin
                        if Val = "text" then
                           Cfg.Prove_Diagnostics := Types.Diagnostics_Text;
                        elsif Val = "json" then
                           Cfg.Prove_Diagnostics := Types.Diagnostics_Json;
                        elsif Val = "md" or else Val = "markdown" then
                           Cfg.Prove_Diagnostics := Types.Diagnostics_Markdown;
                        elsif Val = "jsonl" then
                           Cfg.Prove_Diagnostics := Types.Diagnostics_Jsonl;
                        else
                           Set_Error
                             (Cfg,
                              "--diagnostics must be text, json, md, or jsonl"
                              & " (got: "
                              & Val
                              & ")");
                        end if;
                        Cfg.Prove_Diagnostics_Explicit := True;
                     end;
                  elsif A = "--fail-on" then
                     I := I + 1;
                     if I <= Count then
                        Set_Fail_On (Cfg, Args (I));
                     else
                        Set_Error
                          (Cfg,
                           "--fail-on requires a dimension, for example"
                           & " --fail-on=spark=Gold");
                     end if;
                  elsif Has_Prefix (A, "--fail-on=") then
                     Set_Fail_On (Cfg, A (A'First + 10 .. A'Last));
                  elsif A = "--require-spark" then
                     I := I + 1;
                     if I <= Count then
                        declare
                           Val : constant String := Args (I);
                           Lvl : Types.SPARK_Level;
                           OK  : Boolean;
                        begin
                           To_SPARK_Level (Val, Lvl, OK);
                           if OK then
                              Cfg.Require_SPARK := Lvl;
                              Cfg.Require_SPARK_Set := True;
                           else
                              Set_Error
                                (Cfg,
                                 "--require-spark must be Stone, Bronze, Silver, "
                                 & "Gold, or Platinum (got: "
                                 & Val
                                 & ")");
                           end if;
                        end;
                     else
                        Set_Error
                          (Cfg, "--require-spark requires a level argument");
                     end if;
                  elsif Has_Prefix (A, "--require-spark=") then
                     declare
                        Val : constant String := A (A'First + 16 .. A'Last);
                        Lvl : Types.SPARK_Level;
                        OK  : Boolean;
                     begin
                        To_SPARK_Level (Val, Lvl, OK);
                        if OK then
                           Cfg.Require_SPARK := Lvl;
                           Cfg.Require_SPARK_Set := True;
                        else
                           Set_Error
                             (Cfg,
                              "--require-spark must be Stone, Bronze, Silver, "
                              & "Gold, or Platinum (got: "
                              & Val
                              & ")");
                        end if;
                     end;
                  elsif A = "--require-docstrings" then
                     I := I + 1;
                     if I <= Count then
                        Set_Prove_Int
                          (Cfg,
                           Cfg.Require_Docstrings,
                           Args (I),
                           0,
                           100,
                           "--require-docstrings");
                        if not Cfg.CLI_Error then
                           Cfg.Require_Docstrings_Set := True;
                        end if;
                     else
                        Set_Error
                          (Cfg,
                           "--require-docstrings requires a percentage argument");
                     end if;
                  elsif Has_Prefix (A, "--require-docstrings=") then
                     Set_Prove_Int
                       (Cfg,
                        Cfg.Require_Docstrings,
                        A (A'First + 21 .. A'Last),
                        0,
                        100,
                        "--require-docstrings");
                     if not Cfg.CLI_Error then
                        Cfg.Require_Docstrings_Set := True;
                     end if;
                  elsif A = "--require-tests" then
                     I := I + 1;
                     if I <= Count then
                        Set_Prove_Int
                          (Cfg,
                           Cfg.Require_Tests,
                           Args (I),
                           0,
                           1_000_000,
                           "--require-tests");
                        if not Cfg.CLI_Error then
                           Cfg.Require_Tests_Set := True;
                        end if;
                     else
                        Set_Error
                          (Cfg, "--require-tests requires a count argument");
                     end if;
                  elsif Has_Prefix (A, "--require-tests=") then
                     Set_Prove_Int
                       (Cfg,
                        Cfg.Require_Tests,
                        A (A'First + 16 .. A'Last),
                        0,
                        1_000_000,
                        "--require-tests");
                     if not Cfg.CLI_Error then
                        Cfg.Require_Tests_Set := True;
                     end if;
                  elsif A = "--require-proof" then
                     I := I + 1;
                     if I <= Count then
                        Set_Prove_Int
                          (Cfg,
                           Cfg.Require_Proof,
                           Args (I),
                           0,
                           100,
                           "--require-proof");
                        if not Cfg.CLI_Error then
                           Cfg.Require_Proof_Set := True;
                        end if;
                     else
                        Set_Error
                          (Cfg,
                           "--require-proof requires a percentage argument");
                     end if;
                  elsif Has_Prefix (A, "--require-proof=") then
                     Set_Prove_Int
                       (Cfg,
                        Cfg.Require_Proof,
                        A (A'First + 16 .. A'Last),
                        0,
                        100,
                        "--require-proof");
                     if not Cfg.CLI_Error then
                        Cfg.Require_Proof_Set := True;
                     end if;
                  elsif A = "--help" or else A = "-h" then
                     --  Full usage is printed by the caller (main / tests) when
                     --  Help_Requested is set, so `--help`, `-h`, `help`, and
                     --  `help TOPIC` share one printing path. A subcommand
                     --  before the flag selects that topic, so
                     --  `adacovex prove --help` and `adacovex prove -h` read
                     --  like `prove help`.
                     Cfg.Help_Requested := True;
                     if I > 1
                       and then Ada.Strings.Fixed.Index
                                  (Subcommands_With_Help,
                                   "|" & Args (I - 1) & "|")
                                > 0
                     then
                        Set_String
                          (Cfg.Help_Topic, Cfg.Help_Topic_Len, Args (I - 1));
                     end if;
                  else
                     --  Unknown token: reject loudly instead of silently running
                     --  an assessment. Flag-like tokens (--foo) and bare words
                     --  (a typo'd subcommand) both get a "did you mean" hint.
                     --  When no similar flag exists the hint is empty; the main
                     --  program then prints the full usage so the user lands on
                     --  the flag list instead of a bare one-line error.
                     declare
                        Sugg : constant Flag_Suggestion := Suggest_Flags (A);
                        Hint : constant String := Sugg.Text (1 .. Sugg.Len);
                     begin
                        if A'Length >= 1 and then A (A'First) = '-' then
                           Set_Error
                             (Cfg, "unknown option '" & A & "'" & Hint);
                        else
                           Set_Error
                             (Cfg, "unknown argument '" & A & "'" & Hint);
                        end if;
                        if Hint'Length = 0 then
                           Cfg.Unknown_No_Suggest := True;
                        end if;
                     end;
                  end if;
               end;
               I := I + 1;
            end loop;

            --  The sbom subcommand and the serve dashboard are standard-aware:
            --  without an explicit --standard / --asil / --class they default to
            --  all standards, so the SBOM carries the joined DO-178C / ISO
            --  26262 / IEC 62304 properties at the shared DAL tier and the
            --  served dashboard renders every standard's compliance level. An
            --  explicit standard flag narrows them to that single standard
            --  (e.g. --asil=B -> ISO 26262 at ASIL B).
            if (Cfg.SBOM_Mode or Cfg.Serve_Mode) and not Cfg.Standard_Explicit
            then
               Cfg.Standard_All := True;
            end if;
         end Parse_Tokens;
      begin
         Normalize_Aliases (Args, NA);
         Parse_Tokens (NA, Cfg);
      end Parse_Args;

      procedure Parse_Command_Line (Cfg : out CLI_Config) is
         Args : Arg_Vectors.Vector;
      begin
         for I in 1 .. Ada.Command_Line.Argument_Count loop
            Arg_Vectors.Append (Args, Ada.Command_Line.Argument (I));
         end loop;
         Parse_Args (Args, Cfg);
      end Parse_Command_Line;

      function Parse_All (Args : Arg_Vectors.Vector) return CLI_Config is
         Cfg : CLI_Config;
      begin
         --  A bare invocation asks for a flag instead of running an
         --  assessment on the current directory. The main program prints
         --  the usage frame and the hint that names --target=., so the
         --  caller exits 0 without touching the target tree.
         if Arg_Vectors.Is_Empty (Args) then
            Cfg.Help_Requested := True;
            Cfg.Bare_Invocation := True;
            return Cfg;
         end if;

         Parse_Args (Args, Cfg);

         -- Default skip dirs (used in relaxed mode; .git/obj always skipped)
         if Cfg.Skip_Dir_Ct = 0 then
            Set_String (Cfg.Skip_Dirs, Cfg.Skip_Dir_Ct, "demo,deps,examples");
         end if;

         -- --no-svg overrides --emit-svg
         if Cfg.No_SVG then
            Cfg.Emit_SVG := False;
            Cfg.SVG_Path_Len := 0;
         end if;

         -- --no-md overrides --emit-markdown / --emit-md / --md-path
         if Cfg.No_Markdown then
            Cfg.Emit_Markdown := False;
            Cfg.MD_Path_Len := 0;
         end if;

         -- --serve without an explicit --serve-workers / --workers uses a
         -- sensible pool size derived from the host's logical CPU count
         -- (2..8 workers; see Adacovex.CPUs.Default_Serve_Workers).
         if Cfg.Serve_Mode and then not Cfg.Serve_Workers_Set then
            Cfg.Serve_Workers :=
              Adacovex.CPUs.Default_Serve_Workers
                (Adacovex.CPUs.Detect_Core_Count);
         end if;

         -- Differential modes are mutually exclusive
         if Cfg.Compare_Base_Len > 0 and then Cfg.Coverage_Delta_Len > 0 then
            Set_Error
              (Cfg,
               "--compare-base and --coverage-delta are mutually exclusive");
         end if;

         -- SBOM mode is exclusive with the differential modes
         if Cfg.SBOM_Mode
           and then (Cfg.Compare_Base_Len > 0 or Cfg.Coverage_Delta_Len > 0)
         then
            Set_Error
              (Cfg,
               "sbom cannot be combined with --compare-base/--coverage-delta");
         end if;

         -- Prove mode is exclusive with the differential modes and sbom mode
         if Cfg.Prove_Mode
           and then (Cfg.Compare_Base_Len > 0
                     or Cfg.Coverage_Delta_Len > 0
                     or Cfg.SBOM_Mode)
         then
            Set_Error
              (Cfg,
               "prove cannot be combined with --compare-base, --coverage-delta, "
               & "or sbom");
         end if;

         -- Status mode is a pure toolkit/platform report: no assessment runs.
         if Cfg.Status_Mode
           and then (Cfg.Prove_Mode
                     or Cfg.SBOM_Mode
                     or Cfg.Compare_Base_Len > 0
                     or Cfg.Coverage_Delta_Len > 0)
         then
            Set_Error
              (Cfg,
               "status cannot be combined with prove, sbom, --compare-base, "
               & "or --coverage-delta");
         end if;

         -- --export and --metrics are status-mode output selectors: they only
         -- make sense with the status subcommand.
         if (Cfg.Status_Export or Cfg.Status_Metrics)
           and then not Cfg.Status_Mode
         then
            Set_Error
              (Cfg, "--export and --metrics require the status subcommand");
         end if;

         -- Man mode is a standalone installer: it cannot be combined with any
         -- assessment mode (the man page is generated from the bundled version,
         -- it does not need a target).
         if Cfg.Man_Mode
           and then (Cfg.Status_Mode
                     or Cfg.Prove_Mode
                     or Cfg.SBOM_Mode
                     or Cfg.Compare_Base_Len > 0
                     or Cfg.Coverage_Delta_Len > 0)
         then
            Set_Error
              (Cfg,
               "man cannot be combined with status, prove, sbom, --compare-base, "
               & "or --coverage-delta");
         end if;

         -- tldr mode is a standalone installer too: it writes the bundled
         -- page into the local tldr client and needs no target.
         if Cfg.Tldr_Mode
           and then (Cfg.Status_Mode
                     or Cfg.Prove_Mode
                     or Cfg.SBOM_Mode
                     or Cfg.Compare_Base_Len > 0
                     or Cfg.Coverage_Delta_Len > 0)
         then
            Set_Error
              (Cfg,
               "tldr cannot be combined with status, prove, sbom, --compare-base, "
               & "or --coverage-delta");
         end if;

         -- man and tldr are two installers; one run installs one page.
         if Cfg.Tldr_Mode and then Cfg.Man_Mode then
            Set_Error (Cfg, "tldr cannot be combined with man");
         end if;

         -- --check belongs to both installers; --dir belongs to the man
         -- subcommand only (the tldr target comes from the detected
         -- client). A bare `adacovex --check` is almost certainly a typo,
         -- so fail loudly rather than silently running an assessment that
         -- ignores it.
         if Cfg.Man_Check and then not (Cfg.Man_Mode or else Cfg.Tldr_Mode)
         then
            Set_Error (Cfg, "--check requires the man or tldr subcommand");
         end if;
         if Cfg.Man_Dir_Len > 0 and then not Cfg.Man_Mode then
            Set_Error (Cfg, "--dir requires the man subcommand");
         end if;

         -- --version is a pure banner: nothing else is meaningful with it.
         if Cfg.Version_Requested
           and then (Cfg.Man_Mode
                     or Cfg.Tldr_Mode
                     or Cfg.Init_Mode
                     or Cfg.Status_Mode
                     or Cfg.Prove_Mode
                     or Cfg.SBOM_Mode
                     or Cfg.Compare_Base_Len > 0
                     or Cfg.Coverage_Delta_Len > 0)
         then
            Set_Error (Cfg, "--version cannot be combined with other modes");
         end if;

         -- GNATprove options only make sense in prove mode. --force is shared
         -- with the man subcommand (man --force overrides the installed page),
         -- and tldr mode (both installers rewrite their page), so it is
         -- only an error when prove, man, and tldr mode are all unset.
         if not Cfg.Prove_Mode
           and then not Cfg.Man_Mode
           and then not Cfg.Tldr_Mode
           and then not Cfg.Init_Mode
           and then (Cfg.Prove_Jobs >= 0
                     or Cfg.Prove_Level >= 0
                     or Cfg.Prove_Timeout >= 0
                     or Cfg.Prove_Steps >= 0
                     or Cfg.Prove_Memlimit >= 0
                     or Cfg.GNATprove_Version_Len > 0
                     or Cfg.Prove_Force
                     or Cfg.Prove_No_Loop_Unroll
                     or Cfg.Prove_No_Inlining
                     or Cfg.Prove_Counterexamples_Explicit
                     or Cfg.Prove_Suppress_Explicit
                     or Cfg.Prove_Coverage_Explicit
                     or Cfg.Prove_Diagnostics_Explicit
                     or Cfg.Prove_Fix
                     or Ada.Strings.Unbounded.Length (Cfg.Prove_Args) > 0)
         then
            Set_Error
              (Cfg,
               "prove options (--jobs, --level, --timeout, --steps, --memlimit, "
               & "--gnatprove-version, --force, --no-loop-unrolling, --no-inlining, "
               & "--counterexamples, --args, --suppress-warnings, --quiet, "
               & "--coverage, --fix, --keep-fix, "
               & "--no-coverage, --diagnostics) require the prove subcommand");
         end if;

         --  --fix acts on the findings the concise pass collects, so it
         --  cannot run beside --verbose (which streams and collects none).
         if Cfg.Prove_Fix and then Cfg.Verbose then
            Set_Error
              (Cfg,
               "--fix needs the concise replay; drop --verbose or the fix");
         end if;

         -- --serve-workers only makes sense with --serve; reject a silent no-op.
         if Cfg.Serve_Workers_Set and then not Cfg.Serve_Mode then
            Set_Error
              (Cfg, "--serve-workers requires the serve subcommand (--serve)");
         end if;
         if Cfg.Serve_Watch_Set and then not Cfg.Serve_Mode then
            Set_Error (Cfg, "--watch requires the serve subcommand (--serve)");
         end if;

         -- --excludes and --skip-path only make sense with the complexity
         -- subcommand; they do not work on their own (the wording in the
         -- usage text makes this clear).
         if (Cfg.Excludes_Len > 0 or Cfg.Skip_Paths_Len > 0)
           and then not Cfg.Complexity_Mode
         then
            Set_Error
              (Cfg,
               "--excludes and --skip-path require the complexity subcommand");
         end if;

         --  The spark-coverage display/gate flags only make sense with the
         --  spark-coverage subcommand; reject a silent no-op.
         if (Cfg.Spark_Min > 0
             or else Cfg.Spark_Require_Set
             or else Cfg.Spark_Gate_Metric /= Types.Metric_Statements
             or else Cfg.Spark_Report /= Types.Spark_Text
             or else Cfg.Spark_Group /= Types.Group_File
             or else Cfg.Spark_Metric /= Types.Metric_Statements)
           and then not Cfg.Spark_Coverage_Mode
         then
            Set_Error
              (Cfg,
               "--group, --metric, --spark-format, --min-coverage, "
               & "--require-coverage, and --gate-metric require the "
               & "spark-coverage subcommand");
         end if;

         -- --tz / --timezone must name a supported timezone (validated loudly
         -- so a typo never silently falls back to the OS zone. The local
         -- opt-in, --tz=local, is not a parse spec; it is resolved to the
         -- OS zone via Adacovex.Timezones.Default_Local elsewhere.)
         if Cfg.Time_Zone_Len > 0
           and then not Adacovex.Timezones.Is_Local_Spec
                          (Cfg.Time_Zone (1 .. Cfg.Time_Zone_Len))
         then
            declare
               Info : Adacovex.Timezones.Timezone_Info;
               OK   : Boolean;
            begin
               Adacovex.Timezones.Parse
                 (Cfg.Time_Zone (1 .. Cfg.Time_Zone_Len), Info, OK);
               if not OK then
                  Set_Error
                    (Cfg,
                     "--tz/--timezone must name a supported timezone (got: "
                     & Cfg.Time_Zone (1 .. Cfg.Time_Zone_Len)
                     & "); use an IANA name like Asia/Singapore or a UTC/GMT "
                     & "offset like UTC+8, or --tz=local for the local zone");
               end if;
            end;
         end if;

         -- Automatic SBOM at the end of every assessment is skipped only in the
         -- single-purpose modes (differential, coverage gate, sbom) or when
         -- --no-sbom is passed. Prove mode runs gnatprove and then falls through
         -- to the normal assessment, so the automatic SBOM still applies.
         if Cfg.SBOM_Mode
           or Cfg.Compare_Base_Len > 0
           or Cfg.Coverage_Delta_Len > 0
         then
            Cfg.No_SBOM := True;
         end if;

         -- Default target if not provided: current working directory
         if Cfg.Target_Len = 0 then
            Set_String
              (Cfg.Target_Path,
               Cfg.Target_Len,
               Ada.Directories.Current_Directory);
         end if;

         --  Remember the spelling the caller used before Target_Path is
         --  expanded, so the option summary and /api/info can show it beside
         --  the resolved form.
         Set_String
           (Cfg.Target_Input,
            Cfg.Target_Input_Len,
            Cfg.Target_Path (1 .. Cfg.Target_Len));

         -- Resolve target path to absolute, then derive default manifest
         declare
            Raw : constant String :=
              Expand_User_Path (Cfg.Target_Path (1 .. Cfg.Target_Len));
         begin
            --  --target=~/proj and friends: the shell does not expand a
            --  tilde inside a quoted argument (and never in --target=...),
            --  so expand it here before the cwd-join below, which would
            --  otherwise produce "$CWD/~/proj".
            if Raw /= Cfg.Target_Path (1 .. Cfg.Target_Len) then
               Set_String (Cfg.Target_Path, Cfg.Target_Len, Raw);
            end if;
            if Raw'Length > 0 and then not Adacovex.Paths.Is_Absolute (Raw)
            then
               declare
                  CD : constant String := Ada.Directories.Current_Directory;
                  AP : constant String := CD & "/" & Raw;
               begin
                  -- Normalise a trailing "/." (e.g. "--target=.") to the
                  -- plain directory so display paths stay clean.
                  if AP'Length >= 2 and then AP (AP'Last - 1 .. AP'Last) = "/."
                  then
                     Set_String (Cfg.Target_Path, Cfg.Target_Len, CD);
                  else
                     Set_String (Cfg.Target_Path, Cfg.Target_Len, AP);
                  end if;
               end;
            end if;
         end;

         -- Default SVG output path: project-scoped (relative to resolved target)
         if Cfg.Emit_SVG and then Cfg.SVG_Path_Len = 0 then
            Set_String
              (Cfg.SVG_Path,
               Cfg.SVG_Path_Len,
               Cfg.Target_Path (1 .. Cfg.Target_Len) & "/docs/badges");
         end if;

         -- Default Markdown output path: project-scoped. A bare
         -- --emit-markdown / --emit-md (or --md-path without a value) writes
         -- VERIFICATION.md and TRACE.md into <target>/docs.
         if Cfg.Emit_Markdown and then Cfg.MD_Path_Len = 0 then
            Set_String
              (Cfg.MD_Path,
               Cfg.MD_Path_Len,
               Cfg.Target_Path (1 .. Cfg.Target_Len) & "/docs");
         end if;

         -- Default manifest derived from target
         if Cfg.Manifest_Len = 0 then
            declare
               TDir : constant String := Cfg.Target_Path (1 .. Cfg.Target_Len);
            begin
               if Ada.Directories.Exists (TDir & "/alire.toml") then
                  Set_String
                    (Cfg.Manifest_Path,
                     Cfg.Manifest_Len,
                     TDir & "/alire.toml");
               else
                  Set_String
                    (Cfg.Manifest_Path,
                     Cfg.Manifest_Len,
                     TDir & "/alire-dev.toml");
               end if;
            end;
         end if;

         -- Default SBOM output path: project-scoped, format-aware. Applies to
         -- both the explicit `adacovex sbom` subcommand and the automatic SBOM
         -- generation that runs at the end of every normal assessment (unless
         -- disabled with --no-sbom).
         if Cfg.SBOM_Out_Len = 0 then
            declare
               TDir : constant String := Cfg.Target_Path (1 .. Cfg.Target_Len);
            begin
               case Cfg.SBOM_Format is
                  when Types.SPDX_JSON =>
                     Set_String
                       (Cfg.SBOM_Out,
                        Cfg.SBOM_Out_Len,
                        TDir & "/sbom.spdx.json");

                  when Types.Markdown  =>
                     Set_String
                       (Cfg.SBOM_Out,
                        Cfg.SBOM_Out_Len,
                        TDir & "/docs/compliance/SBOM.md");

                  when others          =>
                     Set_String
                       (Cfg.SBOM_Out, Cfg.SBOM_Out_Len, TDir & "/sbom.json");
               end case;
            end;
         end if;

         return Cfg;
      end Parse_All;

   end Testing;

   --  Trim blanks, tabs, CR, and LF from both ends of S.
   function Trimmed (S : String) return String is
      F : Natural := S'First;
      L : Natural := S'Last;
   begin
      while F <= L
        and then (S (F) = ' '
                  or else S (F) = ASCII.HT
                  or else S (F) = ASCII.CR
                  or else S (F) = ASCII.LF)
      loop
         F := F + 1;
      end loop;
      while L >= F
        and then (S (L) = ' '
                  or else S (L) = ASCII.HT
                  or else S (L) = ASCII.CR
                  or else S (L) = ASCII.LF)
      loop
         L := L - 1;
      end loop;
      if F > L then
         return "";
      end if;
      return S (F .. L);
   end Trimmed;

   --  Strip a trailing `#` comment and one pair of surrounding quotes, then
   --  trim again. The file format has no '#' inside a value, so the first one
   --  always starts the comment.
   function Config_Value (S : String) return String is
      V : String (1 .. S'Length) := S;
      L : Natural := S'Length;
   begin
      for I in V'Range loop
         if V (I) = '#' then
            L := I - 1;
            exit;
         end if;
      end loop;
      declare
         T : constant String := Trimmed (V (1 .. L));
      begin
         if T'Length >= 2 and then T (T'First) = '"' and then T (T'Last) = '"'
         then
            return T (T'First + 1 .. T'Last - 1);
         end if;
         return T;
      end;
   end Config_Value;

   function Read_Settings (Path : String) return Config_Settings is
      use Ada.Text_IO;
      Result  : Config_Settings;
      F       : File_Type;
      Open_Ok : Boolean := False;
      Section : String (1 .. 32) := (others => ' ');
      Sec_Len : Natural := 0;

      --  Copy S into a bounded field, dropping an over-long value rather than
      --  failing the run.
      procedure Set_Field (Field : out String; Len : out Natural; S : String)
      is
      begin
         Len := 0;
         if S'Length <= Field'Length then
            Field (Field'First .. Field'First + S'Length - 1) := S;
            Len := S'Length;
         end if;
      end Set_Field;

      --  Read one integer value; a non-integer leaves the key unset.
      procedure Set_Int (Field : out Integer; S : String) is
      begin
         if S'Length = 0 then
            return;
         end if;
         begin
            Field := Integer'Value (S);
         exception
            when Constraint_Error =>
               null;
         end;
      end Set_Int;

      In_Prove      : Boolean;
      In_Complexity : Boolean;
      In_Cache      : Boolean;
      In_Init       : Boolean;
      In_Output     : Boolean;
      In_Scan       : Boolean;
   begin
      if not Ada.Directories.Exists (Path) then
         return Result;
      end if;
      begin
         Open (F, In_File, Path);
         Open_Ok := True;
      exception
         when others =>
            return Result;
      end;
      while not End_Of_File (F) loop
         declare
            Line : constant String := Trimmed (Get_Line (F));
         begin
            if Line'Length = 0 then
               null;
            elsif Line (Line'First) = '#' then
               null;
            elsif Line (Line'First) = '[' and then Line (Line'Last) = ']' then
               Section := (others => ' ');
               Sec_Len := Line'Length - 2;
               if Sec_Len > Section'Length then
                  Sec_Len := 0;
               end if;
               Section (1 .. Sec_Len) :=
                 Line (Line'First + 1 .. Line'Last - 1);
            else
               declare
                  Eq : Natural := 0;
               begin
                  for I in Line'Range loop
                     if Line (I) = '=' then
                        Eq := I;
                        exit;
                     end if;
                  end loop;
                  if Eq > Line'First then
                     declare
                        Key : constant String :=
                          Trimmed (Line (Line'First .. Eq - 1));
                        Val : constant String :=
                          Config_Value (Line (Eq + 1 .. Line'Last));
                     begin
                        In_Prove :=
                          Sec_Len = 5 and then Section (1 .. 5) = "prove";
                        In_Complexity :=
                          Sec_Len = 10
                          and then Section (1 .. 10) = "complexity";
                        In_Cache :=
                          Sec_Len = 5 and then Section (1 .. 5) = "cache";
                        In_Init :=
                          Sec_Len = 4 and then Section (1 .. 4) = "init";
                        In_Output :=
                          Sec_Len = 6 and then Section (1 .. 6) = "output";
                        In_Scan :=
                          Sec_Len = 4 and then Section (1 .. 4) = "scan";
                        if In_Prove and then Key = "coverage" then
                           Result.Coverage :=
                             Val = "true"
                             or else Val = "True"
                             or else Val = "TRUE";
                           Result.Coverage_Set := True;
                        elsif In_Prove and then Key = "jobs" then
                           Set_Int (Result.Jobs, Val);
                        elsif In_Prove and then Key = "level" then
                           Set_Int (Result.Level, Val);
                        elsif In_Prove and then Key = "timeout" then
                           Set_Int (Result.Timeout, Val);
                        elsif In_Prove and then Key = "steps" then
                           Set_Int (Result.Steps, Val);
                        elsif In_Prove and then Key = "memlimit" then
                           Set_Int (Result.Memlimit, Val);
                        elsif In_Prove and then Key = "gnatprove-version" then
                           Set_Field
                             (Result.Prover_Version,
                              Result.Prover_Version_Len,
                              Val);
                        elsif In_Complexity and then Key = "excludes" then
                           Set_Field
                             (Result.Excludes, Result.Excludes_Len, Val);
                        elsif In_Complexity and then Key = "skip-path" then
                           Set_Field
                             (Result.Skip_Paths, Result.Skip_Paths_Len, Val);
                        elsif In_Cache and then Key = "expiry-days" then
                           Set_Int (Result.Expiry_Days, Val);
                           --  A negative lifetime is meaningless; keep the
                           --  key unset so the default applies instead.
                           if Result.Expiry_Days < 0 then
                              Result.Expiry_Days := -1;
                           end if;
                        elsif In_Init and then Key = "scaffold" then
                           Result.Scaffold :=
                             Val = "true"
                             or else Val = "True"
                             or else Val = "TRUE";
                           Result.Scaffold_Set := True;
                        elsif In_Output and then Key = "progress" then
                           Result.Progress :=
                             Val = "true"
                             or else Val = "True"
                             or else Val = "TRUE";
                           Result.Progress_Set := True;
                        elsif In_Scan and then Key = "gitignore" then
                           Result.Gitignore :=
                             Val = "true"
                             or else Val = "True"
                             or else Val = "TRUE";
                           Result.Gitignore_Set := True;
                        elsif In_Scan and then Key = "skip-dir" then
                           Set_Field
                             (Result.Scan_Skip_Dirs,
                              Result.Scan_Skip_Dirs_Len,
                              Val);
                        end if;
                     end;
                  end if;
               end;
            end if;
         end;
      end loop;
      if Open_Ok and then Is_Open (F) then
         Close (F);
      end if;
      return Result;
   end Read_Settings;

   function Merge_Settings
     (Base, Override : Config_Settings) return Config_Settings
   is
      Result : Config_Settings := Base;
   begin
      if Override.Coverage_Set then
         Result.Coverage := Override.Coverage;
         Result.Coverage_Set := True;
      end if;
      if Override.Jobs >= 0 then
         Result.Jobs := Override.Jobs;
      end if;
      if Override.Level >= 0 then
         Result.Level := Override.Level;
      end if;
      if Override.Timeout >= 0 then
         Result.Timeout := Override.Timeout;
      end if;
      if Override.Steps >= 0 then
         Result.Steps := Override.Steps;
      end if;
      if Override.Memlimit >= 0 then
         Result.Memlimit := Override.Memlimit;
      end if;
      if Override.Prover_Version_Len > 0 then
         Result.Prover_Version_Len := Override.Prover_Version_Len;
         Result.Prover_Version (1 .. Override.Prover_Version_Len) :=
           Override.Prover_Version (1 .. Override.Prover_Version_Len);
      end if;
      if Override.Scan_Skip_Dirs_Len > 0 then
         Result.Scan_Skip_Dirs_Len := Override.Scan_Skip_Dirs_Len;
         Result.Scan_Skip_Dirs (1 .. Override.Scan_Skip_Dirs_Len) :=
           Override.Scan_Skip_Dirs (1 .. Override.Scan_Skip_Dirs_Len);
      end if;
      if Override.Excludes_Len > 0 then
         Result.Excludes_Len := Override.Excludes_Len;
         Result.Excludes (1 .. Override.Excludes_Len) :=
           Override.Excludes (1 .. Override.Excludes_Len);
      end if;
      if Override.Skip_Paths_Len > 0 then
         Result.Skip_Paths_Len := Override.Skip_Paths_Len;
         Result.Skip_Paths (1 .. Override.Skip_Paths_Len) :=
           Override.Skip_Paths (1 .. Override.Skip_Paths_Len);
      end if;
      if Override.Expiry_Days >= 0 then
         Result.Expiry_Days := Override.Expiry_Days;
      end if;
      if Override.Scaffold_Set then
         Result.Scaffold := Override.Scaffold;
         Result.Scaffold_Set := True;
      end if;
      if Override.Progress_Set then
         Result.Progress := Override.Progress;
         Result.Progress_Set := True;
      end if;
      if Override.Gitignore_Set then
         Result.Gitignore := Override.Gitignore;
         Result.Gitignore_Set := True;
      end if;
      return Result;
   end Merge_Settings;

   procedure Apply_Settings
     (Cfg : in out CLI_Config; Settings : Config_Settings) is
   begin
      if Settings.Coverage_Set and then not Cfg.Prove_Coverage_Explicit then
         Cfg.Prove_Show_Coverage := Settings.Coverage;
      end if;
      if Settings.Jobs >= 0 and then Cfg.Prove_Jobs < 0 then
         Cfg.Prove_Jobs := Settings.Jobs;
      end if;
      if Settings.Level >= 0 and then Cfg.Prove_Level < 0 then
         Cfg.Prove_Level := Settings.Level;
      end if;
      if Settings.Timeout >= 0 and then Cfg.Prove_Timeout < 0 then
         Cfg.Prove_Timeout := Settings.Timeout;
      end if;
      if Settings.Steps >= 0 and then Cfg.Prove_Steps < 0 then
         Cfg.Prove_Steps := Settings.Steps;
      end if;
      if Settings.Memlimit >= 0 and then Cfg.Prove_Memlimit < 0 then
         Cfg.Prove_Memlimit := Settings.Memlimit;
      end if;
      if Settings.Prover_Version_Len > 0 and then Cfg.GNATprove_Version_Len = 0
      then
         Cfg.GNATprove_Version (1 .. Settings.Prover_Version_Len) :=
           Settings.Prover_Version (1 .. Settings.Prover_Version_Len);
         Cfg.GNATprove_Version_Len := Settings.Prover_Version_Len;
      end if;
      if Settings.Scan_Skip_Dirs_Len > 0 and then Cfg.Skip_Dir_Ct = 0 then
         Cfg.Skip_Dirs (1 .. Settings.Scan_Skip_Dirs_Len) :=
           Settings.Scan_Skip_Dirs (1 .. Settings.Scan_Skip_Dirs_Len);
         Cfg.Skip_Dir_Ct := Settings.Scan_Skip_Dirs_Len;
      end if;
      if Settings.Excludes_Len > 0 and then Cfg.Excludes_Len = 0 then
         Cfg.Complexity_Excludes (1 .. Settings.Excludes_Len) :=
           Settings.Excludes (1 .. Settings.Excludes_Len);
         Cfg.Excludes_Len := Settings.Excludes_Len;
      end if;
      if Settings.Skip_Paths_Len > 0 and then Cfg.Skip_Paths_Len = 0 then
         Cfg.Complexity_Skip_Paths (1 .. Settings.Skip_Paths_Len) :=
           Settings.Skip_Paths (1 .. Settings.Skip_Paths_Len);
         Cfg.Skip_Paths_Len := Settings.Skip_Paths_Len;
      end if;
      if Settings.Expiry_Days >= 0 and then not Cfg.Cache_Expiry_Set then
         Cfg.Cache_Expiry_Days := Settings.Expiry_Days;
      end if;
      if Settings.Progress_Set and then not Cfg.No_Progress_Set then
         Cfg.No_Progress := not Settings.Progress;
      end if;
      if Settings.Gitignore_Set and then not Cfg.Gitignore_Set then
         Cfg.Gitignore := Settings.Gitignore;
      end if;
   end Apply_Settings;

   function Write_Sample_Project_File
     (Target_Dir : String; Force : Boolean) return Scaffold_Status
   is
      use Ada.Text_IO;
      Path : constant String := Target_Dir & "/" & Config_File_Name;
      F    : File_Type;
   begin
      if Ada.Directories.Exists (Path) and then not Force then
         return Scaffold_Exists;
      end if;
      begin
         Create (F, Out_File, Path);
      exception
         when others =>
            return Scaffold_Failed;
      end;
      begin
         Put_Line (F, "# adacovex project configuration.");
         Put_Line (F, "#");
         Put_Line
           (F,
            "# Generated by `adacovex init`. Every key overrides a built-in");
         Put_Line
           (F,
            "# default. An explicit command-line flag overrides this file,");
         Put_Line
           (F,
            "# and this file overrides the global one at"
            & " <config>/adacovex.toml.");
         Put_Line (F, "# Delete the file to return to the built-in defaults.");
         Put_Line (F, "#");
         Put_Line
           (F,
            "# Reference: https://adacovex.readthedocs.io/en/latest/"
            & "usage/configuration.html");
         Put_Line (F, "");
         Put_Line (F, "[prove]");
         Put_Line
           (F,
            "# Print the proof-coverage summary line after a successful run.");
         Put_Line (F, "coverage = true");
         Put_Line (F, "");
         Put_Line
           (F,
            "# gnatprove parallelism. 0 = all cores, N = pin N processes,"
            & " omit = auto.");
         Put_Line (F, "# jobs = 4");
         Put_Line (F, "");
         Put_Line
           (F,
            "# Proof effort 0-4. Omit to use the prove subcommand's"
            & " default (4).");
         Put_Line (F, "# level = 2");
         Put_Line (F, "");
         Put_Line (F, "# Per-check prover timeout in seconds.");
         Put_Line (F, "# timeout = 60");
         Put_Line (F, "");
         Put_Line
           (F,
            "# Maximum proof steps. Omit to use the prove subcommand's"
            & " reproducible 10000-step budget.");
         Put_Line (F, "# steps = 10000");
         Put_Line (F, "");
         Put_Line (F, "# Prover memory limit in MB.");
         Put_Line (F, "# memlimit = 4096");
         Put_Line (F, "");
         Put_Line
           (F,
            "# How the prover version is chosen: auto, latest-major,"
            & " latest-minor, latest-patch, or a pinned version.");
         Put_Line (F, "# gnatprove-version = auto");
         Put_Line (F, "");
         Put_Line (F, "[complexity]");
         Put_Line
           (F, "# File extensions the complexity/LOC gate skips (no dots).");
         Put_Line (F, "# excludes = ""md,rst""");
         Put_Line (F, "");
         Put_Line (F, "# Path fragments the complexity/LOC gate skips.");
         Put_Line (F, "# skip-path = ""docs/api-docs""");
         Put_Line (F, "");
         Put_Line (F, "[cache]");
         Put_Line (F, "# Cache entry lifetime in days. 0 = never expire.");
         Put_Line (F, "# expiry-days = 7");
         Put_Line (F, "");
         Put_Line (F, "[output]");
         Put_Line
           (F,
            "# Redraw a one-line progress bar in place on a terminal."
            & " false prints one line per phase.");
         Put_Line (F, "# progress = true");
         Put_Line (F, "");
         Put_Line (F, "[scan]");
         Put_Line
           (F,
            "# Honour the target's root .gitignore in the source walk."
            & " false scans every directory.");
         Put_Line (F, "# gitignore = true");
         Put_Line (F, "");
         Put_Line
           (F,
            "# Comma-separated directory names the source walk skips, in"
            & " addition to the built-in defaults.");
         Put_Line (F, "# skip-dir = demo,deps,examples");
         Close (F);
      exception
         when others =>
            if Is_Open (F) then
               Close (F);
            end if;
            return Scaffold_Failed;
      end;
      return Scaffold_Created;
   end Write_Sample_Project_File;

   function Parse_CLI return CLI_Config is
      Args : Testing.Arg_Vectors.Vector;
   begin
      for I in 1 .. Ada.Command_Line.Argument_Count loop
         Testing.Arg_Vectors.Append (Args, Ada.Command_Line.Argument (I));
      end loop;
      return Testing.Parse_All (Args);
   end Parse_CLI;

   --  The identity line every help surface opens with, so the full usage and
   --  contextual help state the same tool and version.
   Help_Banner : constant String :=
     "adacovex v"
     & Adacovex.Version
     & " -- Ada/SPARK coverage, proof, and multi-standard compliance tool";

   --  The base usage frame. It is a summary by design: one phrase per flag,
   --  grouped by the job a user is doing, and a closing pointer to the
   --  contextual topics and the man page that carry the detail. The full
   --  reference lives in `adacovex help <topic>` and in the man page, so a
   --  user never has to read a 260-line wall to find a flag (R1).
   procedure Print_Usage is
      --  Print a group heading and the blank line above it, so the groups
      --  stay readable without a blank line being written by hand.
      --  @param Name  Heading text, ending with a colon.
      procedure Head (Name : String) is
      begin
         Ada.Text_IO.Put_Line (Name);
      end Head;

   begin
      Ada.Text_IO.Put_Line (Help_Banner);
      Ada.Text_IO.Put_Line ("");
      Ada.Text_IO.Put_Line
        ("Usage: adacovex [options]                    assess the target project");
      Ada.Text_IO.Put_Line
        ("       adacovex prove [--target=PATH]        adacovex status [--target=PATH]");
      Ada.Text_IO.Put_Line
        ("       adacovex complexity [--target=PATH]   adacovex spark-coverage");
      Ada.Text_IO.Put_Line
        ("       adacovex sbom [--format=FMT]          adacovex man [--check]");
      Ada.Text_IO.Put_Line
        ("       adacovex tldr [--check]               adacovex init [--target=PATH]");
      Ada.Text_IO.Put_Line
        ("       adacovex completion [SHELL]           adacovex help [TOPIC]");
      Ada.Text_IO.Put_Line ("");
      Ada.Text_IO.Put_Line ("Options:");
      Ada.Text_IO.Put_Line ("");
      Head ("Assess:");
      Ada.Text_IO.Put_Line
        ("  --target=PATH, -t PATH  project to assess (default: current directory)");
      Ada.Text_IO.Put_Line ("  --manifest=PATH         manifest override");
      Ada.Text_IO.Put_Line
        ("  --standard=NAME         do178c | iso26262 | iec62304 | all (default: do178c)");
      Ada.Text_IO.Put_Line
        ("  --dal, --asil, --class  compliance tier (default: C)");
      Head ("Report:");
      Ada.Text_IO.Put_Line
        ("  --emit-svg[=PATH]       SVG badges (alias --svg-path)");
      Ada.Text_IO.Put_Line
        ("  --emit-markdown[=PATH]  VERIFICATION.md + TRACE.md (alias --emit-md;)");
      Ada.Text_IO.Put_Line
        ("  --no-md, --no-svg, --no-progress   suppress reports / the progress bar");
      Ada.Text_IO.Put_Line
        ("  --emit-metrics=FILE     JSON metrics + dependency graph");
      Ada.Text_IO.Put_Line
        ("  --serve, -s             HTTP dashboard on :8080 (--port, --theme, --serve-workers)");
      Ada.Text_IO.Put_Line
        ("  --timezone=ZONE         display timezone (alias --tz)");
      Head ("Prove:");
      Ada.Text_IO.Put_Line
        ("  --jobs=N, -j N          gnatprove parallelism (default: detected cores)");
      Ada.Text_IO.Put_Line
        ("  --level=N, -l N         proof effort 0-4 (default: 4)");
      Ada.Text_IO.Put_Line
        ("  --timeout=N, --steps=N, --memlimit=N   prover budget");
      Ada.Text_IO.Put_Line
        ("  --counterexamples=on|off   breaking input on a failed check (default: on)");
      Ada.Text_IO.Put_Line
        ("  --args=FLAGS            extra raw gnatprove flags");
      Ada.Text_IO.Put_Line
        ("  --gnatprove-version=RULE   prover choice: auto, latest-major, latest-minor, latest-patch, or a version");
      Ada.Text_IO.Put_Line
        ("  --quiet, --suppress-warnings[=SETS]   hide notices (--verbose shows all)");
      Head ("Cache and scope:");
      Ada.Text_IO.Put_Line
        ("  --cache, -c / --no-cache   result cache (default: on)");
      Ada.Text_IO.Put_Line
        ("  --cache-dir, --cache-max, --cache-expiry   cache policy");
      Ada.Text_IO.Put_Line
        ("  --cache-clear           remove every cache entry, then exit");
      Ada.Text_IO.Put_Line
        ("  --relaxed / --strict    docstring strictness (strict is the default)");
      Ada.Text_IO.Put_Line
        ("  --skip-dir=NAME         skip a directory name (repeatable)");
      Ada.Text_IO.Put_Line
        ("  --no-gitignore          scan directories the root .gitignore lists");
      Head ("CI gates:");
      Ada.Text_IO.Put_Line
        ("  --require-spark=LVL, --require-docstrings=PCT, --require-tests=N,");
      Ada.Text_IO.Put_Line
        ("  --require-proof=PCT, --fail-on=DIM[=VAL]   fail loudly on a threshold");
      Head ("Differential and SBOM:");
      Ada.Text_IO.Put_Line
        ("  --compare-base=REF, -b REF   compare against a base revision (alias --diff)");
      Ada.Text_IO.Put_Line
        ("  --coverage-delta=REF, -d REF   docstring coverage gate");
      Ada.Text_IO.Put_Line
        ("  --sbom-format=FMT, --no-sbom   SBOM written with every assessment");
      Head ("More detail:");
      Ada.Text_IO.Put_Line
        ("  adacovex help TOPIC      every flag of one topic; TOPIC --help and -h agree");
      Ada.Text_IO.Put_Line
        ("  adacovex man             the full offline reference");
      Ada.Text_IO.Put_Line ("");
      Ada.Text_IO.Put_Line
        ("Zero-dependency Ada/SPARK formal verification and compliance toolkit for coverage");
      Ada.Text_IO.Put_Line
        ("analysis, proof verification, test-result parsing, multi-standard safety-compliance");
      Ada.Text_IO.Put_Line
        ("assessment (DO-178C / ISO 26262 / IEC 62304), and interactive dashboards.");
   end Print_Usage;

   --  Topics whose usage names a subcommand, as one pipe-delimited string so
   --  the check is a substring test rather than a second branch chain.
   Subcommand_Topics : constant String :=
     "|sbom|prove|status|man|tldr|init|complexity|spark-coverage|completion"
     & "|help|";

   --  Topics that describe the served dashboard.
   Serve_Topics : constant String :=
     "|serve|theme|port|watch|no-watch|serve-workers|workers|";

   --  The usage line a topic's frame names: its own subcommand when it has
   --  one, the serve form for the dashboard topics, and the generic option
   --  form for a plain flag.
   --  @param T  Normalized topic name.
   --  @return The usage line printed under the `Usage:` fence.
   function Topic_Usage (T : String) return String is
   begin
      if Ada.Strings.Fixed.Index (Serve_Topics, "|" & T & "|") > 0 then
         return "adacovex [--serve] [serve options]";
      elsif Ada.Strings.Fixed.Index (Subcommand_Topics, "|" & T & "|") > 0 then
         return "adacovex " & T & " [options]";
      end if;
      return "adacovex [options]";
   end Topic_Usage;

   --  Open a contextual help frame the way --help opens: the version line, a
   --  `Usage:` fence, and the `Options:` heading.
   --  @param Usage  Line printed under the `Usage:` fence.
   procedure Print_Help_Opening (Usage : String) is
   begin
      Ada.Text_IO.Put_Line (Help_Banner);
      Ada.Text_IO.Put_Line ("");
      Ada.Text_IO.Put_Line ("Usage:");
      Ada.Text_IO.Put_Line ("  " & Usage);
      Ada.Text_IO.Put_Line ("");
      Ada.Text_IO.Put_Line ("Options:");
   end Print_Help_Opening;

   --  Close a contextual help frame with the same pointer --help gives.
   procedure Print_Help_Footer is
   begin
      Ada.Text_IO.Put_Line ("");
      Ada.Text_IO.Put_Line
        ("Run 'adacovex man' for the full reference, or 'adacovex --help' for the summary.");
   end Print_Help_Footer;

   --  Close a topic with the sections every Unix help page carries: one
   --  example, the exit codes that are not the default 0/1 pair, and a See
   --  also pointer. An empty Exit_Codes omits that block, because 0 means
   --  success and 1 means failure everywhere else.
   --  @param Example  One indented command line that uses the topic.
   --  @param See_Also  The related topics and the page that explains them.
   --  @param Exit_Codes  Extra exit-code lines, or "" for the default pair.
   procedure Print_Topic_Tail
     (Example : String; See_Also : String; Exit_Codes : String := "")
   is
      --  Print a block of lines separated by line feeds.
      --  @param Text  The block to print.
      procedure Print_Lines (Text : String) is
         Start : Natural := Text'First;
      begin
         while Start <= Text'Last loop
            declare
               Fin : Natural := Start;
            begin
               while Fin < Text'Last and then Text (Fin) /= ASCII.LF loop
                  Fin := Fin + 1;
               end loop;
               if Text (Fin) = ASCII.LF then
                  Ada.Text_IO.Put_Line (Text (Start .. Fin - 1));
               else
                  Ada.Text_IO.Put_Line (Text (Start .. Fin));
               end if;
               exit when Fin = Text'Last;
               Start := Fin + 1;
            end;
         end loop;
      end Print_Lines;
   begin
      Ada.Text_IO.Put_Line ("");
      Ada.Text_IO.Put_Line ("Examples:");
      Print_Lines (Example);
      if Exit_Codes'Length > 0 then
         Ada.Text_IO.Put_Line ("");
         Ada.Text_IO.Put_Line ("Exit codes:");
         Print_Lines (Exit_Codes);
      end if;
      Ada.Text_IO.Put_Line ("");
      Ada.Text_IO.Put_Line ("See also: " & See_Also);
   end Print_Topic_Tail;

   --  Lowercase a string, stripping a leading "--"/"-" and any "=value"
   --  suffix so "--standard=all", "--Serve", "-r", and "standard" all
   --  match a canonical topic. A single shorthand letter resolves to its
   --  canonical flag name, so `help -r` prints the require-proof section.
   --  The Pre keeps the topic non-empty (so its bounds are valid index
   --  values) and far enough from Natural'Last that the First + 2 /
   --  First + 1 arithmetic below cannot overflow; it is written as a
   --  subtraction so the Pre itself cannot overflow while being checked.
   --  The only caller passes a bounded help-topic buffer slice.
   function Normalize_Topic (Topic : String) return String
   with
     SPARK_Mode => On,
     Pre        => Topic'Length >= 1 and Topic'Last < Natural'Last - 2
   is
      First : Natural := Topic'First;
      Last  : Natural := Topic'Last;
      Buf   : String (1 .. Topic'Length) := (others => ' ');
      Len   : Natural := 0;
   begin
      if Last - First + 1 >= 2
        and then Topic (First) = '-'
        and then Topic (First + 1) = '-'
      then
         First := First + 2;
      elsif Last - First + 1 >= 1 and then Topic (First) = '-' then
         First := First + 1;
      end if;
      for I in First .. Last loop
         pragma Loop_Invariant (Len = I - First);
         exit when Topic (I) = '=';
         Len := Len + 1;
         Buf (Len) := Topic (I);
      end loop;
      for I in 1 .. Len loop
         if Buf (I) in 'A' .. 'Z' then
            Buf (I) := Character'Val (Character'Pos (Buf (I)) + 32);
         end if;
      end loop;
      if Len = 1 then
         case Buf (1) is
            when 't'    =>
               return "target";

            when 'm'    =>
               return "manifest";

            when 's'    =>
               return "serve";

            when 'p'    =>
               return "port";

            when 'c'    =>
               return "cache";

            when 'b'    =>
               return "compare-base";

            when 'd'    =>
               return "coverage-delta";

            when 'l'    =>
               return "level";

            when 'r'    =>
               return "require-proof";

            when 'j'    =>
               return "jobs";

            when others =>
               null;
         end case;
      end if;
      return Buf (1 .. Len);
   end Normalize_Topic;

   procedure Print_Topic_Help (Topic : String) is
      T      : constant String := Normalize_Topic (Topic);
      Usage  : constant String := Topic_Usage (T);
      Framed : Boolean := False;

      --  Print one named help section. The first section of a topic opens the
      --  shared frame, so every topic reads like --help: version line, usage
      --  fence, options heading, body, and footer.
      --  @param Title  Section heading.
      --  @param Body_Text  Section lines, separated by line feeds.
      procedure Print_Section (Title : String; Body_Text : String) is
         Start : Natural := Body_Text'First;
      begin
         if not Framed then
            Print_Help_Opening (Usage);
            Framed := True;
         end if;
         Ada.Text_IO.Put_Line ("");
         Ada.Text_IO.Put_Line (Title);
         while Start <= Body_Text'Last loop
            declare
               Fin : Natural := Start;
            begin
               while Fin < Body_Text'Last and then Body_Text (Fin) /= ASCII.LF
               loop
                  Fin := Fin + 1;
               end loop;
               if Body_Text (Fin) = ASCII.LF then
                  Ada.Text_IO.Put_Line (Body_Text (Start .. Fin - 1));
               else
                  Ada.Text_IO.Put_Line (Body_Text (Start .. Fin));
               end if;
               exit when Fin = Body_Text'Last;
               Start := Fin + 1;
            end;
         end loop;
      end Print_Section;
   begin
      if T = "" then
         Print_Usage;
      elsif T = "help" then
         Print_Section
           ("help [TOPIC]",
            "Show the usage summary, or contextual help for a single"
            & ASCII.LF
            & "flag or subcommand when TOPIC names one."
            & ASCII.LF
            & ASCII.LF
            & "  adacovex help serve       contextual help for --serve"
            & ASCII.LF
            & "  adacovex help --standard  contextual help for --standard"
            & ASCII.LF
            & "  adacovex --serve help     topic after the flag also works"
            & ASCII.LF
            & "  adacovex help             usage summary"
            & ASCII.LF
            & ASCII.LF
            & "TOPIC is case-insensitive; a leading -- is optional, and a"
            & ASCII.LF
            & "=value suffix is ignored (help --standard=all == help standard).");
         Print_Topic_Tail
           ("  adacovex help prove",
            "adacovex --help, adacovex help completion;"
            & " docs/usage/cli-reference.md");
      elsif T = "serve" then
         Print_Section
           ("--serve",
            "Start the built-in HTTP/1.1 web dashboard on --port (default"
            & ASCII.LF
            & "8080) after the assessment.  Endpoints:"
            & ASCII.LF
            & ASCII.LF
            & "  GET /                HTML dashboard (coverage, proof, tests,"
            & ASCII.LF
            & "                       compliance cards)"
            & ASCII.LF
            & "  GET /api/metrics     JSON object with key metrics"
            & ASCII.LF
            & "  GET /badge/*.svg     SVG badges (spark, tests, do178c,"
            & ASCII.LF
            & "                       iso26262, iec62304)"
            & ASCII.LF
            & "  GET /docs            bundled offline manual (Sphinx HTML,"
            & ASCII.LF
            & "                       built into the binary, no external assets)"
            & ASCII.LF
            & ASCII.LF
            & "Standard-aware: like the sbom subcommand it defaults to all"
            & ASCII.LF
            & "standards when no --standard / --asil / --class is given; an"
            & ASCII.LF
            & "explicit standard flag narrows the dashboard to that single"
            & ASCII.LF
            & "standard.  The dashboard supports light / dark / system themes"
            & ASCII.LF
            & "via the header dropdown (--theme sets the initial choice; the"
            & ASCII.LF
            & "browser's own choice persists in localStorage)."
            & ASCII.LF
            & ASCII.LF
            & "Related: --theme, --port.");
         Print_Topic_Tail
           ("  adacovex --serve --port=9000 --theme=dark",
            "--port, --theme, --no-watch; docs/usage/dashboard.md");
      elsif T = "theme" then
         Print_Section
           ("--theme=NAME",
            "Dashboard color theme for --serve:"
            & ASCII.LF
            & ASCII.LF
            & "  system   follow the browser's prefers-color-scheme (default)"
            & ASCII.LF
            & "  light    force the light theme"
            & ASCII.LF
            & "  dark     force the dark theme"
            & ASCII.LF
            & ASCII.LF
            & "The header dropdown switches live between the three; the"
            & ASCII.LF
            & "browser's selection is persisted in localStorage and wins over"
            & ASCII.LF
            & "--theme on later visits.  Only relevant with --serve.");
         Print_Topic_Tail
           ("  adacovex --serve --theme=light",
            "--serve, --port; docs/usage/dashboard-api.md");
      elsif T = "port" then
         Print_Section
           ("--port=N",
            "HTTP server port for --serve (default 8080).  Must be a valid"
            & ASCII.LF
            & "positive integer.  Only relevant with --serve.");
         Print_Topic_Tail
           ("  adacovex --serve --port=8081",
            "--serve, --serve-workers; docs/usage/dashboard.md");
      elsif T = "serve-workers" or else T = "workers" then
         Print_Section
           ("--serve-workers=N / --workers=N",
            "HTTP server task-pool worker count for --serve.  Default: 2..8"
            & ASCII.LF
            & "scaled to the host's logical CPU count."
            & ASCII.LF
            & "Raise it to handle more concurrent dashboard requests; lower"
            & ASCII.LF
            & "it to use less memory.  Must be a positive integer.  Only"
            & ASCII.LF
            & "relevant with --serve (rejected otherwise)."
            & ASCII.LF
            & ASCII.LF
            & "Related: --serve, --port.");
         Print_Topic_Tail
           ("  adacovex --serve --serve-workers=4",
            "--serve, --port; docs/usage/dashboard.md");
      elsif T = "tz" or else T = "timezone" then
         Print_Section
           ("--tz=ZONE / --timezone=ZONE",
            "Display timezone for status reports.  Accepts an IANA zone name"
            & ASCII.LF
            & "(Asia/Singapore) or a fixed UTC/GMT offset (UTC+8, GMT+8,"
            & ASCII.LF
            & "UTC+08, GMT+08, UTC+08:30).  Without the flag adacovex uses"
            & ASCII.LF
            & "the operating system's timezone (the TZ variable and"
            & ASCII.LF
            & "/etc/localtime).  Named zones resolve to their standard-time"
            & ASCII.LF
            & "offset (no DST), and the value is matched case-insensitively."
            & ASCII.LF
            & ASCII.LF
            & "  adacovex status --tz=Asia/Singapore"
            & ASCII.LF
            & "  adacovex status --timezone=UTC+8");
         Print_Topic_Tail
           ("  adacovex status --tz=Asia/Singapore",
            "adacovex help status, --timezone; docs/usage/platforms.md");
      elsif T = "excludes" or else T = "complexity" or else T = "skip-path"
      then
         Print_Section
           ("complexity --excludes / --skip-path",
            "Cyclomatic-complexity + LOC gating.  The complexity subcommand"
            & ASCII.LF
            & "scans every supported source file (Ada, C-family, Python,"
            & ASCII.LF
            & "Rust, Markdown, and more).  --excludes=EXT,EXT skips file"
            & ASCII.LF
            & "extensions (e.g. --excludes=md,rst); --skip-path=PATH skips"
            & ASCII.LF
            & "any file whose full path contains PATH and is repeatable."
            & ASCII.LF
            & "Both only work with the complexity subcommand."
            & ASCII.LF
            & ASCII.LF
            & "A file can also opt out of the gate with a marker in its"
            & ASCII.LF
            & "leading comment block: no-covex-complexity-scan (or"
            & ASCII.LF
            & "no-covex-analysis for every gate)."
            & ASCII.LF
            & ASCII.LF
            & "  adacovex complexity --target=. --excludes=md,rst"
            & ASCII.LF
            & "  adacovex complexity --target=. --skip-path=docs/api-docs");
         Print_Topic_Tail
           ("  adacovex complexity --target=. --excludes=md,rst",
            "adacovex help --target, adacovex help --relaxed;"
            & " docs/usage/cli-reference-flags.md");
      elsif T = "spark-coverage"
        or else T = "group"
        or else T = "metric"
        or else T = "spark-format"
        or else T = "min-coverage"
        or else T = "require-coverage"
        or else T = "gate-metric"
      then
         Print_Section
           ("spark-coverage",
            "SPARK proof-coverage report: statement, subprogram, and VC"
            & ASCII.LF
            & "coverage, grouped by file, folder, or package, with the off"
            & ASCII.LF
            & "breakdown (irreducible / I/O-bound / work queue).  It reads"
            & ASCII.LF
            & "obj/gnatprove/gnatprove.out and gnatprove.sarif; it never"
            & ASCII.LF
            & "runs the prover."
            & ASCII.LF
            & "  --group=file|folder|package   row grouping (default file)"
            & ASCII.LF
            & "  --metric=statements|subprograms|vcs   summary metric"
            & ASCII.LF
            & "  --spark-format=text|json      report shape"
            & ASCII.LF
            & "  --min-coverage=PCT            hide rows below PCT"
            & ASCII.LF
            & "  --require-coverage=PCT        CI gate: exit 1 below PCT"
            & ASCII.LF
            & "  --gate-metric=METRIC          metric the gate applies to"
            & ASCII.LF
            & ASCII.LF
            & "  adacovex spark-coverage --target=. --group=package"
            & ASCII.LF
            & "  adacovex spark-coverage --require-coverage=60 "
            & "--gate-metric=subprograms");
         Print_Topic_Tail
           ("  adacovex spark-coverage --target=. --group=package",
            "adacovex help --require-coverage;"
            & " docs/usage/cli-reference-flags.md",
            "  1  --require-coverage is below its threshold");
      elsif T = "standard"
        or else T = "dal"
        or else T = "asil"
        or else T = "class"
      then
         Print_Section
           ("--standard / --dal / --asil / --class",
            "Select the compliance standard and integrity level.  Standard"
            & ASCII.LF
            & "selection stays on --standard (the -l shorthand is the"
            & ASCII.LF
            & "GNATprove proof level, not a compliance tier).  The"
            & ASCII.LF
            & "evidence checks are identical across standards; only the"
            & ASCII.LF
            & "level labels change:"
            & ASCII.LF
            & ASCII.LF
            & "  --standard=do178c    DO-178C DAL A-E (default)"
            & ASCII.LF
            & "  --standard=iso26262  ISO 26262 ASIL D/QM"
            & ASCII.LF
            & "  --standard=iec62304  IEC 62304 Class C/A"
            & ASCII.LF
            & "  --standard=all       all standards at the shared tier"
            & ASCII.LF
            & "  --standard=DAL-B     combined standard + tier token"
            & ASCII.LF
            & "  --standard=asil-b    same as --asil=B"
            & ASCII.LF
            & "  --standard=class-c   same as --class=C"
            & ASCII.LF
            & "  --dal=LEVEL          shared rigor tier A-E"
            & ASCII.LF
            & "  --asil=LEVEL         ISO 26262 level (sets standard + tier)"
            & ASCII.LF
            & "  --class=LEVEL        IEC 62304 class (sets standard + tier)"
            & ASCII.LF
            & ASCII.LF
            & "Run `adacovex status` for toolkit state; see docs/standards.md"
            & ASCII.LF
            & "for the full tier mapping.");
         Print_Topic_Tail
           ("  adacovex --target=. --standard=all",
            "--dal, --asil, --class; docs/usage/standards.md");
      elsif T = "target" or else T = "manifest" then
         Print_Section
           ("--target / --manifest",
            "--target=PATH (shorthand -t) sets the project root to scan and"
            & ASCII.LF
            & "assess (default current directory); relative paths are resolved"
            & ASCII.LF
            & "to absolute.  --manifest=PATH (shorthand -m) overrides the"
            & ASCII.LF
            & "auto-detected Alire manifest (alire-dev.toml, then alire.toml).");
         Print_Topic_Tail
           ("  adacovex --target=../my-project --dal=C",
            "--manifest, --standard; docs/usage/target-projects.md");
      elsif T = "compare-base"
        or else T = "coverage-delta"
        or else T = "diff"
        or else T = "base"
        or else T = "delta"
      then
         Print_Section
           ("--compare-base / --coverage-delta",
            "Shorthands: --compare-base has the aliases --diff and --base"
            & ASCII.LF
            & "(and -b); --coverage-delta has the alias --delta (and -d)."
            & ASCII.LF
            & ASCII.LF
            & "Differential modes: snapshot a base revision in a temporary"
            & ASCII.LF
            & "directory and compare it against the current working tree"
            & ASCII.LF
            & "without touching the repo.  --compare-base reports the full"
            & ASCII.LF
            & "VC/DAL delta; --coverage-delta gates on docstring coverage"
            & ASCII.LF
            & "only.  Works on git, mercurial, subversion, fossil, and jj.");
         Print_Topic_Tail
           ("  adacovex --target=. --compare-base=v1.2.0",
            "--coverage-delta; docs/usage/vcs.md");
      elsif T = "sbom"
        or else T = "format"
        or else T = "out"
        or else T = "no-sbom"
        or else T = "sbom-format"
      then
         Print_Section
           ("adacovex sbom",
            "Generate a proof-aware software bill of materials (CycloneDX"
            & ASCII.LF
            & "1.5, SPDX 2.3, or Markdown).  Standard-aware: defaults to all"
            & ASCII.LF
            & "standards unless narrowed by --standard / --asil / --class."
            & ASCII.LF
            & ASCII.LF
            & "  adacovex sbom --format=cyclonedx-json --dal=C"
            & ASCII.LF
            & "  adacovex sbom --format=spdx-json --asil=B --out=sbom.spdx.json"
            & ASCII.LF
            & ASCII.LF
            & "--format (alias --sbom-format) and --out select the format"
            & ASCII.LF
            & "and destination.  --no-sbom skips SBOM generation in the main"
            & ASCII.LF
            & "pipeline entirely.");
         Print_Topic_Tail
           ("  adacovex sbom --format=spdx-json --out=sbom.spdx.json",
            "--format, --out, --no-sbom; docs/usage/sbom.md");
      elsif T = "prove"
        or else T = "jobs"
        or else T = "level"
        or else T = "timeout"
        or else T = "steps"
        or else T = "memlimit"
        or else T = "gnatprove-version"
        or else T = "force"
        or else T = "no-loop-unrolling"
        or else T = "no-inlining"
        or else T = "suppress-warnings"
        or else T = "quiet"
        or else T = "args"
        or else T = "diagnostics"
        or else T = "counterexamples"
      then
         Print_Section
           ("adacovex prove",
            "Resolve gnatprove (manifest pin, PATH, cached toolkit, or"
            & ASCII.LF
            & "download), run it on the target, then assess the result."
            & ASCII.LF
            & ASCII.LF
            & "  --jobs=N, -j N"
            & ASCII.LF
            & "      GNATprove parallelism (default: auto-detect CPU count;"
            & ASCII.LF
            & "      0 = all cores)."
            & ASCII.LF
            & ASCII.LF
            & "  --level=N, -l N"
            & ASCII.LF
            & "      GNATprove proof effort 0-4 (default: 4, the deepest"
            & ASCII.LF
            & "      effort).  Without --level gnatprove runs one prover with"
            & ASCII.LF
            & "      no per-check timeout, which is what the default avoids."
            & ASCII.LF
            & ASCII.LF
            & "  --timeout=N"
            & ASCII.LF
            & "      Per-check prover timeout in seconds."
            & ASCII.LF
            & ASCII.LF
            & "  --steps=N"
            & ASCII.LF
            & "      Max proof steps (reproducible)."
            & ASCII.LF
            & ASCII.LF
            & "  --memlimit=N"
            & ASCII.LF
            & "      Prover memory limit in MB."
            & ASCII.LF
            & ASCII.LF
            & "  --gnatprove-version=RULE"
            & ASCII.LF
            & "      How the prover version is chosen (default: auto)."
            & ASCII.LF
            & "      auto defers to the target manifest, then PATH, the"
            & ASCII.LF
            & "      cache, and the download.  latest-major, latest-minor,"
            & ASCII.LF
            & "      and latest-patch resolve through the Alire index from"
            & ASCII.LF
            & "      the manifest version, or 15.1.0 when it declares"
            & ASCII.LF
            & "      none.  Any other value is a pinned version."
            & ASCII.LF
            & ASCII.LF
            & "  --force"
            & ASCII.LF
            & "      Bypass the result cache and re-run every check."
            & ASCII.LF
            & ASCII.LF
            & "  --no-loop-unrolling"
            & ASCII.LF
            & "      Disable automatic loop unrolling (always on: the"
            & ASCII.LF
            & "      prove subcommand never unrolls loops)."
            & ASCII.LF
            & ASCII.LF
            & "  --no-inlining"
            & ASCII.LF
            & "      Disable contextual analysis inlining."
            & ASCII.LF
            & ASCII.LF
            & "  --counterexamples=on|off"
            & ASCII.LF
            & "      Ask the prover for a breaking input on every failed"
            & ASCII.LF
            & "      check (default: on).  off skips the search; the switch"
            & ASCII.LF
            & "      is part of the proof result-cache identity, and the"
            & ASCII.LF
            & "      input shows in the --diagnostics block."
            & ASCII.LF
            & ASCII.LF
            & "  --args=FLAGS"
            & ASCII.LF
            & "      Pass extra raw GNATprove flags verbatim (space-split)."
            & ASCII.LF
            & ASCII.LF
            & "  --quiet / --suppress-warnings[=SETS]"
            & ASCII.LF
            & "      Hide benign GNATprove info notices from stdout; quiet"
            & ASCII.LF
            & "      is the default for local runs and --verbose shows"
            & ASCII.LF
            & "      everything.  SETS names the tags to hide; the"
            & ASCII.LF
            & "      reserved name all hides every tagged notice."
            & ASCII.LF
            & ASCII.LF
            & "  --coverage / --no-coverage"
            & ASCII.LF
            & "      Show or hide the proof-coverage summary line"
            & ASCII.LF
            & "      (default: show)."
            & ASCII.LF
            & ASCII.LF
            & "  --diagnostics=text|json|md|jsonl"
            & ASCII.LF
            & "      Shape of the finding detail after the replay (default:"
            & ASCII.LF
            & "      text).  json prints one object, md a table, and jsonl"
            & ASCII.LF
            & "      one object per finding line; all carry the same fields."
            & ASCII.LF
            & ASCII.LF
            & "A source file can opt out of the proof with a"
            & ASCII.LF
            & "no-covex-spark-proof (or no-covex-analysis) marker in its"
            & ASCII.LF
            & "leading comment block; `adacovex prove` then excludes it"
            & ASCII.LF
            & "from the gnatprove run via -u and its checks no longer count"
            & ASCII.LF
            & "against the proof metrics.");
         Print_Topic_Tail
           ("  adacovex prove --level=2 --jobs=4",
            "adacovex help --diagnostics, adacovex help --counterexamples;"
            & " docs/usage/cli-reference-flags.md",
            "  1  a check is unproved, or the proof run failed");
      elsif T = "status" then
         Print_Section
           ("adacovex status",
            "Report toolkit + platform state without running an assessment"
            & ASCII.LF
            & "or downloading anything: alire/gnatprove detectability, CPU"
            & ASCII.LF
            & "count, CI status, and which VCS tools are on PATH."
            & ASCII.LF
            & ASCII.LF
            & "--export[=PATH]  write the report as machine-readable JSON to"
            & ASCII.LF
            & "                 PATH (or stdout when no path is given)."
            & ASCII.LF
            & "--metrics        print the report as a compact key=value"
            & ASCII.LF
            & "                 metrics summary (one per line) for scripts.");
         Print_Topic_Tail
           ("  adacovex status --metrics",
            "--export; docs/usage/platforms.md");
      elsif T = "tldr" then
         Print_Section
           ("adacovex tldr",
            "Install the bundled tldr page (docs/tldr/adacovex.md) into the"
            & ASCII.LF
            & "local tldr client, so `tldr adacovex` works offline.  The"
            & ASCII.LF
            & "installer detects the client: tealdeer gets its custom pages"
            & ASCII.LF
            & "directory, and a base client gets its cache pages tree (the"
            & ASCII.LF
            & "common page plus the platform page)."
            & ASCII.LF
            & ASCII.LF
            & "--check exits 0 when the installed page matches the bundled"
            & ASCII.LF
            & "page, 1 when it is missing or stale.  --force always rewrites"
            & ASCII.LF
            & "the page.  With no supported client the page is printed to"
            & ASCII.LF
            & "stdout instead, so the command is never useless.");
         Print_Topic_Tail
           ("  adacovex tldr --check",
            "adacovex help man; docs/tldr/adacovex.md",
            "  0  the installed page matches the bundled one"
            & ASCII.LF
            & "  1  the page is missing or stale");
      elsif T = "init" then
         Print_Section
           ("adacovex init",
            "Write the sample project configuration (adacovex.toml) into"
            & ASCII.LF
            & "the target directory.  The file states the default of every"
            & ASCII.LF
            & "supported key and links to the configuration guide."
            & ASCII.LF
            & ASCII.LF
            & "An existing file is left untouched and the command exits 1,"
            & ASCII.LF
            & "so a project's own settings are never lost by accident."
            & ASCII.LF
            & "--force overwrites it.  `[init] scaffold = false` in the"
            & ASCII.LF
            & "global configuration disables the scaffold for every project.");
         Print_Topic_Tail
           ("  adacovex init --target=../my-project",
            "--target, --force; docs/usage/configuration.md",
            "  1  adacovex.toml exists and --force is not given");
      elsif T = "watch" or else T = "no-watch" or else T = "serve-workers" then
         Print_Section
           ("--watch / --no-watch",
            "Refresh the served dashboard's document metrics when the"
            & ASCII.LF
            & "target's sources change.  Watch is on by default for"
            & ASCII.LF
            & "--serve; --no-watch turns it off.  Each refresh rescans the"
            & ASCII.LF
            & "target (with the result cache) and reloads the page when the"
            & ASCII.LF
            & "documented or total count changes.  Proof, test, and"
            & ASCII.LF
            & "compliance results keep the values of the run that started"
            & ASCII.LF
            & "the server.  The prove subcommand never watches.");
         Print_Topic_Tail
           ("  adacovex --serve --no-watch",
            "--serve, --theme; docs/usage/dashboard.md");
      elsif T = "man" or else T = "check" or else T = "dir" or else T = "force"
      then
         Print_Section
           ("adacovex man",
            "Install the man page into the local man database and refresh"
            & ASCII.LF
            & "it with mandb (man-db) or makewhatis (mandoc).  The default"
            & ASCII.LF
            & "root is the first home-owned $MANPATH entry, otherwise the"
            & ASCII.LF
            & "platform data home plus /man; --dir=PATH overrides.  --check"
            & ASCII.LF
            & "exits 0 when the installed page matches this binary's"
            & ASCII.LF
            & "version, 1 otherwise."
            & ASCII.LF
            & ASCII.LF
            & "--force always (re)writes the installed page even when it"
            & ASCII.LF
            & "already matches this binary -- use it to repair a hand-edited"
            & ASCII.LF
            & "or corrupt installed page.");
         Print_Topic_Tail
           ("  adacovex man --check",
            "adacovex help tldr; docs/usage/platforms.md",
            "  0  the installed page matches this binary"
            & ASCII.LF
            & "  1  the page is missing, or a newer version is available");
      elsif T = "emit-svg" or else T = "no-svg" or else T = "svg-path" then
         Print_Section
           ("--emit-svg / --no-svg",
            "Write SVG badges (spark, tests, do178c, iso26262, iec62304) into"
            & ASCII.LF
            & "a directory.  The value is optional: bare --emit-svg (or the"
            & ASCII.LF
            & "--svg-path=PATH alias) uses the default <target>/docs/badges."
            & ASCII.LF
            & "--no-svg suppresses badge output and wins over the emit form.");
         Print_Topic_Tail
           ("  adacovex --target=. --emit-svg=docs/badges",
            "--no-svg, --emit-markdown; docs/usage/cli-reference-emit.md");
      elsif T = "emit-markdown"
        or else T = "emit-md"
        or else T = "md-path"
        or else T = "no-md"
      then
         Print_Section
           ("--emit-markdown[=PATH] / --no-md",
            "Write the Markdown verification report (VERIFICATION.md) and"
            & ASCII.LF
            & "traceability report (TRACE.md) into the given directory."
            & ASCII.LF
            & "Aliases: --emit-md[=PATH] and --md-path=PATH.  The value is"
            & ASCII.LF
            & "optional: bare forms use the default <target>/docs."
            & ASCII.LF
            & "--no-md suppresses the reports and wins over the emit forms.");
         Print_Topic_Tail
           ("  adacovex --target=. --emit-markdown=docs",
            "--no-md, --emit-svg; docs/usage/cli-reference-emit.md");
      elsif T = "emit-metrics" then
         Print_Section
           ("--emit-metrics=FILE",
            "Write a JSON export of the assessment metrics and the resolved"
            & ASCII.LF
            & "dependency graph to FILE (spark level and VCs, test totals,"
            & ASCII.LF
            & "docstring coverage, DAL status, per-standard levels, and the"
            & ASCII.LF
            & "dependency tree) -- the same data the served dashboard's"
            & ASCII.LF
            & "/api/metrics + /api/deps expose.");
         Print_Topic_Tail
           ("  adacovex --target=. --emit-metrics=metrics.json",
            "--serve, --emit-markdown; docs/usage/cli-reference-emit.md");
      elsif T = "completion" then
         Print_Section
           ("completion [bash|fish|zsh|pwsh]",
            "Print a shell auto-completion script for adacovex (and the"
            & ASCII.LF
            & "covex alias) to stdout.  Pipe it into your shell's completion"
            & ASCII.LF
            & "setup, e.g.  adacovex completion bash >> ~/.bashrc.  The script"
            & ASCII.LF
            & "completes the live flag set (the same list the 'did you mean'"
            & ASCII.LF
            & "suggestion walks) plus the subcommands.");
         Print_Topic_Tail
           ("  adacovex completion bash > ~/.bashrc",
            "adacovex --help; docs/usage/cli-reference.md");
      elsif T = "skip-dir" or else T = "relaxed" or else T = "strict" then
         Print_Section
           ("--skip-dir / --relaxed",
            "--relaxed disables strict mode (docstrings then only count in"
            & ASCII.LF
            & "source dirs, and patch overlays are inactive).  --skip-dir=NAME"
            & ASCII.LF
            & "adds a directory to the skip list in relaxed mode.");
         Print_Topic_Tail
           ("  adacovex --target=. --relaxed --skip-dir=vendor",
            "--strict, --target; docs/usage/target-projects.md");
      elsif T = "verbose" then
         Print_Section
           ("--verbose",
            "Print extra progress detail while scanning, proving, parsing,"
            & ASCII.LF
            & "and rendering.");
         Print_Topic_Tail
           ("  adacovex --target=. --verbose",
            "adacovex help status; docs/usage/cli-reference-options.md");
      elsif T = "version" then
         Print_Section
           ("--version",
            "Print the bundled version and exit.  The version source depends"
            & ASCII.LF
            & "on the installation method: ADACOVEX_VERSION (release builds),"
            & ASCII.LF
            & "then alire-dev.toml (source checkouts), then alire.toml.");
         Print_Topic_Tail
           ("  adacovex --version",
            "adacovex help status; docs/usage/installation.md");
      elsif T = "cache"
        or else T = "no-cache"
        or else T = "cache-dir"
        or else T = "cache-max"
        or else T = "cache-expiry"
        or else T = "cache-clear"
      then
         Print_Section
           ("--cache / --no-cache / --cache-dir / --cache-max /"
            & ASCII.LF
            & "--cache-expiry / --cache-clear",
            "Result caching: unchanged inputs are served from an on-disk"
            & ASCII.LF
            & "content-addressed cache (default on).  --cache-dir relocates"
            & ASCII.LF
            & "it; --cache-max caps entries before oldest-first eviction."
            & ASCII.LF
            & "--cache-expiry=DAYS sets the entry lifetime (default 7; 0 ="
            & ASCII.LF
            & "never).  --cache-clear removes every entry and exits.");
         Print_Topic_Tail
           ("  adacovex --cache-dir=.cache --cache-expiry=30",
            "--no-cache, --cache-clear; docs/usage/configuration.md");
      elsif T = "require-spark"
        or else T = "require-docstrings"
        or else T = "require-tests"
        or else T = "require-proof"
        or else T = "spark"
        or else T = "docstrs"
        or else T = "tests"
      then
         Print_Section
           ("--require-* CI gates",
            "Fail loudly (exit 1) when a pinned minimum is not met:"
            & ASCII.LF
            & "--require-spark=LVL (alias --spark), --require-docstrings=PCT"
            & ASCII.LF
            & "(alias --docstrs), --require-tests=N (alias --tests),"
            & ASCII.LF
            & "--require-proof=PCT (shorthand -r).  Default off.");
         Print_Topic_Tail
           ("  adacovex --target=. --require-spark=Gold --require-tests=2489",
            "--fail-on; docs/usage/cli-reference-options.md",
            "  1  a pinned minimum is not met");
      else
         --  An unknown topic names itself, suggests the nearest known topic
         --  or flag, and lists the valid topics before the full usage, so
         --  the reader does not have to scroll past the option list to find
         --  out what went wrong.
         Ada.Text_IO.Put_Line ("adacovex: unknown help topic '" & Topic & "'");
         declare
            S : constant Flag_Suggestion := Suggest_Flags (Topic);
         begin
            if S.Len > 0 then
               Ada.Text_IO.Put_Line ("  " & S.Text (1 .. S.Len));
            end if;
         end;
         Ada.Text_IO.Put_Line ("  Valid topics: " & Known_Topics);
         Ada.Text_IO.Put_Line ("");
         Print_Usage;
      end if;
      if Framed then
         Print_Help_Footer;
      end if;
   end Print_Topic_Help;

end Adacovex.Config;
