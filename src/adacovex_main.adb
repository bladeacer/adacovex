with Ada.Text_IO;
with Ada.Exceptions;
with Ada.Command_Line;
with Ada.Calendar;
with Ada.Environment_Variables;
with Ada.Strings.Unbounded;
with GNAT.Sockets;
with Adacovex.Types;
with Adacovex.Dir_Cache;
with Adacovex.Paths;
with Adacovex.Config;
with Adacovex.Completion;
with Adacovex.Diff;
with Adacovex.Prove;
with Adacovex.Prove_Fix;
with Adacovex.Prove_Output;
with Adacovex.Parsers.Source;
with Adacovex.Parsers.GNATprove;
with Adacovex.Parsers.Tests;
with Adacovex.Parsers.DO178C;
with Adacovex.Parsers.Manifest;
with Adacovex.Compliance.DAL;
with Adacovex.Renderers.ANSI;
with Adacovex.Ansi;
with Adacovex.Progress;
with Adacovex.Renderers.SVG;
with Adacovex.Renderers.HTML;
with Adacovex.Renderers.Markdown;
with Adacovex.Renderers.Man;
with Adacovex.Renderers.Tldr;
with Adacovex.Renderers.SBOM;
with Adacovex.Server.HTTP;
with Adacovex.Cache;
with Adacovex.Complexity;
with Adacovex.Spark_Coverage;

