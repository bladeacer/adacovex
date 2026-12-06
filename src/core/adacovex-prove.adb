with Ada.Directories;
with Ada.Characters.Handling;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Ada.Text_IO;
with Ada.Environment_Variables;
with Ada.Streams;
with Ada.Streams.Stream_IO;
with GNAT.Expect;
with GNAT.OS_Lib;
with Adacovex;
with Adacovex.Progress;
with Adacovex.Ansi;
with Adacovex.CPUs;
with Adacovex.Install;
with Adacovex.Paths;
with Adacovex.Timezones;
with Adacovex.Cache;
with Adacovex.Parsers.GNATprove;
with Adacovex.VCS;
with Adacovex.Prove_Patch;
with Adacovex.Prove_Units;
with Adacovex.Prover_Version;
with Adacovex.Opt_Outs;
with Adacovex.Spark_Coverage;

package body Adacovex.Prove is

   use GNAT.OS_Lib;
   use Ada.Strings.Fixed;
   use type Adacovex.Prover_Version.Strategy;

   --  The toolkit cache lives in the platform data directory
   --  (Adacovex.Paths.Data_Root: XDG_DATA_HOME on Linux, ~/Library/
   --  Application Support on macOS, %LOCALAPPDATA% on Windows, or
   --  $ADACOVEX_STATE_HOME/data when that override is set), under toolkit/.
   Bin_Subdir : constant String := "/bin/gnatprove";

   function Toolkit_Cache return String is
   begin
      return Adacovex.Paths.Data_Root & "/toolkit";
   end Toolkit_Cache;

   --  The global configuration file: <config>/adacovex.toml. The
   --  configuration directory is the platform one (Adacovex.Paths.Config_Root:
   --  XDG_CONFIG_HOME on Linux, ~/Library/Application Support on macOS,
   --  %APPDATA% on Windows, or $ADACOVEX_STATE_HOME when that override is set).
   --  @return The path of the global configuration file.
   function Config_File return String is
   begin
      return Adacovex.Paths.Config_Root & "/adacovex.toml";
   end Config_File;

   --  Print the proof-coverage summary line for a completed run: the
   --  statement, subprogram, and VC coverage the spark-coverage report
   --  measures. A missing or unreadable artefact set prints nothing and
   --  never fails the run it follows. The line is a summary, not a gate: the
   --  `--require-*` flags and `--fail-on` decide pass or fail.
   --  @param Target_Dir  Target whose obj/gnatprove artefacts are read.
   procedure Report_Coverage_Line
     (Totals : Adacovex.Types.Implementation.Spark_Coverage_Totals)
   is
      Line : String (1 .. 512) := (others => ' ');
      L    : Natural := 0;

      procedure Add (S : String) is
      begin
         if L + S'Length <= Line'Last then
            Line (L + 1 .. L + S'Length) := S;
            L := L + S'Length;
         end if;
      end Add;

      --  A percentage with its numerator and denominator. A zero denominator
      --  reports n/a, never a division by zero and never 100 percent.
      function Pct (Proved : Natural; Total : Natural) return String is
      begin
         if Total = 0 then
            return "n/a";
         end if;
         return
           Trim
             (Long_Long_Integer'Image
                ((Long_Long_Integer (Proved) * 100)
                 / Long_Long_Integer (Total)),
              Ada.Strings.Left)
           & "% ("
           & Trim (Natural'Image (Proved), Ada.Strings.Left)
           & "/"
           & Trim (Natural'Image (Total), Ada.Strings.Left)
           & ")";
      end Pct;

      procedure Add_Metric
        (Label : String; M : Adacovex.Types.Spark_Metric_Kind)
      is
         Proved : Natural := 0;
         Total  : Natural := 0;
      begin
         Adacovex.Spark_Coverage.Metric_Values (Totals, M, Proved, Total);
         Add (" " & Label & " " & Pct (Proved, Total));
      end Add_Metric;
   begin
      if Totals.Stmts_Total = 0
        and then Totals.Subs_Total = 0
        and then Totals.Checks_Total = 0
      then
         return;
      end if;
      Add ("  coverage: ");
      Add_Metric ("statements", Adacovex.Types.Metric_Statements);
      Add_Metric ("subprograms", Adacovex.Types.Metric_Subprograms);
      Add_Metric ("VCs", Adacovex.Types.Metric_Checks);
      Ada.Text_IO.Put_Line (Line (1 .. L));
   end Report_Coverage_Line;

   procedure Report_Coverage (Target_Dir : String) is
      Units   : Adacovex.Types.Implementation.Spark_Coverage_Vectors.Vector;
      Groups  : Adacovex.Types.Implementation.Spark_Group_Vectors.Vector;
      Totals  : Adacovex.Types.Implementation.Spark_Coverage_Totals;
      Skipped : Natural := 0;
      P_OK    : Boolean := False;
   begin
      Adacovex.Spark_Coverage.Analyze
        (Target_Dir,
         "",
         Adacovex.Types.Group_File,
         Units,
         Groups,
         Totals,
         Skipped,
         P_OK);
      if not P_OK then
         return;
      end if;
      Report_Coverage_Line (Totals);
   end Report_Coverage;

   --  Normalise a trailing separator off a directory path. Both '/' and '\'
   --  are accepted, so a Windows path passed with its native separator keeps
   --  its last component.
   function Strip_Trailing_Slash (S : String) return String is
   begin
      if S'Length > 1 and then Adacovex.Paths.Is_Separator (S (S'Last)) then
         return S (S'First .. S'Last - 1);
      else
         return S;
      end if;
   end Strip_Trailing_Slash;

   --  The gnatprove binary under a toolkit directory: the host executable
   --  suffix is tried first ("gnatprove.exe" on Windows, from
   --  Adacovex.Paths.Executable_Suffix), then the bare name. Ada.Directories
   --  never guesses an extension, so a bare-name test silently misses an
   --  already deployed Windows toolkit and the runner re-downloads a
   --  prover it already has (the `alr -n get` re-deploy then fails, because
   --  the crate is present).
   --  @param Dir  Toolkit or deployed-crate directory (its bin/ is probed).
   --  @return The path of the gnatprove binary under Dir/bin.
   function Gnatprove_Binary (Dir : String) return String is
      With_Suffix : constant String :=
        Adacovex.Paths.Executable_Name (Dir & Bin_Subdir);
   begin
      if Ada.Directories.Exists (With_Suffix) then
         return With_Suffix;
      end if;
      return Dir & Bin_Subdir;
   end Gnatprove_Binary;

   procedure Copy_To (Dst : out String; Dst_Len : out Natural; Src : String) is
   begin
      Dst_Len := Src'Length;
      for I in Src'Range loop
         Dst (I - Src'First + 1) := Src (I);
      end loop;
   end Copy_To;

   --  Detect the number of logical CPUs on the host. Delegates to the
   --  cross-platform Adacovex.CPUs implementation (Linux /proc/cpuinfo,
   --  macOS/FreeBSD sysctl, Windows env, fallback 1).
   function Detect_Core_Count return Natural is
   begin
      return Adacovex.CPUs.Detect_Core_Count;
   end Detect_Core_Count;

   function Is_Proof_Input (Name : String) return Boolean is
   begin
      return
        Name /= "adacovex-docs_template.ads"
        and then Name /= "adacovex-dashboard_template.ads";
   end Is_Proof_Input;

   --  Combined SHA-256 of everything that determines a gnatprove run: the
   --  root .gpr path, the resolved option string, and the content hash of
   --  every prove-relevant Ada source file under the target (skipping the
   --  always-excluded directories and the generated bundle specs, see
   --  Is_Proof_Input). Two runs with identical inputs produce the same
   --  digest, so an unchanged project reuses a prior proof via the result
   --  cache.
   function Compute_Prove_Input_Hash
     (Target_Dir : String; GPR : String; Options : String) return String
   is
      use Ada.Directories;

      --  Always-excluded directories for the proof-input walk. The walk
      --  hashes every .ads/.adb under the target on every prove run (cold
      --  or warm), so its skip set must cover every directory that cannot
      --  hold project proof units: VCS metadata, build/proof outputs,
      --  installer and doc trees, vendored dependency stores, and Python
      --  virtual environments (a .venv mirrors the requirements*.txt
      --  declared packages in thousands of installed files that are never
      --  part of the proof surface).
      function Skip (Name : String) return Boolean is
      begin
         return
           Name = ".git"
           or else Name = ".jj"
           or else Name = ".hg"
           or else Name = ".svn"
           or else Name = ".fslckout"
           or else Name = "_FOSSIL_"
           or else Name = "obj"
           or else Name = "bin"
           or else Name = "tests"
           or else Name = "config"
           or else Name = ".adacovex"
           or else Name = "alire"
           or else Name = "gnatprove"
           or else Name = "__pycache__"
           or else Name = "node_modules"
           or else Name = ".venv"
           or else Name = ".headroom"
           or else Name = ".lccst"
           or else Name = "_build"
           or else Name = "dist"
           or else Name = "index"
           or else Name = "resources"
           or else Name = "docs";
      end Skip;

      function Walk (Dir : String) return String is
         S    : Search_Type;
         E    : Directory_Entry_Type;
         Hash : String (1 .. 64) := (others => ' ');
         Comb : String (1 .. 64) := (others => ' ');
      begin
         Comb := Adacovex.Cache.Hash_String (Dir & Options);
         if Exists (Dir) and then Kind (Dir) = Directory then
            Start_Search (S, Dir, "");
            while More_Entries (S) loop
               Get_Next_Entry (S, E);
               declare
                  N : constant String := Full_Name (E);
                  --  Kind (E) reuses the dirent data readdir already
                  --  fetched; Kind (N) would stat the path again.
                  K : constant File_Kind := Kind (E);
               begin
                  if K = Directory then
                     if Simple_Name (E) /= "."
                       and then Simple_Name (E) /= ".."
                       and then not Skip (Simple_Name (E))
                     then
                        declare
                           Sub : constant String := Walk (N);
                        begin
                           Comb := Adacovex.Cache.Hash_String (Comb & Sub);
                        end;
                     end if;
                  elsif K = Ordinary_File then
                     declare
                        Ext  : constant String := Simple_Name (E);
                        Last : Natural := Ext'Last;
                     begin
                        while Last >= Ext'First and then Ext (Last) /= '.' loop
                           Last := Last - 1;
                        end loop;
                        if Last >= Ext'First then
                           declare
                              E2 : constant String :=
                                Ext (Last + 1 .. Ext'Last);
                           begin
                              if (E2 = "ads" or else E2 = "adb")
                                and then Is_Proof_Input (Ext)
                              then
                                 Hash := Adacovex.Cache.Hash_File (N);
                                 Comb :=
                                   Adacovex.Cache.Hash_String (Comb & Hash);
                              end if;
                           end;
                        end if;
                     end;
                  end if;
               end;
            end loop;
            End_Search (S);
         end if;
         return Comb;
      end Walk;

   begin
      declare
         P : constant String := Adacovex.Prove_Patch.Patches_Hash (Target_Dir);
      begin
         if P'Length > 0 then
            --  Proof patches change what gnatprove sees (the patched spec
            --  copies), so a patch edit must invalidate the cached proof.
            return
              Walk (Target_Dir)
              & Adacovex.Cache.Hash_String (GPR & Options & P);
         end if;
      end;
      return Walk (Target_Dir) & Adacovex.Cache.Hash_String (GPR & Options);
   end Compute_Prove_Input_Hash;

   --  Build the gnatprove option string (without the -P project pair).
   --  Always forwards -j <jobs>; the resolved job count is passed in by the
   --  caller (Opts.Jobs when >= 0, else a detected core count). The other
   --  switches are appended only when configured, so a default invocation
   --  still parallelizes while remaining minimal.
   function Build_Option_String
     (Opts : Prove_Options; Jobs : Natural) return String
   is
      S : String (1 .. 4096);
      P : Natural := 0;

      procedure App (T : String) is
      begin
         if P >= S'Last then
            return;
         end if;
         if P > 0 then
            P := P + 1;
            if P > S'Last then
               return;
            end if;
            S (P) := ' ';
         end if;
         for I in T'Range loop
            exit when P >= S'Last;
            P := P + 1;
            S (P) := T (I);
         end loop;
      end App;
   begin
      App ("-j" & Integer'Image (Jobs));
      --  Always send a level. gnatprove with no --level runs cvc5 alone
      --  with no per-check timeout, which is weaker than every predefined
      --  level, so a gate that omitted it proved less than its output
      --  claimed. The string is the proof result-cache identity, so an
      --  explicit level and the default now share a key only when they
      --  name the same effort.
      if Opts.Level >= 0 then
         App ("--level" & Integer'Image (Opts.Level));
      else
         App ("--level" & Integer'Image (Default_Proof_Level));
      end if;
      if Opts.Timeout >= 0 then
         App ("--timeout" & Integer'Image (Opts.Timeout));
      end if;
      if Opts.Steps >= 0 then
         App ("--steps" & Integer'Image (Opts.Steps));
      else
         --  Default proof budget, well above gnatprove's own step limit, so
         --  solver-timeout false negatives are not reported as unproved.
         --  An explicit --steps=... always overrides this default. Raised
         --  from 5000 to 10000 in 1.10.0 when the multi-standard type layer
         --  grew the proof surface; 5000 sat on the solver's non-determinism
         --  boundary and intermittently left a trivial string contract
         --  unproved.
         App ("--steps 10000");
      end if;
      if Opts.Memlimit >= 0 then
         App ("--memlimit" & Integer'Image (Opts.Memlimit));
      end if;
      if Opts.Force then
         App ("-f");
      end if;
      --  Ask for a counterexample on every failed check unless the user
      --  turned it off. A proved check never prints one, so this costs
      --  nothing on a clean run, and a failed check states the input that
      --  breaks it instead of only the kind. The switch is part of the
      --  option string, so it is part of the proof result-cache identity too.
      if Opts.Counterexamples then
         App ("--counterexamples=on");
      else
         App ("--counterexamples=off");
      end if;
      --  Loop unrolling is always disabled: GNATprove emits the purely
      --  informational "cannot unroll loop (too many loop iterations)"
      --  notice for loops it would like to unroll but cannot, which is
      --  noise in every proof run (e.g. Ada_CRDT's Find_Actor / LEB128
      --  loops and generic instantiations). Disabling unrolling removes
      --  the notice entirely and is proof-neutral for the dogfood targets
      --  (720/720 adacovex and 589/589 Ada_CRDT VCs, 0 unproved).
      App ("--no-loop-unrolling");
      if Opts.No_Inlining then
         App ("--no-inlining");
      end if;
      --  Raw --args passthrough: any extra GNATprove switches the user
      --  supplied are appended verbatim at the end of the option list.
      declare
         EA : constant String :=
           Ada.Strings.Unbounded.To_String (Opts.Extra_Args);
      begin
         if EA'Length > 0 then
            App (EA);
         end if;
      end;
      return S (1 .. P);
   end Build_Option_String;

   --  Split a space-separated option string into individual Argument_List
   --  entries (option values never contain spaces). Appends to Args at N.
   procedure Append_Option_Tokens
     (Args   : in out GNAT.OS_Lib.Argument_List;
      N      : in out Natural;
      Tokens : String)
   is
      Start : Natural := Tokens'First;
   begin
      while Start <= Tokens'Last loop
         while Start <= Tokens'Last and then Tokens (Start) = ' ' loop
            Start := Start + 1;
         end loop;
         exit when Start > Tokens'Last;
         declare
            Stop : Natural := Start;
         begin
            while Stop < Tokens'Last and then Tokens (Stop + 1) /= ' ' loop
               Stop := Stop + 1;
            end loop;
            N := N + 1;
            Args (N) := new String'(Tokens (Start .. Stop));
            Start := Stop + 1;
         end;
      end loop;
   end Append_Option_Tokens;

   --  True when a directory name is generated or dependency content that a
   --  unit-file walk must never descend into (the proof tree copies live
   --  under obj/, and .adacovex/ holds patches and toolkit state, never
   --  project units).
   function Proof_Skip_Dir (N : String) return Boolean is
   begin
      return
        N = ".git"
        or else N = ".hg"
        or else N = ".svn"
        or else N = ".jj"
        or else N = "_darcs"
        or else N = ".alire"
        or else N = ".venv"
        or else N = ".adacovex"
        or else N = "obj"
        or else N = "bin"
        or else N = "dist"
        or else N = "build"
        or else N = "_build"
        or else N = "node_modules"
        or else N = "alire"
        or else N = "index"
        or else N = "media";
   end Proof_Skip_Dir;

   --  Extract the literal Source_Dirs attribute of a GNAT project file into
   --  Dirs as a comma-separated list of directories (relative to the
   --  project). GNATprove analyses only the current project's own units,
   --  which live under those directories, so the -u include list for the
   --  per-file proof opt-outs must be drawn from them: gnatprove rejects a
   --  -u file that is not a unit of the project. When the attribute is
   --  absent the GNAT default (the project directory) applies. Returns
   --  False when the attribute exists but is not a plain list of string
   --  literals (variables or concatenation) -- the caller then proves the
   --  whole project and warns instead of guessing membership.
   function GPR_Source_Dirs
     (GPR_Path : String; Dirs : out String; Dirs_Len : out Natural)
      return Boolean
   is
      use Ada.Text_IO;
      F           : File_Type;
      Content     : String (1 .. 131_072);
      CLen        : Natural := 0;
      Parsed      : Boolean := True;
      Found_Attr  : Boolean := False;
      Open_Paren  : Natural := 0;
      Close_Paren : Natural := 0;
      I           : Natural;
   begin
      Dirs_Len := 0;
      begin
         Open (F, In_File, GPR_Path);
         while not End_Of_File (F) and then CLen < Content'Last loop
            declare
               Buf : String (1 .. 4096);
               BL  : Natural;
            begin
               Get_Line (F, Buf, BL);
               if CLen + BL <= Content'Last then
                  for J in 1 .. BL loop
                     CLen := CLen + 1;
                     Content (CLen) := Buf (J);
                  end loop;
               end if;
            end;
         end loop;
         Close (F);
      exception
         when others =>
            if Is_Open (F) then
               Close (F);
            end if;
            return False;
      end;

      --  Locate `for Source_Dirs use (` (case-insensitive, attributes are
      --  case-insensitive in GNAT project files) and its closing paren.
      I := 1;
      while I <= CLen - 19 loop
         declare
            Up : String (1 .. 20) := (others => ' ');
         begin
            for J in 1 .. 20 loop
               Up (J) :=
                 Ada.Characters.Handling.To_Lower (Content (I + J - 1));
            end loop;
            if Up = "for source_dirs use " then
               Found_Attr := True;
               exit;
            end if;
         end;
         I := I + 1;
      end loop;
      if not Found_Attr then
         --  GNAT default source directory: the project directory itself.
         if Dirs'Length >= 1 then
            Dirs (1) := '.';
            Dirs_Len := 1;
         end if;
         return True;
      end if;
      I := I + 20;
      while I <= CLen and then Content (I) /= '(' loop
         I := I + 1;
      end loop;
      if I > CLen then
         return False;
      end if;
      Open_Paren := I;
      Close_Paren := Open_Paren;
      while Close_Paren <= CLen and then Content (Close_Paren) /= ')' loop
         Close_Paren := Close_Paren + 1;
      end loop;
      if Close_Paren > CLen then
         return False;
      end if;

      --  Walk the parenthesised body: collect quoted string literals as
      --  source directories; anything outside quotes other than commas,
      --  blanks, and the parens makes the attribute non-literal.
      I := Open_Paren + 1;
      while I < Close_Paren loop
         if Content (I) = '"' then
            declare
               J   : Natural := I + 1;
               Tok : String (1 .. 4096);
               TL  : Natural := 0;
            begin
               while J < Close_Paren and then Content (J) /= '"' loop
                  if TL < Tok'Last then
                     TL := TL + 1;
                     Tok (TL) := Content (J);
                  end if;
                  J := J + 1;
               end loop;
               if J >= Close_Paren then
                  return False;
               end if;
               if TL > 0 then
                  if Dirs_Len > 0 and then Dirs_Len < Dirs'Length then
                     Dirs_Len := Dirs_Len + 1;
                     Dirs (Dirs_Len) := ',';
                  end if;
                  for K in 1 .. TL loop
                     exit when Dirs_Len >= Dirs'Length;
                     Dirs_Len := Dirs_Len + 1;
                     Dirs (Dirs_Len) := Tok (K);
                  end loop;
               end if;
               I := J + 1;
            end;
         elsif Content (I) = ' '
           or else Content (I) = ASCII.HT
           or else Content (I) = ','
         then
            I := I + 1;
         elsif Content (I) = '&' or else Content (I) = '<' then
            Parsed := False;
            exit;
         else
            I := I + 1;
         end if;
      end loop;
      return Parsed and then Dirs_Len > 0;
   end GPR_Source_Dirs;

   --  Append `-u` plus every .ads/.adb unit file of the project (absolute
   --  paths) to the gnatprove argument list, except unit files whose
   --  leading comment block carries the no-covex-spark-proof (or
   --  no-covex-analysis) marker. The marker belongs on the unit's .ads
   --  spec: gnatprove selects a whole unit from its spec, so a body of an
   --  opted-out spec is dropped from the list too even when the body
   --  itself carries no marker. Project membership comes from the literal
   --  Source_Dirs attribute of the root project file at GPR_Path. When the
   --  attribute is non-literal, nothing is appended, Parsed is False and
   --  Applied is False (the caller then proves the whole project and
   --  warns). Opted_Out is the number of marker-carrying unit files
   --  found; Included is the number of -u paths appended.
   procedure Append_Unit_List
     (GPR_Path  : String;
      Args      : in out GNAT.OS_Lib.Argument_List;
      N         : in out Natural;
      Parsed    : out Boolean;
      Applied   : out Boolean;
      Opted_Out : out Natural;
      Included  : out Natural)
   is
      use Ada.Directories;
      use Ada.Characters.Handling;
      Dirs     : String (1 .. Types.Max_Path);
      Dirs_Len : Natural := 0;
      Root     : Natural := GPR_Path'First;
      Opted    : Natural := 0;
      Keep     : Natural := 0;
   begin
      Applied := False;
      Parsed := False;
      Opted_Out := 0;
      Included := 0;
      for I in reverse GPR_Path'Range loop
         if GPR_Path (I) = '/' then
            Root := I;
            exit;
         end if;
      end loop;
      if Root < GPR_Path'First then
         return;
      end if;
      if not GPR_Source_Dirs (GPR_Path, Dirs, Dirs_Len) then
         return;
      end if;
      Parsed := True;

      --  Walk a source directory tree, counting opt-out markers (Mode
      --  Count) or appending the non-opted-out unit paths to Args (Mode
      --  Append).
      declare
         type Walk_Mode is (Count, Append);

         function Lower_Ext (Nm : String) return String is
            Dot : Integer := 0;
         begin
            for I in reverse Nm'Range loop
               if Nm (I) = '.' then
                  Dot := I;
                  exit;
               end if;
            end loop;
            if Dot <= Nm'First then
               return "";
            end if;
            declare
               Buf : String (1 .. 4);
               Len : Natural := 0;
            begin
               for I in Dot + 1 .. Nm'Last loop
                  exit when Len = 4;
                  Len := Len + 1;
                  Buf (Len) := To_Lower (Nm (I));
               end loop;
               return Buf (1 .. Len);
            end;
         end Lower_Ext;

         procedure Walk (Dir : String; Mode : Walk_Mode) is
            Search : Search_Type;
            Ent    : Directory_Entry_Type;
         begin
            Start_Search (Search, Dir, "");
            while More_Entries (Search) loop
               Get_Next_Entry (Search, Ent);
               declare
                  Nm : constant String := Simple_Name (Ent);
               begin
                  if Nm = "." or else Nm = ".." then
                     null;
                  elsif Kind (Ent) = Directory then
                     if (Nm'Length = 0 or else Nm (Nm'First) /= '.')
                       and then not Proof_Skip_Dir (Nm)
                     then
                        Walk (Full_Name (Ent), Mode);
                     end if;
                  elsif Kind (Ent) = Ordinary_File then
                     declare
                        Ext : constant String := Lower_Ext (Nm);
                     begin
                        if Ext = "ads" or else Ext = "adb" then
                           declare
                              Full : constant String := Full_Name (Ent);
                           begin
                              if Adacovex.Opt_Outs.File_Opts_Out
                                   (Full, Adacovex.Opt_Outs.SPARK_Proof)
                              then
                                 if Mode = Count then
                                    Opted := Opted + 1;
                                 end if;
                              elsif Mode = Append then
                                 declare
                                    Skip_Unit : Boolean := False;
                                 begin
                                    if Ext = "adb" then
                                       --  A body whose spec opts out is
                                       --  part of the excluded unit; never
                                       --  list it alone under -u.
                                       declare
                                          Spec_Path :
                                            String (1 .. Types.Max_Path);
                                          SPL       : Natural := 0;
                                       begin
                                          for I in Full'Range loop
                                             if SPL < Spec_Path'Last then
                                                SPL := SPL + 1;
                                                Spec_Path (SPL) := Full (I);
                                             end if;
                                          end loop;
                                          if SPL >= 4 then
                                             Spec_Path (SPL - 3 .. SPL) :=
                                               ".ads";
                                          end if;
                                          if SPL > 0
                                            and then Ada.Directories.Exists
                                                       (Spec_Path (1 .. SPL))
                                            and then Adacovex
                                                       .Opt_Outs
                                                       .File_Opts_Out
                                                          (Spec_Path
                                                             (1 .. SPL),
                                                           Adacovex
                                                             .Opt_Outs
                                                             .SPARK_Proof)
                                          then
                                             Skip_Unit := True;
                                          end if;
                                       end;
                                    end if;
                                    if not Skip_Unit then
                                       Keep := Keep + 1;
                                       N := N + 1;
                                       if N <= Args'Last then
                                          Args (N) := new String'(Full);
                                       end if;
                                    end if;
                                 end;
                              end if;
                           end;
                        end if;
                     end;
                  end if;
               end;
            end loop;
            End_Search (Search);
         exception
            when others =>
               null;
         end Walk;

         D_Start : Natural := Dirs'First;
      begin
         while D_Start <= Dirs'First + Dirs_Len - 1 loop
            declare
               D_End : Natural := D_Start;
            begin
               while D_End <= Dirs'First + Dirs_Len - 1
                 and then Dirs (D_End) /= ','
               loop
                  D_End := D_End + 1;
               end loop;
               declare
                  Rel      : constant String := Dirs (D_Start .. D_End - 1);
                  --  Root points at the '/' before the project file name,
                  --  so the slice includes the trailing separator.
                  Full_Dir : constant String :=
                    GPR_Path (GPR_Path'First .. Root) & Rel;
               begin
                  if Exists (Full_Dir) then
                     Walk (Full_Dir, Count);
                  end if;
               end;
               exit when D_End > Dirs'First + Dirs_Len - 1;
               D_Start := D_End + 1;
            end;
         end loop;

         --  Only when at least one unit opts out does the run switch to the
         --  -u include list (a plain project keeps its exact invocation).
         if Opted > 0 then
            N := N + 1;
            if N <= Args'Last then
               Args (N) := new String'("-u");
            end if;
            D_Start := Dirs'First;
            while D_Start <= Dirs'First + Dirs_Len - 1 loop
               declare
                  D_End : Natural := D_Start;
               begin
                  while D_End <= Dirs'First + Dirs_Len - 1
                    and then Dirs (D_End) /= ','
                  loop
                     D_End := D_End + 1;
                  end loop;
                  declare
                     Rel      : constant String := Dirs (D_Start .. D_End - 1);
                     --  Root points at the '/' before the project file
                     --  name, so the slice includes the trailing separator.
                     Full_Dir : constant String :=
                       GPR_Path (GPR_Path'First .. Root) & Rel;
                  begin
                     if Exists (Full_Dir) then
                        Walk (Full_Dir, Append);
                     end if;
                  end;
                  exit when D_End > Dirs'First + Dirs_Len - 1;
                  D_Start := D_End + 1;
               end;
            end loop;
            Applied := True;
         end if;
      end;
      Opted_Out := Opted;
      Included := Keep;
   end Append_Unit_List;

   procedure Run_Command
     (Args        : GNAT.OS_Lib.Argument_List;
      Output_File : String;
      Success     : out Boolean;
      Code        : out Integer)
   is
      Prog : String_Access :=
        Locate_Exec_On_Path (Adacovex.CPUs.Get_Shell_Command);
   begin
      if Prog = null then
         Success := False;
         Code := 127;
         return;
      end if;
      Spawn (Prog.all, Args, Output_File, Success, Code, Err_To_Out => True);
      Free (Prog);
   end Run_Command;

   --  Return the gnatprove version constraint declared in the manifest file
   --  at Path (the `gnatprove = "..."` value inside `[[depends-on]]`), or ""
   --  when the manifest does not declare gnatprove. A simple TOML scan:
   --  section headers are `[name]` lines and dependency entries are
   --  `name = "version"` lines inside `[[depends-on]]`. Missing files report
   --  "". Used to fold the prover identity into the proof result cache key so
   --  a different pinned gnatprove version can never reuse a stale proof.
   function File_GNATprove_Version (Path : String) return String is
      use Ada.Text_IO;
      F          : File_Type;
      In_Depends : Boolean := False;
      Res        : String (1 .. 32);
      RLen       : Natural := 0;
      procedure Emit (S : String) is
      begin
         for I in S'Range loop
            if RLen < Res'Last then
               RLen := RLen + 1;
               Res (RLen) := S (I);
            end if;
         end loop;
      end Emit;
   begin
      if not Ada.Directories.Exists (Path) then
         return "";
      end if;
      Open (F, In_File, Path);
      while not End_Of_File (F) loop
         declare
            Raw  : constant String := Get_Line (F);
            --  A manifest stored with CRLF line endings keeps the CR at the
            --  line end: Ada.Text_IO strips the LF only on POSIX, so the CR
            --  would remain the line's LAST character and defeat the
            --  section-header test below (it compares that character with
            --  ']'). Strip it with the other blanks, so a CRLF alire.toml
            --  parses exactly like an LF one on every platform.
            Line : constant String :=
              Trim
                (Raw
                   (Raw'First
                    .. Raw'Last
                       - (if Raw'Length > 0 and then Raw (Raw'Last) = ASCII.CR
                          then 1
                          else 0)),
                 Ada.Strings.Both);
         begin
            if Line'Length > 2
              and then Line (Line'First) = '['
              and then Line (Line'Last) = ']'
            then
               declare
                  Sec_Name : constant String :=
                    Line (Line'First + 1 .. Line'Last - 1);
               begin
                  In_Depends :=
                    Trim (Sec_Name, Ada.Strings.Both) = "depends-on";
                  if not In_Depends
                    and then Sec_Name'Length > 1
                    and then Sec_Name (Sec_Name'First) = '['
                    and then Sec_Name (Sec_Name'Last) = ']'
                  then
                     --  [[depends-on]] array-of-tables form.
                     In_Depends :=
                       Trim
                         (Sec_Name (Sec_Name'First + 1 .. Sec_Name'Last - 1),
                          Ada.Strings.Both)
                       = "depends-on";
                  end if;
               end;
            elsif In_Depends then
               declare
                  Eq : constant Natural := Index (Line, "=");
               begin
                  if Eq > Line'First then
                     declare
                        Name : constant String :=
                          Trim (Line (Line'First .. Eq - 1), Ada.Strings.Both);
                     begin
                        if Name = "gnatprove" then
                           declare
                              Q1 : constant Natural :=
                                Index (Line (Eq .. Line'Last), """");
                              Q2 : Natural := 0;
                           begin
                              if Q1 > 0 then
                                 Q2 :=
                                   Index (Line (Q1 + 1 .. Line'Last), """");
                              end if;
                              if Q1 > 0 and then Q2 > Q1 then
                                 Emit (Line (Q1 + 1 .. Q2 - 1));
                              end if;
                           end;
                           Close (F);
                           return Res (1 .. RLen);
                        end if;
                     end;
                  end if;
               end;
            end if;
         end;
      end loop;
      Close (F);
      return "";
   end File_GNATprove_Version;

   --  True when the manifest file at Path declares a gnatprove dependency in
   --  its `[[depends-on]]` section. See File_GNATprove_Version for the scan
   --  rules. Missing files report False.
   function File_Declares_GNATprove (Path : String) return Boolean is
   begin
      return File_GNATprove_Version (Path) /= "";
   end File_Declares_GNATprove;

   --  True when <target>/alire-dev.toml or <target>/alire.toml declares a
   --  gnatprove dependency. The dev manifest is consulted first because it
   --  extends alire.toml with the proof toolchain for local task targets.
   function Manifest_Declares_GNATprove (Target_Dir : String) return Boolean is
   begin
      return
        File_Declares_GNATprove
          (Strip_Trailing_Slash (Target_Dir) & "/alire-dev.toml")
        or else File_Declares_GNATprove
                  (Strip_Trailing_Slash (Target_Dir) & "/alire.toml");
   end Manifest_Declares_GNATprove;

   --  Download and unpack the platform toolkit bundle into the toolkit
   --  cache (see Toolkit_Cache). Last-resort fallback only: used when neither
   --  an alire-managed gnatprove nor a gnatprove on $PATH nor a cached
   --  toolkit is available. Uses the ADACOVEX_TOOLKIT_URL environment
   --  variable if set, otherwise the default GitHub release asset
   --  adacovex-toolkit-<os>-<arch>.tar.gz from the project's releases.
   procedure Download_Toolkit (Success : out Boolean) is
      Dst     : constant String := Toolkit_Cache;
      Tmp     : constant String :=
        Adacovex.CPUs.Get_Temp_Directory & "/adacovex-toolkit.tar.gz";
      URL     : String (1 .. Types.Max_Path);
      URL_Len : Natural := 0;
   begin
      Ada.Directories.Create_Path (Dst);

      if Ada.Environment_Variables.Exists ("ADACOVEX_TOOLKIT_URL") then
         declare
            V : constant String :=
              Ada.Environment_Variables.Value ("ADACOVEX_TOOLKIT_URL");
         begin
            if V'Length <= Types.Max_Path then
               URL_Len := V'Length;
               for I in 1 .. V'Length loop
                  URL (I) := V (I);
               end loop;
            end if;
         end;
      else
         declare
            V : constant String :=
              "https://github.com/bladeacer/adacovex/releases/latest/download/"
              & "adacovex-toolkit-linux-x86_64.tar.gz";
         begin
            URL_Len := V'Length;
            for I in 1 .. V'Length loop
               URL (I) := V (I);
            end loop;
         end;
      end if;

      declare
         OK : Boolean;
         C  : Integer;
      begin
         Run_Command
           ((new String'("-c"),
             new String'
               ("curl -fsSL '" & URL (1 .. URL_Len) & "' -o '" & Tmp & "'")),
            "/dev/null",
            OK,
            C);
         if not OK or else C /= 0 then
            Success := False;
            return;
         end if;
      end;

      declare
         OK : Boolean;
         C  : Integer;
      begin
         Run_Command
           ((new String'("-c"),
             new String'
               ("mkdir -p '"
                & Dst
                & "' && tar -xzf '"
                & Tmp
                & "' -C '"
                & Dst
                & "'")),
            "/dev/null",
            OK,
            C);
         if not OK or else C /= 0 then
            Success := False;
            return;
         end if;
      end;

      Success := True;
   end Download_Toolkit;

   --  Strip a version-set expression (`^16.1.0`, `~16.1.0`, `>=16.0.0`,
   --  `16.1.0`) down to the bare numeric version alr accepts on the
   --  `alr get gnatprove=<v>` command line: skip leading operators/spaces,
   --  then take digits and dots up to the first other character. Returns ""
   --  when no version could be extracted.
   function Bare_Version (Con : String) return String is
      --  Adacovex.Prover_Version owns the grammar: the manifest pin, the
      --  configured pin, and the strategy baseline all read one rule, so a
      --  constraint such as `^16.1.0` and `=16.1.0` name the same version.
   begin
      return Adacovex.Prover_Version.Bare (Con);
   end Bare_Version;

   --  The configured prover version choice, with an empty value read as the
   --  automatic resolution order.
   function Configured_Spec (Value : String) return String is
      Automatic : constant String := "auto";
   begin
      if Value'Length > 0 then
         return Value;
      end if;
      return Automatic;
   end Configured_Spec;

   --  The version the target manifest declares for gnatprove, or "" when
   --  it declares none. alire-dev.toml is read first because it extends
   --  alire.toml with the proof toolchain for local task targets.
   function Manifest_GNATprove_Version (Target_Dir : String) return String is
      T : constant String := Strip_Trailing_Slash (Target_Dir);
      V : constant String := File_GNATprove_Version (T & "/alire-dev.toml");
   begin
      if V'Length > 0 then
         return V;
      end if;
      return File_GNATprove_Version (T & "/alire.toml");
   end Manifest_GNATprove_Version;

   --  Ask the Alire index which release a selector resolves to: `alr show
   --  gnatprove~16.1.0` answers with a first line shaped
   --  `gnatprove=16.1.0: Automatic formal verification ...`. The command's
   --  output is captured in a temporary file so the run banner is never
   --  mixed with the index's property dump. Success is False when alr is
   --  missing, the index has no matching release, or the output does not
   --  name one.
   procedure Resolve_Index_Version
     (Selector : String;
      Version  : out String;
      VLen     : out Natural;
      Success  : out Boolean)
   is
      Tmp     : constant String :=
        Adacovex.CPUs.Get_Temp_Directory & "/adacovex-prover.txt";
      Line    : String (1 .. 1024);
      Line_Ln : Natural := 0;
      F       : Ada.Text_IO.File_Type;
      OK      : Boolean;
      Code    : Integer;
   begin
      VLen := 0;
      Success := False;
      Run_Command
        ((new String'("-c"),
          new String'
            ("alr show '" & Selector & "' > '" & Tmp & "' 2>/dev/null")),
         "/dev/null",
         OK,
         Code);
      if not OK or else Code /= 0 then
         return;
      end if;
      begin
         Ada.Text_IO.Open (F, Ada.Text_IO.In_File, Tmp);
         if not Ada.Text_IO.End_Of_File (F) then
            Ada.Text_IO.Get_Line (F, Line, Line_Ln);
         end if;
         Ada.Text_IO.Close (F);
      exception
         when others =>
            if Ada.Text_IO.Is_Open (F) then
               Ada.Text_IO.Close (F);
            end if;
            return;
      end;
      begin
         Ada.Directories.Delete_File (Tmp);
      exception
         when others =>
            null;
      end;
      if Line_Ln = 0 then
         return;
      end if;
      declare
         V : constant String :=
           Adacovex.Prover_Version.Resolved_Version (Line (1 .. Line_Ln));
      begin
         if V'Length = 0 or else V'Length > Version'Length then
            return;
         end if;
         Version (Version'First .. Version'First + V'Length - 1) := V;
         VLen := V'Length;
         Success := True;
      end;
   end Resolve_Index_Version;

   --  Locate a gnatprove crate previously deployed under Root by `alr get`:
   --  a `gnatprove_<version>_<hash>/` directory containing bin/gnatprove.
   --  When Version is non-empty only directories with that exact version
   --  prefix match; when empty, any gnatprove_* crate qualifies (the greatest
   --  name wins -- a later version/hash). Returns the crate directory.
   procedure Find_Deployed_GNATprove
     (Root    : String;
      Version : String;
      Dir     : out String;
      Dir_Len : out Natural;
      Found   : out Boolean)
   is
      use Ada.Directories;
      Prefix    : constant String :=
        (if Version'Length > 0
         then "gnatprove_" & Version & "_"
         else "gnatprove_");
      Srch      : Search_Type;
      Ent       : Directory_Entry_Type;
      Best_Name : String (1 .. Types.Max_Filename);
      Best_Len  : Natural := 0;
   begin
      Found := False;
      if not Exists (Root) then
         return;
      end if;
      Start_Search (Srch, Root, "gnatprove_*");
      while More_Entries (Srch) loop
         Get_Next_Entry (Srch, Ent);
         if Kind (Ent) = Directory then
            declare
               N : constant String := Simple_Name (Ent);
            begin
               if N'Length > Prefix'Length
                 and then N (N'First .. N'First + Prefix'Length - 1) = Prefix
                 and then Ada.Directories.Exists
                            (Gnatprove_Binary (Full_Name (Ent)))
               then
                  if Best_Len = 0 or else N > Best_Name (1 .. Best_Len) then
                     Best_Len := N'Length;
                     for I in 1 .. N'Length loop
                        Best_Name (I) := N (N'First + I - 1);
                     end loop;
                  end if;
               end if;
            end;
         end if;
      end loop;
      End_Search (Srch);
      if Best_Len > 0 then
         Copy_To (Dir, Dir_Len, Root & "/" & Best_Name (1 .. Best_Len));
         Found := True;
      end if;
   end Find_Deployed_GNATprove;

   --  Deploy ONLY the gnatprove binary crate (a self-contained bundle, no
   --  dependencies) into <data>/toolkit/ via
   --  `alr -n get gnatprove=<bare-version>` when the target manifest declares
   --  gnatprove. The deployed binary -- not the `alr` wrapper -- is what
   --  Run_Prove executes, so no dev-manifest swap and no composition of the
   --  target's whole dependency set is ever needed (the previous `alr exec`
   --  path pulled in covex/gnatdoc_bin/gnatformat_bin etc., whose flaky
   --  downloads could fail CI proof runs). Idempotent: an existing crate for
   --  the same version is reused without re-running alr, so a restored
   --  toolkit cache never re-downloads.
   procedure Deploy_GNATprove
     (Bare        : String;
      Exe_Path    : out String;
      Exe_Len     : out Natural;
      Toolkit_Dir : out String;
      Dir_Len     : out Natural;
      Success     : out Boolean)
   is
      Dst  : constant String := Toolkit_Cache;
      Dir  : String (1 .. Types.Max_Path);
      DLen : Natural := 0;
      OK   : Boolean;
      C    : Integer;
   begin
      Find_Deployed_GNATprove (Dst, Bare, Dir, DLen, Success);
      if Success then
         Copy_To (Exe_Path, Exe_Len, Gnatprove_Binary (Dir (1 .. DLen)));
         Copy_To (Toolkit_Dir, Dir_Len, Dir (1 .. DLen) & "/bin");
         return;
      end if;

      --  First deployment of this gnatprove version: alr downloads a
      --  ~130 MB toolkit bundle and unpacks it, which can take a minute
      --  on a slow link. Say so up front -- a silent minute of nothing
      --  looks like a hang. The deployment is one-time per version: every
      --  later run reuses the deployed crate above without any download.
      Ada.Text_IO.Put_Line
        ("  deploy:    gnatprove "
         & Bare
         & " not in "
         & Dst
         & " -- downloading via alr"
         & " (one-time, may take a minute)...");
      Ada.Directories.Create_Path (Dst);
      Run_Command
        ((new String'("-c"),
          new String'
            ("cd '" & Dst & "' && alr -n get gnatprove='" & Bare & "'")),
         "/dev/null",
         OK,
         C);
      if not OK or else C /= 0 then
         Success := False;
         return;
      end if;
      Find_Deployed_GNATprove (Dst, Bare, Dir, DLen, Success);
      if Success then
         Copy_To (Exe_Path, Exe_Len, Gnatprove_Binary (Dir (1 .. DLen)));
         Copy_To (Toolkit_Dir, Dir_Len, Dir (1 .. DLen) & "/bin");
      end if;
   end Deploy_GNATprove;

   procedure Resolve_GNATprove
     (Target_Dir   : String;
      Version_Spec : String;
      Exe_Path     : out String;
      Exe_Len      : out Natural;
      Toolkit_Dir  : out String;
      Dir_Len      : out Natural;
      Identity     : out String;
      Ident_Len    : out Natural;
      Success      : out Boolean)
   is
      Toolkit : constant String := Toolkit_Cache;
      Bin_Dir : constant String := Toolkit & "/bin";
      Exe     : String_Access;

      --  Identity is a short fingerprint folded into the proof result-cache
      --  key so proofs from different gnatprove deployments are never mixed:
      --  for the `alr get` deployment path it is the pinned version;
      --  otherwise it is the resolved executable path (which embeds the
      --  version hash for downloaded/cached toolchains and the absolute path
      --  for on-PATH installs).
      procedure Set_Identity (S : String) is
         Max : constant Natural := Natural'Min (S'Length, Identity'Length);
      begin
         Ident_Len := Max;
         for I in 1 .. Max loop
            Identity (I) := S (S'First + I - 1);
         end loop;
      end Set_Identity;
      --  The configured value, and the strategy it names. An empty value is
      --  the automatic resolution order; anything else is an explicit
      --  choice that overrides the manifest declaration below.
      Spec  : constant String := Configured_Spec (Version_Spec);
      Strat : constant Adacovex.Prover_Version.Strategy :=
        Adacovex.Prover_Version.Kind (Spec);
      --  A latest strategy measures from the manifest-declared version, or
      --  from the documented floor when the manifest declares none.
      Base  : constant String :=
        Adacovex.Prover_Version.Baseline
          (Manifest_GNATprove_Version (Target_Dir));
   begin
      Ident_Len := 0;

      --  An explicit strategy or pin: resolve the release, deploy it, state
      --  the rule in the banner, and record it for the SBOM. It is
      --  authoritative and never falls back, because a different gnatprove
      --  can change which VCs are discharged.
      if Strat /= Adacovex.Prover_Version.Auto then
         declare
            Rule     : constant String :=
              Adacovex.Prover_Version.Rule (Spec, Base);
            Selector : constant String :=
              Adacovex.Prover_Version.Alr_Selector (Spec, Base);
            Resolved : String (1 .. Types.Max_Id_Str);
            RLen     : Natural := 0;
            Found    : Boolean := False;
         begin
            if Strat = Adacovex.Prover_Version.Pinned then
               declare
                  B : constant String := Bare_Version (Spec);
               begin
                  if B'Length = 0 then
                     Ada.Text_IO.Put_Line
                       (Ada.Text_IO.Standard_Error,
                        "  ERROR: gnatprove pin '"
                        & Spec
                        & "' is not a parseable gnatprove version.");
                     Success := False;
                     return;
                  end if;
                  Resolved (1 .. B'Length) := B;
                  RLen := B'Length;
                  Found := True;
               end;
            else
               Resolve_Index_Version (Selector, Resolved, RLen, Found);
               if not Found then
                  Ada.Text_IO.Put_Line
                    (Ada.Text_IO.Standard_Error,
                     "  ERROR: could not resolve '"
                     & Selector
                     & "' through the Alire index ('"
                     & Rule
                     & "').");
                  Ada.Text_IO.Put_Line
                    (Ada.Text_IO.Standard_Error,
                     "  Install Alire, or pin a version with"
                     & " --gnatprove-version=16.1.0.");
                  Success := False;
                  return;
               end if;
            end if;
            Deploy_GNATprove
              (Resolved (1 .. RLen),
               Exe_Path,
               Exe_Len,
               Toolkit_Dir,
               Dir_Len,
               Success);
            if not Success then
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "  ERROR: gnatprove "
                  & Resolved (1 .. RLen)
                  & " could not be deployed via `alr -n get`; refusing to"
                  & " fall back to a different gnatprove.  Install Alire and"
                  & " re-run.");
               return;
            end if;
            Set_Identity ("alr:" & Resolved (1 .. RLen));
            Ada.Text_IO.Put_Line
              ("  prover:    gnatprove "
               & Resolved (1 .. RLen)
               & " ("
               & Rule
               & ")");
            Adacovex.Prover_Version.Write_State (Resolved (1 .. RLen), Rule);
            return;
         end;
      end if;

      --  Priority 1: the target declares gnatprove in alire.toml /
      --  alire-dev.toml -- deploy only that binary crate and run it directly.
      if Manifest_Declares_GNATprove (Target_Dir) then
         declare
            T    : constant String := Strip_Trailing_Slash (Target_Dir);
            Ver  : constant String :=
              File_GNATprove_Version (T & "/alire-dev.toml");
            Con  : constant String :=
              (if Ver'Length > 0
               then Ver
               else File_GNATprove_Version (T & "/alire.toml"));
            Bare : constant String := Bare_Version (Con);
         begin
            if Bare'Length > 0 then
               Deploy_GNATprove
                 (Bare, Exe_Path, Exe_Len, Toolkit_Dir, Dir_Len, Success);
               if Success then
                  Set_Identity ("alr:" & Bare);
                  --  Record the version this run used, so a later SBOM can
                  --  state it. An automatic choice states the manifest rule.
                  Adacovex.Prover_Version.Write_State (Bare, "manifest");
                  return;
               end if;
               --  A manifest-declared prover is authoritative: fail the run
               --  rather than silently falling back to a different gnatprove,
               --  because a prover version drift can change which VCs are
               --  discharged (e.g. CI Bronze vs local Platinum on identical
               --  sources).
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "  ERROR: manifest pins gnatprove '"
                  & Bare
                  & "' but it could not be deployed via `alr -n get`;");
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "  refusing to fall back to a different gnatprove.  Install"
                  & " Alire and re-run.");
               Success := False;
               return;
            end if;
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "  ERROR: manifest declares gnatprove with an unparseable"
               & " version expression '"
               & Con
               & "'; refusing to guess which prover to use.");
            Success := False;
            return;
         end;
      end if;

      --  Priority 2: a gnatprove already on $PATH.
      Exe := Locate_Exec_On_Path ("gnatprove");
      if Exe /= null then
         Copy_To (Exe_Path, Exe_Len, Exe.all);
         Free (Exe);
         Dir_Len := 0;
         Set_Identity ("path:" & Exe_Path (1 .. Exe_Len));
         Success := True;
         return;
      end if;

      --  Priority 3: the local toolkit directory -- the download layout
      --  (<toolkit>/bin) or a previously alr-get-deployed gnatprove_* crate.
      if Ada.Directories.Exists (Gnatprove_Binary (Bin_Dir)) then
         Copy_To (Exe_Path, Exe_Len, Gnatprove_Binary (Bin_Dir));
         Copy_To (Toolkit_Dir, Dir_Len, Bin_Dir);
         Set_Identity ("cache:" & Bin_Dir);
         Success := True;
         return;
      end if;
      declare
         Dir  : String (1 .. Types.Max_Path);
         DLen : Natural := 0;
      begin
         Find_Deployed_GNATprove (Toolkit, "", Dir, DLen, Success);
         if Success then
            Copy_To (Exe_Path, Exe_Len, Gnatprove_Binary (Dir (1 .. DLen)));
            Copy_To (Toolkit_Dir, Dir_Len, Dir (1 .. DLen) & "/bin");
            Set_Identity ("cache:" & Toolkit_Dir (1 .. Dir_Len));
            return;
         end if;
      end;

      --  Priority 4: last resort, download the platform toolkit into the
      --  toolkit cache (see Toolkit_Cache).
      Ada.Text_IO.Put_Line
        ("  gnatprove not found via alire, PATH, or " & Toolkit);
      Ada.Text_IO.Put_Line ("  last resort: downloading platform toolkit...");
      declare
         OK : Boolean;
      begin
         Download_Toolkit (OK);
         if not OK then
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "  ERROR: could not download the gnatprove toolchain.");
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "  Declare gnatprove in your alire.toml, install gnatprove,"
               & " or set ADACOVEX_TOOLKIT_URL.");
            Success := False;
            return;
         end if;
      end;

      if Ada.Directories.Exists (Gnatprove_Binary (Bin_Dir)) then
         Copy_To (Exe_Path, Exe_Len, Gnatprove_Binary (Bin_Dir));
         Copy_To (Toolkit_Dir, Dir_Len, Bin_Dir);
         Set_Identity ("cache:" & Bin_Dir);
         Success := True;
      else
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "  ERROR: toolkit unpacked but gnatprove missing.");
         Success := False;
      end if;
   end Resolve_GNATprove;

   procedure Find_Root_GPR
     (Target_Dir : String;
      GPR_Path   : out String;
      GPR_Len    : out Natural;
      Success    : out Boolean)
   is
      use Ada.Directories;
      Dir        : constant String := Strip_Trailing_Slash (Target_Dir);
      Found      : Boolean := False;
      First_Name : String (1 .. Types.Max_Filename);
      First_Len  : Natural := 0;
      Ct         : Natural := 0;
      Search     : Search_Type;
      Ent        : Directory_Entry_Type;
   begin
      if not Exists (Dir) or else Kind (Dir) /= Directory then
         Success := False;
         return;
      end if;

      Start_Search (Search, Dir, "*.gpr");
      while More_Entries (Search) loop
         Get_Next_Entry (Search, Ent);
         if Kind (Ent) = Ordinary_File then
            Ct := Ct + 1;
            if Ct = 1 then
               declare
                  N : constant String := Simple_Name (Ent);
               begin
                  if N'Length <= Types.Max_Filename then
                     First_Len := N'Length;
                     for I in 1 .. N'Length loop
                        First_Name (I) := N (I);
                     end loop;
                  end if;
               end;
            end if;
            exit when Ct > 1;
         end if;
      end loop;
      End_Search (Search);

      if Ct = 1 and then First_Len > 0 then
         Copy_To (GPR_Path, GPR_Len, Dir & "/" & First_Name (1 .. First_Len));
         Success := True;
      else
         Success := False;
      end if;
   end Find_Root_GPR;

   --  Read the global gnatprove version pin -- the version Run_Prove passes to
   --  Resolve_GNATprove for projects that do not declare gnatprove in their
   --  own manifest. Empty means "no global pin" (fall back to PATH / cache /
   --  download). Priority: the ADACOVEX_GNATPROVE_VERSION environment
   --  variable, then the `[prove] gnatprove-version = "X.Y.Z"` key in the
   --  global config file (see Config_File). The returned value is clamped to
   --  Types.Max_Id_Str like every other CLI/config string.
   function Global_GNATprove_Pin return String is
      use Ada.Text_IO;
      Buf  : String (1 .. Types.Max_Id_Str);
      BLen : Natural := 0;
   begin
      if Ada.Environment_Variables.Exists ("ADACOVEX_GNATPROVE_VERSION") then
         declare
            V : constant String :=
              Ada.Environment_Variables.Value ("ADACOVEX_GNATPROVE_VERSION");
         begin
            if V'Length > 0 then
               for I in V'Range loop
                  if BLen < Buf'Last then
                     BLen := BLen + 1;
                     Buf (BLen) := V (I);
                  end if;
               end loop;
               return Buf (1 .. BLen);
            end if;
         end;
      end if;

      declare
         F        : File_Type;
         In_Prove : Boolean := False;
      begin
         if not Ada.Directories.Exists (Config_File) then
            return "";
         end if;
         Open (F, In_File, Config_File);
         while not End_Of_File (F) loop
            declare
               Raw  : constant String := Get_Line (F);
               --  A CRLF config file keeps the CR at the line end
               --  (Ada.Text_IO strips the LF only on POSIX); the
               --  section-header test below compares the line's LAST
               --  character, so the CR must go. Strip it with the other
               --  blanks.
               Line : constant String :=
                 Trim
                   (Raw
                      (Raw'First
                       .. Raw'Last
                          - (if Raw'Length > 0
                               and then Raw (Raw'Last) = ASCII.CR
                             then 1
                             else 0)),
                    Ada.Strings.Both);
            begin
               if Line'Length > 2
                 and then Line (Line'First) = '['
                 and then Line (Line'Last) = ']'
                 and then Trim
                            (Line (Line'First + 1 .. Line'Last - 1),
                             Ada.Strings.Both)
                          = "prove"
               then
                  In_Prove := True;
               elsif Line'Length > 0 and then Line (Line'First) = '[' then
                  In_Prove := False;
               elsif In_Prove then
                  declare
                     Eq : constant Natural := Index (Line, "=");
                  begin
                     if Eq > Line'First then
                        declare
                           Name : constant String :=
                             Trim
                               (Line (Line'First .. Eq - 1), Ada.Strings.Both);
                        begin
                           if Name = "gnatprove-version" then
                              declare
                                 Q1 : constant Natural :=
                                   Index (Line (Eq .. Line'Last), """");
                                 Q2 : Natural := 0;
                              begin
                                 if Q1 > 0 then
                                    Q2 :=
                                      Index (Line (Q1 + 1 .. Line'Last), """");
                                 end if;
                                 if Q1 > 0 and then Q2 > Q1 then
                                    Close (F);
                                    return Line (Q1 + 1 .. Q2 - 1);
                                 end if;
                              end;
                           end if;
                        end;
                     end if;
                  end;
               end if;
            end;
         end loop;
         Close (F);
         return "";
      end;
   end Global_GNATprove_Pin;

   --  Replay a captured gnatprove output file as one framed block, dropping
   --  the noise a finished run no longer needs. Sets is a comma-separated
   --  list of suppression-set names (empty = the default set,
   --  "unrolling-inlining"); a set name S suppresses every message block
   --  carrying the `[info-S]` tag (or a bare `[S]` tag) -- purely
   --  informational notices, the proof outcome is unaffected. A block
   --  appears in two shapes:
   --
   --     info: cannot unroll loop (too many loop iterations) [info-unrolling-inlining]
   --    --> crdt-core-leb128.adb:28:51
   --
   --  and, inside generic instantiations:
   --
   --     info: in instantiation at crdt-lww_sets.adb:19
   --    --> proof_instantiations.ads:37:04
   --          + cannot unroll loop (too many loop iterations) [info-unrolling-inlining]
   --
   --  A small FIFO buffers the header lines ("info:" + "-->" location) so
   --  the whole block -- tag line, header, and any "+" sub-message -- is
   --  dropped together. The drop continues over the block's continuation
   --  lines (location, code excerpt, caret ruler, sub-message) so no
   --  fragment of a removed notice is left behind. The `Phase N of M:`
   --  progress lines are dropped too: a replay runs after the fact, so
   --  progress is meaningless there. Every other gnatprove line (checks,
   --  errors, warnings, summary) passes through untouched.
   --
   --  The output is framed: blank-line runs collapse to one, one blank line
   --  opens the block so it cannot run into the caller's status lines, one
   --  blank line closes it, and a footer reports how many notices were
   --  hidden when any were. The counts go to Stats.
   --
   --  Out_Path names the destination file; it is created or overwritten.
   --  An empty Out_Path replays to standard output, which is the
   --  quiet-by-default path Run_Prove streams to.
   procedure Replay_Suppressed
     (Path     : String;
      Sets     : String;
      Out_Path : String;
      Stats    : out Replay_Stats)
   is
      use Ada.Text_IO;
      use Ada.Strings.Fixed;

      Max_Line : constant Natural := 1024;
      --  Suppression-set names, parsed from the comma-separated Sets string
      --  (empty => the single default set "unrolling-inlining").
      Max_Sets : constant := 8;
      type Set_Array is array (1 .. Max_Sets) of String (1 .. 64);
      Set_Bufs : Set_Array;
      Set_Lens : array (1 .. Max_Sets) of Natural := (others => 0);
      Set_Ct   : Natural := 0;

      type Line_Array is array (1 .. 4) of String (1 .. Max_Line);
      Bufs      : Line_Array;
      Lens      : array (1 .. 4) of Natural := (others => 0);
      Ct        : Natural := 0;
      Skip_Cont : Boolean := False;
      F         : File_Type;
      Dest      : File_Type;

      --  Framing state and pass counts, copied into Stats before return.
      Kept         : Natural := 0;  --  content lines written
      Prev_Blank   : Boolean := True;
      N_Hidden     : Natural := 0;
      N_Progress   : Natural := 0;
      N_Errors     : Natural := 0;
      N_Warnings   : Natural := 0;
      N_Duplicates : Natural := 0;

      --  Diagnostic lines emitted so far, each preceded by a line feed so a
      --  match is a whole-line match. The prover prints one warning per
      --  inlined call site, so the same file, line, column, and message can
      --  arrive many times in one stream. The blob is bounded: past the cap
      --  the replay stops remembering, so a later repeat is kept (the output
      --  can be longer, never wrong).
      Max_Seen_Chars : constant := 1_000_000;
      Seen           : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.To_Unbounded_String (String'(1 => ASCII.LF));

      --  First non-blank character of S (' ' when S is blank).
      function Head (S : String) return Character is
      begin
         for I in S'Range loop
            if S (I) not in ' ' | ASCII.HT then
               return S (I);
            end if;
         end loop;
         return ' ';
      end Head;

      --  True when S (trimmed) starts with Prefix.
      function Starts (S : String; Prefix : String) return Boolean is
         T : constant String := Trim (S, Ada.Strings.Both);
      begin
         return
           T'Length >= Prefix'Length
           and then T (T'First .. T'First + Prefix'Length - 1) = Prefix;
      end Starts;

      --  True when L is gnatprove's phase-progress banner, such as
      --  "Phase 2 of 3: generation of Global contracts ...". It only says
      --  how far the run has got, so a replay that runs after the fact
      --  drops it as tool noise.
      function Is_Progress (L : String) return Boolean is
         T : constant String := Trim (L, Ada.Strings.Both);
      begin
         return
           T'Length >= 7
           and then T (T'First .. T'First + 5) = "Phase "
           and then T (T'First + 6) in '0' .. '9';
      end Is_Progress;

      --  True when L continues a message block instead of starting one.
      --  gnatprove starts every top-level message with a letter: a severity
      --  word (`error:`, `info:`) or a banner (`Success:`, `gnatprove:`).
      --  Every continuation -- a `-->` location, a code excerpt, a caret
      --  ruler, a `+` sub-message, or the blank line after a block -- starts
      --  with a symbol, a digit, or white space.
      function Is_Continuation (L : String) return Boolean is
      begin
         return Head (L) not in 'A' .. 'Z' | 'a' .. 'z';
      end Is_Continuation;

      --  True when L names an error: a top-level `error:` severity message,
      --  a compiler-style `file:line:col: error:` message, or gnatprove's
      --  own `gnatprove: error ...` failure banner.
      function Is_Error_Line (L : String) return Boolean is
         T : constant String := Trim (L, Ada.Strings.Both);
      begin
         return
           Starts (T, "error:")
           or else Starts (T, "gnatprove: error")
           or else Index (L, ": error:") > 0;
      end Is_Error_Line;

      --  True when L names a warning, in the same three shapes as
      --  Is_Error_Line.
      function Is_Warning_Line (L : String) return Boolean is
         T : constant String := Trim (L, Ada.Strings.Both);
      begin
         return
           Starts (T, "warning:")
           or else Starts (T, "gnatprove: warning")
           or else Index (L, ": warning:") > 0;
      end Is_Warning_Line;

      --  Write one line to the destination file, or to standard output when
      --  Out_Path is empty.
      procedure Say (S : String) is
      begin
         if Out_Path'Length = 0 then
            Put_Line (S);
         else
            Put_Line (Dest, S);
         end if;
      end Say;

      --  Write one filtered line as part of the framed block. A blank line
      --  is kept only between two content lines, and the first content line
      --  is preceded by one blank line that separates the replay from
      --  whatever the caller printed before it.
      procedure Emit (Line : String) is
      begin
         if Head (Line) = ' ' then
            if Kept > 0 and then not Prev_Blank then
               Say ("");
               Prev_Blank := True;
            end if;
            return;
         end if;
         if Kept = 0 then
            Say ("");
            Prev_Blank := True;
         end if;
         Say (Line);
         Kept := Kept + 1;
         Prev_Blank := False;
      end Emit;

      --  Queue S for later output, flushing the oldest line once full.
      procedure Push (S : String) is
         L : constant Natural := Natural'Min (S'Length, Max_Line);
      begin
         if Ct = 4 then
            Emit (Bufs (1) (1 .. Lens (1)));
            for I in 1 .. 3 loop
               Bufs (I) := Bufs (I + 1);
               Lens (I) := Lens (I + 1);
            end loop;
            Ct := 3;
         end if;
         Ct := Ct + 1;
         Lens (Ct) := L;
         for I in 1 .. L loop
            Bufs (Ct) (I) := S (S'First + I - 1);
         end loop;
      end Push;

      --  True when L carries a suppressed tag: `[info-<Set>]` or `[<Set>]`
      --  for any configured set name. The reserved name `all` hides every
      --  tagged informational block, so a reader who asks for every notice
      --  does not have to name each gnatprove tag.
      function Is_Suppressed (L : String) return Boolean is
      begin
         for I in 1 .. Set_Ct loop
            declare
               S : constant String := Set_Bufs (I) (1 .. Set_Lens (I));
            begin
               if Index (L, "[info-" & S & "]") > 0
                 or else Index (L, "[" & S & "]") > 0
               then
                  return True;
               elsif S = "all" and then Index (L, "[info-") > 0 then
                  return True;
               end if;
            end;
         end loop;
         return False;
      end Is_Suppressed;

      --  True when a diagnostic line with this text was already emitted, and
      --  remember it when it is new. The comparison is on the trimmed line,
      --  so the file, line, column, severity, and message are always compared
      --  together.
      --  @param L  Candidate diagnostic line.
      --  @return True when the same line was emitted earlier in this pass.
      function Duplicate (L : String) return Boolean is
         T   : constant String := Trim (L, Ada.Strings.Both);
         Key : constant String := ASCII.LF & T;
      begin
         if Ada.Strings.Unbounded.Index (Seen, Key) > 0 then
            return True;
         elsif Ada.Strings.Unbounded.Length (Seen) < Max_Seen_Chars then
            Ada.Strings.Unbounded.Append (Seen, Key);
         end if;
         return False;
      end Duplicate;
   begin
      --  Parse the comma-separated set list; empty => default set.
      declare
         T     : constant String :=
           (if Sets'Length = 0 then "unrolling-inlining" else Sets);
         Start : Natural := T'First;
      begin
         for I in T'First .. T'Last + 1 loop
            if I > T'Last or else T (I) = ',' then
               if I > Start and then Set_Ct < Max_Sets then
                  Set_Ct := Set_Ct + 1;
                  declare
                     Len : constant Natural := I - Start;
                  begin
                     Set_Lens (Set_Ct) := Natural'Min (Len, 64);
                     for J in 1 .. Set_Lens (Set_Ct) loop
                        Set_Bufs (Set_Ct) (J) := T (Start + J - 1);
                     end loop;
                  end;
               end if;
               Start := I + 1;
            end if;
         end loop;
      end;
      if Set_Ct = 0 then
         Set_Lens (1) := 1;
         Set_Bufs (1) (1) := ' ';  --  no sets parsed: suppress nothing
         Set_Ct := 1;
      end if;

      --  The destination is a caller-named file, created here, or the
      --  default output the quiet replay has always streamed to.
      if Out_Path'Length > 0 then
         Create (Dest, Out_File, Out_Path);
      end if;

      Open (F, In_File, Path);
      while not End_Of_File (F) loop
         declare
            L : constant String := Get_Line (F);
         begin
            if Is_Suppressed (L) then
               --  Tagged line: drop it and count it. For a "+" sub-message
               --  (the in-instantiation shape) also drop its "info:" +
               --  "-->" header pair that is still waiting in the buffer.
               N_Hidden := N_Hidden + 1;
               if Head (L) = '+' and then Ct >= 2 then
                  if Starts (Bufs (Ct) (1 .. Lens (Ct)), "-->")
                    and then Starts
                               (Bufs (Ct - 1) (1 .. Lens (Ct - 1)), "info:")
                  then
                     Ct := Ct - 2;
                  end if;
               end if;
               Skip_Cont := True;
            elsif Is_Progress (L) then
               --  Phase banner: pure progress, meaningless once the run is
               --  over, so the replay drops it and counts it.
               N_Progress := N_Progress + 1;
            elsif Skip_Cont and then Is_Continuation (L) then
               --  Location, code excerpt, caret ruler, or sub-message of
               --  the dropped block: no fragment of it survives.
               null;
            else
               Skip_Cont := False;
               if (Is_Error_Line (L) or else Is_Warning_Line (L))
                 and then Duplicate (L)
               then
                  --  The prover printed this exact diagnostic before, one
                  --  copy per inlined call site: keep the first copy and its
                  --  excerpt, and drop the repeat with its continuation.
                  N_Duplicates := N_Duplicates + 1;
                  Skip_Cont := True;
               else
                  if Is_Error_Line (L) then
                     N_Errors := N_Errors + 1;
                  elsif Is_Warning_Line (L) then
                     N_Warnings := N_Warnings + 1;
                  end if;
                  Push (L);
               end if;
            end if;
         end;
      end loop;
      while Ct > 0 loop
         Emit (Bufs (1) (1 .. Lens (1)));
         for I in 1 .. Ct - 1 loop
            Bufs (I) := Bufs (I + 1);
            Lens (I) := Lens (I + 1);
         end loop;
         Ct := Ct - 1;
      end loop;
      Close (F);

      --  State what the replay filtered out, then close the framed block
      --  with one blank line so the caller's next line cannot run into it.
      if N_Hidden > 0 then
         Emit
           ("  filtered: "
            & Natural'Image (N_Hidden)
            & " informational notice(s) hidden (--verbose shows them)");
      end if;
      if N_Duplicates > 0 then
         Emit
           ("  duplicates: "
            & Natural'Image (N_Duplicates)
            & " repeated diagnostic line(s) shown once (--verbose shows them)");
      end if;
      if Kept > 0 and then not Prev_Blank then
         Say ("");
      end if;
      if Out_Path'Length > 0 then
         Close (Dest);
      end if;
      Stats :=
        (Hidden     => N_Hidden,
         Progress   => N_Progress,
         Errors     => N_Errors,
         Warnings   => N_Warnings,
         Duplicates => N_Duplicates);
   end Replay_Suppressed;

   --  The actionable tail of the failure line: how many error and warning
   --  lines the replay above contained, so the outcome is stated apart from
   --  the prover's informational noise. It is empty when nothing was
   --  replayed (a spawn failure, or a --verbose run that streams straight to
   --  the terminal) or when the replay carried neither kind of line.
   --  @param Done  True when the quiet replay ran and reported statistics.
   --  @param Stats  Counts gathered by that replay.
   --  @return Text appended to the ERROR line, or "" when there is none.
   function Failure_Detail (Done : Boolean; Stats : Replay_Stats) return String
   is
   begin
      if not Done or else (Stats.Errors = 0 and then Stats.Warnings = 0) then
         return "";
      end if;
      if Stats.Errors > 0 and then Stats.Warnings > 0 then
         return
           " (error lines:"
           & Natural'Image (Stats.Errors)
           & ", warning lines:"
           & Natural'Image (Stats.Warnings)
           & " above)";
      elsif Stats.Errors > 0 then
         return " (error lines:" & Natural'Image (Stats.Errors) & " above)";
      else
         return
           " (warning lines:" & Natural'Image (Stats.Warnings) & " above)";
      end if;
   end Failure_Detail;

   --  Spawn gnatprove with its combined output on a pipe, copy every chunk
   --  to the capture file, and draw the phase line as gnatprove reports
   --  `Phase N of M:`. The capture file is byte-identical to what the old
   --  Spawn wrote, so the replay, the failure collection, and the cache
   --  below are unchanged. A read loop (rather than Expect) keeps the text
   --  intact: the capture is replayed verbatim, and a regexp would rewrite
   --  it. Only called when a terminal can take the bar; every other run
   --  keeps the batch Spawn.
   --  @param Program  Resolved gnatprove binary.
   --  @param Args  Its argument vector.
   --  @param Capture_Path  File that receives the combined output.
   --  @param OK  True when the process exited with status 0.
   --  @param Code  Its exit status.
   procedure Spawn_With_Phase_Progress
     (Program      : String;
      Args         : GNAT.OS_Lib.Argument_List;
      Capture_Path : String;
      OK           : out Boolean;
      Code         : out Integer)
   is
      Descriptor : GNAT.Expect.Process_Descriptor;
      Fd         : GNAT.OS_Lib.File_Descriptor;
      File       : Ada.Streams.Stream_IO.File_Type;
      Buf        : String (1 .. 4096);
      Len        : Integer;
      Line       : String (1 .. 256);
      LLen       : Natural := 0;
      Last_Done  : Natural := 0;
      Last_Total : Natural := 0;

      --  Draw a phase line when S is `Phase N of M: ...`. The parser is
      --  deliberately narrow: anything else leaves the bar where it is.
      --  @param S  One line of gnatprove output, without its newline.
      procedure Note_Phase (S : String) is
         I  : Natural;
         N1 : Natural := 0;
         N2 : Natural := 0;
      begin
         if S'Length < 12 or else S (S'First .. S'First + 5) /= "Phase " then
            return;
         end if;
         I := S'First + 6;
         while I <= S'Last and then S (I) in '0' .. '9' loop
            N1 := N1 * 10 + (Character'Pos (S (I)) - Character'Pos ('0'));
            I := I + 1;
         end loop;
         if I > S'Last - 3 or else S (I .. I + 3) /= " of " then
            return;
         end if;
         I := I + 4;
         while I <= S'Last and then S (I) in '0' .. '9' loop
            N2 := N2 * 10 + (Character'Pos (S (I)) - Character'Pos ('0'));
            I := I + 1;
         end loop;
         if N1 = 0 or else N2 = 0 or else N1 > N2 or else N2 > 50 then
            return;
         end if;
         if N1 /= Last_Done or else N2 /= Last_Total then
            Last_Done := N1;
            Last_Total := N2;
            Adacovex.Progress.Draw (N1, N2, "prove");
         end if;
      end Note_Phase;
   begin
      Ada.Streams.Stream_IO.Create
        (File, Ada.Streams.Stream_IO.Out_File, Capture_Path);
      GNAT.Expect.Non_Blocking_Spawn
        (Descriptor, Program, Args, Buffer_Size => 1024, Err_To_Out => True);
      Fd := GNAT.Expect.Get_Output_Fd (Descriptor);
      loop
         Len := GNAT.OS_Lib.Read (Fd, Buf'Address, Buf'Length);
         exit when Len <= 0;
         String'Write (Ada.Streams.Stream_IO.Stream (File), Buf (1 .. Len));
         for I in 1 .. Len loop
            if Buf (I) = ASCII.LF then
               Note_Phase (Line (1 .. LLen));
               LLen := 0;
            elsif LLen < Line'Last then
               LLen := LLen + 1;
               Line (LLen) := Buf (I);
            end if;
         end loop;
      end loop;
      GNAT.Expect.Close (Descriptor, Code);
      Ada.Streams.Stream_IO.Close (File);
      OK := Code = 0;
   exception
      when others =>
         if Ada.Streams.Stream_IO.Is_Open (File) then
            Ada.Streams.Stream_IO.Close (File);
         end if;
         OK := False;
         Code := 1;
   end Spawn_With_Phase_Progress;

   --  Namespace the cached quiet-replay text under the input hash. The
   --  replay is what a user reads on a cold run (warnings, the diagnostics
   --  block, and the filtered/duplicates footers). Caching it lets a warm hit
   --  print the same findings instead of a silent "reusing prior proof" line,
   --  so a cached run and a fresh run no longer disagree about what the
   --  prover reported.
   --  The cached replay also depends on the diagnostics shape: a text replay
   --  carries the prose block, a JSON replay carries the object, a Markdown
   --  replay the table, and a JSON Lines replay one object per line. Keep
   --  them apart so a warm hit prints the shape the caller asked for.
   --  @param Input_Hash  Proof input hash.
   --  @param Format  Selected --diagnostics shape.
   --  @return The replay cache key.
   function Proof_Replay_Key
     (Input_Hash : String; Format : Types.Diagnostics_Format) return String is
   begin
      return
        "provereplay:"
        & Input_Hash
        & (case Format is
             when Types.Diagnostics_Text     => "",
             when Types.Diagnostics_Json     => ":json",
             when Types.Diagnostics_Markdown => ":md",
             when Types.Diagnostics_Jsonl    => ":jsonl");
   end Proof_Replay_Key;

   --  Render the finding detail in the shape the caller asked for. It lives
   --  outside Run_Prove so the format case adds its branches to a small
   --  function instead of the runner's cyclomatic budget.
   --  @param Format  Selected --diagnostics shape.
   --  @param Prover  Resolved prover identity, or "".
   --  @param Stats  Findings gathered from the captured stream.
   --  @param Root  Directory the finding locations are relative to.
   --  @return The selected block, or "" when there is nothing to report.
   function Render_Diagnostics
     (Format : Types.Diagnostics_Format;
      Prover : String;
      Stats  : Failure_Stats;
      Root   : String) return String is
   begin
      case Format is
         when Types.Diagnostics_Text     =>
            return
              Adacovex.Prove_Output.Diagnostics_Text (Prover, Stats, Root);

         when Types.Diagnostics_Json     =>
            return
              Adacovex.Prove_Output.Diagnostics_Json (Prover, Stats, Root);

         when Types.Diagnostics_Markdown =>
            return
              Adacovex.Prove_Output.Diagnostics_Markdown (Prover, Stats, Root);

         when Types.Diagnostics_Jsonl    =>
            return
              Adacovex.Prove_Output.Diagnostics_Jsonl (Prover, Stats, Root);
      end case;
   end Render_Diagnostics;

   procedure Run_Prove
     (Target_Dir : String;
      Opts       : Prove_Options;
      Success    : out Boolean;
      Findings   : out Failure_Stats)
   is
      Exe     : String (1 .. Types.Max_Path);
      Exe_Len : Natural := 0;
      TDir    : String (1 .. Types.Max_Path);
      TLen    : Natural := 0;
      GPR     : String (1 .. Types.Max_Path);
      GLen    : Natural := 0;
      Ident   : String (1 .. Types.Max_Path);
      ILen    : Natural := 0;
      OK      : Boolean;
      Code    : Integer;
      Args    : GNAT.OS_Lib.Argument_List (1 .. 2048);
      N       : Natural := 0;
      Jobs    : Natural := 0;
      Options : String (1 .. 512);
      OLen    : Natural := 0;

      --  Statistics of the quiet replay, which streams to the terminal
      --  (empty Out_Path). Replayed is set only after a capture was
      --  replayed, so the failure line below carries the detail only when
      --  there is any to carry.
      R_Stats  : Replay_Stats;
      Replayed : Boolean := False;

      --  The unproved findings of the same captured stream. They are
      --  gathered before the capture file is deleted and printed as one
      --  diagnostics block after the replay, so a failure names its source
      --  locations instead of only its exit code.
      F_Stats   : Failure_Stats;
      --  The prover identity the diagnostics block reports. It is the
      --  resolved identity when resolution supplied one.
      Prover_Id : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;

      --  True when proof patches were applied and gnatprove ran against the
      --  patched proof tree instead of the target itself. When set, the
      --  freshly generated gnatprove.out is copied back to the canonical
      --  <target>/obj/gnatprove/ path after a successful run so the
      --  assessment pipeline finds it.
      GPR_Patched : Boolean := False;

      --  Per-unit proof entries for this run. Every unit has its own key,
      --  so the run can report which units the cached proof covers rather
      --  than one project-wide hit or miss. The whole-run entry above stays
      --  the correctness gate: gnatprove proves the project in one
      --  invocation, so a partial unit edit still runs it.
      Units      : Adacovex.Prove_Units.Unit_Vectors.Vector;
      Unit_Hits  : Natural := 0;
      Unit_Total : Natural := 0;

      --  A non-negative count as digits (no leading space).
      --  @param N  Count to render.
      --  @return Decimal digits.
      function Img (N : Natural) return String is
      begin
         return Trim (Natural'Image (N), Ada.Strings.Left);
      end Img;

      --  The unit count stored in the whole-run hit marker. The marker
      --  carries "1|<N>"; an older "1" marker has no count and reports 0.
      --  Reading the count here keeps a warm hit from walking the tree just
      --  to print the split: the whole-run key already proves that every
      --  unit is unchanged, so the stored count is the hit count.
      --  @param Key  Whole-run proof key.
      --  @return Stored unit count, or 0 when the marker has none.
      function Cached_Unit_Count (Key : String) return Natural is
         Buf   : String (1 .. 64);
         Len   : Natural := 0;
         Found : Boolean := False;
      begin
         Adacovex.Cache.Get_Cached (Key, Buf, Len, Found);
         if not Found or else Len = 0 then
            return 0;
         end if;
         for I in 1 .. Len loop
            if Buf (I) = '|' then
               declare
                  N : Natural := 0;
               begin
                  for J in I + 1 .. Len loop
                     if Buf (J) in '0' .. '9' then
                        N :=
                          N
                          * 10
                          + Character'Pos (Buf (J))
                          - Character'Pos ('0');
                     else
                        return 0;
                     end if;
                  end loop;
                  return N;
               end;
            end if;
         end loop;
         return 0;
      end Cached_Unit_Count;

      --  Build the proof result-cache key. It must capture everything that
      --  can change the (cached) gnatprove.out: the source tree content, the
      --  .gpr, the options, AND the prover identity. Folding the prover
      --  identity in means a different gnatprove deployment (pinned version,
      --  on-PATH upgrade, or re-downloaded toolkit) can never reuse a stale
      --  proof from a previous toolkit. Stale cache entries simply miss and
      --  are transparently re-proved, so no explicit cache invalidation is
      --  needed when the toolkit changes.
      function Prove_Cache_Key return String is
      begin
         return
           "prove:"
           & Adacovex.Cache.Hash_String
               (Ident (1 .. ILen)
                & ASCII.NUL
                & Compute_Prove_Input_Hash
                    (Adacovex.Paths.Resolve
                       (Strip_Trailing_Slash (Target_Dir)),
                     Adacovex.Paths.Resolve (GPR (1 .. GLen)),
                     Options (1 .. OLen)));
      end Prove_Cache_Key;

      --  Namespace the cached gnatprove.out *content* under the input hash.
      --  Three blobs are stored per proved input: the "1" marker under the
      --  bare input hash (a cheap hit probe), the summary text under this
      --  derived key, and the SARIF under Sarif_Output_Key. A warm hit
      --  restores the artefacts the assessment pipeline and the
      --  spark-coverage report parse even when obj/gnatprove/ was wiped.
      function Proof_Output_Key (Input_Hash : String) return String is
      begin
         return "proveout:" & Input_Hash;
      end Proof_Output_Key;

      --  Namespace the cached gnatprove.sarif *content* under the input
      --  hash. The SARIF is the second artefact of a proof run: the
      --  spark-coverage report (and therefore its CI gate) reads it beside
      --  the summary, and a warm hit that restored only gnatprove.out would
      --  leave that report with no artefacts. Both artefacts are therefore
      --  cached together, and the hit marker is written only when both are
      --  cached, so a warm hit always restores the complete pair.
      function Sarif_Output_Key (Input_Hash : String) return String is
      begin
         return "provesarif:" & Input_Hash;
      end Sarif_Output_Key;

      --  Read a proof artefact from disk into Buf, returning False when the
      --  file is absent, empty, or larger than Buf. The size test is
      --  explicit rather than letting the read truncate: an artefact that
      --  does not fit the cache blob is re-proved, never served as a
      --  partial one. The file is read in fixed blocks into a small local
      --  buffer, because a blob-sized local array would double the warm
      --  path's peak stack use (the caller's Buf is already one blob long).
      function Read_Artefact
        (Path : String; Buf : out String; Len : out Natural) return Boolean
      is
         use Ada.Streams.Stream_IO;
         use type Ada.Streams.Stream_Element_Offset;
         Chunk : constant := 65_536;
         Fill  :
           Ada.Streams.Stream_Element_Array
             (0 .. Ada.Streams.Stream_Element_Offset (Chunk - 1));
         F     : File_Type;
         Size  : Natural;
      begin
         Len := 0;
         if not Ada.Directories.Exists (Path) then
            return False;
         end if;
         begin
            Size := Natural (Ada.Directories.Size (Path));
         exception
            when others =>
               return False;
         end;
         if Size = 0 or else Size > Buf'Length then
            return False;
         end if;
         Open (F, In_File, Path);
         loop
            declare
               --  Start below Fill so the end-of-file case (a Last under
               --  Fill'First) is distinguishable from a full block.
               Last : Ada.Streams.Stream_Element_Offset := Fill'First - 1;
               Got  : Natural := 0;
            begin
               begin
                  Read (F, Fill, Last);
               exception
                  when End_Error =>
                     --  End of file: no further elements.
                     null;
                  when others =>
                     --  A read that cannot complete still delivers the
                     --  elements it placed in Fill, so keep whatever Last
                     --  reports and let the bounds test below decide.
                     null;
               end;
               --  Only a Last inside Fill carries data: the end of the
               --  file is reported either as End_Error or as a Last below
               --  the first index.
               if Last >= Fill'First and then Last <= Fill'Last then
                  Got := Natural (Last - Fill'First) + 1;
               end if;
               exit when Got = 0;
               for I in 0 .. Got - 1 loop
                  Len := Len + 1;
                  Buf (Len) :=
                    Character'Val
                      (Fill (Ada.Streams.Stream_Element_Offset (I)));
               end loop;
               --  A block short of Fill'Last means the file ended inside
               --  it, so the next read would only report the same end.
               exit when Last < Fill'Last;
            end;
            exit when Len >= Buf'Length;
         end loop;
         Close (F);
         return Len > 0;
      exception
         when others =>
            if Is_Open (F) then
               Close (F);
            end if;
            return False;
      end Read_Artefact;

      --  Write a cached artefact back to Path. Returns False when the file
      --  cannot be written; the caller then falls through to a real
      --  gnatprove run instead of claiming a warm hit over a missing
      --  artefact.
      function Write_Artefact
        (Path : String; Blob : String; BLen : Natural) return Boolean
      is
         use Ada.Streams.Stream_IO;
         F   : File_Type;
         SEA :
           Ada.Streams.Stream_Element_Array
             (0 .. Ada.Streams.Stream_Element_Offset (BLen - 1));
      begin
         for I in 1 .. BLen loop
            SEA (Ada.Streams.Stream_Element_Offset (I - 1)) :=
              Ada.Streams.Stream_Element (Character'Pos (Blob (I)));
         end loop;
         Create (F, Out_File, Path);
         Write (F, SEA);
         Close (F);
         return True;
      exception
         when others =>
            if Is_Open (F) then
               Close (F);
            end if;
            return False;
      end Write_Artefact;

      --  True when a gnatprove.out text carries a summary row with a
      --  non-zero Unproved column. A summary like that must never be
      --  served from the cache: gnatprove exits 0 on solver timeouts (the
      --  "not proved" rows stay in the output), so a run interrupted or
      --  degraded by a partial session can store a bad summary under an
      --  input hash that a later healthy run shares. Serving it would
      --  silently downgrade the assessment (observed as Silver/15-unproved
      --  after a killed level-4 session). Such a blob is dropped on hit.
      --  @param Blob  Cached gnatprove.out text (first BLen characters).
      --  @param BLen  Blob length.
      --  @return True when the blob's Total row reports unproved VCs.
      function Summary_Has_Unproved
        (Blob : String; BLen : Natural) return Boolean
      is
         Line_Start : Positive := Blob'First;
         Line_End   : Natural;
      begin
         --  Bounded scan: the summary table sits in the first ~30 lines of
         --  gnatprove.out, so the loop stops at the first blank line after
         --  the Total row (or after 200 lines, whichever comes first).
         for Line_Num in 1 .. 200 loop
            exit when Line_Start > Blob'First + BLen - 1;
            Line_End := Line_Start;
            while Line_End < Blob'First + BLen - 1
              and then Blob (Line_End) /= ASCII.LF
            loop
               Line_End := Line_End + 1;
            end loop;
            declare
               Row : constant String := Blob (Line_Start .. Line_End - 1);
            begin
               if Row'Length >= 5
                 and then Row (Row'First .. Row'First + 4) = "Total"
               then
                  --  The Total row is "Total | Flow | Provers | Justified
                  --  | Unproved". A healthy all-proved row ends with "."
                  --  in the Unproved column; any number there is unproved.
                  return
                    Adacovex.Parsers.GNATprove.Total_Row_Unproved (Row) > 0;
               end if;
            end;
            exit when Line_End >= Blob'First + BLen - 1;
            Line_Start := Line_End + 1;
         end loop;
         return False;
      end Summary_Has_Unproved;

      --  Write the cached proof artefacts back to the canonical path the
      --  assessment pipeline and the spark-coverage report parse
      --  (<target>/obj/gnatprove/gnatprove.out and its gnatprove.sarif
      --  sibling). Returns True only when the complete pair now sits under
      --  obj/gnatprove/. Returns False when either blob is missing,
      --  oversized, poisoned (the summary reports unproved VCs), or a write
      --  fails: the caller must then fall through to a real gnatprove run
      --  instead of claiming a warm hit, because absent artefacts would
      --  leave the pipeline at Stone/0-VC and the spark-coverage gate with
      --  nothing to read.
      function Restore_Proof_Output
        (Dir : String; Input_Hash : String) return Boolean
      is
         Blob      : String (1 .. Adacovex.Cache.Max_Cache_Blob);
         BLen      : Natural := 0;
         Found     : Boolean := False;
         Proof_Dir : constant String :=
           Strip_Trailing_Slash (Dir) & "/obj/gnatprove";
         --  Replace the artefact at Path with Blob. The directory is
         --  created on the first write and an existing file is removed
         --  first, so a partial file from an interrupted run never survives
         --  as a truncated artefact.
         function Put (Name : String) return Boolean is
         begin
            Ada.Directories.Create_Path (Proof_Dir);
            if Ada.Directories.Exists (Proof_Dir & "/" & Name) then
               Ada.Directories.Delete_File (Proof_Dir & "/" & Name);
            end if;
            return Write_Artefact (Proof_Dir & "/" & Name, Blob, BLen);
         exception
            when others =>
               return False;
         end Put;
      begin
         Adacovex.Cache.Get_Cached
           (Proof_Output_Key (Input_Hash), Blob, BLen, Found);
         if not Found or else BLen = 0 then
            return False;
         end if;
         --  Cache-poison guard: a stored summary that itself reports
         --  unproved VCs comes from a degraded run (solver timeouts kept
         --  gnatprove's exit code 0). Drop the poisoned blobs -- the hit
         --  marker, the summary, and its SARIF sibling -- so the caller
         --  falls through to a real gnatprove run instead of serving the
         --  bad proof. The freshly run prover then overwrites the store
         --  with a healthy artefact pair under the same input hash.
         if Summary_Has_Unproved (Blob, BLen) then
            declare
               OK : Boolean := False;
            begin
               Adacovex.Cache.Delete (Input_Hash, OK);
               Adacovex.Cache.Delete (Proof_Output_Key (Input_Hash), OK);
               Adacovex.Cache.Delete (Sarif_Output_Key (Input_Hash), OK);
            end;
            Ada.Text_IO.Put_Line
              ("  cache:     stored summary reports unproved VCs --"
               & " discarding it and re-proving");
            return False;
         end if;
         if not Put ("gnatprove.out") then
            return False;
         end if;

         --  The SARIF is restored into the same buffer: the two artefacts
         --  are never needed at once, so one blob-sized buffer serves both
         --  and the peak stack use of the warm path is unchanged.
         BLen := 0;
         Adacovex.Cache.Get_Cached
           (Sarif_Output_Key (Input_Hash), Blob, BLen, Found);
         if not Found or else BLen = 0 then
            --  A cache written before the SARIF was cached carries the
            --  summary alone. Drop the pair so the next run re-proves once
            --  and caches the complete artefact set.
            declare
               OK : Boolean := False;
            begin
               Adacovex.Cache.Delete (Input_Hash, OK);
               Adacovex.Cache.Delete (Proof_Output_Key (Input_Hash), OK);
               Adacovex.Cache.Delete (Sarif_Output_Key (Input_Hash), OK);
            end;
            return False;
         end if;
         return Put ("gnatprove.sarif");
      end Restore_Proof_Output;
   begin
      --  A run that returns before the concise capture (a failed resolution,
      --  a warm cache hit, or a patched-tree error) collected no finding.
      Findings := F_Stats;
      Resolve_GNATprove
        (Target_Dir,
         Ada.Strings.Unbounded.To_String (Opts.GNATprove_Version),
         Exe,
         Exe_Len,
         TDir,
         TLen,
         Ident,
         ILen,
         OK);
      if not OK then
         Success := False;
         return;
      end if;
      --  Keep the resolved identity for the diagnostics block: a failure
      --  report states which prover produced the result.
      Prover_Id :=
        Ada.Strings.Unbounded.To_Unbounded_String (Ident (1 .. ILen));

      Find_Root_GPR (Target_Dir, GPR, GLen, OK);
      if not OK then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "  ERROR: no root .gpr project file found in " & Target_Dir);
         Success := False;
         return;
      end if;

      --  Proof patches (SPARK aspects carried by .adacovex/patches files)
      --  make the vendored specs part of the proof: build a patched copy of
      --  the target tree (with the merged specs in place) and run gnatprove
      --  against the copy's root project. The copy lives under the
      --  target's obj/ (excluded from scanning and hashing) and preserves
      --  the original project structure exactly, so the target's own units
      --  analyse identically -- only the patched vendored specs differ.
      --  A target with no proof patches is proved against its own tree as
      --  before.
      declare
         PCount : constant Natural :=
           Adacovex.Prove_Patch.Count_Proof_Patches (Target_Dir);
      begin
         if PCount > 0 then
            declare
               CDir  : String (1 .. Types.Max_Path);
               CDLen : Natural := 0;
               CGPR  : String (1 .. Types.Max_Path);
               CGLen : Natural := 0;
            begin
               Adacovex.Prove_Patch.Build_Patched_Copy
                 (Target_Dir, GPR (1 .. GLen), CDir, CDLen, CGPR, CGLen, OK);
               if not OK then
                  Ada.Text_IO.Put_Line
                    (Ada.Text_IO.Standard_Error,
                     "  ERROR: could not build the patched proof tree for"
                     & " proof patches under .adacovex/patches/");
                  Success := False;
                  return;
               end if;
               Ada.Text_IO.Put_Line
                 ("  proof patches:"
                  & Natural'Image (PCount)
                  & " vendored source(s) patched (proof tree: "
                  & CDir (1 .. CDLen)
                  & ")");
               GLen := CGLen;
               for I in 1 .. CGLen loop
                  GPR (I) := CGPR (I);
               end loop;
               GPR_Patched := True;
            end;
         end if;
      end;

      --  Resolve the parallelism. Default (Opts.Jobs < 0) uses
      --  max(1, cores-2) on a developer machine but all cores inside CI;
      --  --jobs=0 means all cores; --jobs=N pins N processes. The chosen
      --  basis is printed so the run is auditable ("which check is
      --  justified" by the environment).
      Jobs :=
        Adacovex.CPUs.Resolve_Jobs (Opts.Jobs, Adacovex.CPUs.Is_Running_In_CI);
      Copy_To (Options, OLen, Build_Option_String (Opts, Jobs));
      Ada.Text_IO.Put_Line ("  gnatprove: " & Exe (1 .. Exe_Len));
      Ada.Text_IO.Put_Line ("  project:   " & GPR (1 .. GLen));
      Ada.Text_IO.Put_Line ("  options:   " & Options (1 .. OLen));
      Ada.Text_IO.Put_Line
        ("  jobs:      "
         & Adacovex.CPUs.Jobs_Justification
             (Opts.Jobs,
              Adacovex.CPUs.Detect_Core_Count,
              Adacovex.CPUs.Is_Running_In_CI));

      --  Result-cache short-circuit: if the exact set of inputs (source tree
      --  content + .gpr + options) has been proved before, restore the prior
      --  artefacts instead of re-running the prover. This is the single
      --  biggest CI speedup: an unchanged project serves the proof from disk.
      --  The cached blobs carry the artefact contents themselves (stored
      --  after a successful run, below), so a warm hit rebuilds both
      --  gnatprove.out (the summary the assessment pipeline parses) and
      --  gnatprove.sarif (the per-check report the spark-coverage gate
      --  reads) even when obj/gnatprove/ was wiped -- without the restore, a
      --  warm hit on a wiped tree left Stone/0-VC output, a failing
      --  assessment, and a spark-coverage gate with no artefacts to read.
      if Opts.Cache then
         declare
            In_Hash : constant String := Prove_Cache_Key;
            Hit     : Boolean := Adacovex.Cache.Exists (In_Hash);
         begin
            if Hit then
               if Restore_Proof_Output (Target_Dir, In_Hash) then
                  declare
                     Warm_Units : constant Natural :=
                       Cached_Unit_Count (In_Hash);
                  begin
                     if Warm_Units > 0 then
                        Ada.Text_IO.Put_Line
                          ("  cache:     gnatprove inputs unchanged --"
                           & " reusing prior proof (proof artefacts served"
                           & " from cache,"
                           & Img (Warm_Units)
                           & "/"
                           & Img (Warm_Units)
                           & " unit(s) hit)");
                     else
                        Ada.Text_IO.Put_Line
                          ("  cache:     gnatprove inputs unchanged --"
                           & " reusing prior proof (proof artefacts served"
                           & " from cache)");
                     end if;
                  end;
                  --  Print the diagnostics the original run reported, so a
                  --  warm hit and a cold run tell the same story. The text
                  --  is cached without colour; the printer colours it here.
                  if Opts.Suppress_Warnings then
                     Adacovex.Prove_Output.Print_Cached_Replay
                       (Proof_Replay_Key (In_Hash, Opts.Diagnostics));
                  end if;
                  if Opts.Show_Coverage then
                     Report_Coverage (Target_Dir);
                  end if;
                  Success := True;
                  return;
               end if;
               --  The cached artefacts were missing, poisoned, or could
               --  not be written back. The hit marker (if any) is already
               --  gone, so fall through to a real gnatprove run: a warm
               --  claim over missing artefacts would leave the pipeline
               --  parsing nothing and reporting Stone/0-VC, and the
               --  spark-coverage report with nothing to read.
               Ada.Text_IO.Put_Line
                 ("  cache:     cached proof artefacts incomplete"
                  & " -- running gnatprove");
            end if;
            --  Only a re-prove needs the per-unit split. Enumerating here
            --  (rather than before the whole-run check) keeps a warm hit at
            --  the cost of one marker read instead of a tree walk.
            Adacovex.Prove_Units.Enumerate
              (Target_Dir, Options (1 .. OLen), Ident (1 .. ILen), Units);
            Unit_Total := Natural (Units.Length);
            Adacovex.Prove_Units.Count_Hits (Units, Unit_Hits);
            if Unit_Total > 0 and then Unit_Hits < Unit_Total then
               Ada.Text_IO.Put_Line
                 ("  proof cache:"
                  & Img (Unit_Hits)
                  & "/"
                  & Img (Unit_Total)
                  & " unit(s) hit,"
                  & Img (Unit_Total - Unit_Hits)
                  & " changed -- running gnatprove for the project proof");
            end if;
         end;
      end if;

      --  Resolve_GNATprove always returns a directly-executable gnatprove binary
      --  (the `alr get` deployment path runs the deployed binary itself, never
      --  the alr wrapper), so there is exactly one spawn shape. Prepend the
      --  toolkit bin dir to PATH so gnatprove finds its solvers
      --  (Z3/CVC5/Alt-Ergo), which live in the deployment's bin/libexec dirs.
      if TLen > 0 then
         declare
            Old_Path : String_Access := GNAT.OS_Lib.Getenv ("PATH");
            New_Path : constant String :=
              TDir (1 .. TLen)
              & GNAT.OS_Lib.Path_Separator
              & (if Old_Path = null then "" else Old_Path.all);
         begin
            GNAT.OS_Lib.Setenv ("PATH", New_Path);
            Free (Old_Path);
         end;
      end if;

      Args (1) := new String'("-P");
      Args (2) := new String'(GPR (1 .. GLen));
      N := 2;
      Append_Option_Tokens (Args, N, Options (1 .. OLen));

      --  Per-file proof opt-outs (no-covex-spark-proof / no-covex-analysis
      --  markers in a file's leading comment block): when any unit file of
      --  the project opts out, gnatprove runs with -u plus every project
      --  unit except the opted-out ones, so their checks never appear in
      --  the output and never count against the proof metrics. The marker
      --  lives in the file's content, which is part of the prove input
      --  hash, so a cache hit always reflects the current opt-out set.
      --  A project whose Source_Dirs attribute is not literal (variables
      --  or concatenation) cannot be enumerated safely: gnatprove rejects
      --  -u paths outside the project, so such a project is proved whole
      --  with a warning instead of guessing membership.
      declare
         Opt_Parsed  : Boolean := False;
         Opt_Applied : Boolean := False;
         Opt_Count   : Natural := 0;
         Inc_Count   : Natural := 0;
      begin
         Append_Unit_List
           (GPR (1 .. GLen),
            Args,
            N,
            Opt_Parsed,
            Opt_Applied,
            Opt_Count,
            Inc_Count);
         if not Opt_Parsed then
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "  Warning: .gpr Source_Dirs is not a plain literal list; "
               & "per-file no-covex-spark-proof opt-outs were not applied "
               & "(the project is proved whole)");
         elsif Opt_Applied then
            Ada.Text_IO.Put_Line
              ("  proof opt-outs:"
               & Natural'Image (Opt_Count)
               & " unit file(s) excluded from this proof run ("
               & Natural'Image (Inc_Count)
               & " analysed)");
         end if;
      end;
      if Opts.Suppress_Warnings then
         --  Capture gnatprove's combined output, replay it to stdout with
         --  the configured suppression sets (default: the
         --  [info-unrolling-inlining] blocks) filtered out, then remove the
         --  capture file. The summary / check results always pass through
         --  -- only the benign info notices are hidden. Output appears
         --  once the run finishes (no live tail) -- quiet is the default
         --  for local runs, never for --verbose or CI (which passes
         --  --verbose).
         --  The capture file lives in the system temp directory with a
         --  PID-suffixed name (GNAT.OS_Lib.Create_Temp_File would drop a
         --  GNAT-TEMP-*.TMP in the current directory instead, which leaks
         --  into the project tree on interrupted runs).
         declare
            Pid     : constant Integer :=
              GNAT.OS_Lib.Pid_To_Integer (GNAT.OS_Lib.Current_Process_Id);
            Pid_Img : constant String := Integer'Image (Pid);
            Tmp     : constant String :=
              Adacovex.CPUs.Get_Temp_Directory
              & "/adacovex-prove-output-"
              & Pid_Img (2 .. Pid_Img'Last)
              & ".tmp";
         begin
            if Adacovex.Progress.Enabled then
               Spawn_With_Phase_Progress
                 (Exe (1 .. Exe_Len), Args (1 .. N), Tmp, OK, Code);
               Adacovex.Progress.Finish;
            else
               Spawn
                 (Exe (1 .. Exe_Len),
                  Args (1 .. N),
                  Tmp,
                  OK,
                  Code,
                  Err_To_Out => True);
            end if;
            if Ada.Directories.Exists (Tmp) then
               declare
                  Tmp_Replay : constant String := Tmp & ".replay";
               begin
                  --  Replay into a file first, so the same plain text can be
                  --  printed now and cached under the proof input hash. A
                  --  later warm hit prints it unchanged.
                  Replay_Suppressed
                    (Tmp,
                     Ada.Strings.Unbounded.To_String (Opts.Suppress_Sets),
                     Tmp_Replay,
                     R_Stats);
                  Replayed := True;
                  --  The captured stream is still on disk: gather the
                  --  unproved findings from it, then report them as their
                  --  own block. The replay above already carries the raw
                  --  check lines with their code excerpts, so the block adds
                  --  the prover identity, the source locations, and the fix
                  --  hint.
                  Collect_Failures
                    (Tmp,
                     F_Stats,
                     Strip_Trailing_Slash (Target_Dir)
                     & "/obj/gnatprove/gnatprove.out");
                  --  Publish the findings to the caller, which the autofix
                  --  pass reads after the run.
                  Findings := F_Stats;
                  Adacovex.Prove_Output.Append_Text
                    (Tmp_Replay,
                     Render_Diagnostics
                       (Opts.Diagnostics,
                        Ada.Strings.Unbounded.To_String (Prover_Id),
                        F_Stats,
                        Target_Dir));
                  --  Print the replay (coloured per severity), then cache
                  --  the plain text so a warm hit can print it again.
                  Adacovex.Prove_Output.Print_Replay_File (Tmp_Replay);
                  if Opts.Cache and then Code = 0 then
                     Adacovex.Prove_Output.Cache_Replay
                       (Proof_Replay_Key (Prove_Cache_Key, Opts.Diagnostics),
                        Tmp_Replay);
                  end if;
                  Adacovex.Prove_Output.Emit_Annotations (F_Stats);
                  declare
                     Del_OK : Boolean;
                  begin
                     GNAT.OS_Lib.Delete_File (Tmp, Del_OK);
                     GNAT.OS_Lib.Delete_File (Tmp_Replay, Del_OK);
                  end;
               end;
            end if;
         end;
      else
         Spawn (Exe (1 .. Exe_Len), Args (1 .. N), "/dev/stdout", OK, Code);
      end if;
      for I in 1 .. N loop
         GNAT.OS_Lib.Free (Args (I));
      end loop;

      if OK and then Code = 0 then
         Success := True;
         --  The patched proof tree generated the artefacts; copy them to the
         --  canonical <target>/obj/gnatprove/ path the assessment pipeline
         --  and the spark-coverage report parse (the copy itself lives under
         --  the target's obj/ and is never scanned or hashed). Both files
         --  move: the summary alone would leave the spark-coverage gate with
         --  no artefacts to read, exactly as a warm cache hit over only the
         --  summary did.
         if GPR_Patched then
            declare
               --  The proof artefacts live in the patched tree's own object
               --  dir: <copy>/obj/gnatprove/<file> (the copy's root project
               --  path is <copy>/<basename>.gpr).
               Dir_Part : constant String := "obj/gnatprove/";
               Prefix   : Natural := GLen;
               Src_Out  : String (1 .. Types.Max_Path);
               Src_Len  : Natural;

               --  Copy one proof artefact to the canonical path. The name
               --  arrives as an unconstrained String, so no padded literal
               --  and no name width stand between the caller and the bound
               --  check: every artefact takes the same one bound, Max_Path.
               --  @param Name  Artefact file name (for example gnatprove.out).
               procedure Copy_Artefact (Name : String) is
               begin
                  --  An over-long path is reported, never truncated.
                  if Prefix + Dir_Part'Length + Name'Length > Src_Out'Length
                  then
                     Ada.Text_IO.Put_Line
                       (Ada.Text_IO.Standard_Error,
                        "  ERROR: patched proof tree path exceeds"
                        & " Max_Path; cannot copy "
                        & Name);
                     return;
                  end if;
                  Src_Len := Prefix;
                  for I in 1 .. Prefix - 1 loop
                     Src_Out (I) := GPR (I);
                  end loop;
                  Src_Out (Src_Len) := '/';
                  for I in Dir_Part'Range loop
                     Src_Len := Src_Len + 1;
                     Src_Out (Src_Len) := Dir_Part (I);
                  end loop;
                  for I in Name'Range loop
                     Src_Len := Src_Len + 1;
                     Src_Out (Src_Len) := Name (I);
                  end loop;
                  declare
                     C1 : Boolean;
                     C2 : Integer;
                  begin
                     Run_Command
                       ((new String'("-c"),
                         new String'
                           ("mkdir -p '"
                            & Target_Dir
                            & "/obj/gnatprove' && cp -f '"
                            & Src_Out (1 .. Src_Len)
                            & "' '"
                            & Target_Dir
                            & "/obj/gnatprove/"
                            & Name
                            & "'")),
                        "/dev/null",
                        C1,
                        C2);
                     if not C1 or else C2 /= 0 then
                        Ada.Text_IO.Put_Line
                          (Ada.Text_IO.Standard_Error,
                           "  ERROR: could not copy the proof result to "
                           & Target_Dir
                           & "/obj/gnatprove/"
                           & Name);
                     end if;
                  end;
               end Copy_Artefact;
            begin
               while Prefix > 1 and then GPR (Prefix) /= '/' loop
                  Prefix := Prefix - 1;
               end loop;
               Copy_Artefact ("gnatprove.out");
               Copy_Artefact ("gnatprove.sarif");
            end;
         end if;
         if Opts.Cache then
            declare
               In_Hash   : constant String := Prove_Cache_Key;
               OK2       : Boolean;
               Unit_Ct   : Natural := 0;
               Buf       : String (1 .. Adacovex.Cache.Max_Cache_Blob);
               Len       : Natural := 0;
               Proof_Dir : constant String :=
                 Strip_Trailing_Slash (Target_Dir) & "/obj/gnatprove";
               Out_Ok    : Boolean;
               Sarif_Ok  : Boolean;
            begin
               --  Cache both artefacts of the run -- gnatprove.out and
               --  gnatprove.sarif -- under keys derived from the input
               --  hash. A later warm hit (possibly on a tree whose
               --  obj/gnatprove/ was wiped) then restores the complete
               --  artefact set: the summary the assessment pipeline parses
               --  and the SARIF the spark-coverage report and its CI gate
               --  read. The hit marker is written only when both blobs
               --  were cached, so a marker can no longer promise an
               --  artefact pair the store does not hold (a run whose SARIF
               --  exceeds the blob cap is re-proved rather than served as
               --  a partial hit).
               Out_Ok :=
                 Read_Artefact (Proof_Dir & "/gnatprove.out", Buf, Len);
               if Out_Ok then
                  Adacovex.Cache.Store
                    (Proof_Output_Key (In_Hash), Buf (1 .. Len), OK2);
                  Out_Ok := OK2;
               end if;
               Sarif_Ok :=
                 Read_Artefact (Proof_Dir & "/gnatprove.sarif", Buf, Len);
               if Sarif_Ok then
                  Adacovex.Cache.Store
                    (Sarif_Output_Key (In_Hash), Buf (1 .. Len), OK2);
                  Sarif_Ok := OK2;
               end if;
               if Out_Ok and then Sarif_Ok then
                  --  Record every unit's marker only after the complete
                  --  artefact pair is cached, so a unit hit always names
                  --  a proof whose summary and SARIF are both present. The
                  --  run marker carries the stored count, so a warm hit can
                  --  report the split without walking the tree.
                  Adacovex.Prove_Units.Store (Units, Unit_Ct);
                  Adacovex.Cache.Store (In_Hash, "1|" & Img (Unit_Ct), OK2);
                  if OK2 then
                     Ada.Text_IO.Put_Line
                       ("  cache:     gnatprove result cached for these inputs"
                        & " ("
                        & Img (Unit_Ct)
                        & "/"
                        & Img (Unit_Total)
                        & " unit(s) recorded)");
                  end if;
               end if;
            end;
         end if;
         --  The coverage summary describes the proof, not the cache: it is
         --  printed for every successful run, including --no-cache.
         if Opts.Show_Coverage then
            Report_Coverage (Target_Dir);
         end if;
      else
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "  ERROR: gnatprove exited with code"
            & Integer'Image (Code)
            & Failure_Detail (Replayed, R_Stats));
         Success := False;
      end if;
   end Run_Prove;

   --  Report the availability of a VCS command-line tool on PATH (used by
   --  Run_Status's vcs section): "found (/path)" or "not found".
   procedure Status_VCS_Row (Label : String; Tool : String) is
      Exe : String_Access := Locate_Exec_On_Path (Tool);
   begin
      if Exe /= null then
         Ada.Text_IO.Put_Line
           ("    "
            & Label
            & (1 .. (19 - Label'Length) => ' ')
            & "found ("
            & Exe.all
            & ")");
         Free (Exe);
      else
         Ada.Text_IO.Put_Line
           ("    " & Label & (1 .. (19 - Label'Length) => ' ') & "not found");
      end if;
   end Status_VCS_Row;

   --  Gathered status-report data, shared by the human text report
   --  (Run_Status), the JSON export (Export_Status) and the key=value
   --  metrics report (Run_Status_Metrics) so the three outputs never
   --  drift. String fields are fixed buffers + a length (0 = empty).
   type VCS_Tool_Flags is array (1 .. 7) of Boolean;
   type Status_Data is record
      Target           : String (1 .. Types.Max_Path) := (others => ' ');
      Target_Len       : Natural := 0;
      Alr              : String (1 .. Types.Max_Path) := (others => ' ');
      Alr_Len          : Natural := 0;   --  0 = not found on PATH
      Declared         : Boolean := False;
      Pin              : String (1 .. Types.Max_Path) := (others => ' ');
      Pin_Len          : Natural := 0;
      Gnatprove        : String (1 .. Types.Max_Path) := (others => ' ');
      Gnatprove_Ln     : Natural := 0;   --  0 = not found on PATH
      Cached           : Boolean := False;
      Cached_Dir       : String (1 .. Types.Max_Path) := (others => ' ');
      Cached_Len       : Natural := 0;
      Cores            : Natural := 1;
      In_CI            : Boolean := False;
      --  VCS command-line tool availability on PATH in this fixed order:
      --  git, hg, svn, fossil, jj, mandb (man-db indexer), makewhatis
      --  (mandoc indexer).
      VCS_Tool         : VCS_Tool_Flags := (others => False);
      Repo_Kind        : String (1 .. 64) := (others => ' ');
      Repo_Len         : Natural := 0;   --  0 = none detected
      Repo_Tool        : String (1 .. 64) := (others => ' ');
      Repo_Tool_Ln     : Natural := 0;
      Repo_Note        : Boolean :=
        False;  --  target repo tool missing on PATH
      Needs_Alr        : Boolean := False;  --  manifest pin or global pin set
      Alr_Ok           : Boolean := True;
      OK               : Boolean := False;  --  overall usable verdict
      --  Effective display timezone (--tz / --timezone override, else the
      --  operating system's zone) and how many dated release changelogs the
      --  target carries under docs/changelogs.
      Time_Zone        : Adacovex.Timezones.Timezone_Info;
      Dated_Changelogs : Natural := 0;
      --  How adacovex itself is installed on this machine, and the path
      --  of the running binary (0 = unresolvable). The SBOM classifies a
      --  project's reference to adacovex by the same method.
      Install_Method   : Adacovex.Install.Install_Method :=
        Adacovex.Install.On_Path;
      Install_Path     : String (1 .. Types.Max_Path) := (others => ' ');
      Install_Len      : Natural := 0;
   end record;

   --  Fill a Status_Data record by probing PATH, the target manifest, the
   --  global pin, and the toolkit cache. Never deploys or downloads
   --  anything (same contract as Run_Status).
   --  Resolve the display timezone: --tz=local opts into the operator's
   --  wall-clock timezone; any other explicit spec is parsed; otherwise the
   --  default is UTC+0.
   function Effective_TZ
     (TZ_Spec : String) return Adacovex.Timezones.Timezone_Info
   is
      Info : Adacovex.Timezones.Timezone_Info;
      OK   : Boolean;
   begin
      if Adacovex.Timezones.Is_Local_Spec (TZ_Spec) then
         return Adacovex.Timezones.Default_Local;
      elsif TZ_Spec'Length > 0 then
         Adacovex.Timezones.Parse (TZ_Spec, Info, OK);
         if OK then
            return Info;
         end if;
      end if;
      return Adacovex.Timezones.Default;
   end Effective_TZ;

   --  Count the dated release-changelog files under Dir/changelogs: every
   --  docs/changelogs/adacovex-*.md file represents one dated release entry.
   function Count_Dated_Changelogs (Dir : String) return Natural is
      use Ada.Directories;
      Search : Search_Type;
      Ent    : Directory_Entry_Type;
      N      : Natural := 0;
   begin
      if not Exists (Dir & "/docs/changelogs") then
         return 0;
      end if;
      Start_Search (Search, Dir & "/docs/changelogs", "*");
      while More_Entries (Search) loop
         Get_Next_Entry (Search, Ent);
         declare
            Nm : constant String := Simple_Name (Ent);
         begin
            if Kind (Ent) = Ordinary_File
              and then Nm'Length > 9
              and then Nm (Nm'First .. Nm'First + 8) = "adacovex-"
              and then Nm (Nm'Last - 2 .. Nm'Last) = ".md"
            then
               N := N + 1;
            end if;
         end;
      end loop;
      End_Search (Search);
      return N;
   exception
      when others =>
         End_Search (Search);
         return 0;
   end Count_Dated_Changelogs;

   procedure Gather_Status
     (Target_Dir : String; TZ_Spec : String; S : out Status_Data)
   is
      Exe   : String_Access;
      T     : constant String := Strip_Trailing_Slash (Target_Dir);
      Kind  : constant Adacovex.VCS.VCS_Kind := Adacovex.VCS.Detect (T);
      Names : constant array (1 .. 7) of String (1 .. 12) :=
        ("git" & 9 * " ",
         "hg" & 10 * " ",
         "svn" & 9 * " ",
         "fossil" & 6 * " ",
         "jj" & 10 * " ",
         "mandb" & 7 * " ",
         "makewhatis" & 2 * " ");
      Lens  : constant array (1 .. 7) of Natural := (3, 2, 3, 6, 2, 5, 10);
      KName : constant String := Adacovex.VCS.To_String (Kind);
      Need  : constant String := Adacovex.VCS.Tool_Name (Kind);
   begin
      S := (others => <>);
      S.Target_Len := T'Length;
      for I in 1 .. T'Length loop
         S.Target (I) := T (T'First + I - 1);
      end loop;
      S.Declared := Manifest_Declares_GNATprove (T);
      declare
         Pin : constant String := Global_GNATprove_Pin;
      begin
         S.Pin_Len := Pin'Length;
         for I in 1 .. Pin'Length loop
            S.Pin (I) := Pin (Pin'First + I - 1);
         end loop;
      end;
      S.Needs_Alr := S.Declared or else S.Pin_Len > 0;

      Exe := Locate_Exec_On_Path ("alr");
      if Exe /= null then
         S.Alr_Len := Exe.all'Length;
         for I in 1 .. Exe.all'Length loop
            S.Alr (I) := Exe.all (Exe.all'First + I - 1);
         end loop;
         Free (Exe);
      end if;
      Exe := Locate_Exec_On_Path ("gnatprove");
      if Exe /= null then
         S.Gnatprove_Ln := Exe.all'Length;
         for I in 1 .. Exe.all'Length loop
            S.Gnatprove (I) := Exe.all (Exe.all'First + I - 1);
         end loop;
         Free (Exe);
      end if;
      Find_Deployed_GNATprove
        (Toolkit_Cache, "", S.Cached_Dir, S.Cached_Len, S.Cached);
      S.Cores := Adacovex.CPUs.Detect_Core_Count;
      S.In_CI := Adacovex.CPUs.Is_Running_In_CI;
      for I in 1 .. 7 loop
         Exe := Locate_Exec_On_Path (Names (I) (1 .. Lens (I)));
         S.VCS_Tool (I) := Exe /= null;
         if Exe /= null then
            Free (Exe);
         end if;
      end loop;
      if KName'Length > 0 then
         S.Repo_Len := KName'Length;
         for I in 1 .. KName'Length loop
            S.Repo_Kind (I) := KName (KName'First + I - 1);
         end loop;
      end if;
      if Need'Length > 0 and then S.Repo_Len > 0 then
         S.Repo_Tool_Ln := Need'Length;
         for I in 1 .. Need'Length loop
            S.Repo_Tool (I) := Need (Need'First + I - 1);
         end loop;
         Exe := Locate_Exec_On_Path (Need);
         if Exe = null then
            S.Repo_Note := True;
         else
            Free (Exe);
         end if;
      end if;
      S.Alr_Ok := S.Alr_Len > 0 or else not S.Needs_Alr;
      S.OK :=
        (S.Gnatprove_Ln > 0
         or else S.Cached
         or else S.Declared
         or else S.Pin_Len > 0)
        and then S.Alr_Ok;
      S.Time_Zone := Effective_TZ (TZ_Spec);
      S.Dated_Changelogs := Count_Dated_Changelogs (T);
      S.Install_Method := Adacovex.Install.Detect;
      declare
         P : constant String := Adacovex.Install.Self_Path;
      begin
         S.Install_Len := P'Length;
         if S.Install_Len > S.Install_Path'Last then
            S.Install_Len := S.Install_Path'Last;
         end if;
         for I in 1 .. S.Install_Len loop
            S.Install_Path (I) := P (P'First + I - 1);
         end loop;
      end;
   end Gather_Status;

   procedure Run_Status
     (Target_Dir : String; TZ_Spec : String; Success : out Boolean)
   is
      S : Status_Data;
   begin
      Gather_Status (Target_Dir, TZ_Spec, S);

      Ada.Text_IO.Put_Line
        (Adacovex.Ansi.Bold ("adacovex v" & Adacovex.Version & " status"));
      Ada.Text_IO.Put_Line
        ("  target:             "
         & Adacovex.Paths.Display (S.Target (1 .. S.Target_Len)));
      --  Installation method of the running binary: which installation
      --  the command on PATH came from, and where it lives.
      Ada.Text_IO.Put_Line
        ("  adacovex install:   "
         & Adacovex.Install.To_String (S.Install_Method)
         & (if S.Install_Len > 0
            then
              " ("
              & Adacovex.Paths.Display (S.Install_Path (1 .. S.Install_Len))
              & ")"
            else ""));

      --  Locale/time: the effective timezone, the current wall-clock date and
      --  time in that zone, and how many dated release changelogs the target
      --  carries under docs/changelogs.
      Ada.Text_IO.Put_Line
        ("  timezone:           "
         & (if S.Time_Zone.Display_Len > 0
            then S.Time_Zone.Display (1 .. S.Time_Zone.Display_Len)
            else "UTC"));
      Ada.Text_IO.Put_Line
        ("  date/time:          " & Adacovex.Timezones.Now_Text (S.Time_Zone));
      Ada.Text_IO.Put_Line
        ("  dated changelogs:   "
         & Natural'Image (S.Dated_Changelogs)
         & (if S.Dated_Changelogs = 1
            then " release entry"
            else " release entries"));

      --  Alire: only required when the manifest or a global pin drives the
      --  `alr -n get` deployment path; otherwise gnatprove on PATH / cache
      --  suffices.
      if S.Alr_Len > 0 then
         Ada.Text_IO.Put_Line
           ("  alire:              installed ("
            & S.Alr (1 .. S.Alr_Len)
            & ")");
      else
         Ada.Text_IO.Put_Line
           ("  alire:              NOT FOUND on PATH"
            & (if S.Needs_Alr
               then " (required: manifest/global pin)"
               else ""));
      end if;

      --  gnatprove detectability across the resolution tiers, without
      --  downloading anything.
      Ada.Text_IO.Put_Line ("  gnatprove:");
      if S.Declared then
         declare
            Ver  : constant String :=
              File_GNATprove_Version
                (S.Target (1 .. S.Target_Len) & "/alire-dev.toml");
            Ver2 : constant String :=
              File_GNATprove_Version
                (S.Target (1 .. S.Target_Len) & "/alire.toml");
            Con  : constant String := (if Ver'Length > 0 then Ver else Ver2);
         begin
            Ada.Text_IO.Put_Line
              ("    manifest pin:     "
               & (if Con'Length > 0 then Con else "declared"));
         end;
      else
         Ada.Text_IO.Put_Line ("    manifest pin:     none");
      end if;
      Ada.Text_IO.Put_Line
        ("    global pin:        "
         & (if S.Pin_Len > 0 then S.Pin (1 .. S.Pin_Len) else "none"));
      if S.Gnatprove_Ln > 0 then
         Ada.Text_IO.Put_Line
           ("    on PATH:           "
            & Adacovex.Paths.Display (S.Gnatprove (1 .. S.Gnatprove_Ln)));
      else
         Ada.Text_IO.Put_Line ("    on PATH:           not found");
      end if;
      if S.Cached then
         Ada.Text_IO.Put_Line
           ("    toolkit cache:     "
            & Adacovex.Paths.Display (S.Cached_Dir (1 .. S.Cached_Len)));
      else
         Ada.Text_IO.Put_Line ("    toolkit cache:     empty");
      end if;

      --  Platform support / parallelism basis.
      Ada.Text_IO.Put_Line ("  platform:");
      Ada.Text_IO.Put_Line
        ("    logical CPUs:      "
         & Natural'Image (S.Cores) (2 .. Natural'Image (S.Cores)'Last));
      Ada.Text_IO.Put_Line
        ("    CI environment:    " & (if S.In_CI then "yes" else "no"));
      Ada.Text_IO.Put_Line
        ("    prove -j default:  "
         & Adacovex.CPUs.Jobs_Justification (-1, S.Cores, S.In_CI));

      --  VCS support: which VCS tools are available for the differential
      --  modes (--compare-base / --coverage-delta), the VCS managing the
      --  target repo, and a warning when the target's VCS tool is missing.
      Ada.Text_IO.Put_Line ("  vcs:");
      Status_VCS_Row ("git", "git");
      Status_VCS_Row ("mercurial", "hg");
      Status_VCS_Row ("subversion", "svn");
      Status_VCS_Row ("fossil", "fossil");
      Status_VCS_Row ("jj", "jj");
      Status_VCS_Row ("man-db indexer", "mandb");
      Status_VCS_Row ("mandoc indexer", "makewhatis");
      if not S.VCS_Tool (6) and then not S.VCS_Tool (7) then
         Ada.Text_IO.Put_Line
           ("    note: neither mandb (man-db) nor makewhatis (mandoc) is on");
         Ada.Text_IO.Put_Line
           ("          PATH; `adacovex man` still installs the page but");
         Ada.Text_IO.Put_Line
           ("          cannot refresh the man database (read it with "
            & "`man -l`).");
      end if;
      Ada.Text_IO.Put_Line
        ("    target repo:       "
         & (if S.Repo_Len > 0
            then S.Repo_Kind (1 .. S.Repo_Len)
            else "none detected"));
      if S.Repo_Note then
         Ada.Text_IO.Put_Line
           ("    note: '"
            & S.Repo_Tool (1 .. S.Repo_Tool_Ln)
            & "' is not on PATH; differential");
         Ada.Text_IO.Put_Line
           ("          modes (--compare-base / --coverage-delta)");
         Ada.Text_IO.Put_Line
           ("          need it to snapshot base revisions.");
      end if;

      Ada.Text_IO.Put_Line
        ("  release note: CI release binary is Linux x86-64 only for now");

      Success := S.OK;
      if Success then
         Ada.Text_IO.Put_Line
           (Adacovex.Ansi.Green
              ("  => OK (alr + gnatprove available or dependency-managed)"));
      else
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            Adacovex.Ansi.Red
              ("  => FAIL: gnatprove not detectable without a download"
               & (if not S.Alr_Ok
                  then " (and alr is required but missing)"
                  else "")));
      end if;
   end Run_Status;

   --  Escape a string value for JSON output (the same pairing rules as
   --  Adacovex.Renderers.HTML.Json_Escape: backslash and quote are escaped,
   --  everything else passes through).
   function Status_Json_Escape (S : String) return String is
      R : Ada.Strings.Unbounded.Unbounded_String;
      use Ada.Strings.Unbounded;
   begin
      for I in S'Range loop
         case S (I) is
            when '"'    =>
               --  JSON escape: backslash + quote
               Append (R, "\""");

            when '\'    =>
               --  JSON escape: backslash + backslash
               Append (R, "\\");

            when others =>
               Append (R, S (I));
         end case;
      end loop;
      return To_String (R);
   end Status_Json_Escape;

   procedure Export_Status
     (Target_Dir : String;
      Out_Path   : String;
      TZ_Spec    : String;
      Success    : out Boolean)
   is
      S         : Status_Data;
      use Ada.Strings.Unbounded;
      R         : Unbounded_String;
      F         : Ada.Text_IO.File_Type;
      VCS_Names : constant array (1 .. 7) of String (1 .. 12) :=
        ("git" & 9 * " ",
         "hg" & 10 * " ",
         "svn" & 9 * " ",
         "fossil" & 6 * " ",
         "jj" & 10 * " ",
         "mandb" & 7 * " ",
         "makewhatis" & 2 * " ");
      VCS_Lens  : constant array (1 .. 7) of Natural := (3, 2, 3, 6, 2, 5, 10);
      Label     : String (1 .. 12) := (others => ' ');
      LLen      : Natural := 0;

      --  A single double-quote character, and a string rendering of a
      --  boolean, used to build the JSON document with Ada's doubled-quote
      --  string syntax (no backslash escapes needed).
      Q : constant String := """";

      procedure Put (S : String) is
      begin
         Append (R, S);
      end Put;

      procedure Field (K : String; V : String) is
      begin
         Put (Q & K & Q & ":" & Q & Status_Json_Escape (V) & Q);
      end Field;

      procedure Field_Bool (K : String; B : Boolean) is
      begin
         Put (Q & K & Q & ":" & (if B then "true" else "false"));
      end Field_Bool;
   begin
      Gather_Status (Target_Dir, TZ_Spec, S);
      Put ("{");
      Field ("version", Adacovex.Version);
      Put (",");
      Field ("target", S.Target (1 .. S.Target_Len));
      Put (",");
      Field ("install_method", Adacovex.Install.To_String (S.Install_Method));
      Put (",");
      Field ("install_path", S.Install_Path (1 .. S.Install_Len));
      Put (",");
      Field
        ("timezone",
         (if S.Time_Zone.Display_Len > 0
          then S.Time_Zone.Display (1 .. S.Time_Zone.Display_Len)
          else "UTC"));
      Put (",");
      Field ("date_time", Adacovex.Timezones.Now_Text (S.Time_Zone));
      Put (",");
      Put
        (Q
         & "dated_changelogs"
         & Q
         & ":"
         & Natural'Image (S.Dated_Changelogs)
             (2 .. Natural'Image (S.Dated_Changelogs)'Last));
      Put (",");
      if S.Alr_Len > 0 then
         Field ("alire", S.Alr (1 .. S.Alr_Len));
      else
         Field ("alire", "");
      end if;
      Put (",");
      Field_Bool ("gnatprove_declared", S.Declared);
      Put (",");
      Field ("gnatprove_pin", S.Pin (1 .. S.Pin_Len));
      Put (",");
      Field ("gnatprove_path", S.Gnatprove (1 .. S.Gnatprove_Ln));
      Put (",");
      Field_Bool ("gnatprove_cached", S.Cached);
      Put (",");
      Put
        (Q
         & "logical_cpus"
         & Q
         & ":"
         & Natural'Image (S.Cores) (2 .. Natural'Image (S.Cores)'Last));
      Put (",");
      Field_Bool ("ci", S.In_CI);
      Put (",");
      --  VCS tool availability as a nested object of booleans.
      Put (Q & "vcs" & Q & ":{");
      for I in 1 .. 7 loop
         if I > 1 then
            Put (",");
         end if;
         LLen := VCS_Lens (I);
         Label (1 .. LLen) := VCS_Names (I) (1 .. LLen);
         Put (Q & Label (1 .. LLen) & Q & ":");
         if S.VCS_Tool (I) then
            Put ("true");
         else
            Put ("false");
         end if;
      end loop;
      Put ("}");
      Put (",");
      Field ("target_repo", S.Repo_Kind (1 .. S.Repo_Len));
      Put (",");
      Field_Bool ("ok", S.OK);
      Put ("}");

      if Out_Path'Length = 0 then
         Ada.Text_IO.Put_Line (To_String (R));
         Success := True;
      else
         begin
            Ada.Text_IO.Create (F, Ada.Text_IO.Out_File, Out_Path);
            Ada.Text_IO.Put_Line (F, To_String (R));
            Ada.Text_IO.Close (F);
            Success := True;
         exception
            when others =>
               if Ada.Text_IO.Is_Open (F) then
                  Ada.Text_IO.Close (F);
               end if;
               Success := False;
         end;
      end if;
   end Export_Status;

   procedure Run_Status_Metrics
     (Target_Dir : String; TZ_Spec : String; Success : out Boolean)
   is
      S         : Status_Data;
      VCS_Names : constant array (1 .. 7) of String (1 .. 12) :=
        ("git" & 9 * " ",
         "hg" & 10 * " ",
         "svn" & 9 * " ",
         "fossil" & 6 * " ",
         "jj" & 10 * " ",
         "mandb" & 7 * " ",
         "makewhatis" & 2 * " ");
      VCS_Lens  : constant array (1 .. 7) of Natural := (3, 2, 3, 6, 2, 5, 10);
   begin
      Gather_Status (Target_Dir, TZ_Spec, S);
      Ada.Text_IO.Put_Line ("version=" & Adacovex.Version);
      Ada.Text_IO.Put_Line ("target=" & S.Target (1 .. S.Target_Len));
      Ada.Text_IO.Put_Line
        ("install_method=" & Adacovex.Install.To_String (S.Install_Method));
      Ada.Text_IO.Put_Line
        ("install_path=" & S.Install_Path (1 .. S.Install_Len));
      Ada.Text_IO.Put_Line
        ("timezone="
         & (if S.Time_Zone.Display_Len > 0
            then S.Time_Zone.Display (1 .. S.Time_Zone.Display_Len)
            else "UTC"));
      Ada.Text_IO.Put_Line
        ("date_time=" & Adacovex.Timezones.Now_Text (S.Time_Zone));
      Ada.Text_IO.Put_Line
        ("dated_changelogs="
         & Natural'Image (S.Dated_Changelogs)
             (2 .. Natural'Image (S.Dated_Changelogs)'Last));
      Ada.Text_IO.Put_Line
        ("alire="
         & (if S.Alr_Len > 0 then S.Alr (1 .. S.Alr_Len) else "missing"));
      Ada.Text_IO.Put_Line
        ("gnatprove_declared=" & (if S.Declared then "true" else "false"));
      Ada.Text_IO.Put_Line
        ("gnatprove_pin="
         & (if S.Pin_Len > 0 then S.Pin (1 .. S.Pin_Len) else "none"));
      Ada.Text_IO.Put_Line
        ("gnatprove_path="
         & (if S.Gnatprove_Ln > 0
            then S.Gnatprove (1 .. S.Gnatprove_Ln)
            else "missing"));
      Ada.Text_IO.Put_Line
        ("gnatprove_cached=" & (if S.Cached then "yes" else "no"));
      Ada.Text_IO.Put_Line
        ("logical_cpus="
         & Natural'Image (S.Cores) (2 .. Natural'Image (S.Cores)'Last));
      Ada.Text_IO.Put_Line ("ci=" & (if S.In_CI then "yes" else "no"));
      for I in 1 .. 7 loop
         Ada.Text_IO.Put_Line
           ("vcs_"
            & VCS_Names (I) (1 .. VCS_Lens (I))
            & "="
            & (if S.VCS_Tool (I) then "yes" else "no"));
      end loop;
      Ada.Text_IO.Put_Line
        ("target_repo="
         & (if S.Repo_Len > 0 then S.Repo_Kind (1 .. S.Repo_Len) else "none"));
      Ada.Text_IO.Put_Line ("ok=" & (if S.OK then "yes" else "no"));
      Success := S.OK;
   end Run_Status_Metrics;

end Adacovex.Prove;
