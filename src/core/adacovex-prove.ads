with Adacovex.Prove_Output;
with Adacovex.Types;
with Ada.Strings.Unbounded;

--  GNATprove runner for the `adacovex prove` subcommand.
--  It resolves a gnatprove executable. It runs it against a target
--  project's root .gpr file. It leaves a fresh obj/gnatprove/gnatprove.out
--  for the standard assessment pipeline to parse.
--
--  Resolution priority (lightweight: adacovex only requires `alr` on PATH):
--    1. If the target's alire.toml or alire-dev.toml declares gnatprove as
--       a dependency, deploy only the gnatprove binary crate. This crate is
--       a self-contained bundle with no dependencies. Deploy it into
--       <data>/toolkit via `alr -n get gnatprove=<version>`, then run
--       it directly. This avoids the fragile `alr exec` path. That path
--       used to compose the target's entire dev-manifest dependency set
--       (covex, gnatdoc_bin, gnatformat_bin, and more). Flaky third-party
--       downloads in CI cannot fail a proof run. No dev-manifest swap is
--       ever needed. The manifest can declare the version as a rich set
--       expression (`^16.1.0`, `~16.1.0`, and more). The leading operator is
--       stripped to yield the bare version that alr accepts. A
--       manifest-declared prover is authoritative. When it cannot be
--       deployed, the run fails instead of falling back. A different
--       gnatprove version can change which VCs are discharged. Results must
--       always come from the pinned prover. The first deployment downloads
--       a ~130 MB bundle through alr (one-time per version; a progress line
--       says so up front). Every later run reuses the deployed crate under
--       <data>/toolkit with no download, and two projects pinning different
--       versions keep both toolchains side by side there.
--    2. An explicit prover version choice (`--gnatprove-version`, the
--       `[prove] gnatprove-version` key, or ADACOVEX_GNATPROVE_VERSION).
--       The value is `latest-major`, `latest-minor`, `latest-patch`, or a
--       pinned version. A latest strategy asks the Alire index for the
--       newest release, measured from the manifest-declared version, or from
--       the supported floor 15.1.0 when the manifest declares none. The
--       resolved release is deployed via `alr -n get gnatprove=<version>` and
--       run directly. An explicit choice overrides the manifest declaration
--       above, because it states a decision. Like the manifest pin it is
--       authoritative: a failure to deploy is a failure to run. The concrete
--       version is folded into the proof result-cache identity, so a
--       different prover never reuses a stale proof, and the run banner
--       states the version and the rule that chose it.
--    3. A gnatprove already on $PATH.
--    4. A cached gnatprove in <data>/toolkit/bin (download layout) or a
--       previously `alr get`-deployed gnatprove_*/ crate under the same dir.
--    5. Last resort: a platform toolkit download. It uses curl. It is
--       used only when no deployable, on-PATH, or cached gnatprove is
--       available.
--  So the order is: manifest pin (automatic choice only) > explicit strategy
--  or pin > PATH > cache > download.
--  HLR-PROVE: GNATprove subcommand

