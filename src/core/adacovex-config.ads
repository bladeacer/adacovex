with Adacovex.Types;
with Ada.Containers.Indefinite_Vectors;
with Ada.Strings.Unbounded;

--  Command-line argument parser for adacovex.
--  Parses short and long option forms (--key=value and --key value)
--  and returns a populated CLI_Config record.
--  HLR-CLI: CLI argument parsing

package Adacovex.Config is

   --  Every option one run is configured with, as the parser fills it.
   type CLI_Config is record
      Target_Path : String (1 .. Types.Max_Path);
      Target_Len  : Natural := 0;

      --  The target exactly as the caller typed it (or the current
      --  directory when no --target was given), kept before Target_Path is
      --  expanded to an absolute, normalised spelling. The banner and the
      --  JSON API show the resolved form, and the option summary shows this
      --  one, so a reader can still recognise what they typed.
      Target_Input     : String (1 .. Types.Max_Path);
      Target_Input_Len : Natural := 0;
      Manifest_Path    : String (1 .. Types.Max_Path);
      Manifest_Len     : Natural := 0;
      DAL_Target       : Types.DAL_Level := Types.DAL_C;
      Standard_Target  : Types.Compliance_Standard := Types.DO_178C;

      --  True when --standard=all is given. The assessment runs once at the
      --  shared tier. It emits badges and reports for every compliance
      --  standard (DO-178C, ISO 26262, IEC 62304) instead of the selected
      --  one.
      Standard_All : Boolean := False;

      --  True when the user passes --standard, --asil, or --class
      --  explicitly. The sbom subcommand and the serve dashboard default to
      --  Standard_All when none is given. The SBOM carries the joined
      --  all-standards properties, and the dashboard renders every standard.
      --  An explicit standard flag narrows them to that single standard.
      Standard_Explicit : Boolean := False;
      Serve_Mode        : Boolean := False;
      Port              : Positive := 8080;

      --  Number of HTTP server task-pool workers for --serve (default: 4).
      --  --serve-workers=N raises or lowers how many concurrent requests the
      --  dashboard server handles. Only relevant with --serve.
      Serve_Workers     : Positive := 4;
      Serve_Workers_Set : Boolean := False;

      --  True when serve refreshes the document metrics as the target's
      --  sources change. Watch is on by default for serve; --no-watch turns
      --  it off, and --watch states it explicitly.
      Serve_Watch     : Boolean := True;
      Serve_Watch_Set : Boolean := False;

      --  Display timezone override (--tz / --timezone). Empty means UTC+0
      --  (timestamps are stored as UTC+0 by default). --tz=local opts into
      --  the operating system's local timezone for this invocation.
      --  Accepted forms: a well-known IANA name ("Asia/Singapore"), a fixed
      --  UTC/GMT offset ("UTC+8", "GMT+8", "UTC+08", "GMT+08", "UTC+08:30"),
      --  or "local" for the operator's wall-clock zone. See
      --  Adacovex.Timezones. Consumed by `status` and the local
      --  date/time reports.
      Time_Zone     : String (1 .. Types.Max_Filename);
      Time_Zone_Len : Natural := 0;

      --  Comma-separated file extensions to skip in `complexity` mode
      --  (--excludes=md,rst). Only valid with the complexity subcommand.
      Complexity_Excludes : String (1 .. Types.Max_Filename);
      Excludes_Len        : Natural := 0;

      --  Comma-separated path fragments to skip in `complexity` mode
      --  (--skip-path=PATH, repeatable). A file whose full path contains
      --  one of the fragments is excluded from the complexity/LOC gate.
      --  Only valid with the complexity subcommand.
      Complexity_Skip_Paths : String (1 .. Types.Max_Path);
      Skip_Paths_Len        : Natural := 0;

      --  Dashboard colour theme for --serve (system/light/dark). "system"
      --  follows the browser's prefers-color-scheme. "light" and "dark"
      --  force a theme. Relevant only with --serve.
      Theme         : Types.Dashboard_Theme := Types.System_Theme;
      No_SVG        : Boolean := False;
      Emit_SVG      : Boolean := True;
      SVG_Path      : String (1 .. Types.Max_Path);
      SVG_Path_Len  : Natural := 0;
      Emit_Markdown : Boolean := False;
      MD_Path       : String (1 .. Types.Max_Path);
      MD_Path_Len   : Natural := 0;

      --  True when --no-md is given. Like --no-svg it wins over the emit
      --  forms: no Markdown report is written even when --emit-markdown,
      --  --emit-md, or --md-path is also present.
      No_Markdown      : Boolean := False;
      Emit_Metrics     : Boolean := False;
      Metrics_Path     : String (1 .. Types.Max_Path);
      Metrics_Path_Len : Natural := 0;
      Verbose          : Boolean := False;
      Strict_Mode      : Boolean := True;

      --  True when --no-progress is given. A run prints one progress line
      --  per phase instead of redrawing a bar in place, so a captured log
      --  stays plain. No_Progress_Set records the explicit flag, so the
      --  configuration file can supply the default without overriding it.
      No_Progress     : Boolean := False;
      No_Progress_Set : Boolean := False;

      --  Result caching (see Adacovex.Cache). Enabled by default. The
      --  cache is keyed by the SHA-256 of each analysed input. Unchanged
      --  code is served from disk instead of re-scanned, re-parsed, or
      --  re-proved.
      Cache_Enabled     : Boolean := True;
      Cache_Dir         : String (1 .. Types.Max_Path);
      Cache_Dir_Len     : Natural := 0;
      Cache_Max_Entries : Natural := 4096;

      --  Entry lifetime in days (--cache-expiry=DAYS; [cache] expiry-days
      --  in a configuration file). A load older than the lifetime is a miss
      --  and removes the entry. Zero means entries never expire.
      Cache_Expiry_Days : Natural := 7;
      Cache_Expiry_Set  : Boolean := False;

      --  True when --cache-clear is given: remove every entry under the
      --  resolved cache root, print the path and the entry count, and exit.
      Cache_Clear : Boolean := False;

      CLI_Error : Boolean := False;

      --  True when an unknown flag or argument is rejected and no similar
      --  known flag is found to suggest (Suggest_Flags returned ""). The
      --  main program prints the full usage text to stdout after the error.
      --  A totally unrecognised token still lands the user on the flag list
      --  instead of a bare one-line error.
      Unknown_No_Suggest : Boolean := False;

      Help_Requested    : Boolean := False;
      Help_Topic        : String (1 .. Types.Max_Path);
      Help_Topic_Len    : Natural := 0;
      Version_Requested : Boolean := False;
      Man_Mode          : Boolean := False;

      --  True when the command line is empty. A bare invocation asks for a
      --  flag: Help_Requested is set as well, and the main program prints
      --  the usage plus a hint that names --target=. The old bare form ran
      --  an assessment on the current directory; --target=. is its exact
      --  replacement.
      Bare_Invocation : Boolean := False;

      --  True when the `init` subcommand is given. It writes the sample
      --  project configuration into the target directory and exits. It
      --  shares --force with man and tldr to overwrite an existing file.
      Init_Mode : Boolean := False;

      --  True when the tldr subcommand is given. It installs the bundled
      --  tldr page into the local client and is a standalone mode, like
      --  man. It shares --check and --force with the man subcommand.
      Tldr_Mode : Boolean := False;

      --  True when --check is given. With the man subcommand it checks the
      --  installed man page; with the tldr subcommand it checks the
      --  installed tldr page.
      Man_Check : Boolean := False;

      --  True when --force is given in man or tldr mode (always rewrite the
      --  installed page). Prove mode uses Prove_Force.
      Man_Force : Boolean := False;

      --  --dir=PATH override for the man subcommand (install under
      --  PATH/man1). The tldr subcommand uses the detected client's own
      --  page directory instead.
      Man_Dir     : String (1 .. Types.Max_Path);
      Man_Dir_Len : Natural := 0;
      Skip_Dir_Ct : Natural := 0;
      Skip_Dirs   : Types.Name_Field;

      --  True when the source walk also skips every directory and file the
      --  target's root `.gitignore` lists. On by default: a tree git already
      --  ignores is not authored source. --no-gitignore turns it off for one
      --  run, and [scan] gitignore holds the project default.
      Gitignore           : Boolean := True;
      Gitignore_Set       : Boolean := False;
      Compare_Base        : String (1 .. Types.Max_Path);
      Compare_Base_Len    : Natural := 0;
      Coverage_Delta      : String (1 .. Types.Max_Path);
      Coverage_Delta_Len  : Natural := 0;
      Prove_Mode          : Boolean := False;
      Complexity_Mode     : Boolean := False;
      Status_Mode         : Boolean := False;
      Spark_Coverage_Mode : Boolean := False;

      --  spark-coverage subcommand options. --group selects the row
      --  grouping (file/folder/package), --metric selects the metric
      --  shown first and used for the default gate, --spark-format
      --  selects text or JSON output, --min-coverage filters display
      --  rows, --require-coverage sets the CI gate, and --gate-metric
      --  names which metric the gate applies to.
      Spark_Group       : Types.Spark_Group_Kind := Types.Group_File;
      Spark_Metric      : Types.Spark_Metric_Kind := Types.Metric_Statements;
      Spark_Report      : Types.Spark_Report_Kind := Types.Spark_Text;
      Spark_Min         : Natural := 0;
      Spark_Require     : Natural := 0;      --  minimum verified %
      Spark_Require_Set : Boolean := False;
      Spark_Gate_Metric : Types.Spark_Metric_Kind := Types.Metric_Statements;

      --  True when the user gives `status --export[=PATH]`. The status
      --  report is written as machine-readable JSON to PATH (or stdout when
      --  no path is supplied). It replaces the human-readable text report.
      Status_Export          : Boolean := False;
      Status_Export_Path     : String (1 .. Types.Max_Path);
      Status_Export_Path_Len : Natural := 0;

      --  True when the user gives `status --metrics`. The status report is
      --  printed as a compact key=value metrics summary (one per line).
      --  Shell scripts and CI can consume it without parsing prose.
      Status_Metrics       : Boolean := False;
      Completion_Mode      : Boolean := False;
      Completion_Shell     : String (1 .. Types.Max_Filename);
      Completion_Shell_Len : Natural := 0;
      SBOM_Mode            : Boolean := False;
      SBOM_Format          : Types.SBOM_Format_Kind := Types.CycloneDX_JSON;
      SBOM_Out             : String (1 .. Types.Max_Path);
      SBOM_Out_Len         : Natural := 0;
      No_SBOM              : Boolean := False;

      --  GNATprove invocation options (prove mode). A value of -1 means
      --  "not configured". --jobs auto-detects the core count. The level,
      --  timeout, steps, and memlimit options are not passed to gnatprove.
      --  --jobs=0 forwards -j0 (all cores). The prove subcommand applies
      --  its own --steps=10000 default when --steps is not passed (see
      --  Build_Option_String). Proofs then get a reproducible budget
      --  instead of gnatprove's step-limit false negatives.
      Prove_Jobs     : Integer := -1;
      Prove_Level    : Integer := -1;
      Prove_Timeout  : Integer := -1;
      Prove_Steps    : Integer := -1;
      Prove_Memlimit : Integer := -1;

      --  How the prove subcommand chooses the gnatprove version
      --  (`--gnatprove-version`): `auto` (the default), `latest-major`,
      --  `latest-minor`, `latest-patch`, or a pinned version. Empty keeps
      --  the automatic resolution order. The grammar and the resolution
      --  live in Adacovex.Prover_Version.
      GNATprove_Version     : String (1 .. Types.Max_Id_Str);
      GNATprove_Version_Len : Natural := 0;
      Prove_Force           : Boolean := False;
      Prove_No_Loop_Unroll  : Boolean := False;
      Prove_No_Inlining     : Boolean := False;

      --  True when `--fix` is given. With no path the prove subcommand only
      --  reports the files that hold a fixable warning; with one or more
      --  `--fix=PATH` values it edits exactly those files.
      Prove_Fix      : Boolean := False;
      Prove_Keep_Fix : Boolean := False;

      --  The `--fix=PATH` opt-in list, separated by commas. A file the list
      --  does not name is never edited.
      Fix_Paths     : String (1 .. Types.Max_Path);
      Fix_Paths_Len : Natural := 0;

      --  True when the prove subcommand asks gnatprove for a counterexample
      --  on every failed check (--counterexamples=on, the default).
      --  --counterexamples=off turns the search off, so a run that only
      --  wants the verdict spends no prover time on it.
      Prove_Counterexamples : Boolean := True;

      --  True when --counterexamples is given. Only the explicit form is a
      --  prove-mode flag for the "requires the prove subcommand" check.
      Prove_Counterexamples_Explicit : Boolean := False;

      --  Quiet-by-default prove output. Unless --verbose is given, the
      --  prove subcommand hides GNATprove's benign informational messages
      --  from stdout. The hidden set is the default suppression set
      --  (loop-unrolling and inlining notices). --verbose always wins over
      --  it and shows every message. CI passes --verbose because CI output
      --  stays authoritative. The default is True. Local runs are quiet
      --  without any flag.
      Prove_Suppress_Warnings : Boolean := True;

      --  Comma-separated suppression-set names for --suppress-warnings=SETS
      --  (and --quiet, which is the default set). Empty means the default
      --  set (unrolling-inlining). A set name suppresses gnatprove info
      --  tags `[info-<SET>]` (or `[<SET>]`). See
      --  Adacovex.Prove.Replay_Suppressed.
      Prove_Suppress_Sets : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;

      --  True when the user explicitly passes --quiet or --suppress-warnings.
      --  This differs from the quiet-by-default state. Only the explicit
      --  form is a prove-mode flag for the "requires the prove subcommand"
      --  validation. A plain local run never trips it.
      Prove_Suppress_Explicit : Boolean := False;

      --  True when the prove summary prints the proof-coverage line after a
      --  successful run. It is on by default. --no-coverage turns it off,
      --  --coverage forces it on, and `[prove] coverage = false` in the
      --  global config file turns it off for every local run.
      Prove_Show_Coverage : Boolean := True;

      --  True when --coverage or --no-coverage is given. Only the explicit
      --  form is a prove-mode flag for the "requires the prove subcommand"
      --  validation, and an explicit flag wins over the config file.
      Prove_Coverage_Explicit : Boolean := False;

      --  Shape of the prove diagnostics block (`--diagnostics=`). The
      --  default (text) keeps the prose block; json, md, and jsonl carry the
      --  same facts in a machine- or report-readable form.
      Prove_Diagnostics : Types.Diagnostics_Format := Types.Diagnostics_Text;

      --  True when --diagnostics is given. Only the explicit form is a
      --  prove-mode flag for the "requires the prove subcommand" check.
      Prove_Diagnostics_Explicit : Boolean := False;

      --  Raw GNATprove arguments passed through verbatim (--args="...").
      --  The value is space-split into individual gnatprove command-line
      --  tokens and appended to the option list the prove subcommand
      --  builds. Only valid with the prove subcommand.
      Prove_Args : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;

      --  CI threshold gates (default: all off). When set, the assessment
      --  fails with exit code 1 and an explicit reason if the target does
      --  not meet the minimum required level. These are extra gates on top
      --  of the DAL criteria. A CI workflow pins these values to stop a
      --  regression from slipping through unnoticed.
      Require_SPARK          : Types.SPARK_Level := Types.Stone;
      Require_SPARK_Set      : Boolean := False;
      Require_Docstrings     : Natural := 0;  --  minimum docstring coverage %
      Require_Docstrings_Set : Boolean := False;
      Require_Tests          : Natural := 0;  --  minimum passing test count
      Require_Tests_Set      : Boolean := False;
      Require_Proof          : Natural := 0;  --  minimum proved-VC coverage %
      Require_Proof_Set      : Boolean := False;
   end record;

   --  Parse Ada.Command_Line arguments and return a fully populated config.
   --  The parser reads command-line arguments via Ada.Command_Line.
   --  Default values are used for any option not provided. It resolves
   --  relative target paths to absolute paths. It checks that the target's
   --  manifest file exists.
   --  @return Fully populated CLI_Config from parsed command-line arguments.
   function Parse_CLI return CLI_Config
   with
     Post =>
       Parse_CLI'Result.Target_Len <= Types.Max_Path
       and then Parse_CLI'Result.Manifest_Len <= Types.Max_Path
       and then Parse_CLI'Result.SVG_Path_Len <= Types.Max_Path
       and then Parse_CLI'Result.MD_Path_Len <= Types.Max_Path
       and then Parse_CLI'Result.Metrics_Path_Len <= Types.Max_Path
       and then Parse_CLI'Result.Compare_Base_Len <= Types.Max_Path
       and then Parse_CLI'Result.Coverage_Delta_Len <= Types.Max_Path
       and then Parse_CLI'Result.SBOM_Out_Len <= Types.Max_Path
       and then Parse_CLI'Result.Man_Dir_Len <= Types.Max_Path
       and then Parse_CLI'Result.Prove_Jobs in -1 .. 1024
       and then Parse_CLI'Result.Prove_Level in -1 .. 4
       and then Parse_CLI'Result.Prove_Timeout in -1 .. 3600
       and then Parse_CLI'Result.Prove_Steps in -1 .. 100_000_000
       and then Parse_CLI'Result.Prove_Memlimit in -1 .. 1_000_000
       and then Parse_CLI'Result.Require_Docstrings in 0 .. 100
       and then Parse_CLI'Result.Require_Proof in 0 .. 100
       and then Parse_CLI'Result.Spark_Min in 0 .. 100
       and then Parse_CLI'Result.Spark_Require in 0 .. 100
       and then Parse_CLI'Result.Help_Topic_Len <= Types.Max_Path;

   --  Add a directory name to the comma-separated skip list.
   --  The procedure appends Name to the Skip_Dirs field. It inserts a ','
   --  separator if the list is non-empty.
   --  @param Cfg  Config record to modify.
   --  @param Name  Directory name to add to skip list.
   procedure Add_Skip_Dir (Cfg : in out CLI_Config; Name : String);

   --  All known CLI flag names, space-separated. The "did you mean"
   --  suggestion walks the same list. The shell-completion generator
   --  embeds the live flag set into the scripts it emits.
   --  @return Space-separated flag names (without leading dashes).
   function Flag_List return String
   with Post => Flag_List'Result'Length > 0, Global => null;

   --  Print usage help text to standard output.
   --  The procedure displays all CLI options, default values, and usage
   --  examples.
   --  @return Print usage information to stdout.
   procedure Print_Usage;

   --  Print contextual help for a single flag or subcommand.
   --  The procedure matches Topic case-insensitively, with or without the
   --  leading "--" (for example "serve", "--serve", "standard",
   --  "--standard"). It prints flag-specific detail (purpose, accepted
   --  values, related flags) for known topics. It prints the full usage
   --  text for "help" itself. For anything else it prints a short
   --  "unknown topic" notice followed by the full usage.
   --  @param Topic  Flag or subcommand name to explain.
   procedure Print_Topic_Help (Topic : String);

   --  The file name of a configuration file, used in the project directory
   --  and in the platform configuration directory alike.
   Config_File_Name : constant String := "adacovex.toml";

   --  The values one configuration file supplies. A key that the file does
   --  not mention keeps its "set" flag False (or its -1 / 0 sentinel), so it
   --  never overwrites a built-in default or another file. `[prove] jobs`,
   --  `level`, `timeout`, `steps`, and `memlimit` take an integer;
   --  `[prove] coverage` takes true or false; `[complexity] excludes` and
   --  `skip-path` take a comma-separated string; `[cache] expiry-days` takes
   --  a non-negative integer (0 means never expire). `[init] scaffold` takes true
   --  or false; only the global file reads it, and it turns the `init`
   --  subcommand off for every project on the machine. `[scan] gitignore`
   --  takes true or false and sets whether the source walk honours the
   --  target's root `.gitignore`.
   type Config_Settings is record
      Coverage           : Boolean := True;
      Coverage_Set       : Boolean := False;
      Scaffold           : Boolean := True;
      Scaffold_Set       : Boolean := False;
      Progress           : Boolean := True;
      Progress_Set       : Boolean := False;
      Gitignore          : Boolean := True;
      Gitignore_Set      : Boolean := False;
      Jobs               : Integer := -1;
      Level              : Integer := -1;
      Timeout            : Integer := -1;
      Steps              : Integer := -1;
      Memlimit           : Integer := -1;
      Excludes           : String (1 .. Types.Max_Filename);
      Excludes_Len       : Natural := 0;
      Skip_Paths         : String (1 .. Types.Max_Path);
      Skip_Paths_Len     : Natural := 0;
      --  Comma-separated directory names the source walk skips
      --  (`[scan] skip-dir`). The list adds to the built-in defaults and
      --  wins over a `.gitignore` negation, like `--skip-dir`.
      Scan_Skip_Dirs     : String (1 .. Types.Max_Filename);
      Scan_Skip_Dirs_Len : Natural := 0;
      --  The prover version choice (`[prove] gnatprove-version`): auto,
      --  a latest strategy, or a pinned version.
      Prover_Version     : String (1 .. Types.Max_Id_Str);
      Prover_Version_Len : Natural := 0;
      --  Cache entry lifetime in days (`[cache] expiry-days`). -1 means the
      --  file does not set it; 0 is a valid value (never expire).
      Expiry_Days        : Integer := -1;
   end record;

   --  Read one `adacovex.toml`. A missing or unreadable file returns the
   --  defaults (every key unset). An unknown key, an unknown section, a
   --  comment, and a bare `#` after a value are all ignored, so a file is
   --  safe to extend. Values may be quoted; an integer that is not an
   --  integer is ignored rather than failing the run.
   --  @param Path  Configuration file to read.
   --  @return The settings the file supplies.
   function Read_Settings (Path : String) return Config_Settings;

   --  Merge two settings sets key by key: every key Override supplies wins,
   --  and every key it does not supply keeps the value Base carries. Call it
   --  with the global file as Base and the project file as Override, so the
   --  project file wins over the global one while the command line still wins
   --  over the merged result.
   --  @param Base  Settings from the lower-priority file.
   --  @param Override  Settings from the higher-priority file.
   --  @return The merged settings.
   function Merge_Settings
     (Base, Override : Config_Settings) return Config_Settings;

   --  Apply Settings to Cfg, key by key, only where the command line left the
   --  field unset: a prove integer below zero, an empty excludes or skip-path
   --  list, and a coverage state that --coverage or --no-coverage did not
   --  choose. Apply the global file first and the project file second, so the
   --  project wins over the global file while the command line wins over
   --  both.
   --  @param Cfg  Parsed configuration to fill in.
   --  @param Settings  Values read from one configuration file.
   procedure Apply_Settings
     (Cfg : in out CLI_Config; Settings : Config_Settings);

   --  What `adacovex init` did with the project file.
   type Scaffold_Status is
     (Scaffold_Created,  --  the file was written
      Scaffold_Exists,   --  the file was left alone (no --force)
      Scaffold_Failed);  --  the file could not be written

   --  Write the sample project configuration into Target_Dir.
   --  The sample states the default of every supported key and links to the
   --  deployed manual. An existing file is left untouched unless Force is
   --  True, so a project's own settings are never lost by accident.
   --  @param Target_Dir  Directory that receives adacovex.toml.
   --  @param Force  Overwrite an existing file.
   --  @return Created, Exists (left alone), or Failed.
   function Write_Sample_Project_File
     (Target_Dir : String; Force : Boolean) return Scaffold_Status;

   --  Testable CLI-parser core. Kept out of SPARK. It operates on an
   --  unbounded string vector and reports parse errors to Standard_Error.
   --  Unit tests can drive flag precedence through Parse_Args without
   --  touching Ada.Command_Line. Parse_CLI wraps Parse_Args with the real
   --  command line and then finalises filesystem defaults.
   package Testing is

      package Arg_Vectors is new
        Ada.Containers.Indefinite_Vectors (Positive, String);

      --  Parse an argument vector into Cfg. The procedure applies each
      --  argument (--flag=value and --flag value forms) in order. Flag
      --  precedence is last-write-wins per field. --dal sets only the
      --  shared tier. --asil and --class set both the standard and the
      --  tier. --standard sets only the standard (or the "all" expansion).
      --  @param Args  Argument strings in command-line order.
      --  @param Cfg  Config record to populate (fields are overwritten in
      --              argument order).
      procedure Parse_Args
        (Args : Arg_Vectors.Vector; Cfg : in out CLI_Config);

      --  Parse an argument vector and apply every cross-flag validation
      --  (subcommand gating, --excludes/--serve-workers/--tz rules, derived
      --  defaults). This is the testable core of Parse_CLI: the command-line
      --  reader builds the vector and delegates here, and the unit tests call
      --  it directly without touching Ada.Command_Line.
      --  @param Args  Argument strings in command-line order.
      --  @return Fully populated CLI_Config after validation.
      function Parse_All (Args : Arg_Vectors.Vector) return CLI_Config;

      --  Read the real Ada.Command_Line into an argument vector and delegate
      --  to Parse_Args. Kept here (non-SPARK). Parse_CLI's body stays free
      --  of access-type objects.
      --  @param Cfg  Config record to populate from the command line.
      procedure Parse_Command_Line (Cfg : out CLI_Config);
   end Testing;

end Adacovex.Config;
