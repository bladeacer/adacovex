with Ada.Directories;
with Ada.Strings.Fixed;
with Ada.Strings;
with Ada.Text_IO;
with Ada.Environment_Variables;
with GNAT.OS_Lib;

package body Adacovex.CPUs is

   use Ada.Strings.Fixed;
   use GNAT.OS_Lib;

   --  Parse a non-negative integer from the leading digits of S, ignoring
   --  trailing whitespace/garbage. Returns -1 when no digit is found, and
   --  -1 when the digit run would overflow Integer (the value is then not
   --  representable, and a wrapped result would be a wrong answer).
   function Parse_Natural (S : String) return Integer with SPARK_Mode => On is
      --  One cursor serves both phases of the scan. Start first advances to
      --  the first digit and then walks the digit run, so the run's end
      --  position -- the only thing a second variable held -- is never read.
      --  A second cursor would therefore be initialised and then overwritten
      --  before any read, which gnatprove reports as an initialisation with no
      --  effect.
      Start : Natural := S'First;
      Val   : Long_Long_Integer := 0;
      Found : Boolean := False;
   begin
      while Start <= S'Last loop
         pragma Loop_Invariant (Start in S'First .. S'Last + 1);
         pragma Loop_Variant (Decreases => S'Last - Start);
         exit when S (Start) in '0' .. '9';
         Start := Start + 1;
      end loop;
      if Start > S'Last then
         return -1;
      end if;
      while Start <= S'Last and then S (Start) in '0' .. '9' loop
         pragma Loop_Invariant (Val in 0 .. 21_474_836_479);
         pragma Loop_Invariant (Start in S'First .. S'Last + 1);
         pragma Loop_Variant (Decreases => S'Last - Start);
         declare
            Digit : constant Long_Long_Integer :=
              Long_Long_Integer
                (Character'Pos (S (Start)) - Character'Pos ('0'));
         begin
            if Val > Long_Long_Integer (Integer'Last) then
               return -1;
            end if;
            Val := Val * 10 + Digit;
         end;
         Found := True;
         Start := Start + 1;
      end loop;
      if not Found then
         return -1;
      end if;
      if Val > Long_Long_Integer (Integer'Last) then
         return -1;
      end if;
      return Integer (Val);
   end Parse_Natural;

   --  Whether the host is Windows. The path separator is the one
   --  compile-time fact that identifies the platform, so no environment
   --  read is needed and the answer cannot disagree with Executable_Suffix.
   --  GNAT.OS_Lib carries no Global contracts (the runtime is not analysed
   --  by gnatprove), so the same scoped warning pragma the env-var readers
   --  use covers this constant read. The pragma only silences the missing
   --  contract notice: the constant is a value, not a write, so the flow
   --  analysis has no data dependency to prove.
   pragma Warnings (Off, "no Global contract available");
   function Is_Windows return Boolean with SPARK_Mode => On is
   begin
      return GNAT.OS_Lib.Directory_Separator = '\';
   end Is_Windows;
   pragma Warnings (On, "no Global contract available");

   --  The path separator as a Character, so a platform rule that needs the
   --  literal byte (a suffix test, a directory split) reads it once and
   --  never repeats the OS_Lib name. It is the same value on both platforms.
   function Path_Separator return Character is
   begin
      return GNAT.OS_Lib.Directory_Separator;
   end Path_Separator;

   procedure Run_Capture
     (Cmd      : String;
      Out_Line : out String;
      Out_Len  : out Natural;
      Ok       : out Boolean)
   is
      Tmp   : constant String := Get_Temp_Directory & "/adacovex-sysctl.tmp";
      --  The redirect is POSIX or cmd.exe syntax, matching the shell below.
      Redir : constant String :=
        (if Is_Windows
         then " > " & '"' & Tmp & '"' & " 2>" & Get_Null_Device
         else " > '" & Tmp & "' 2>" & Get_Null_Device);
      Args  : Argument_List :=
        (new String'(Get_Shell_Option), new String'(Cmd & Redir));
      Code  : Integer;
      Succ  : Boolean;
      F     : Ada.Text_IO.File_Type;
   begin
      Out_Len := 0;
      Ok := False;
      Spawn
        (Get_Shell_Command,
         Args,
         Get_Null_Device,
         Succ,
         Code,
         Err_To_Out => True);
      Free (Args (1));
      Free (Args (2));
      if not Succ or else Code /= 0 then
         return;
      end if;
      begin
         Ada.Text_IO.Open (F, Ada.Text_IO.In_File, Tmp);
         if not Ada.Text_IO.End_Of_File (F) then
            declare
               L : constant String :=
                 Trim (Ada.Text_IO.Get_Line (F), Ada.Strings.Both);
            begin
               if L'Length <= Out_Line'Length then
                  Out_Len := L'Length;
                  Out_Line (Out_Line'First .. Out_Line'First + Out_Len - 1) :=
                    L;
                  Ok := True;
               end if;
            end;
         end if;
         Ada.Text_IO.Close (F);
      exception
         when others =>
            if Ada.Text_IO.Is_Open (F) then
               Ada.Text_IO.Close (F);
            end if;
      end;
      begin
         if Ada.Directories.Exists (Tmp) then
            Ada.Directories.Delete_File (Tmp);
         end if;
      exception
         when others =>
            null;
      end;
   end Run_Capture;

   --  Memoised core count. Detect_Core_Count is called from the prove and
   --  status paths (Run_Prove resolves jobs and prints the justification,
   --  Resolve_Jobs auto-detects, status reports the platform) and every
   --  call re-reads /proc/cpuinfo. The machine topology cannot change
   --  inside one run, so the first successful detection is cached. The
   --  unit is I/O-bound and skipped by gnatprove (see
   --  docs/explanation/proof/16.1.0-ledger.md), so the memoised state adds no proof
   --  surface. The fallback 1 is deliberately not memoised: a transient
   --  probe failure should not poison every later call.
   Memoized_Cores : Natural := 0;

   function Detect_Core_Count return Natural is
      --  The detection cascade, extracted so the memo wrapper is a single
      --  call site. Returns a real core count or 1 when nothing is
      --  detectable.
      function Compute return Natural is
         use Ada.Text_IO;
         F        : File_Type;
         Count    : Natural := 0;
         Line     : String (1 .. 256);
         LLen     : Natural;
         Captured : String (1 .. 32);
         CLen     : Natural;
         Ok       : Boolean;
         N        : Integer;
      begin
         --  Linux: count "processor" entries in /proc/cpuinfo.
         begin
            Open (F, In_File, "/proc/cpuinfo");
            while not End_Of_File (F) loop
               Get_Line (F, Line, LLen);
               if LLen >= 9
                 and then Line (Line'First .. Line'First + 8) = "processor"
               then
                  Count := Count + 1;
               end if;
            end loop;
            Close (F);
            if Count > 0 then
               return Count;
            end if;
         exception
            when others =>
               if Is_Open (F) then
                  Close (F);
               end if;
         end;

         --  macOS / FreeBSD: sysctl -n hw.ncpu
         Run_Capture ("sysctl -n hw.ncpu", Captured, CLen, Ok);
         if Ok then
            N := Parse_Natural (Captured (1 .. CLen));
            if N > 0 then
               return Natural (N);
            end if;
         end if;

         --  Linux fallback: nproc
         Run_Capture ("nproc", Captured, CLen, Ok);
         if Ok then
            N := Parse_Natural (Captured (1 .. CLen));
            if N > 0 then
               return Natural (N);
            end if;
         end if;

         --  Windows: NUMBER_OF_PROCESSORS env var.
         if Ada.Environment_Variables.Exists ("NUMBER_OF_PROCESSORS") then
            declare
               V : constant String :=
                 Ada.Environment_Variables.Value ("NUMBER_OF_PROCESSORS");
            begin
               N := Parse_Natural (V);
               if N > 0 then
                  return Natural (N);
               end if;
            end;
         end if;

         --  Windows fallback: PowerShell CIM query.
         Run_Capture
           ("powershell -NoProfile -Command "
            & """(Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors""",
            Captured,
            CLen,
            Ok);
         if Ok then
            N := Parse_Natural (Captured (1 .. CLen));
            if N > 0 then
               return Natural (N);
            end if;
         end if;

         return 1;
      end Compute;

      Result : Natural;
   begin
      if Memoized_Cores > 0 then
         return Memoized_Cores;
      end if;
      Result := Compute;
      if Result > 1 then
         Memoized_Cores := Result;
      end if;
      return Result;
   end Detect_Core_Count;

   function Is_Running_In_CI return Boolean is
      function Has (Name : String) return Boolean is
      begin
         return Ada.Environment_Variables.Exists (Name);
      end Has;
   begin
      return
        Has ("CI")
        or else Has ("GITHUB_ACTIONS")
        or else Has ("GITLAB_CI")
        or else Has ("TF_BUILD")
        or else Has ("BUILDKITE")
        or else Has ("CIRCLECI")
        or else Has ("TRAVIS")
        or else Has ("APPVEYOR")
        or else Has ("JENKINS_URL");
   end Is_Running_In_CI;

   function Default_Prove_Jobs
     (Cores : Natural; In_CI : Boolean) return Natural
   with SPARK_Mode => On
   is
   begin
      if In_CI then
         return Cores;
      else
         return Natural'Max (1, Cores - 2);
      end if;
   end Default_Prove_Jobs;

   function Resolve_Jobs (Configured : Integer; In_CI : Boolean) return Natural
   is
   begin
      if Configured = 0 then
         --  -j0 means "all cores" to gnatprove; report the real count.
         return Detect_Core_Count;
      elsif Configured > 0 then
         return Natural (Configured);
      else
         return Default_Prove_Jobs (Detect_Core_Count, In_CI);
      end if;
   end Resolve_Jobs;

   function Default_Serve_Workers (Cores : Natural) return Positive
   with SPARK_Mode => On
   is
   begin
      if Cores < 2 then
         return 2;
      elsif Cores > 8 then
         return 8;
      else
         return Positive (Cores);
      end if;
   end Default_Serve_Workers;

   function Jobs_Justification
     (Configured : Integer; Cores : Natural; In_CI : Boolean) return String
   with SPARK_Mode => On
   is
   begin
      if Configured = 0 then
         return "auto default (all cores): -j0";
      elsif Configured > 0 then
         return "explicit --jobs=" & Integer'Image (Configured);
      elsif In_CI then
         return
           "auto default (CI): using all" & Natural'Image (Cores) & " cores";
      else
         return
           "auto default:"
           & Natural'Image (Cores)
           & " - 2 ="
           & Natural'Image (Natural'Max (1, Cores - 2))
           & " jobs (reserved 2 cores for system)";
      end if;
   end Jobs_Justification;

   --  Portable system temp directory. Checks TMPDIR, TEMP, TMP (in that
   --  order) and falls back to "/tmp". SPARK_Mode On. The runtime
   --  Ada.Environment_Variables subprograms carry no Global contracts, so
   --  gnatprove 16 would emit [assumed-global-null] warnings at each call
   --  ("no Global contract available"); the pragma below silences exactly
   --  those messages and is scoped back on immediately after the function.
   pragma Warnings (Off, "no Global contract available");
   function Get_Temp_Directory return String with SPARK_Mode => On is
      use Ada.Environment_Variables;
   begin
      if Exists ("TMPDIR") then
         return Value ("TMPDIR");
      elsif Exists ("TEMP") then
         return Value ("TEMP");
      elsif Exists ("TMP") then
         return Value ("TMP");
      else
         return "/tmp";
      end if;
   end Get_Temp_Directory;
   pragma Warnings (On, "no Global contract available");

   --  Default shell executable for spawned commands. Pure function of the
   --  host platform (SPARK_Mode On per the spec).
   function Get_Shell_Command return String with SPARK_Mode => On is
   begin
      if Is_Windows then
         return "cmd";
      end if;
      return "sh";
   end Get_Shell_Command;

   --  The flag that passes a command line to that shell.
   function Get_Shell_Option return String with SPARK_Mode => On is
   begin
      if Is_Windows then
         return "/c";
      end if;
      return "-c";
   end Get_Shell_Option;

   --  Where a shell sends discarded output.
   function Get_Null_Device return String with SPARK_Mode => On is
   begin
      if Is_Windows then
         return "NUL";
      end if;
      return "/dev/null";
   end Get_Null_Device;

end Adacovex.CPUs;