package Adacovex.Prove is

   --  The proof level the subcommand sends when the user does not pass
   --  --level. GNATprove without --level does not run a proof level at all:
   --  it runs cvc5 alone with no per-check timeout, which is weaker than
   --  every predefined level. A proof gate must ask for the deepest effort,
   --  so the subcommand always sends a level. The value is part of the
   --  option string and therefore of the proof result-cache identity, so
   --  two callers of one project share one proof.
   Default_Proof_Level : constant Integer := 4;

   --  GNATprove invocation options forwarded to the gnatprove command line.
   --  An integer field of -1 means "not configured". Then --jobs
   --  auto-detects the host core count. --level falls back to
   --  Default_Proof_Level, and timeout, steps, and memlimit keep their own
   --  defaults. --jobs=0 forwards -j0 (all cores).
   --  The default is auto-detected parallelism. CI and the local make
   --  targets use every core without any flag. Users can pin --jobs=12
   --  (or -j12).
   type Prove_Options is record
      Jobs     : Integer := -1;
      --  -1 selects Default_Proof_Level; 0 .. 4 is the user's choice.
      Level    : Integer := -1;
      Timeout  : Integer := -1;
      Steps    : Integer := -1;
      Memlimit : Integer := -1;

      --  How the prover version is chosen (`--gnatprove-version`, the
      --  `[prove] gnatprove-version` key, or ADACOVEX_GNATPROVE_VERSION):
      --  empty for the automatic resolution order, `latest-major`,
      --  `latest-minor`, `latest-patch`, or a pinned version. A strategy or
      --  pin overrides a manifest declaration, because it is an explicit
      --  choice; the grammar lives in Adacovex.Prover_Version.
      GNATprove_Version : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;

      Force       : Boolean := False;
      No_Inlining : Boolean := False;

      --  True when gnatprove runs with --counterexamples=on (the default).
      --  A failed check then states the input that breaks it, and the
      --  diagnostics block prints that input beside its fix hint.
      --  --counterexamples=off forwards =off instead, so a run that only
      --  wants the verdict skips the counterexample search. The switch is
      --  part of the option string, so it is part of the proof result-cache
      --  identity as well.
      Counterexamples : Boolean := True;

      --  Raw extra GNATprove arguments (--args="..."), space-split into
      --  individual tokens and appended to the gnatprove command line
      --  after the options Build_Option_String produces. Empty by default.
      --  A value is forwarded verbatim: the caller is responsible for it
      --  being a valid gnatprove switch group.
      Extra_Args : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;

      --  True when gnatprove's benign informational messages are hidden from
      --  stdout. It is quiet by default for local runs. It is always off
      --  under --verbose. CI passes --verbose, so the CI output stays
      --  authoritative.
      Suppress_Warnings : Boolean := True;

      --  Comma-separated suppression-set names for --suppress-warnings=SETS.
      --  Empty (the default, also --quiet) means the default set
      --  (unrolling-inlining). A set name S suppresses gnatprove info tags
      --  `[info-S]` or `[S]`. See Replay_Suppressed. It is consulted only
      --  when Suppress_Warnings is True.
      Suppress_Sets : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;

      Cache : Boolean := True;

      --  True when the run prints the proof-coverage summary line after a
      --  successful prove: the statement, subprogram, and VC coverage the
      --  spark-coverage report measures. It is on by default; --no-coverage
      --  or `[prove] coverage = false` in the global config turns it off.
      Show_Coverage : Boolean := True;

      --  Shape of the diagnostics block (`--diagnostics=`): prose, one JSON
      --  object, a Markdown table, or one JSON object per finding line. The
      --  replay itself is unchanged; only the finding detail changes shape.
      Diagnostics : Types.Diagnostics_Format := Types.Diagnostics_Text;
   end record;

   --  Detect the number of logical CPUs on the host. It reads /proc/cpuinfo
   --  (Linux). It falls back to 1 elsewhere or when the file is unreadable.
   --  @return Number of logical processors (>= 1).
   function Detect_Core_Count return Natural;

   --  Whether an Ada source file participates in the proof-input hash. Every
   --  project source does, except the generated bundle specs
   --  (`adacovex-docs_template.ads` and `adacovex-dashboard_template.ads`).
   --  Both are multi-thousand-line string constants (base64 gzip chunks and
   --  inlined HTML/CSS/JS) with no subprogram and no check, so a docs or
   --  dashboard regeneration cannot change a proof result. Excluding them
   --  keeps a documentation edit from invalidating the cached proof. The
   --  match is exact and case-sensitive on the file base name.
   --  @param Name  File base name, with extension.
   --  @return True when the file is hashed into the proof-input digest.
   function Is_Proof_Input (Name : String) return Boolean;

   --  Build the gnatprove option arguments as a space-separated string.
   --  Exclude the -P <project> pair. Always include `-j <jobs>`,
   --  a proof level, and `--no-loop-unrolling`. Pass the resolved job count
   --  (Opts.Jobs when >= 0, else a detected core count). The level is
   --  Opts.Level, or Default_Proof_Level when the user passed none, so the
   --  gate never falls into gnatprove's level-less default (cvc5 alone, no
   --  timeout). Loop unrolling is
   --  always disabled. GNATprove then never emits the purely-informational
   --  "cannot unroll loop (too many loop iterations) [info-unrolling-inlining]"
   --  notice. This is proof-neutral for the dogfood targets. Those targets
   --  are 720/720 adacovex and 589/589 Ada_CRDT VCs with 0 unproved either
   --  way. Timeout, steps, and memlimit are included only when
   --  configured. --force and --no-inlining map to the corresponding gnatprove
   --  switches. `--counterexamples=on` is included unless
   --  Opts.Counterexamples is False, which forwards `--counterexamples=off`
   --  instead. Any raw --args value in Opts.Extra_Args is appended
   --  verbatim (space-split) at the end.
   --  @param Opts  GNATprove options.
   --  @param Jobs  Resolved job count to forward (-j value).
   --  @return Space-separated gnatprove option string.
   function Build_Option_String
     (Opts : Prove_Options; Jobs : Natural) return String;

   --  Resolve how to run gnatprove for a target project.
   --  The priority is manifest-declared deployment via `alr get`. Then the
   --  prover version choice follows (see Version_Spec in the package
   --  comment).
   --  Then PATH, then <data>/toolkit/bin, then a platform toolkit
   --  download.
   --  When Version_Spec names a strategy or a pinned version it overrides
   --  the manifest declaration, because it states a decision. It resolves
   --  the release through the Alire index when it is a latest strategy,
   --  deploys it via `alr -n get gnatprove=<version>`, and runs it directly.
   --  A failure to deploy is a failure to run. It is never a silent
   --  fallback to a different prover. This is how mission-critical CI fixes
   --  the proof toolchain across projects that do not pin one themselves.
   --  Exe_Path always holds a directly-executable gnatprove binary. It is
   --  never the `alr` wrapper. The deployment path runs the deployed binary
   --  itself. Toolkit_Dir is the bin directory to prepend to PATH for the
   --  child. It is empty when the binary is already on PATH. Identity is a
   --  short fingerprint of the resolved prover. For the deploy path it is the
   --  pinned version. Otherwise it is the executable or toolchain path.
   --  Run_Prove folds Identity into the result-cache key. Proofs from
   --  different gnatprove deployments are then never mixed.
   --  @param Target_Dir  Project root directory.
   --  @param Version_Spec  Prover version choice: "" or `auto` keeps the
   --  automatic order, the manifest pin first; a latest strategy or a pinned
   --  version overrides the manifest and resolves through the Alire index.
   --  @param Exe_Path  Output buffer for the executable path.
   --  @param Exe_Len  Length of the resolved executable path.
   --  @param Toolkit_Dir  Output buffer for the toolkit bin directory.
   --  @param Dir_Len  Length of the toolkit bin directory path.
   --  @param Identity  Output buffer for the prover identity fingerprint.
   --  @param Ident_Len  Length of the identity fingerprint.
   --  @param Success  True if a usable gnatprove was found.
   procedure Resolve_GNATprove
     (Target_Dir   : String;
      Version_Spec : String;
      Exe_Path     : out String;
      Exe_Len      : out Natural;
      Toolkit_Dir  : out String;
      Dir_Len      : out Natural;
      Identity     : out String;
      Ident_Len    : out Natural;
      Success      : out Boolean);

   --  Locate the root GNAT project file for a target directory.
   --  It searches the target root for a single *.gpr file (the build project).
   --  If no .gpr is found, Success is False.
   --  @param Target_Dir  Project root directory.
   --  @param GPR_Path  Output buffer for the .gpr path.
   --  @param GPR_Len  Length of the resolved .gpr path.
   --  @param Success  True if a root .gpr file was found.
   procedure Find_Root_GPR
     (Target_Dir : String;
      GPR_Path   : out String;
      GPR_Len    : out Natural;
      Success    : out Boolean);

   --  Counts gathered by one quiet-mode replay pass over a captured gnatprove
   --  output file. They keep the actionable detail apart from the tool noise:
   --  Hidden is how many informational notice blocks the suppression sets
   --  removed, Progress is how many phase-progress lines the replay dropped
   --  (pure progress, meaningless once the run has finished), Errors and
   --  Warnings count the message lines that named a failure, and Duplicates is
   --  how many repeated diagnostic lines the replay folded into their first
   --  copy.
   type Replay_Stats is record
      --  Informational notice blocks dropped by the suppression sets.
      Hidden     : Natural := 0;
      --  `Phase N of M:` progress lines dropped.
      Progress   : Natural := 0;
      --  Emitted lines carrying an error message.
      Errors     : Natural := 0;
      --  Emitted lines carrying a warning message.
      Warnings   : Natural := 0;
      --  Repeated diagnostic lines folded into their first occurrence. The
      --  prover prints one warning per inlined call site, so the same file,
      --  line, column, and message can arrive many times in one stream.
      Duplicates : Natural := 0;
   end record;

   --  The proof finding model, the pass that reads a captured stream, the
   --  rendered diagnostics block, and the annotation shape live in
   --  `Adacovex.Prove_Output`. They are re-exported here so the prove API
   --  stays one package for callers and tests.
   subtype Prove_Failure is Adacovex.Prove_Output.Prove_Failure;

   --  The most unproved findings one diagnostics block lists.
   Max_Failure_Items : constant := Adacovex.Prove_Output.Max_Failure_Items;

   --  The fixed finding array one diagnostics pass fills.
   subtype Failure_Array is Adacovex.Prove_Output.Failure_Array;

   --  Counts gathered by one diagnostics pass over a captured gnatprove
   --  output file.
   subtype Failure_Stats is Adacovex.Prove_Output.Failure_Stats;

   --  Collect the actionable failure detail of a captured gnatprove stream.
   --  The rules (severity stripping, deduplication, the bounded seen table)
   --  are documented on `Adacovex.Prove_Output.Collect_Failures`.
   --  @param Path  Captured gnatprove output file to read.
   --  @param Stats  Findings gathered during the pass.
   --  @param Summary_Path  Gnatprove summary whose prover column attributes
   --  a prover set to each finding category ("" when unavailable).
   procedure Collect_Failures
     (Path : String; Stats : out Failure_Stats; Summary_Path : String := "")
   renames Adacovex.Prove_Output.Collect_Failures;

   --  Render the diagnostics block for a proof run that left unproved
   --  checks.
   --  @param Prover  The resolved prover identity (version or path), or "".
   --  @param Stats  Findings gathered by Collect_Failures.
   --  @param Source_Root  Directory the finding locations are relative to.
   --  @return The diagnostics block, or "" when there is nothing to report.
   function Diagnostics_Text
     (Prover : String; Stats : Failure_Stats; Source_Root : String := "")
      return String
   renames Adacovex.Prove_Output.Diagnostics_Text;

   --  Render the same findings as one JSON object for `--diagnostics=json`.
   --  @param Prover  The resolved prover identity, or "".
   --  @param Stats  Findings gathered by Collect_Failures.
   --  @param Source_Root  Directory the finding locations are relative to.
   --  @return One JSON object, or "" when there is nothing to report.
   function Diagnostics_Json
     (Prover : String; Stats : Failure_Stats; Source_Root : String := "")
      return String
   renames Adacovex.Prove_Output.Diagnostics_Json;

   --  Build the GitHub Actions workflow command for one unproved finding.
   --  @param Location  Source location as Collect_Failures recorded it.
   --  @param Kind  Check kind (for example "range check").
   --  @return The workflow command, or "" when the location is malformed.
   function Annotation_Line (Location : String; Kind : String) return String
   renames Adacovex.Prove_Output.Annotation_Line;

   --  Replay a captured gnatprove output file (its combined stdout and
   --  stderr) as one framed block, dropping the noise a finished run no
   --  longer needs and keeping every actionable line:
   --    * the informational blocks whose tags match Sets, together with
   --      their `-->` location, code excerpt, caret ruler, and `+`
   --      sub-message continuation lines;
   --    * the `Phase N of M:` progress lines, which only mean something
   --      while the run is still going;
   --    * a diagnostic line the replay already emitted -- the same file,
   --      line, column, severity, and message -- with its continuation
   --      lines, because the prover prints one warning per inlined call
   --      site;
   --    * the orphan blank lines those drops leave behind -- runs of blank
   --      lines collapse to one.
   --  Checks, errors, warnings, and the summary pass through untouched. The
   --  block is framed: one blank line opens it so it never runs into the
   --  caller's own status lines, and one blank line closes it. When notices
   --  or repeats were dropped, a footer states how many and that --verbose
   --  shows them, so a reader always learns that output was edited.
   --  @param Path  Captured gnatprove output file to replay.
   --  @param Sets  Comma-separated suppression-set names. Empty selects the
   --  default set (`unrolling-inlining`). A set name S drops blocks tagged
   --  `[info-S]` or `[S]`.
   --  @param Out_Path  Destination file. Empty replays to standard output.
   --  The directory of a named file must already exist.
   --  @param Stats  Counts gathered during the pass.
   procedure Replay_Suppressed
     (Path     : String;
      Sets     : String;
      Out_Path : String;
      Stats    : out Replay_Stats);

   --  Run gnatprove against a target project's root .gpr file.
   --  The procedure resolves gnatprove (see Resolve_GNATprove) and spawns
   --  `gnatprove -P <gpr> <options>` directly. When the deployment is not
   --  already on PATH, it prepends the toolkit bin directory to PATH for
   --  the child. It forwards the options (jobs, level, timeout, steps,
   --  memlimit, force, unrolling, inlining) to gnatprove. On success,
   --  gnatprove writes a fresh <target>/obj/gnatprove/gnatprove.out, and
   --  both the success marker and the summary content go into the proof
   --  result cache. A later run over unchanged inputs short-circuits: it
   --  restores the cached gnatprove.out (so the assessment pipeline can
   --  parse it even when obj/gnatprove/ was wiped) and skips the prover
   --  entirely. The command's stdout and stderr stream to the parent's
   --  terminal.
   --  @param Target_Dir  Project root directory.
   --  @param Opts  GNATprove invocation options.
   --  @param Success  True if gnatprove ran and exited 0.
   --  @param Findings  The findings the concise pass collected, which the
   --  autofix reads. A warm cache hit that replays a stored summary
   --  collects none, so a run with --fix uses --no-cache.
   procedure Run_Prove
     (Target_Dir : String;
      Opts       : Prove_Options;
      Success    : out Boolean;
      Findings   : out Adacovex.Prove_Output.Failure_Stats);

   --  Print the proof-coverage summary line (statement, subprogram, and VC
   --  coverage) for a target whose obj/gnatprove/ artefacts are readable.
   --  It is a summary, not a gate: a missing or unreadable artefact set
   --  prints nothing and never fails the caller. Used by `adacovex prove`
   --  and by a plain `adacovex` run when proof data is available.
   --  @param Target_Dir  Project root whose obj/gnatprove artefacts are read.
   procedure Report_Coverage (Target_Dir : String);

   --  Print the same summary line from an already-measured rollup. A caller
   --  that measured the coverage itself reuses it instead of paying for a
   --  second walk of the target tree (debt D16).
   --  @param Totals  Measured statement, subprogram, and VC coverage.
   procedure Report_Coverage_Line
     (Totals : Adacovex.Types.Implementation.Spark_Coverage_Totals);

   --  Print a non-mutating toolkit and platform report for the `adacovex
   --  status` subcommand. It checks, in order, whether:
   --    * Alire (`alr`) is installed on $PATH.
   --    * the target manifest declares gnatprove (dependency-managed), a
   --      global pin is set, or a gnatprove is already on $PATH or cached in
   --      <data>/toolkit.
   --    * the host logical-CPU count and CI status drive GNATprove
   --      parallelism.
   --  Unlike Resolve_GNATprove and Run_Prove, it never deploys or downloads
   --  anything. Success is True when a usable gnatprove is detectable
   --  without a download and alr is present whenever the deploy path is the
   --  only option. It also prints the release note. The CI release binary is
   --  Linux x86-64 only for now.
   --  @param Target_Dir  Project root directory.
   --  @param TZ_Spec  Display timezone override (--tz / --timezone), or ""
   --  for the operating system's timezone.
   --  @param Success  True when alr and gnatprove are available or
   --  dependency-managed.
   procedure Run_Status
     (Target_Dir : String; TZ_Spec : String; Success : out Boolean);

   --  Write the `adacovex status` report as machine-readable JSON for the
   --  `status --export[=PATH]` mode. The JSON holds the version, the target,
   --  alire and gnatprove detectability (manifest or global pin, PATH,
   --  toolkit cache), the platform (logical CPUs, CI, default -j), the VCS
   --  tool report, and the overall OK verdict. Like Run_Status, it never
   --  deploys or downloads anything. When Out_Path is empty, the JSON prints
   --  to stdout. Otherwise it is written to Out_Path, which is created or
   --  overwritten.
   --  @param Target_Dir  Project root directory.
   --  @param Out_Path  Output file path, or "" for stdout.
   --  @param TZ_Spec  Display timezone override (--tz / --timezone), or ""
   --  for the operating system's timezone.
   --  @param Success  True when the report was gathered and written.
   procedure Export_Status
     (Target_Dir : String;
      Out_Path   : String;
      TZ_Spec    : String;
      Success    : out Boolean);

   --  Print the `adacovex status --metrics` report. It shows the same data
   --  as Run_Status. It uses compact key=value lines (one per line, keys
   --  lowercase with - separators). Shell scripts and CI can then consume the
   --  report without parsing prose. It never deploys or downloads anything.
   --  @param Target_Dir  Project root directory.
   --  @param TZ_Spec  Display timezone override (--tz / --timezone), or ""
   --  for the operating system's timezone.
   --  @param Success  True when alr and gnatprove are available or
   --  dependency-managed (same meaning as Run_Status).
   procedure Run_Status_Metrics
     (Target_Dir : String; TZ_Spec : String; Success : out Boolean);

end Adacovex.Prove;
