with Adacovex.Types;

--  The prover version strategy of the `prove` subcommand.
--
--  A user states how the gnatprove version is chosen, once, instead of
--  pinning a path by hand:
--
--  - `auto` (the default) keeps the documented resolution order: the
--    target manifest declaration first, then a gnatprove on `$PATH`, then a
--    cached toolkit, then the platform download;
--  - `latest-major` asks the Alire index for the newest release, whatever
--    the baseline is;
--  - `latest-minor` asks for the newest release with the baseline's major
--    version;
--  - `latest-patch` asks for the newest release with the baseline's major
--    and minor version;
--  - a pinned version (`16.1.0`, `=16.1.0`, or a constraint such as
--    `^16.1.0`, whose operator is stripped) deploys exactly that version.
--
--  The baseline a latest strategy measures from is the version the target
--  manifest declares (`alire-dev.toml` first, then `alire.toml`), or, when
--  the manifest declares no gnatprove, the documented floor `Min_Supported`.
--  A strategy or pin is an explicit choice, so it overrides a manifest
--  declaration; `auto` defers to the manifest.
--
--  The configured value comes from `--gnatprove-version`, then
--  `ADACOVEX_GNATPROVE_VERSION`, then the project `[prove] gnatprove-version`
--  key, then the global one.
--  HLR-PROVE: GNATprove subcommand

package Adacovex.Prover_Version is

   --  The oldest gnatprove release that carries the output, SARIF, unit
   --  (`-u`), and option features the parsers read. It is the baseline for
   --  a latest strategy when no manifest declares gnatprove.
   Min_Supported : constant String := "15.1.0";

   --  The widest resolved version the state record keeps.
   Max_Version : constant := Types.Max_Id_Str;

   --  The widest rule description the state record keeps.
   Max_Rule : constant := 96;

   --  The widest resolver output the parser reads. `alr show` prints one
   --  line for the release and a property dump after it, so a generous
   --  bound keeps the parse total without letting the index scan grow the
   --  function's arithmetic surface.
   Max_Resolver_Output : constant := 4096;

   --  How a configured value chooses the prover version.
   type Strategy is
     (Auto,          --  no explicit choice: the documented resolution order
      Latest_Major,  --  newest release in the index
      Latest_Minor,  --  newest release with the baseline's major version
      Latest_Patch,  --  newest release with the baseline's major.minor
      Pinned);       --  exactly the version the value names

   --  Whether a configured value is a strategy token or a version. True for
   --  an empty value, `auto`, the three latest tokens, and any value that
   --  carries a version number. False for an unknown word, so a typo fails
   --  the command line instead of silently choosing `auto`.
   --  @param Value  Configured value as typed.
   --  @return True when the value can choose a prover version.
   function Is_Valid (Value : String) return Boolean
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        => Value'First >= 1 and then Value'Last < Natural'Last;

   --  The strategy a configured value selects. Call it only when
   --  `Is_Valid` holds.
   --  @param Value  Configured value as typed.
   --  @return The strategy the value selects.
   function Kind (Value : String) return Strategy
   with SPARK_Mode => On, Global => null;

   --  The largest version whose digits and dots start at the first one in a
   --  constraint, so `^16.1.0` and `=16.1.0` both report `16.1.0`. Empty
   --  when the value carries no digit.
   --  @param Value  Version or version constraint.
   --  @return The bare version, or "".
   function Bare (Value : String) return String
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        => Value'First >= 1 and then Value'Last < Natural'Last,
     Post       => Bare'Result'Length <= Value'Length;

   --  The version a latest strategy measures from: the bare manifest
   --  version when it declares one, otherwise `Min_Supported`.
   --  @param Declared  Manifest-declared version or constraint ("" if none).
   --  @return The baseline version, never empty.
   function Baseline (Declared : String) return String
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        => Declared'First >= 1 and then Declared'Last < Natural'Last;

   --  The Alire selector for a configured value: `gnatprove` for the newest
   --  release, `gnatprove^<baseline>` for the newest minor-compatible one,
   --  `gnatprove~<baseline>` for the newest patch-compatible one, and
   --  `gnatprove=<version>` for a pin. Empty for `auto`, which does not
   --  resolve through the index.
   --  @param Value  Configured value as typed.
   --  @param Base  Baseline version `Baseline` returned.
   --  @return The selector `alr show` and `alr get` accept, or "".
   function Alr_Selector (Value : String; Base : String) return String
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        =>
       Value'First >= 1
       and then Value'Last < Natural'Last
       and then Value'Length <= Max_Version
       and then Base'Length <= Max_Version;

   --  The rule that chose the version, in words: `automatic`, `latest
   --  major`, `latest minor of 16.1.0`, `latest patch of 16.1.0`, or
   --  `pinned 16.1.0`. The run banner and the SBOM state it beside the
   --  version that was used.
   --  @param Value  Configured value as typed.
   --  @param Base  Baseline version `Baseline` returned.
   --  @return The rule description, or "" for `auto`.
   function Rule (Value : String; Base : String) return String
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        =>
       Value'First >= 1
       and then Value'Last < Natural'Last
       and then Value'Length <= Max_Version
       and then Base'Length <= Max_Version;

   --  The version in the first line of `alr show <selector>` output, whose
   --  shape is `gnatprove=16.2.0: Automatic formal verification ...`.
   --  Empty when the line does not name a gnatprove release.
   --  @param Show_Output  The resolver command's output.
   --  @return The resolved version, or "".
   function Resolved_Version (Show_Output : String) return String
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        =>
       Show_Output'First >= 1
       and then Show_Output'Last < Natural'Last
       and then Show_Output'Length <= Max_Resolver_Output;

   --  Record the prover a run resolved, so the SBOM a later assessment
   --  writes states the version that was used and the rule that chose it.
   --  The record lives in `<data>/toolkit/prover-state.txt`, one value per
   --  line: the version, then the rule.
   --  @param Version  Resolved gnatprove version.
   --  @param Rule  Rule description that chose it.
   procedure Write_State (Version : String; Rule : String);

   --  Read the record `Write_State` wrote. A missing or unreadable file
   --  leaves both lengths zero, so a report states nothing it cannot
   --  support.
   --  @param Version  Buffer that receives the version.
   --  @param Version_Len  Length of the version, 0 when unknown.
   --  @param Rule  Buffer that receives the rule description.
   --  @param Rule_Len  Length of the rule description, 0 when unknown.
   procedure Read_State
     (Version     : out String;
      Version_Len : out Natural;
      Rule        : out String;
      Rule_Len    : out Natural);

end Adacovex.Prover_Version;
