with Ada.Directories;
with Ada.Strings.Fixed;
with GNAT.OS_Lib;
with Adacovex.Test_Support;
with Adacovex.Cli_Help;
with Adacovex.Config;
with Adacovex.Renderers.Man;
with Adacovex.CPUs;

package body Adacovex_Man_Tests is

   use type Adacovex.Renderers.Man.Database_Tool;

   procedure Run (R : in out Adacovex.Test_Support.Runner'Class) is
      use Ada.Strings.Fixed;
      Page : constant String := Adacovex.Renderers.Man.Render_Page ("1.10.0");
      Pid  : constant String :=
        Integer'Image
          (GNAT.OS_Lib.Pid_To_Integer (GNAT.OS_Lib.Current_Process_Id));
      Dir  : constant String :=
        Adacovex.CPUs.Get_Temp_Directory
        & "/adacovex-man-test-"
        & Pid (2 .. Pid'Last);
      --  The man path list separator follows the host: `:` on POSIX,
      --  `;` on Windows. The man path fixtures join their entries with
      --  it, so one test body exercises both platforms: the readers
      --  split on GNAT.OS_Lib.Path_Separator, so a fixture joined with
      --  the wrong character is one giant entry.
      Sep  : constant Character := GNAT.OS_Lib.Path_Separator;
   begin
      --  The generated page carries the roff structure and the version.
      R.Check
        (Index (Page, ".TH ADACOVEX 1") > 0, "man page has a .TH header");
      R.Check
        (Index (Page, ".SH SYNOPSIS") > 0, "man page has a SYNOPSIS section");
      R.Check
        (Index (Page, ".SH OPTIONS") > 0, "man page has an OPTIONS section");
      R.Check
        (Index (Page, ".SH VERSION") > 0, "man page has a VERSION section");
      R.Check
        (Index (Page, ".SH EXIT STATUS") > 0,
         "man page has an EXIT STATUS section");
      R.Check
        (Index (Page, "adacovex v1.10.0") > 0, "man page embeds the version");
      R.Check
        (Index (Page, "--compare-base") > 0,
         "man page documents --compare-base");
      --  Every option carries its own description: a stub that points the
      --  reader back at --help makes the man page useless offline (R2).
      R.Check
        (Index (Page, "See --help for details") = 0,
         "man page option entries carry a real description");
      R.Check
        (Index (Page, "Alias for --serve-workers") > 0,
         "man page describes the --workers alias");
      R.Check
        (Index (Page, "skip every file whose path contains") > 0,
         "man page describes --skip-path");

      --  R12.4: an alias entry follows its canonical option immediately, so
      --  the next option entry after --serve-workers is --workers (and the
      --  same for --tz and --timezone).
      declare
         Serve_W : constant Natural := Index (Page, ".B --serve-workers");
         Workers : constant Natural := Index (Page, ".B --workers");
         Tz      : constant Natural := Index (Page, ".B --tz");
         Zone    : constant Natural := Index (Page, ".B --timezone");
      begin
         R.Check
           (Serve_W > 0
            and then Workers > Serve_W
            and then Index (Page, ".B --", Serve_W + 1) = Workers,
            "the --workers alias is the next option after --serve-workers");
         R.Check
           (Tz > 0
            and then Zone > Tz
            and then Index (Page, ".B --", Tz + 1) = Zone,
            "the --timezone alias is the next option after --tz");
      end;
      --  SEE ALSO names only tools that ship a manual page, and points at
      --  the adacovex commands that answer the next question instead.
      R.Check
        (Index (Page, "alr(1)") = 0 and then Index (Page, "gnatprove(1)") = 0,
         "SEE ALSO names no tool without a manual page");
      R.Check
        (Index (Page, "adacovex help prove") > 0
         and then Index (Page, "adacovex status") > 0,
         "SEE ALSO points at adacovex help prove and adacovex status");

      --  One option table: every flag Known_Flags names carries its own text
      --  and appears once, and the page is grouped the way `--help` is (R2).
      declare
         Flags : constant String := Adacovex.Config.Flag_List;
         Start : Positive := Flags'First;
         Fin   : Natural;
      begin
         loop
            Fin := Start;
            while Fin <= Flags'Last and then Flags (Fin) /= ' ' loop
               Fin := Fin + 1;
            end loop;
            declare
               Flag : constant String := Flags (Start .. Fin - 1);
            begin
               R.Check
                 (Adacovex.Cli_Help.Describe (Flag)'Length > 0,
                  "the option table describes --" & Flag);
            end;
            exit when Fin > Flags'Last;
            Start := Fin + 1;
         end loop;
      end;
      for G in Adacovex.Cli_Help.All_Groups'Range loop
         declare
            H : constant String :=
              Adacovex.Cli_Help.Heading (Adacovex.Cli_Help.All_Groups (G));
         begin
            R.Check
              (Index (Page, ".SS " & H (H'First .. H'Last - 1)) > 0,
               "man page carries the " & H & " group");
         end;
      end loop;
      R.Check (Index (Page, "--version") > 0, "man page documents --version");
      R.Check (Index (Page, "mercurial") > 0, "man page mentions VCS support");
      --  Platform support: both indexers and the man path are documented.
      R.Check
        (Index (Page, "makewhatis") > 0,
         "man page documents the mandoc indexer");
      R.Check (Index (Page, ".B MANPATH") > 0, "man page documents MANPATH");
      R.Check
        (Index (Page, "Application Support/man") > 0,
         "man page documents the macOS man root");

      --  SYNOPSIS rendering regression: the old .RI multi-argument macro
      --  concatenated tokens without spaces ([--format=FMT][--out=PATH]) and
      --  .br-interleaved lines made groff pad the paragraph with tab stops
      --  ("adacovex<gap>sbom"). Every SYNOPSIS line must now be a single
      --  quoted .B argument that preserves spaces, and no .RI may remain.
      R.Check
        (Index (Page, ".RI") = 0, "SYNOPSIS no longer uses .RI concatenation");
      R.Check
        (Index (Page, ".B ""adacovex [options]""") > 0,
         "SYNOPSIS adacovex line is a single quoted .B argument");
      R.Check
        (Index (Page, "--format=FMT] [--out=PATH]") > 0,
         "SYNOPSIS keeps spaces between bracket groups");

      --  Installed_Version on a directory with no page returns "".
      R.Check
        (Adacovex.Renderers.Man.Installed_Version (Dir) = "",
         "no installed version when the man page is missing");

      --  Install + read-back round-trip through the real file system.
      declare
         OK : Boolean;
      begin
         Adacovex.Renderers.Man.Install (Dir, "1.10.0", OK);
         R.Check (OK, "man page install succeeds");
         R.Check
           (Adacovex.Renderers.Man.Installed_Version (Dir) = "1.10.0",
            "installed version round-trips from the man page");
         R.Check
           (Ada.Directories.Exists (Dir & "/man1/adacovex.1"),
            "man page file exists at man1/adacovex.1");
      end;

      --  An empty (dev) version still renders a valid page.
      R.Check
        (Index (Adacovex.Renderers.Man.Render_Page (""), ".SH NAME") > 0,
         "empty version renders a valid page");

      --  Manpath_Contains splits a man path list and ignores trailing
      --  separators. It must not match a prefix of an entry.
      R.Check
        (Adacovex.Renderers.Man.Manpath_Contains
           ("/usr/share/man" & Sep & "/usr/local/share/man",
            "/usr/local/share/man"),
         "manpath match finds a later entry");
      R.Check
        (Adacovex.Renderers.Man.Manpath_Contains
           ("/usr/share/man" & Sep & "/home/u/.local/share/man/",
            "/home/u/.local/share/man"),
         "manpath match ignores a trailing slash");
      R.Check
        (not Adacovex.Renderers.Man.Manpath_Contains
               ("/usr/share/man" & Sep & "/home/u/.local/share/man2",
                "/home/u/.local/share/man"),
         "manpath match rejects an entry prefix");
      R.Check
        (not Adacovex.Renderers.Man.Manpath_Contains ("", "/usr/share/man"),
         "empty manpath matches nothing");

      --  A home-owned MANPATH entry is preferred over the platform root.
      R.Check
        (Adacovex.Renderers.Man.Manpath_User_Entry
           ("/usr/share/man" & Sep & "/home/u/.local/share/man", "/home/u")
         = "/home/u/.local/share/man",
         "home-owned manpath entry is selected");
      R.Check
        (Adacovex.Renderers.Man.Manpath_User_Entry
           ("/usr/share/man" & Sep & "/usr/local/share/man", "/home/u")
         = "",
         "no home-owned entry reports empty");
      R.Check
        (Adacovex.Renderers.Man.Manpath_User_Entry
           ("/home/user2/man", "/home/user")
         = "",
         "a sibling home directory is not a home-owned entry");

      --  The default root is always usable (a MANPATH entry or a platform
      --  data path), never empty.
      R.Check
        (Adacovex.Renderers.Man.Default_Dir'Length > 0,
         "default man root is never empty");

      --  Update_Database reports whether the man database was refreshed and
      --  must never report True when neither indexer is on PATH -- that is
      --  the contract `adacovex man` warns about. The value when an indexer
      --  IS present depends on its exit code, so only the missing-tool
      --  direction is asserted (deterministic in any environment).
      declare
         use GNAT.OS_Lib;
         Mandb       : String_Access := Locate_Exec_On_Path ("mandb");
         Makewhatis  : String_Access := Locate_Exec_On_Path ("makewhatis");
         Has_Indexer : constant Boolean := Mandb /= null or Makewhatis /= null;
         Tool        : Adacovex.Renderers.Man.Database_Tool;
         Updated     : constant Boolean :=
           Adacovex.Renderers.Man.Update_Database
             ("/nonexistent/man-root", Tool);
      begin
         if Mandb /= null then
            Free (Mandb);
         end if;
         if Makewhatis /= null then
            Free (Makewhatis);
         end if;
         R.Check
           ((not Updated) or Has_Indexer,
            "Update_Database never reports True without an indexer on PATH");
         R.Check
           ((if Updated
             then
               Tool = Adacovex.Renderers.Man.Man_DB
               or else Tool = Adacovex.Renderers.Man.Makewhatis
             else Tool = Adacovex.Renderers.Man.No_Tool),
            "Update_Database reports the indexer that ran");
      end;

      --  Best-effort cleanup of the temp man root.
      begin
         Ada.Directories.Delete_File (Dir & "/man1/adacovex.1");
         Ada.Directories.Delete_Directory (Dir & "/man1");
         Ada.Directories.Delete_Directory (Dir);
      exception
         when others =>
            null;
      end;
   end Run;

end Adacovex_Man_Tests;
