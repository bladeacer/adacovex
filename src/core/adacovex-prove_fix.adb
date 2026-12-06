with Ada.Directories;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Adacovex.Paths;
with Adacovex.Prove;
with Adacovex.Prove_Output;
with Adacovex.Types;

package body Adacovex.Prove_Fix is

   No_Effect_Kind   : constant String := "statement has no effect";
   Unreachable_Kind : constant String := "unreachable statement";

   --  One applied edit: the resolved file, the backup copy that rolls it
   --  back, and the request it serves.
   type Edit_Record is record
      Path    : Unbounded_String := Null_Unbounded_String;
      Backup  : Unbounded_String := Null_Unbounded_String;
      File    : Unbounded_String := Null_Unbounded_String;
      Kind    : Fix_Kind := No_Effect;
      Applied : Boolean := False;
   end record;

   type Edit_Array is array (1 .. Max_Requests) of Edit_Record;

   --  Trim the leading spacing of a line.
   --  @param Line  Source line.
   --  @return The line from its first non-space character.
   function Trimmed (Line : String) return String is
      Start : Natural;
   begin
      if Line'Length = 0 then
         return "";
      end if;
      Start := Line'First;
      while Start < Line'Last and then Line (Start) = ' ' loop
         pragma Loop_Invariant (Start in Line'Range);
         pragma Loop_Variant (Increases => Start);
         Start := Start + 1;
      end loop;
      if Line (Start) = ' ' then
         return "";
      end if;
      return Line (Start .. Line'Last);
   end Trimmed;

   --  True when S starts with Prefix.
   --  @param S  Text to test.
   --  @param Prefix  Expected prefix.
   --  @return True when the prefix fits and matches.
   function Starts_With (S : String; Prefix : String) return Boolean is
   begin
      if Prefix'Length = 0 or else S'Length < Prefix'Length then
         return False;
      end if;
      return S (S'First .. S'First + Prefix'Length - 1) = Prefix;
   end Starts_With;

   --  Split "file:line:column" as the prover reports it.
   --  @param Text  Location text.
   --  @param File  The file name.
   --  @param Line  The line number, or 0 when unreadable.
   --  @param Col  The column, or 0 when unreadable.
   --  @return True when both numbers parsed.
   function Parse_Location
     (Text : String;
      File : out Unbounded_String;
      Line : out Natural;
      Col  : out Natural) return Boolean
   is
      Last_Colon  : Natural := 0;
      First_Colon : Natural := 0;
   begin
      File := Null_Unbounded_String;
      Line := 0;
      Col := 0;
      if Text'Length = 0 then
         return False;
      end if;
      for I in Text'Range loop
         if Text (I) = ':' then
            First_Colon := Last_Colon;
            Last_Colon := I;
         end if;
      end loop;
      if Last_Colon = 0 or else First_Colon = 0 then
         return False;
      end if;
      if Last_Colon = Text'First or else First_Colon = Text'First then
         return False;
      end if;
      File := To_Unbounded_String (Text (Text'First .. First_Colon - 1));
      begin
         Line := Natural'Value (Text (First_Colon + 1 .. Last_Colon - 1));
         Col := Natural'Value (Text (Last_Colon + 1 .. Text'Last));
      exception
         when Constraint_Error =>
            Line := 0;
            Col := 0;
            return False;
      end;
      return Line > 0;
   end Parse_Location;

   function Fixable (Kind : String) return Boolean with SPARK_Mode => On is
   begin
      return Kind = No_Effect_Kind or else Kind = Unreachable_Kind;
   end Fixable;

   function Kind_Of (Kind : String) return Fix_Kind with SPARK_Mode => On is
   begin
      if Kind = No_Effect_Kind then
         return No_Effect;
      end if;
      return Unreachable;
   end Kind_Of;

   function Block_Statement (Line : String) return Boolean
   with SPARK_Mode => On
   is
      Start : Natural;
   begin
      if Line'Length < 3 then
         return False;
      end if;
      Start := Line'First;
      while Start < Line'Last and then Line (Start) = ' ' loop
         pragma Loop_Invariant (Start in Line'Range);
         pragma Loop_Variant (Increases => Start);
         Start := Start + 1;
      end loop;
      if Start > Line'Last - 2 then
         return False;
      end if;
      return
        Line (Start) = 'i'
        and then Line (Start + 1) = 'f'
        and then Line (Start + 2) = ' ';
   end Block_Statement;

   function Case_Alternative (Line : String; Column : Natural) return Boolean
   with SPARK_Mode => On
   is
      Stop : Natural;
   begin
      if Line'Length = 0 or else Column = 0 then
         return False;
      end if;
      Stop := Natural'Min (Column - 1, Line'Last);
      if Stop < Line'First then
         return False;
      end if;
      for I in Line'First .. Stop loop
         if I < Stop and then Line (I) = '=' and then Line (I + 1) = '>' then
            return True;
         end if;
      end loop;
      return False;
   end Case_Alternative;

   function Sole_Statement (Line : String; Column : Natural) return Boolean
   with SPARK_Mode => On
   is
      Last  : Natural;
      Limit : Natural;
      Ok    : Boolean := True;
   begin
      if Line'Length = 0 then
         return False;
      end if;
      Last := Line'Last;
      while Last > Line'First and then Line (Last) = ' ' loop
         pragma Loop_Invariant (Last in Line'Range);
         pragma Loop_Variant (Decreases => Last);
         Last := Last - 1;
      end loop;
      if Line (Last) /= ';' then
         return False;
      end if;
      if Column = 0 then
         Limit := Line'First;
      else
         Limit := Natural'Min (Column, Last);
      end if;
      if Limit > Line'First then
         for I in Line'First .. Limit - 1 loop
            if Line (I) /= ' ' then
               Ok := False;
            end if;
         end loop;
      end if;
      return Ok;
   end Sole_Statement;

   function Collect
     (Stats : Adacovex.Prove_Output.Failure_Stats) return Fix_List
   is
      Result : Fix_List;
      File   : Unbounded_String;
      Line   : Natural;
      Col    : Natural;
   begin
      for I in 1 .. Stats.Count loop
         declare
            Item : constant Adacovex.Prove_Output.Prove_Failure :=
              Stats.Items (I);
            Kind : constant String := To_String (Item.Kind);
         begin
            if Item.Warning
              and then Fixable (Kind)
              and then Parse_Location
                         (To_String (Item.Location), File, Line, Col)
            then
               exit when Result.Count >= Max_Requests;
               Result.Count := Result.Count + 1;
               Result.Items (Result.Count) :=
                 (File   => File,
                  Line   => Line,
                  Column => Col,
                  Kind   => Kind_Of (Kind));
            end if;
         end;
      end loop;
      return Result;
   end Collect;

   --  Name one request the way the report prints it.
   --  @param Request  Fixable warning.
   --  @return `file:line` text.
   function Where (Request : Fix_Request) return String is
   begin
      return
        To_String (Request.File)
        & ":"
        & Ada.Strings.Fixed.Trim
            (Natural'Image (Request.Line), Ada.Strings.Left);
   end Where;

   procedure Report (List : Fix_List; Target : String) is
      pragma Unreferenced (Target);
   begin
      if List.Count = 0 then
         return;
      end if;
      Ada.Text_IO.Put_Line
        ("  fix:       "
         & Ada.Strings.Fixed.Trim
             (Natural'Image (List.Count), Ada.Strings.Left)
         & " fixable warning(s)");
      for I in 1 .. List.Count loop
         Ada.Text_IO.Put_Line
           ("    "
            & Where (List.Items (I))
            & ": "
            & (if List.Items (I).Kind = No_Effect
               then No_Effect_Kind
               else Unreachable_Kind));
      end loop;
      Ada.Text_IO.Put_Line
        ("  fix:       pass --fix=PATH to apply the edit for one file,"
         & " or --fix=PATH --keep-fix to keep an edit whose warning"
         & " survives");
   end Report;

   --  Resolve a prover-reported file name under the target.
   --  @param Target  Project root.
   --  @param Name  File name as the prover reported it.
   --  @param Path  Resolved path.
   --  @return True when the file was found.
   function Resolve_File
     (Target : String; Name : String; Path : out Unbounded_String)
      return Boolean
   is
      Src_Path  : constant String :=
        Adacovex.Paths.Join (Adacovex.Paths.Join (Target, "src"), Name);
      Root_Path : constant String := Adacovex.Paths.Join (Target, Name);
   begin
      if Ada.Directories.Exists (Src_Path) then
         Path := To_Unbounded_String (Src_Path);
         return True;
      elsif Ada.Directories.Exists (Root_Path) then
         Path := To_Unbounded_String (Root_Path);
         return True;
      end if;
      return False;
   end Resolve_File;

   --  True when an opt-in list names a file.
   --  @param Opted  Comma-separated opt-in paths.
   --  @param Name  File name as the prover reported it.
   --  @return True when one entry equals the name or ends with "/<name>".
   function Path_Opted (Opted : String; Name : String) return Boolean is
      Start : Natural := Opted'First;
      Stop  : Natural;
   begin
      if Opted'Length = 0 or else Name'Length = 0 then
         return False;
      end if;
      loop
         Stop := Start;
         while Stop <= Opted'Last and then Opted (Stop) /= ',' loop
            Stop := Stop + 1;
         end loop;
         declare
            Part : constant String := Opted (Start .. Stop - 1);
         begin
            if Part = Name then
               return True;
            end if;
            if Part'Length > Name'Length then
               declare
                  Tail : constant String :=
                    Part (Part'Last - Name'Length + 1 .. Part'Last);
               begin
                  if Tail = Name
                    and then Part'Last - Name'Length >= Part'First
                    and then Part (Part'Last - Name'Length) = '/'
                  then
                     return True;
                  end if;
               end;
            end if;
         end;
         exit when Stop > Opted'Last;
         Start := Stop + 1;
         exit when Start > Opted'Last;
      end loop;
      return False;
   end Path_Opted;

   --  Remove one statement from a source file.
   --  @param Path  Source file.
   --  @param Request  The warning and its location.
   --  @param Success  True when the file was rewritten.
   procedure Apply_Edit
     (Path : String; Request : Fix_Request; Success : out Boolean)
   is
      Temp   : constant String := Path & ".adacovex-fix";
      In_F   : Ada.Text_IO.File_Type;
      Out_F  : Ada.Text_IO.File_Type;
      Number : Natural := 0;
      Done   : Boolean := False;
   begin
      Success := False;
      Ada.Text_IO.Open (In_F, Ada.Text_IO.In_File, Path);
      Ada.Text_IO.Create (Out_F, Ada.Text_IO.Out_File, Temp);
      while not Ada.Text_IO.End_Of_File (In_F) loop
         declare
            Line : constant String := Ada.Text_IO.Get_Line (In_F);
         begin
            Number := Number + 1;
            if Number < Request.Line then
               Ada.Text_IO.Put_Line (Out_F, Line);
            elsif Number = Request.Line then
               if Case_Alternative (Line, Request.Column) then
                  --  The statement shares its line with a case alternative,
                  --  so the alternative is the statement.
                  Done := True;
               elsif Block_Statement (Line) and then Request.Kind = No_Effect
               then
                  --  Drop the whole `if ... end if` block. Its body must be a
                  --  bare `null;`, so the proof warning named the block and
                  --  nothing inside it changes behaviour.
                  declare
                     Depth   : Natural := 1;
                     Ok      : Boolean := True;
                     Skipped : Unbounded_String := To_Unbounded_String (Line);
                  begin
                     while not Ada.Text_IO.End_Of_File (In_F) loop
                        declare
                           Next : constant String :=
                             Ada.Text_IO.Get_Line (In_F);
                           Text : constant String := Trimmed (Next);
                        begin
                           Number := Number + 1;
                           Skipped := Skipped & ASCII.LF & Next;
                           if Text = "end if;" then
                              Depth := Depth - 1;
                              exit when Depth = 0;
                           elsif Block_Statement (Next) then
                              Ok := False;
                              exit;
                           elsif Text /= ""
                             and then not Starts_With (Text, "--")
                             and then Text /= "null;"
                           then
                              Ok := False;
                              exit;
                           end if;
                        end;
                     end loop;
                     if Depth /= 0 then
                        Ok := False;
                     end if;
                     if not Ok then
                        --  The block holds more than a bare null statement.
                        --  Copy it back unchanged, so the file is intact.
                        Ada.Text_IO.Put_Line (Out_F, To_String (Skipped));
                     else
                        Done := True;
                     end if;
                  end;
               elsif Sole_Statement (Line, Request.Column) then
                  Done := True;
               else
                  Ada.Text_IO.Put_Line (Out_F, Line);
               end if;
            else
               Ada.Text_IO.Put_Line (Out_F, Line);
            end if;
         end;
      end loop;
      Ada.Text_IO.Close (Out_F);
      Ada.Text_IO.Close (In_F);
      if Done then
         --  Keep the first backup of a file, so two edits to one helper file
         --  roll back to the original source rather than to each other.
         if not Ada.Directories.Exists (Path & ".adacovex-fixbak") then
            Ada.Directories.Copy_File (Path, Path & ".adacovex-fixbak");
         end if;
         Ada.Directories.Delete_File (Path);
         Ada.Directories.Rename (Temp, Path);
         Success := True;
      else
         Ada.Directories.Delete_File (Temp);
      end if;
   exception
      when others =>
         if Ada.Text_IO.Is_Open (Out_F) then
            Ada.Text_IO.Close (Out_F);
         end if;
         if Ada.Text_IO.Is_Open (In_F) then
            Ada.Text_IO.Close (In_F);
         end if;
         if Ada.Directories.Exists (Temp) then
            Ada.Directories.Delete_File (Temp);
         end if;
         Success := False;
   end Apply_Edit;

   --  Restore one file from its backup.
   --  @param Path  Source file to restore.
   --  @return True when the restore succeeded.
   function Restore (Path : String) return Boolean is
      Backup : constant String := Path & ".adacovex-fixbak";
   begin
      if not Ada.Directories.Exists (Backup) then
         return False;
      end if;
      if Ada.Directories.Exists (Path) then
         Ada.Directories.Delete_File (Path);
      end if;
      Ada.Directories.Rename (Backup, Path);
      return True;
   exception
      when others =>
         return False;
   end Restore;

   --  True when a findings set still carries a warning of a kind for a file.
   --  @param Stats  Findings of the second run.
   --  @param File  File name as the prover reports it.
   --  @param Kind  The warning class.
   --  @return True when the warning survived.
   function Still_Warns
     (Stats : Adacovex.Prove_Output.Failure_Stats;
      File  : String;
      Kind  : Fix_Kind) return Boolean is
   begin
      for I in 1 .. Stats.Count loop
         declare
            Item    : constant Adacovex.Prove_Output.Prove_Failure :=
              Stats.Items (I);
            Loc     : constant String := To_String (Item.Location);
            Kind_At : constant String := To_String (Item.Kind);
            Name    : Unbounded_String;
            Line    : Natural;
            Col     : Natural;
         begin
            if Item.Warning
              and then Fixable (Kind_At)
              and then Kind_Of (Kind_At) = Kind
              and then Parse_Location (Loc, Name, Line, Col)
              and then To_String (Name) = File
            then
               return True;
            end if;
         end;
      end loop;
      return False;
   end Still_Warns;

   procedure Run
     (Target    : String;
      List      : Fix_List;
      Opted     : String;
      Keep      : Boolean;
      Opts      : Adacovex.Prove.Prove_Options;
      All_Fixed : out Boolean)
   is
      Edits       : Edit_Array;
      Edit_Ct     : Natural := 0;
      Any_Opted   : Boolean := False;
      Applied_Ct  : Natural := 0;
      Re_Stats    : Adacovex.Prove_Output.Failure_Stats;
      Re_Ok       : Boolean := False;
      Second_Opts : Adacovex.Prove.Prove_Options := Opts;
      Unfixed     : Natural := 0;
   begin
      All_Fixed := False;
      Report (List, Target);
      --  Apply the edits bottom-up, so a removal never shifts the line a
      --  later request names.
      for I in reverse 1 .. List.Count loop
         declare
            Request : constant Fix_Request := List.Items (I);
            Name    : constant String := To_String (Request.File);
            Path    : Unbounded_String;
            OK      : Boolean;
         begin
            if Path_Opted (Opted, Name) then
               Any_Opted := True;
               if Resolve_File (Target, Name, Path) then
                  Apply_Edit (To_String (Path), Request, OK);
                  if OK then
                     Applied_Ct := Applied_Ct + 1;
                     if Edit_Ct < Max_Requests then
                        Edit_Ct := Edit_Ct + 1;
                        Edits (Edit_Ct) :=
                          (Path    => Path,
                           Backup  =>
                             To_Unbounded_String
                               (To_String (Path) & ".adacovex-fixbak"),
                           File    => Request.File,
                           Kind    => Request.Kind,
                           Applied => True);
                     end if;
                  else
                     Ada.Text_IO.Put_Line
                       ("  fix:       "
                        & Name
                        & ": no mechanical edit applies to this statement");
                  end if;
               else
                  Ada.Text_IO.Put_Line
                    ("  fix:       "
                     & Name
                     & ": the prover named a file the target tree does not"
                     & " hold");
               end if;
            end if;
         end;
      end loop;
      if not Any_Opted then
         return;
      end if;
      if Applied_Ct = 0 then
         return;
      end if;
      --  Prove again, without the result cache and with a full reanalysis,
      --  so the findings come from the edited sources rather than a stored
      --  replay or a stale incremental unit.
      Second_Opts.Cache := False;
      Second_Opts.Force := True;
      Adacovex.Prove.Run_Prove (Target, Second_Opts, Re_Ok, Re_Stats);
      for I in 1 .. Edit_Ct loop
         if not Edits (I).Applied then
            null;
         elsif Still_Warns
                 (Re_Stats, To_String (Edits (I).File), Edits (I).Kind)
         then
            if Keep then
               Ada.Text_IO.Put_Line
                 ("  fix:       "
                  & To_String (Edits (I).File)
                  & ": the warning survives; the edit is kept (--keep-fix)");
            else
               declare
                  Restored : constant Boolean :=
                    Restore (To_String (Edits (I).Path));
                  pragma Unreferenced (Restored);
               begin
                  null;
               end;
               Ada.Text_IO.Put_Line
                 ("  fix:       "
                  & To_String (Edits (I).File)
                  & ": the warning survives; the edit is rolled back");
            end if;
            Edits (I).Applied := False;
            Unfixed := Unfixed + 1;
         else
            Ada.Text_IO.Put_Line
              ("  fix:       "
               & To_String (Edits (I).File)
               & ": the warning is gone");
            if Ada.Directories.Exists (To_String (Edits (I).Backup)) then
               Ada.Directories.Delete_File (To_String (Edits (I).Backup));
            end if;
         end if;
      end loop;
      if not Re_Ok then
         Ada.Text_IO.Put_Line
           ("  fix:       the second proof run failed; see the report above");
      end if;
      if Unfixed = 0 and then Re_Ok then
         All_Fixed := Applied_Ct = List.Count;
         if not All_Fixed then
            Ada.Text_IO.Put_Line
              ("  fix:       "
               & Ada.Strings.Fixed.Trim
                   (Natural'Image (List.Count - Applied_Ct), Ada.Strings.Left)
               & " warning(s) are still waiting for an opt-in path");
         end if;
      else
         Ada.Text_IO.Put_Line
           ("  fix:       "
            & Ada.Strings.Fixed.Trim
                (Natural'Image (Unfixed), Ada.Strings.Left)
            & " warning(s) not fixed");
      end if;
   end Run;

end Adacovex.Prove_Fix;