procedure Adacovex_Main is
   use Ada.Calendar;
   use Adacovex.Types, Adacovex.Types.Implementation;

   function Img (N : Natural) return String is
      S : constant String := Natural'Image (N);
   begin
      return S (2 .. S'Last);
   end Img;

   Start_Time : constant Time := Clock;
   Cfg        : Adacovex.Config.CLI_Config;
   Target     : String (1 .. Max_Path);
   TLen       : Natural;

   Use_Color : Boolean := False;

   Packages   : Package_Vectors.Vector;
   Skipped_Ct : Natural := 0;

   Doc_Metrics : Docstring_Metrics;
   Proof       : Proof_Summary;
   Tests       : Test_Summary;
   DAL_Assess  : DAL_Assessment;

   --  SPARK proof coverage of the target, measured once per run. The
   --  proof summary's SPARK level needs it (Platinum requires full proof
   --  coverage), and --serve reuses the same rollup for its Proof tab.
   Cov_Units  : Spark_Coverage_Vectors.Vector;
   Cov_Groups : Spark_Group_Vectors.Vector;
   Cov_Totals : Spark_Coverage_Totals;
   Cov_OK     : Boolean := False;

   Cache_Hits   : Natural := 0;
   Cache_Misses : Natural := 0;

   package Proof_Store is new Adacovex.Cache.Serialization (Proof_Summary);
   package Test_Store is new Adacovex.Cache.Serialization (Test_Summary);

   procedure Verbose (Msg : String) is
   begin
      if Cfg.Verbose then
         Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, Msg);
      end if;
   end Verbose;

   --  Print the bundled tldr page on stdout. Ada.Text_IO completes the last
   --  line when the file closes, so the page's own final newline is dropped
   --  first and New_Line restores exactly one.
   procedure Put_Bundled_Page is
      P : constant String := Adacovex.Renderers.Tldr.Page;
   begin
      if P'Length > 0 and then P (P'Last) = ASCII.LF then
         Ada.Text_IO.Put (P (P'First .. P'Last - 1));
         Ada.Text_IO.New_Line;
      else
         Ada.Text_IO.Put_Line (P);
      end if;
   end Put_Bundled_Page;

   Success : Boolean;
   Exit_St : Ada.Command_Line.Exit_Status := 0;

   --  Progress phase counter. Phase_Total is set once the run knows
   --  whether the SBOM and the server are part of it, so the bar never
   --  stops short of its own total.
   Phase       : Natural := 1;
   Phase_Total : Natural := 5;

   --  True when the global configuration permits `adacovex init` to write a
   --  project file. `[init] scaffold = false` in the global file turns the
   --  scaffold off for every project on the machine.
   Scaffold_Allowed : Boolean := True;

   --  The manifest and SBOM paths as the caller typed them, kept before the
   --  fields are resolved so the option summary can show both spellings.
   Manifest_Input     : String (1 .. Max_Path);
   Manifest_Input_Len : Natural := 0;
   SBOM_Input         : String (1 .. Max_Path);
   SBOM_Input_Len     : Natural := 0;

   --  Resolve a bounded path field in place: fold a leading '~', make it
   --  absolute, and collapse '.' and '..' segments, so every line that
   --  prints the field names one spelling. A field whose resolved form
   --  would not fit the buffer is left as it is rather than truncated.
   --  @param Buf  The path field.
   --  @param Len  Its used length, updated to the resolved length.
   procedure Resolve_Path_Field (Buf : in out String; Len : in out Natural) is
   begin
      if Len > 0 and then Len <= Buf'Length then
         declare
            Norm : constant String :=
              Adacovex.Paths.Resolve (Buf (Buf'First .. Buf'First + Len - 1));
         begin
            if Norm'Length > 0 and then Norm'Length <= Buf'Length then
               Len := Norm'Length;
               Buf (Buf'First .. Buf'First + Len - 1) := Norm;
            end if;
         end;
      end if;
   end Resolve_Path_Field;

   --  The scan phase's option summary: the manifest, the result-cache
   --  policy, and the scan scope. One block printed under the phase it
   --  describes, instead of a flat list before the work starts. Only a
   --  --verbose run prints it; the default run shows the progress line and
   --  the summary alone.
   procedure Report_Scan_Options is
   begin
      if not Cfg.Verbose then
         return;
      end if;

      if Cfg.Manifest_Len > 0 then
         if Manifest_Input_Len > 0
           and then Manifest_Input (1 .. Manifest_Input_Len)
                    /= Cfg.Manifest_Path (1 .. Cfg.Manifest_Len)
         then
            Verbose
              ("  manifest: "
               & Cfg.Manifest_Path (1 .. Cfg.Manifest_Len)
               & " (given as "
               & Manifest_Input (1 .. Manifest_Input_Len)
               & ")");
         else
            Verbose
              ("  manifest: " & Cfg.Manifest_Path (1 .. Cfg.Manifest_Len));
         end if;
      end if;

      if Cfg.Cache_Enabled then
         Verbose
           ("  result cache: enabled (cap="
            & Img (Cfg.Cache_Max_Entries)
            & ", expiry="
            & Img (Cfg.Cache_Expiry_Days)
            & " day(s))");
      else
         Verbose ("  result cache: disabled");
      end if;

      if Cfg.Strict_Mode then
         Verbose ("  scope: strict (patches from .adacovex/patches/ applied)");
      else
         Verbose
           ("  scope: relaxed (skip list: "
            & Cfg.Skip_Dirs (1 .. Cfg.Skip_Dir_Ct)
            & ")");
      end if;

      if Cfg.Gitignore then
         Verbose ("  gitignore: honoured in the source walk");
      else
         Verbose ("  gitignore: ignored (--no-gitignore)");
      end if;
   end Report_Scan_Options;

   --  Print the detected VCS and any UX recommendation for the target so a
   --  differential run on a legacy VCS is self-explanatory.
   procedure Report_VCS (Target_Dir : String) is
      VName : constant String := Adacovex.Diff.Repo_Kind_Name (Target_Dir);
      Note  : constant String := Adacovex.Diff.UX_Note (Target_Dir);
   begin
      Verbose ("vcs: " & (if VName'Length > 0 then VName else "unknown"));
      if Note'Length > 0 then
         Ada.Text_IO.Put_Line (Note);
      end if;
   end Report_VCS;

   --  Differential mode (--compare-base): assess the target at a base
   --  revision and at the current working tree, report the delta, and set
   --  the exit code to 1 on regression or current DAL failure. Works on
   --  git, mercurial, subversion, fossil, and jj repositories.
   procedure Run_Diff is
      Base_Ref  : constant String :=
        Cfg.Compare_Base (1 .. Cfg.Compare_Base_Len);
      Tmp_Path  : String (1 .. Max_Path);
      Tmp_Len   : Natural := 0;
      OK        : Boolean;
      Base_R    : Adacovex.Diff.Assessment_Result;
      Cur_R     : Adacovex.Diff.Assessment_Result;
      Regressed : Boolean;
   begin
      if not Adacovex.Diff.Is_Repo (Target (1 .. TLen)) then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "Error: --compare-base requires "
            & Target (1 .. TLen)
            & " to be a git, mercurial, subversion, fossil, or jj "
            & "repository");
         Exit_St := 1;
         return;
      end if;

      Report_VCS (Target (1 .. TLen));
      Adacovex.Diff.Make_Worktree
        (Target (1 .. TLen), Base_Ref, Tmp_Path, Tmp_Len, OK);
      if not OK then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "Error: could not create worktree for base ref '"
            & Base_Ref
            & "' (ref not found or not a git repo)");
         Exit_St := 1;
         return;
      end if;

      Verbose ("base worktree: " & Tmp_Path (1 .. Tmp_Len));
      Base_R :=
        Adacovex.Diff.Assess
          (Tmp_Path (1 .. Tmp_Len),
           Cfg.DAL_Target,
           Use_Cache => Cfg.Cache_Enabled);
      Cur_R :=
        Adacovex.Diff.Assess
          (Target (1 .. TLen), Cfg.DAL_Target, Use_Cache => Cfg.Cache_Enabled);

      Regressed :=
        Adacovex.Diff.Report_Delta (Base_R, Cur_R, Base_Ref, Use_Color);

      Adacovex.Diff.Remove_Worktree
        (Target (1 .. TLen), Tmp_Path (1 .. Tmp_Len));

      if Regressed or else Cur_R.DAL_Status = Unmet then
         Exit_St := 1;
      else
         Exit_St := 0;
      end if;
   end Run_Diff;

   --  Coverage-gate mode (--coverage-delta): compare docstring coverage at a
   --  git base ref against the current working tree. Only scans sources and
   --  computes docstring metrics, so it works even when the base revision
   --  does not commit build artifacts. Exit code is 1 if coverage dropped.
   procedure Run_Coverage is
      Base_Ref  : constant String :=
        Cfg.Coverage_Delta (1 .. Cfg.Coverage_Delta_Len);
      Tmp_Path  : String (1 .. Max_Path);
      Tmp_Len   : Natural := 0;
      OK        : Boolean;
      Base_R    : Adacovex.Diff.Coverage_Result;
      Cur_R     : Adacovex.Diff.Coverage_Result;
      Regressed : Boolean;
   begin
      if not Adacovex.Diff.Is_Repo (Target (1 .. TLen)) then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "Error: --coverage-delta requires "
            & Target (1 .. TLen)
            & " to be a git, mercurial, subversion, fossil, or jj "
            & "repository");
         Exit_St := 1;
         return;
      end if;

      Report_VCS (Target (1 .. TLen));
      Adacovex.Diff.Make_Worktree
        (Target (1 .. TLen), Base_Ref, Tmp_Path, Tmp_Len, OK);
      if not OK then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "Error: could not create worktree for base ref '"
            & Base_Ref
            & "' (ref not found or not a git repo)");
         Exit_St := 1;
         return;
      end if;

      Verbose ("base worktree: " & Tmp_Path (1 .. Tmp_Len));
      Base_R :=
        Adacovex.Diff.Assess_Coverage
          (Tmp_Path (1 .. Tmp_Len), Use_Cache => Cfg.Cache_Enabled);
      Cur_R :=
        Adacovex.Diff.Assess_Coverage
          (Target (1 .. TLen), Use_Cache => Cfg.Cache_Enabled);

      Regressed :=
        Adacovex.Diff.Report_Coverage_Delta
          (Base_R, Cur_R, Base_Ref, Use_Color);

      Adacovex.Diff.Remove_Worktree
        (Target (1 .. TLen), Tmp_Path (1 .. Tmp_Len));

      if Regressed then
         Exit_St := 1;
      else
         Exit_St := 0;
      end if;
   end Run_Coverage;

   --  Generate an SBOM for the target using the assessment state already
   --  computed (Packages, Proof, DAL_Assess). Used by both the explicit
   --  `adacovex sbom` subcommand and the automatic SBOM emitted at the end
   --  of every assessment. Prints the SBOM location on success; never
   --  raises and never changes the assessment exit code (failures are
   --  warnings only).
   procedure Generate_SBOM
     (Skip_List : String;
      SLen      : Natural;
      Out_Path  : String;
      Fail_Hard : Boolean := False)
   is
      Proof_Prop : String (1 .. 16);
      PPLen      : Natural := 0;
      Graph      : Adacovex.Types.Implementation.Component_Vectors.Vector;
      GOK, WOK   : Boolean;
   begin
      declare
         D : constant String :=
           Adacovex.Renderers.SBOM.Proof_Level_Property (Proof.Level);
      begin
         PPLen := D'Length;
         for I in 1 .. PPLen loop
            Proof_Prop (I) := D (D'First + I - 1);
         end loop;
      end;

      Adacovex.Parsers.Manifest.Build_Dependency_Graph
        (Target (1 .. TLen),
         Cfg.Manifest_Path (1 .. Cfg.Manifest_Len),
         Graph,
         GOK,
         Use_Cache => Cfg.Cache_Enabled);
      if not GOK then
         if Fail_Hard then
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "Error: could not resolve dependency graph (no manifest?)");
         else
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "Warning: could not resolve dependency graph; skipping SBOM");
         end if;
         if Fail_Hard then
            Exit_St := 1;
         end if;
         return;
      end if;

      --  System-tool dev dependencies (python3, git, gnatprove, ...) are
      --  discovered from the project's build/dev files + PATH after the
      --  cached manifest graph is resolved, so cache hits and misses stay
      --  consistent and the on-disk graph blob keeps its manifest-only key.
      Adacovex.Parsers.Manifest.Discover_System_Dev_Deps
        (Target (1 .. TLen), Graph);

      Adacovex.Renderers.SBOM.Write_SBOM
        (Cfg.SBOM_Format,
         Out_Path,
         Graph,
         Proof_Prop (1 .. PPLen),
         Cfg.Standard_Target,
         Cfg.DAL_Target,
         Cfg.Standard_All,
         WOK);

      if WOK then
         Ada.Text_IO.Put_Line
           ("SBOM written to "
            & Out_Path
            & " ("
            & Img (Natural (Graph.Length))
            & " components, root proof level "
            & Proof_Prop (1 .. PPLen)
            & (if Cfg.Standard_All
               then ", standards all (DO-178C, ISO 26262, IEC 62304)"
               else
                 ", standard "
                 & Adacovex.Types.To_String (Cfg.Standard_Target)
                 & ", level "
                 & Adacovex.Types.Standard_Level_Name
                     (Cfg.Standard_Target, Cfg.DAL_Target))
            & ")");
      --  Do NOT touch Exit_St here: the automatic SBOM (Fail_Hard False)
      --  must never change the assessment exit code. Only the explicit
      --  `adacovex sbom` subcommand (Fail_Hard True) leaves the default 0
      --  on success.

      else
         if Fail_Hard then
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "Error: could not write SBOM to " & Out_Path);
            Exit_St := 1;
         else
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "Warning: could not write SBOM to " & Out_Path);
         end if;
      end if;
   end Generate_SBOM;

   --  SBOM mode (adacovex sbom): run the assessment pipeline to derive the
   --  proof-aware properties, resolve the dependency graph from the Alire
   --  manifest / alire.lock / .gpr files, and emit a CycloneDX 1.5, SPDX
   --  2.3, or Markdown document. Exit code is 0 when the SBOM is written,
   --  1 on failure; the DAL status is informational only.
   procedure Run_SBOM is
      Skip_List : String (1 .. Max_Path);
      SLen      : Natural := 0;
      Skipped   : Natural;
      Out_Path  : constant String := Cfg.SBOM_Out (1 .. Cfg.SBOM_Out_Len);
   begin
      Verbose ("sbom mode: resolving dependency graph and generating SBOM...");

      Phase := 1;
      Phase_Total := 5;
      Adacovex.Progress.Draw (Phase, Phase_Total, "scan");
      Phase := Phase + 1;
      Report_Scan_Options;
      if not Cfg.Strict_Mode then
         SLen := Cfg.Skip_Dir_Ct;
         for I in 1 .. SLen loop
            Skip_List (I) := Cfg.Skip_Dirs (I);
         end loop;
      end if;
      Adacovex.Parsers.Source.Scan_Project_Cached
        (Target (1 .. TLen),
         Skip_List (1 .. SLen),
         Packages,
         Skipped,
         Cache_Hits,
         Cache_Misses,
         Use_Cache     => Cfg.Cache_Enabled,
         Use_Gitignore => Cfg.Gitignore);
      if Skipped > 0 then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "Warning: "
            & Img (Skipped)
            & " source file(s) skipped: line exceeds Max_Line");
      end if;
      if Cfg.Strict_Mode then
         Adacovex.Parsers.Source.Apply_Patches (Target (1 .. TLen), Packages);
      end if;
      Doc_Metrics :=
        Adacovex.Parsers.Source.Compute_Docstring_Metrics (Packages);

      Adacovex.Progress.Draw (Phase, Phase_Total, "proof");
      Phase := Phase + 1;
      Adacovex.Parsers.GNATprove.Parse_Prove_From_Project
        (Target (1 .. TLen), Proof, Success);
      --  The SBOM records the honest SPARK level, so it needs the same
      --  full-proof-coverage evidence the assessment uses.
      if Proof.Total_VCs > 0 then
         declare
            Units       : Spark_Coverage_Vectors.Vector;
            Groups      : Spark_Group_Vectors.Vector;
            Totals      : Spark_Coverage_Totals;
            Cov_Skipped : Natural;
            P_OK        : Boolean;
         begin
            Adacovex.Spark_Coverage.Analyze
              (Target (1 .. TLen),
               "",
               Group_File,
               Units,
               Groups,
               Totals,
               Cov_Skipped,
               P_OK);
            Adacovex.Spark_Coverage.Apply_To_Proof (Totals, P_OK, Proof);
         end;
      end if;
      Adacovex.Progress.Draw (Phase, Phase_Total, "tests");
      Phase := Phase + 1;
      Adacovex.Parsers.Tests.Parse_Test_Result_From_Project
        (Target (1 .. TLen), Tests, Success);
      Adacovex.Progress.Draw (Phase, Phase_Total, "compliance");
      Phase := Phase + 1;
      Adacovex.Compliance.DAL.Assess_Standard
        (Cfg.Standard_Target,
         Cfg.DAL_Target,
         Target (1 .. TLen),
         Packages,
         Proof,
         Tests,
         DAL_Assess,
         Use_Cache => Cfg.Cache_Enabled);

      Adacovex.Progress.Draw (Phase, Phase_Total, "sbom");
      Generate_SBOM (Skip_List (1 .. SLen), SLen, Out_Path, Fail_Hard => True);
      Adacovex.Progress.Finish;
   end Run_SBOM;

begin
   Cfg := Adacovex.Config.Parse_CLI;

   --  The prover version choice reads the environment before the config
   --  files: it fills the field only when --gnatprove-version did not, so
   --  the order is flag > environment > project file > global file.
   if Cfg.GNATprove_Version_Len = 0
     and then Ada.Environment_Variables.Exists ("ADACOVEX_GNATPROVE_VERSION")
   then
      declare
         V : constant String :=
           Ada.Environment_Variables.Value ("ADACOVEX_GNATPROVE_VERSION");
      begin
         if V'Length > 0 and then V'Length <= Cfg.GNATprove_Version'Length then
            Cfg.GNATprove_Version (1 .. V'Length) := V;
            Cfg.GNATprove_Version_Len := V'Length;
         end if;
      end;
   end if;

   --  Apply the configuration files now that the target is resolved. The
   --  global file is read first and the project file second, so the project
   --  wins; Apply_Settings leaves every field an explicit CLI flag already
   --  set, so the command line wins over both.
   declare
      Global_Settings  : constant Adacovex.Config.Config_Settings :=
        Adacovex.Config.Read_Settings
          (Adacovex.Paths.Config_Root
           & "/"
           & Adacovex.Config.Config_File_Name);
      Project_Dir      : constant String :=
        (if Cfg.Target_Len > 0
         then Cfg.Target_Path (1 .. Cfg.Target_Len)
         else ".");
      Project_Settings : constant Adacovex.Config.Config_Settings :=
        Adacovex.Config.Read_Settings
          (Project_Dir & "/" & Adacovex.Config.Config_File_Name);
   begin
      Scaffold_Allowed := Global_Settings.Scaffold;
      Adacovex.Config.Apply_Settings
        (Cfg,
         Adacovex.Config.Merge_Settings (Global_Settings, Project_Settings));
   end;

   if Cfg.CLI_Error then
      --  An unknown token with no close-enough known flag lands the user on
      --  the full usage text (stdout) instead of a bare one-line error, so
      --  the valid flag list is right there after the error message.
      if Cfg.Unknown_No_Suggest then
         Adacovex.Config.Print_Usage;
      end if;
      Ada.Command_Line.Set_Exit_Status (1);
      return;
   end if;

   if Cfg.Help_Requested then
      if Cfg.Help_Topic_Len > 0 then
         --  Contextual help: `adacovex help serve`, `adacovex help --serve`,
         --  or `adacovex --serve help` prints flag/subcommand-specific text.
         Adacovex.Config.Print_Topic_Help
           (Cfg.Help_Topic (1 .. Cfg.Help_Topic_Len));
      else
         Adacovex.Config.Print_Usage;
         if Cfg.Bare_Invocation then
            --  A bare invocation used to assess the current directory. It
            --  now asks for a flag, and the hint names the exact
            --  replacement so the old habit keeps working.
            Ada.Text_IO.Put_Line ("");
            Ada.Text_IO.Put_Line
              ("No arguments given. Run 'adacovex --target=.' to assess the"
               & " current directory, or pass a subcommand such as"
               & " 'adacovex prove'.");
         end if;
      end if;
      Ada.Command_Line.Set_Exit_Status (0);
      return;
   end if;

   --  --version: print the bundled version (read from alire-dev.toml;
   --  release builds bundle the release tag) and exit.
   if Cfg.Version_Requested then
      Ada.Text_IO.Put_Line ("adacovex v" & Adacovex.Version);
      Ada.Command_Line.Set_Exit_Status (0);
      return;
   end if;

   --  Determine ANSI colour support. Colour is enabled only when the
   --  environment has not opted out (`NO_COLOR` / `TERM=dumb`) and we are not
   --  on a CI runner (`CI`), so raw ANSI escapes never garble CI logs.
   Adacovex.Ansi.Init;
   Use_Color := Adacovex.Ansi.Colour_Enabled;
   Adacovex.Progress.Init (Cfg.No_Progress, Cfg.Verbose);
   if Cfg.Emit_SVG then
      Phase_Total := Phase_Total + 1;
   end if;
   if Cfg.Emit_Markdown then
      Phase_Total := Phase_Total + 1;
   end if;
   if not Cfg.No_SBOM then
      Phase_Total := Phase_Total + 1;
   end if;
   if Cfg.Serve_Mode then
      Phase_Total := Phase_Total + 1;
   end if;

   TLen := Cfg.Target_Len;
   for I in 1 .. TLen loop
      Target (I) := Cfg.Target_Path (I);
   end loop;
   --  Resolve the target once: the result cache key, the proof-input walk,
   --  badge paths, and every printed path use this one spelling, so the
   --  same project hits the same entry from any working directory.
   declare
      Norm : constant String := Adacovex.Paths.Resolve (Target (1 .. TLen));
   begin
      if Norm'Length > 0 and then Norm'Length <= Target'Length then
         TLen := Norm'Length;
         Target (1 .. TLen) := Norm;
      end if;
   end;

   --  Resolve the manifest and the SBOM output once, before anything reads
   --  or prints them, and keep the caller's spelling for the summary. The
   --  target itself was resolved above, and the proof tree is derived from
   --  it, so every printed path names one spelling.
   Manifest_Input_Len := Cfg.Manifest_Len;
   for I in 1 .. Manifest_Input_Len loop
      Manifest_Input (I) := Cfg.Manifest_Path (I);
   end loop;
   Resolve_Path_Field (Cfg.Manifest_Path, Cfg.Manifest_Len);
   SBOM_Input_Len := Cfg.SBOM_Out_Len;
   for I in 1 .. SBOM_Input_Len loop
      SBOM_Input (I) := Cfg.SBOM_Out (I);
   end loop;
   Resolve_Path_Field (Cfg.SBOM_Out, Cfg.SBOM_Out_Len);

   --  Configure the on-disk result cache. The directory and the entry
   --  lifetime apply whether or not caching is enabled for this run, so
   --  --cache-clear reaches the root the user named and --cache-expiry is
   --  honoured by every later run that shares the tree.
   if Cfg.Cache_Dir_Len > 0 then
      Adacovex.Cache.Set_Cache_Dir (Cfg.Cache_Dir (1 .. Cfg.Cache_Dir_Len));
   end if;
   Adacovex.Cache.Set_Cache_Expiry (Cfg.Cache_Expiry_Days);
   if Cfg.Cache_Enabled then
      Adacovex.Cache.Set_Cache_Policy (Cfg.Cache_Max_Entries);
   end if;

   --  --cache-clear: remove every entry under the resolved cache root,
   --  print the path and the count, and exit without assessing anything.
   if Cfg.Cache_Clear then
      declare
         Entries : Natural := 0;
         Cleared : Boolean := False;
         Dir     : String (1 .. Max_Path);
         DLen    : Natural := 0;
      begin
         Adacovex.Cache.Clear (Entries, Cleared);
         Adacovex.Cache.Cache_Dir (Dir, DLen);
         if Cleared then
            Ada.Text_IO.Put_Line
              ("cache cleared: "
               & Img (Entries)
               & " entries removed from "
               & (if DLen > 0 then Dir (1 .. DLen) else "the cache root"));
            Ada.Command_Line.Set_Exit_Status (0);
         else
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "Error: refused to clear "
               & (if DLen > 0 then Dir (1 .. DLen) else "the cache root")
               & " (it names a file-system root or a home directory)");
            Ada.Command_Line.Set_Exit_Status (1);
         end if;
         return;
      end;
   end if;

   -- Init mode: write the sample project configuration into the target and
   -- exit. The file is never replaced without --force, and the global
   -- `[init] scaffold` key can turn the command off for every project.
   if Cfg.Init_Mode then
      declare
         Dir  : constant String := Target (1 .. TLen);
         Path : constant String :=
           Dir & "/" & Adacovex.Config.Config_File_Name;
      begin
         if not Scaffold_Allowed then
            Ada.Text_IO.Put_Line
              ("init: project scaffolding is disabled by [init] scaffold = false"
               & " in "
               & Adacovex.Paths.Config_Root
               & "/"
               & Adacovex.Config.Config_File_Name);
            Ada.Command_Line.Set_Exit_Status (0);
            return;
         end if;
         case Adacovex.Config.Write_Sample_Project_File (Dir, Cfg.Man_Force) is
            when Adacovex.Config.Scaffold_Created =>
               Ada.Text_IO.Put_Line ("init: created " & Path);
               Ada.Command_Line.Set_Exit_Status (0);

            when Adacovex.Config.Scaffold_Exists  =>
               Ada.Text_IO.Put_Line
                 ("init: "
                  & Path
                  & " already exists"
                  & " (use --force to overwrite)");
               Ada.Command_Line.Set_Exit_Status (1);

            when Adacovex.Config.Scaffold_Failed  =>
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "Error: could not write " & Path);
               Ada.Command_Line.Set_Exit_Status (1);
         end case;
         return;
      end;
   end if;

   -- Man mode: install the man page into the local man database (default
   -- root: the first home-owned $MANPATH entry, otherwise the platform data
   -- home plus /man; --dir=PATH overrides) and refresh it with mandb or
   -- makewhatis. --check exits 0 when the installed page matches this
   -- binary's version, 1 when a newer version is available or none is
   -- installed.
   -- --force always (re)writes the page even when the installed one already
   -- matches this binary (e.g. to repair a hand-edited page).
   if Cfg.Man_Mode then
      declare
         Man_Root  : constant String :=
           (if Cfg.Man_Dir_Len > 0
            then Cfg.Man_Dir (1 .. Cfg.Man_Dir_Len)
            else Adacovex.Renderers.Man.Default_Dir);
         Installed : constant String :=
           Adacovex.Renderers.Man.Installed_Version (Man_Root);
         OK        : Boolean;
      begin
         if Cfg.Man_Check then
            if Installed = Adacovex.Version then
               Ada.Text_IO.Put_Line
                 ("man page up to date (adacovex v"
                  & Adacovex.Version
                  & " at "
                  & Man_Root
                  & "/man1/adacovex.1)");
               Ada.Command_Line.Set_Exit_Status (0);
            else
               Ada.Text_IO.Put_Line
                 ("man page out of date: installed "
                  & (if Installed'Length > 0
                     then "v" & Installed
                     else "nothing")
                  & ", binary v"
                  & Adacovex.Version
                  & " (run `adacovex man` to install)");
               Ada.Command_Line.Set_Exit_Status (1);
            end if;
         elsif Cfg.Man_Force and then Installed = Adacovex.Version then
            --  Force override: the page is already current, but the user
            --  explicitly asked to rewrite it (e.g. a hand-edited or corrupt
            --  installed page that Installed_Version still parses).
            Adacovex.Renderers.Man.Install (Man_Root, Adacovex.Version, OK);
            if OK then
               Ada.Text_IO.Put_Line
                 ("man page rewritten: adacovex v"
                  & Adacovex.Version
                  & " -> "
                  & Man_Root
                  & "/man1/adacovex.1");
               Ada.Command_Line.Set_Exit_Status (0);
            else
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "Error: could not install man page to " & Man_Root);
               Ada.Command_Line.Set_Exit_Status (1);
            end if;
         else
            Adacovex.Renderers.Man.Install (Man_Root, Adacovex.Version, OK);
            if OK then
               declare
                  use type Adacovex.Renderers.Man.Database_Tool;
                  Tool         : Adacovex.Renderers.Man.Database_Tool;
                  DB_Refreshed : constant Boolean :=
                    Adacovex.Renderers.Man.Update_Database (Man_Root, Tool);
               begin
                  Ada.Text_IO.Put_Line
                    ("man page installed: adacovex v"
                     & Adacovex.Version
                     & " -> "
                     & Man_Root
                     & "/man1/adacovex.1");
                  if DB_Refreshed then
                     Ada.Text_IO.Put_Line
                       ("man database refreshed with "
                        & (if Tool = Adacovex.Renderers.Man.Makewhatis
                           then "makewhatis"
                           else "mandb"));
                  else
                     Ada.Text_IO.Put_Line
                       (Ada.Text_IO.Standard_Error,
                        "Warning: neither mandb (man-db) nor makewhatis "
                        & "(mandoc) could refresh the database");
                     Ada.Text_IO.Put_Line
                       (Ada.Text_IO.Standard_Error,
                        "         the page is still installed; read it with "
                        & "`man -l "
                        & Man_Root
                        & "/man1/adacovex.1`");
                  end if;
                  --  A user-level root is only readable with `man adacovex`
                  --  when the reader searches it. Say so when it does not,
                  --  instead of promising a command that cannot work.
                  if Adacovex.Renderers.Man.Root_On_Manpath (Man_Root) then
                     Ada.Text_IO.Put_Line
                       ("run 'man adacovex' to read it; `adacovex man "
                        & "--check` detects newer versions");
                  else
                     Ada.Text_IO.Put_Line
                       (Ada.Text_IO.Standard_Error,
                        "Warning: " & Man_Root & " is not on the man path");
                     Ada.Text_IO.Put_Line
                       (Ada.Text_IO.Standard_Error,
                        "         add it to MANPATH, or read the page with "
                        & "`man -l "
                        & Man_Root
                        & "/man1/adacovex.1`");
                     Ada.Text_IO.Put_Line
                       ("`adacovex man --check` detects newer versions");
                  end if;
                  Ada.Command_Line.Set_Exit_Status (0);
               end;
            else
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "Error: could not install man page to " & Man_Root);
               Ada.Command_Line.Set_Exit_Status (1);
            end if;
         end if;
      end;
      return;
   end if;

   -- tldr mode: install the bundled tldr page into the local client. The
   -- installer detects the client family first (tealdeer custom pages, or a
   -- base client's cache pages tree). --check exits 0 when the installed
   -- page matches the bundled one, 1 when it is missing or stale. With no
   -- supported client the page is printed to stdout, so the command still
   -- answers.
   if Cfg.Tldr_Mode then
      declare
         use Adacovex.Renderers.Tldr;
         Kind    : Client_Kind;
         Dir_Buf : String (1 .. Max_Dir);
         Dir_Len : Natural;
      begin
         Detect (Kind, Dir_Buf, Dir_Len);
         if Kind = No_Client or else Kind = Unsupported_Client then
            if Cfg.Man_Check then
               Ada.Text_IO.Put_Line
                 ("tldr page out of date: no supported tldr client found"
                  & " (run `adacovex tldr` to print the bundled page)");
               Ada.Command_Line.Set_Exit_Status (1);
            else
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "Warning: no supported tldr client found ("
                  & Client_Name (Kind)
                  & ") -- printing the bundled page instead");
               Put_Bundled_Page;
               Ada.Command_Line.Set_Exit_Status (0);
            end if;
         else
            declare
               Dir   : constant String := Dir_Buf (1 .. Dir_Len);
               File  : constant String := Page_File (Kind, Dir);
               Match : constant Boolean := Installed (Kind, Dir);
            begin
               if Cfg.Man_Check then
                  if Match then
                     Ada.Text_IO.Put_Line
                       ("tldr page up to date ("
                        & Client_Name (Kind)
                        & ": "
                        & File
                        & ")");
                     Ada.Command_Line.Set_Exit_Status (0);
                  else
                     Ada.Text_IO.Put_Line
                       ("tldr page out of date: "
                        & File
                        & " (run `adacovex tldr` to install)");
                     Ada.Command_Line.Set_Exit_Status (1);
                  end if;
               else
                  declare
                     OK : Boolean;
                  begin
                     Install (Kind, Dir, OK);
                     if OK then
                        Ada.Text_IO.Put_Line
                          ("tldr page installed: "
                           & Client_Name (Kind)
                           & " -> "
                           & File);
                        Ada.Text_IO.Put_Line
                          ("run 'tldr adacovex' to read it; `adacovex tldr "
                           & "--check` detects a stale page");
                        Ada.Command_Line.Set_Exit_Status (0);
                     else
                        Ada.Text_IO.Put_Line
                          (Ada.Text_IO.Standard_Error,
                           "Error: could not install the tldr page to " & Dir);
                        Ada.Command_Line.Set_Exit_Status (1);
                     end if;
                  end;
               end if;
            end;
         end if;
      end;
      return;
   end if;

   -- Status mode: print toolkit + platform status and exit (no
   -- assessment, no scanning). Run_Status never deploys or downloads
   -- anything, so it prints its own header and skips the normal one.
   if Cfg.Status_Mode then
      declare
         OK : Boolean;
      begin
         --  status --export[=PATH]: machine-readable JSON report (stdout or
         --  a file); status --metrics: compact key=value lines for scripts.
         --  Both share the same gathered data as the human report.
         if Cfg.Status_Export then
            Adacovex.Prove.Export_Status
              (Target (1 .. TLen),
               Cfg.Status_Export_Path (1 .. Cfg.Status_Export_Path_Len),
               Cfg.Time_Zone (1 .. Cfg.Time_Zone_Len),
               OK);
            if not OK then
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "Error: could not write status export to "
                  & Cfg.Status_Export_Path (1 .. Cfg.Status_Export_Path_Len));
            end if;
         elsif Cfg.Status_Metrics then
            Adacovex.Prove.Run_Status_Metrics
              (Target (1 .. TLen), Cfg.Time_Zone (1 .. Cfg.Time_Zone_Len), OK);
         else
            Adacovex.Prove.Run_Status
              (Target (1 .. TLen), Cfg.Time_Zone (1 .. Cfg.Time_Zone_Len), OK);
         end if;
         Ada.Command_Line.Set_Exit_Status (if OK then 0 else 1);
      end;
      return;
   end if;

   -- Complexity mode: run cyclomatic-complexity check on the target
   if Cfg.Complexity_Mode then
      declare
         Res : constant Adacovex.Complexity.Complexity_Result :=
           Adacovex.Complexity.Analyze_Project
             (Target (1 .. TLen),
              Cfg.Complexity_Excludes (1 .. Cfg.Excludes_Len),
              Cfg.Complexity_Skip_Paths (1 .. Cfg.Skip_Paths_Len));
         V   : constant Adacovex.Complexity.Violation_Vectors.Vector :=
           Adacovex.Complexity.Check_Gates
             (Res,
              Max_File_LOC        => 4000,
              Max_File_Pct        => 10,
              Max_Fn_Complexity   => 120,
              Max_File_Complexity => 600);
      begin
         Ada.Text_IO.Put_Line
           ("Running complexity check on " & Target (1 .. TLen));
         Adacovex.Complexity.Print_Report
           (Res,
            Check_Mode          => True,
            Violations          => V,
            Max_File_LOC        => 4000,
            Max_File_Pct        => 10,
            Max_Fn_Complexity   => 120,
            Max_File_Complexity => 600);
         Ada.Command_Line.Set_Exit_Status
           (if Integer (Adacovex.Complexity.Violation_Vectors.Length (V)) > 0
            then 1
            else 0);
      end;
      return;
   end if;

   -- spark-coverage mode: SPARK proof-coverage report and CI gate
   if Cfg.Spark_Coverage_Mode then
      declare
         Units   : Adacovex.Types.Implementation.Spark_Coverage_Vectors.Vector;
         Groups  : Adacovex.Types.Implementation.Spark_Group_Vectors.Vector;
         Totals  : Adacovex.Types.Implementation.Spark_Coverage_Totals;
         Skipped : Natural;
         P_OK    : Boolean;
      begin
         Adacovex.Spark_Coverage.Analyze
           (Target (1 .. TLen),
            "",
            Cfg.Spark_Group,
            Units,
            Groups,
            Totals,
            Skipped,
            P_OK);
         if not P_OK then
            Ada.Text_IO.Put_Line
              ("error: gnatprove artefacts not found under "
               & Target (1 .. TLen)
               & "/obj/gnatprove; run `adacovex prove` first");
            Ada.Command_Line.Set_Exit_Status (1);
            return;
         end if;
         case Cfg.Spark_Report is
            when Adacovex.Types.Spark_Text =>
               Adacovex.Spark_Coverage.Print_Report
                 (Totals, Groups, Cfg.Spark_Group, Cfg.Spark_Min);

            when Adacovex.Types.Spark_JSON =>
               Adacovex.Spark_Coverage.Print_JSON
                 (Totals, Units, Groups, Cfg.Spark_Group);
         end case;
         declare
            Proved : Natural;
            Total  : Natural;
            Msg    : Adacovex.Types.Path_Field;
            MLen   : Natural;
            Failed : Boolean := False;
         begin
            Adacovex.Spark_Coverage.Metric_Values
              (Totals, Cfg.Spark_Gate_Metric, Proved, Total);
            if Total > 0 then
               Failed := Proved * 100 < Cfg.Spark_Require * Total;
            else
               Failed := Cfg.Spark_Require_Set;
            end if;
            if Cfg.Spark_Require_Set and then Failed then
               Adacovex.Spark_Coverage.Gate_Failure_Message
                 (Cfg.Spark_Gate_Metric,
                  Proved,
                  Total,
                  Cfg.Spark_Require,
                  Msg,
                  MLen);
               Ada.Text_IO.Put_Line (Msg (1 .. MLen));
            end if;
            Ada.Command_Line.Set_Exit_Status
              (if Cfg.Spark_Require_Set and then Failed then 1 else 0);
         end;
      end;
      return;
   end if;

   -- Completion mode: emit a shell completion script (bash/fish/zsh/pwsh)
   -- for this binary's flag set and exit. The script is generated from
   -- Config.Flag_List so it always matches the live CLI options.
   if Cfg.Completion_Mode then
      declare
         Shell : constant String :=
           (if Cfg.Completion_Shell_Len > 0
            then Cfg.Completion_Shell (1 .. Cfg.Completion_Shell_Len)
            else "bash");
      begin
         Ada.Text_IO.Put
           (Adacovex.Completion.Generate (Shell, Adacovex.Config.Flag_List));
      end;
      Ada.Command_Line.Set_Exit_Status (0);
      return;
   end if;

   Ada.Text_IO.Put_Line
     (Adacovex.Ansi.Bold
        ("adacovex v" & Adacovex.Version & " -- " & Target (1 .. TLen)));
   --  The banner names the resolved target. When the caller typed a
   --  different spelling, show it too, so the summary never hides the input.
   if Cfg.Target_Input_Len > 0
     and then Cfg.Target_Input (1 .. Cfg.Target_Input_Len)
              /= Target (1 .. TLen)
   then
      Ada.Text_IO.Put_Line
        (Adacovex.Ansi.Dim
           ("  given as: " & Cfg.Target_Input (1 .. Cfg.Target_Input_Len)));
   end if;

   -- Differential mode: compare against a git base ref and exit.
   if Cfg.Compare_Base_Len > 0 then
      Run_Diff;
      Ada.Command_Line.Set_Exit_Status (Exit_St);
      return;
   end if;

   -- Coverage-gate mode: check docstring coverage delta against a base ref.
   if Cfg.Coverage_Delta_Len > 0 then
      Run_Coverage;
      Ada.Command_Line.Set_Exit_Status (Exit_St);
      return;
   end if;

   -- Prove mode: run gnatprove on the target, then fall through to the normal
   -- assessment pipeline (which parses the freshly generated gnatprove.out).
   -- gnatprove is resolved from the toolkit, so the target needs no
   -- alire.toml dependency.
   if Cfg.Prove_Mode then
      Verbose ("prove mode: resolving gnatprove and running proof...");
      declare
         OK        : Boolean;
         Opts      : constant Adacovex.Prove.Prove_Options :=
           (Jobs              => Cfg.Prove_Jobs,
            Level             => Cfg.Prove_Level,
            Timeout           => Cfg.Prove_Timeout,
            Steps             => Cfg.Prove_Steps,
            Memlimit          => Cfg.Prove_Memlimit,
            --  The prover version choice (auto, a latest strategy, or a
            --  pinned version), already resolved through the flag, the
            --  environment, the project file, and the global file.
            GNATprove_Version =>
              Ada.Strings.Unbounded.To_Unbounded_String
                (Cfg.GNATprove_Version (1 .. Cfg.GNATprove_Version_Len)),
            Force             => Cfg.Prove_Force,
            No_Inlining       => Cfg.Prove_No_Inlining,
            --  Counterexamples are on by default so a failed check names the
            --  input that breaks it; --counterexamples=off forwards =off.
            Counterexamples   => Cfg.Prove_Counterexamples,
            --  Raw gnatprove flags from --args="...", forwarded verbatim.
            Extra_Args        => Cfg.Prove_Args,
            --  Quiet is the default (local runs suppress the default set);
            --  --quiet / --suppress-warnings[=SETS] pick the sets, and
            --  --verbose always shows every message.
            Suppress_Warnings =>
              Cfg.Prove_Suppress_Warnings and then not Cfg.Verbose,
            Suppress_Sets     => Cfg.Prove_Suppress_Sets,
            --  --fix reads the findings of this run, and a warm cache hit
            --  replays a stored summary without collecting any, so the fix
            --  pass always proves afresh.
            Cache             => Cfg.Cache_Enabled and then not Cfg.Prove_Fix,
            --  The coverage summary is on by default. --coverage and
            --  --no-coverage win over `[prove] coverage` in the global
            --  config file, which is read only for an unflagged run.
            Show_Coverage     => Cfg.Prove_Show_Coverage,
            --  --diagnostics selects the finding-detail shape: prose (the
            --  default), one JSON object, a Markdown table, or one JSON
            --  object per finding line.
            Diagnostics       => Cfg.Prove_Diagnostics);
         Findings  : Adacovex.Prove_Output.Failure_Stats;
         Fix_List  : Adacovex.Prove_Fix.Fix_List;
         All_Fixed : Boolean := True;
      begin
         Adacovex.Prove.Run_Prove (Target (1 .. TLen), Opts, OK, Findings);
         if Cfg.Prove_Fix and then OK then
            Fix_List := Adacovex.Prove_Fix.Collect (Findings);
            if Fix_List.Count > 0 then
               Adacovex.Prove_Fix.Run
                 (Target    => Target (1 .. TLen),
                  List      => Fix_List,
                  Opted     => Cfg.Fix_Paths (1 .. Cfg.Fix_Paths_Len),
                  Keep      => Cfg.Prove_Keep_Fix,
                  Opts      => Opts,
                  All_Fixed => All_Fixed);
            end if;
         end if;
         if not OK or else not All_Fixed then
            Ada.Command_Line.Set_Exit_Status (1);
            return;
         end if;
      end;
   end if;

   -- SBOM mode: generate a proof-aware software bill of materials.
   if Cfg.SBOM_Mode then
      Run_SBOM;
      Ada.Command_Line.Set_Exit_Status (Exit_St);
      return;
   end if;

   -- Step 1: Scan source files (strict mode scans everything + applies patches)
   Adacovex.Progress.Draw (Phase, Phase_Total, "scan");
   Phase := Phase + 1;
   Report_Scan_Options;
   declare
      Skip_List : String (1 .. Max_Path);
      SLen      : Natural := 0;
   begin
      if not Cfg.Strict_Mode then
         SLen := Cfg.Skip_Dir_Ct;
         for I in 1 .. SLen loop
            Skip_List (I) := Cfg.Skip_Dirs (I);
         end loop;
      end if;
      Adacovex.Parsers.Source.Scan_Project_Cached
        (Target (1 .. TLen),
         Skip_List (1 .. SLen),
         Packages,
         Skipped_Ct,
         Cache_Hits,
         Cache_Misses,
         Use_Cache     => Cfg.Cache_Enabled,
         Use_Gitignore => Cfg.Gitignore);
      if Skipped_Ct > 0 then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "Warning: "
            & Img (Skipped_Ct)
            & " source file(s) skipped: line exceeds Max_Line");
      end if;
   end;
   Verbose ("  found " & Img (Natural (Packages.Length)) & " packages");

   -- Apply docstring patches when in strict mode
   if Cfg.Strict_Mode then
      Verbose ("step 1b: applying docstring patches...");
      Adacovex.Parsers.Source.Apply_Patches (Target (1 .. TLen), Packages);
   end if;

   Doc_Metrics := Adacovex.Parsers.Source.Compute_Docstring_Metrics (Packages);
   Verbose
     ("  docstrings:"
      & Img (Doc_Metrics.Documented_Subprogs)
      & "/"
      & Img (Doc_Metrics.Total_Subprograms));

   -- Step 2: Parse GNATprove output
   Adacovex.Progress.Draw (Phase, Phase_Total, "proof");
   Phase := Phase + 1;
   declare
      Pth   : constant String :=
        Adacovex.Parsers.GNATprove.Find_Prove_Output (Target (1 .. TLen));
      Key   : String (1 .. 72);
      Key_L : Natural;
      Blob  : String (1 .. Adacovex.Cache.Max_Cache_Blob);
      Blen  : Natural;
      Found : Boolean;
   begin
      if Cfg.Cache_Enabled and then Pth'Length > 0 then
         declare
            H : constant String := Adacovex.Cache.Hash_File (Pth);
         begin
            Key (1 .. 6) := "prove:";
            Key (7 .. 6 + H'Length) := H;
            Key_L := 6 + H'Length;
            Adacovex.Cache.Get_Cached (Key (1 .. Key_L), Blob, Blen, Found);
            if Found and then Proof_Store.Deserialize (Blob (1 .. Blen), Proof)
            then
               Cache_Hits := Cache_Hits + 1;
               Success := True;
            else
               Adacovex.Parsers.GNATprove.Parse_Prove_From_Project
                 (Target (1 .. TLen), Proof, Success);
               if Success then
                  Cache_Misses := Cache_Misses + 1;
                  declare
                     S_Blob : constant String := Proof_Store.Serialize (Proof);
                  begin
                     if S_Blob'Length > 0 then
                        Adacovex.Cache.Put_Cached
                          (Key (1 .. Key_L), S_Blob, Success);
                     end if;
                  end;
               end if;
            end if;
         end;
      else
         Adacovex.Parsers.GNATprove.Parse_Prove_From_Project
           (Target (1 .. TLen), Proof, Success);
      end if;
   end;

   --  Full proof coverage: the SPARK coverage rollup is the evidence the
   --  Platinum level needs (every subprogram proved), and --serve reuses
   --  the same rollup for its Proof tab. Measure it only when a proof
   --  summary was parsed; with no proof artefacts there is no coverage to
   --  measure, and the level stays whatever the summary alone supports.
   if Proof.Total_VCs > 0 then
      declare
         Cov_Skipped : Natural;
      begin
         Adacovex.Spark_Coverage.Analyze
           (Target (1 .. TLen),
            "",
            Group_File,
            Cov_Units,
            Cov_Groups,
            Cov_Totals,
            Cov_Skipped,
            Cov_OK);
         Adacovex.Spark_Coverage.Apply_To_Proof (Cov_Totals, Cov_OK, Proof);
      end;
   end if;

   --  Show the proof-coverage summary line for a plain run too, when proof
   --  artefacts are available. --no-coverage / [prove] coverage = false hides
   --  it; the default is on, matching `adacovex prove`. A prove-mode run
   --  already printed the line in Run_Prove (on a fresh run and on a warm
   --  cache hit alike), so printing it here again would duplicate it.
   if not Cfg.Prove_Mode
     and then Cfg.Prove_Show_Coverage
     and then Proof.Total_VCs > 0
     and then Cov_OK
   then
      --  Reuse the rollup the level assessment measured above. A second
      --  walk of the target tree for the same numbers cost half of a warm
      --  run's file system traffic (debt D16).
      Adacovex.Prove.Report_Coverage_Line (Cov_Totals);
   end if;

   Verbose
     ("  spark level: "
      & Adacovex.Types.To_String (Proof.Level)
      & " ("
      & Img (Proof.Total_VCs)
      & " VCs)");
   if Proof.Coverage.Measured then
      Verbose
        ("  proof coverage: "
         & Img (Proof.Coverage.Subs_Proved)
         & "/"
         & Img (Proof.Coverage.Subs_Total)
         & " subprograms, "
         & Img (Proof.Coverage.Checks_Proved)
         & "/"
         & Img (Proof.Coverage.Checks_Total)
         & " checks");
   end if;

   -- Step 3: Parse test results
   Adacovex.Progress.Draw (Phase, Phase_Total, "tests");
   Phase := Phase + 1;
   declare
      Pth   : constant String :=
        Adacovex.Parsers.Tests.Find_Test_Result (Target (1 .. TLen));
      Key   : String (1 .. 72);
      Key_L : Natural;
      Blob  : String (1 .. Adacovex.Cache.Max_Cache_Blob);
      Blen  : Natural;
      Found : Boolean;
   begin
      if Cfg.Cache_Enabled and then Pth'Length > 0 then
         declare
            H : constant String := Adacovex.Cache.Hash_File (Pth);
         begin
            Key (1 .. 6) := "tests:";
            Key (7 .. 6 + H'Length) := H;
            Key_L := 6 + H'Length;
            Adacovex.Cache.Get_Cached (Key (1 .. Key_L), Blob, Blen, Found);
            if Found and then Test_Store.Deserialize (Blob (1 .. Blen), Tests)
            then
               Cache_Hits := Cache_Hits + 1;
               Success := True;
            else
               Adacovex.Parsers.Tests.Parse_Test_Result_From_Project
                 (Target (1 .. TLen), Tests, Success);
               if Success then
                  Cache_Misses := Cache_Misses + 1;
                  declare
                     S_Blob : constant String := Test_Store.Serialize (Tests);
                  begin
                     if S_Blob'Length > 0 then
                        Adacovex.Cache.Put_Cached
                          (Key (1 .. Key_L), S_Blob, Success);
                     end if;
                  end;
               end if;
            end if;
         end;
      else
         Adacovex.Parsers.Tests.Parse_Test_Result_From_Project
           (Target (1 .. TLen), Tests, Success);
      end if;
   end;

   -- Step 4: Assess compliance (standard-aware level label)
   Adacovex.Progress.Draw (Phase, Phase_Total, "compliance");
   Phase := Phase + 1;
   declare
      Field : Desc_Field := (others => ' ');
   begin
      Adacovex.Compliance.DAL.Assess_Standard
        (Cfg.Standard_Target,
         Cfg.DAL_Target,
         Target (1 .. TLen),
         Packages,
         Proof,
         Tests,
         DAL_Assess,
         Use_Cache => Cfg.Cache_Enabled);
      if Skipped_Ct > 0 then
         --  A skipped source file means the source set is incomplete; the
         --  assessment cannot claim compliance for unread code, so the DAL is
         --  Unmet regardless of the other criteria.
         declare
            Msg : constant String :=
              Img (Skipped_Ct)
              & " source file(s) skipped: line exceeds Max_Line";
         begin
            if Msg'Length <= Max_Desc_Str then
               Field (1 .. Msg'Length) := Msg;
            end if;
            DAL_Assess.Failed_Reasons.Append (Field);
         end;
         DAL_Assess.Status := Unmet;
         Exit_St := 1;
      end if;
   end;
   Verbose ("  dal status: " & Adacovex.Types.To_String (DAL_Assess.Status));

   --  CI threshold gates (--require-spark / --require-docstrings /
   --  --require-tests / --require-proof). When set, the assessment fails
   --  loudly (exit code 1, explicit reason) if the target is below the
   --  pinned minimum -- an extra gate on top of the DAL criteria that lets a
   --  workflow require e.g. Gold SPARK, 100% docstrings, 2394 passing
   --  tests, and 100% proved VCs and fail if any slips.
   declare
      All_Pass : Boolean := True;
      Prf_Cov  : Natural := 0;
   begin
      if Proof.Total_VCs > 0 then
         Prf_Cov := (Proof.Proved_VCs * 100) / Proof.Total_VCs;
      end if;

      if Cfg.Require_SPARK_Set and then Proof.Level < Cfg.Require_SPARK then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "  CI GATE: SPARK level "
            & Adacovex.Types.To_String (Proof.Level)
            & " below required "
            & Adacovex.Types.To_String (Cfg.Require_SPARK)
            & " (--require-spark)");
         All_Pass := False;
      end if;

      if Cfg.Require_Docstrings_Set
        and then Doc_Metrics.Coverage_Pct < Cfg.Require_Docstrings
      then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "  CI GATE: docstring coverage "
            & Img (Doc_Metrics.Coverage_Pct)
            & "% below required "
            & Img (Cfg.Require_Docstrings)
            & "% (--require-docstrings)");
         All_Pass := False;
      end if;

      if Cfg.Require_Tests_Set and then Tests.Total_Passed < Cfg.Require_Tests
      then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "  CI GATE: "
            & Img (Tests.Total_Passed)
            & " passing tests below required "
            & Img (Cfg.Require_Tests)
            & " (--require-tests)");
         All_Pass := False;
      end if;

      if Cfg.Require_Proof_Set and then Prf_Cov < Cfg.Require_Proof then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "  CI GATE: proved-VC coverage "
            & Img (Prf_Cov)
            & "% below required "
            & Img (Cfg.Require_Proof)
            & "% (--require-proof)");
         All_Pass := False;
      end if;

      if not All_Pass then
         Exit_St := 1;
      end if;
   end;

   if DAL_Assess.Status /= Achieved then
      Exit_St := 1;
   end if;

   -- Step 5: Render ANSI summary (stdout)
   Adacovex.Progress.Draw (Phase, Phase_Total, "render");
   Phase := Phase + 1;
   Adacovex.Renderers.ANSI.Render_Summary
     (Doc_Metrics,
      Proof,
      Tests,
      DAL_Assess,
      Packages,
      Use_Color,
      Cfg.Standard_All,
      Cache_Hits,
      Cache_Misses,
      Adacovex.Cache.Eviction_Count);

   -- Step 6: Emit SVG badges if requested
   if Cfg.Emit_SVG then
      Adacovex.Progress.Draw (Phase, Phase_Total, "badges");
      Phase := Phase + 1;
      declare
         Dir : String renames Cfg.SVG_Path (1 .. Cfg.SVG_Path_Len);
      begin
         Adacovex.Renderers.SVG.Write_Badge_To_File
           (Dir & "/spark.svg",
            Adacovex.Renderers.SVG.Render_SPARK_Badge (Proof.Level));
         Adacovex.Renderers.SVG.Write_Badge_To_File
           (Dir & "/tests.svg",
            Adacovex.Renderers.SVG.Render_Tests_Badge (Tests));
         if Cfg.Standard_All then
            for Std in Adacovex.Types.Compliance_Standard loop
               Adacovex.Renderers.SVG.Write_Badge_To_File
                 (Dir & "/" & Adacovex.Types.Standard_Slug (Std) & ".svg",
                  Adacovex.Renderers.SVG.Render_Compliance_Badge
                    (DAL_Assess, Std));
            end loop;
         else
            Adacovex.Renderers.SVG.Write_Badge_To_File
              (Dir
               & "/"
               & Adacovex.Types.Standard_Slug (DAL_Assess.Standard)
               & ".svg",
               Adacovex.Renderers.SVG.Render_Compliance_Badge
                 (DAL_Assess, DAL_Assess.Standard));
         end if;
         Adacovex.Renderers.SVG.Write_Badge_To_File
           (Dir & "/docs.svg",
            Adacovex.Renderers.SVG.Render_Docstring_Badge (Doc_Metrics));
         Verbose ("  svg badges written to " & Dir);
      end;
   end if;

   -- Step 7: Emit Markdown reports if requested
   if Cfg.Emit_Markdown then
      Adacovex.Progress.Draw (Phase, Phase_Total, "markdown");
      Phase := Phase + 1;
      declare
         Dir : String renames Cfg.MD_Path (1 .. Cfg.MD_Path_Len);
      begin
         Adacovex.Renderers.Markdown.Generate_Verification_Report
           (Dir & "/VERIFICATION.md",
            Doc_Metrics,
            Proof,
            Tests,
            DAL_Assess,
            Packages,
            Cfg.Standard_All);
         Adacovex.Renderers.Markdown.Generate_Trace_Matrix
           (Dir & "/TRACE.md", Packages);
      end;
      Verbose
        ("  markdown reports written to "
         & Cfg.MD_Path (1 .. Cfg.MD_Path_Len));
   end if;

   -- Step 7b: Emit the JSON metrics + dependency export if requested
   if Cfg.Emit_Metrics then
      Verbose ("step 7b/9: emitting metrics export...");
      declare
         Graph    : Adacovex.Types.Implementation.Component_Vectors.Vector;
         GOK      : Boolean;
         Out_Path : constant String :=
           Cfg.Metrics_Path (1 .. Cfg.Metrics_Path_Len);
         F        : Ada.Text_IO.File_Type;
         JSON     : String (1 .. 1_000_000);
         JLen     : Natural := 0;
         J        : Natural := 1;
      begin
         Adacovex.Parsers.Manifest.Build_Dependency_Graph
           (Target (1 .. TLen),
            Cfg.Manifest_Path (1 .. Cfg.Manifest_Len),
            Graph,
            GOK,
            Use_Cache => Cfg.Cache_Enabled);
         --  Discover system-tool dev dependencies for dashboard parity with
         --  the SBOM (python3, git, gnatprove, ... referenced by the
         --  project's build/dev files and present on PATH).
         if GOK then
            Adacovex.Parsers.Manifest.Discover_System_Dev_Deps
              (Target (1 .. TLen), Graph);
         end if;
         declare
            Metrics_JSON : constant String :=
              Adacovex.Renderers.HTML.Render_Metrics_JSON
                (Doc_Metrics, Proof, Tests, DAL_Assess, Cfg.Standard_All);
            Deps_JSON    : constant String :=
              Adacovex.Renderers.HTML.Render_Deps_JSON (Graph);
         begin
            --  Combine into one document: strip the surrounding braces of
            --  each and merge under keys "metrics" and "dependencies".
            --  Simpler: metrics{...} + deps{...} side by side as two keys.
            declare
               M : constant String :=
                 "{""metrics"":"
                 & Metrics_JSON
                 & ",""dependencies"":"
                 & Deps_JSON
                 & "}";
            begin
               if M'Length <= JSON'Length then
                  JSON (1 .. M'Length) := M;
                  JLen := M'Length;
               end if;
            end;
         end;
         if JLen > 0 then
            begin
               Ada.Text_IO.Create (F, Ada.Text_IO.Out_File, Out_Path);
               Ada.Text_IO.Put_Line (F, JSON (1 .. JLen));
               Ada.Text_IO.Close (F);
               Ada.Text_IO.Put_Line
                 ("metrics export written to "
                  & Out_Path
                  & " ("
                  & Img (JLen)
                  & " bytes)");
            exception
               when others =>
                  Ada.Text_IO.Put_Line
                    (Ada.Text_IO.Standard_Error,
                     "Warning: could not write metrics export to " & Out_Path);
            end;
         else
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "Warning: metrics export too large to buffer; skipped");
         end if;
      end;
   end if;

   -- Step 8: Automatically emit a proof-aware SBOM (unless --no-sbom)
   if not Cfg.No_SBOM then
      Adacovex.Progress.Draw (Phase, Phase_Total, "sbom");
      Phase := Phase + 1;
      declare
         Skip_List : String (1 .. Max_Path);
         SLen      : Natural := 0;
      begin
         if not Cfg.Strict_Mode then
            SLen := Cfg.Skip_Dir_Ct;
            for I in 1 .. SLen loop
               Skip_List (I) := Cfg.Skip_Dirs (I);
            end loop;
         end if;
         Generate_SBOM
           (Skip_List (1 .. SLen), SLen, Cfg.SBOM_Out (1 .. Cfg.SBOM_Out_Len));
      end;
   end if;

   -- Step 9: Start HTTP server if requested
   if Cfg.Serve_Mode then
      Adacovex.Progress.Draw (Phase, Phase_Total, "serve");
      Phase := Phase + 1;
      Adacovex.Progress.Finish;
      declare
         State : Adacovex.Server.HTTP.Server_State;
         GOK   : Boolean;
      begin
         State.Port := Cfg.Port;
         State.Workers := Cfg.Serve_Workers;
         State.Watching := Cfg.Serve_Watch;
         State.Doc_Metrics := Doc_Metrics;
         State.Proof := Proof;
         State.Tests := Tests;
         State.DAL_Assess := DAL_Assess;
         State.Packages := Packages;
         State.All_Standards := Cfg.Standard_All;
         State.Theme := Cfg.Theme;
         --  The Proof tab panel and /api/spark serve the rollup the level
         --  classifier already measured, so the dashboard and the SPARK
         --  level always describe the same numbers (best effort: a
         --  missing artefact set serves the "run adacovex prove" note).
         State.Spark_Totals := Cov_Totals;
         State.Spark_Groups := Cov_Groups;
         State.Spark_OK := Cov_OK;
         --  Resolve the dependency graph so /api/deps can serve it (best
         --  effort: an unresolvable graph serves an empty dependency list).
         Adacovex.Parsers.Manifest.Build_Dependency_Graph
           (Target (1 .. TLen),
            Cfg.Manifest_Path (1 .. Cfg.Manifest_Len),
            State.Graph,
            GOK,
            Use_Cache => Cfg.Cache_Enabled);
         --  Discover system-tool dev dependencies so the served dashboard
         --  shows the same system deps as the SBOM (feature parity).
         if GOK then
            Adacovex.Parsers.Manifest.Discover_System_Dev_Deps
              (Target (1 .. TLen), State.Graph);
         end if;
         if not GOK then
            Verbose ("serving dashboard with empty dependency graph");
         end if;
         --  Run metadata for /api/info: the target, the selected standard,
         --  the result-cache counters, and the assessment wall time (the
         --  run up to this point, since the server then blocks). The
         --  Long_Long_Integer form of the millisecond count cannot
         --  overflow, so the clamp below always holds.
         State.Target_Path :=
           Ada.Strings.Unbounded.To_Unbounded_String (Target (1 .. TLen));
         --  /api/info carries the caller's spelling beside the resolved
         --  one, matching the banner and the option summary.
         State.Target_Input :=
           Ada.Strings.Unbounded.To_Unbounded_String
             (if Cfg.Target_Input_Len > 0
              then Cfg.Target_Input (1 .. Cfg.Target_Input_Len)
              else Target (1 .. TLen));
         State.Standard_Target := Cfg.Standard_Target;
         State.Cache_Hits := Cache_Hits;
         State.Cache_Misses := Cache_Misses;
         declare
            Assess_MS : constant Long_Long_Integer :=
              Long_Long_Integer (Clock - Start_Time) * 1_000;
         begin
            State.Assessment_MS :=
              (if Assess_MS <= 0
               then 0
               elsif Assess_MS > Long_Long_Integer (Natural'Last)
               then Natural'Last
               else Natural (Assess_MS));
         end;
         Adacovex.Server.HTTP.Start (State);
      end;
   end if;

   Adacovex.Progress.Finish;

   -- Timing footer
   declare
      Elapsed : constant Duration := Clock - Start_Time;
   begin
      Ada.Text_IO.Put_Line
        (Adacovex.Ansi.Dim ("Completed in" & Duration'Image (Elapsed)));
   end;

   Verbose
     ("dir-cache: hits="
      & Natural'Image (Adacovex.Dir_Cache.Hits)
      & " misses="
      & Natural'Image (Adacovex.Dir_Cache.Misses));

   Ada.Command_Line.Set_Exit_Status (Exit_St);

exception
   when E : others =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "Error: " & Ada.Exceptions.Exception_Message (E));
      Ada.Command_Line.Set_Exit_Status (1);
end Adacovex_Main;
