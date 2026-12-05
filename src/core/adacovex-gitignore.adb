with Ada.Directories;
with Ada.Text_IO;
with Adacovex.Paths;

package body Adacovex.Gitignore is

   --  Index of the last path separator in S, or S'First - 1 when S carries
   --  none. S'First >= 1 in every call, so the result also has a safe lower
   --  bound.
   function Last_Slash (S : String) return Natural
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        => S'First >= 1 and then S'First <= S'Last,
     Post       => Last_Slash'Result in S'First - 1 .. S'Last
   is
      Result : Natural := S'First - 1;
   begin
      for I in S'Range loop
         pragma Loop_Invariant (Result in S'First - 1 .. I - 1);
         if S (I) = '/' then
            Result := I;
         end if;
      end loop;
      return Result;
   end Last_Slash;

   --  Match one pattern against one string.
   --
   --  `*` matches any run of characters except `/`, `?` matches one character
   --  except `/`, and `**` matches any run including `/`. A literal character
   --  matches itself.
   --
   --  The loop keeps the position of the last star (Star_P) and the string
   --  position the rest of the pattern is next tried at (Mark). On a
   --  mismatch the star consumes one more character; with no star the match
   --  fails. A single star never crosses a `/`, so a retry that would consume
   --  one fails at once.
   --  Match the pattern from one position against the string from one
   --  position. A trailing pattern consumes the rest of the string; a star
   --  tries the rest of the pattern here and, failing that, one more
   --  character; any other character must match.
   function Match_From
     (Pat : String; Pi : Natural; Str : String; Si : Natural) return Boolean
   with
     SPARK_Mode         => On,
     Global             => null,
     Subprogram_Variant =>
       (Decreases => (Pat'Last + 1 - Pi) + (Str'Last + 1 - Si)),
     Pre                =>
       Pat'First >= 1
       and Str'First >= 1
       and Pat'Last <= Natural'Last - 2
       and Str'Last <= Natural'Last - 2
       and Pat'Length <= Max_Pattern_Len
       and Str'Length <= Adacovex.Types.Max_Path
       and Pi >= Pat'First
       and Si
           >= Str'First
              --  Written without "Pat'Last + 1" so the check itself cannot
              --  overflow on a pattern near the index type's upper bound.
       and Pi - 1 <= Pat'Last
       and Si - 1 <= Str'Last
   is
   begin
      if Pi > Pat'Last then
         return Si > Str'Last;
      elsif Pat (Pi) = '*' then
         --  A star matches no character, so the rest of the pattern may
         --  match here.
         if Match_From (Pat, Pi + 1, Str, Si) then
            return True;
         end if;
         --  A `**/` also matches no directory at all, so the rest of the
         --  pattern may match after the separator.
         if Pi < Pat'Last
           and then Pat (Pi + 1) = '*'
           and then Pi + 2 <= Pat'Last
           and then Pat (Pi + 2) = '/'
           and then (Pi = Pat'First or else Pat (Pi - 1) = '/')
           and then (Si = Str'First or else Str (Si - 1) = '/')
         then
            --  Name the second star's position once, so the position after
            --  the separator is one addition from a bounded value.
            declare
               Double : constant Natural := Pi + 2;
            begin
               if Match_From (Pat, Double + 1, Str, Si) then
                  return True;
               end if;
            end;
         end if;
         --  Failing that, let the star take one more character. A single
         --  star stops at a path separator; a double star crosses it.
         if Si <= Str'Last then
            if (Pi < Pat'Last and then Pat (Pi + 1) = '*')
              or else Str (Si) /= '/'
            then
               return Match_From (Pat, Pi, Str, Si + 1);
            end if;
         end if;
         return False;
      elsif Si <= Str'Last
        and then (Pat (Pi) = Str (Si)
                  or else (Pat (Pi) = '?' and then Str (Si) /= '/'))
      then
         return Match_From (Pat, Pi + 1, Str, Si + 1);
      else
         return False;
      end if;
   end Match_From;

   --  Match one pattern against one string.
   --
   --  `*` matches any run of characters except `/`, `?` matches one character
   --  except `/`, and `**` matches any run including `/`. A literal character
   --  matches itself.
   function Path_Match (Pat, Str : String) return Boolean
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        =>
       Pat'First >= 1
       and Str'First >= 1
       and Pat'Length <= Max_Pattern_Len
       and Str'Length <= Adacovex.Types.Max_Path
       and Pat'Last <= Natural'Last - 2
       and Str'Last <= Natural'Last - 2
   is
   begin
      if Pat'Length = 0 then
         return Str'Length = 0;
      end if;
      if Str'Length = 0 then
         --  Only a run of stars matches an empty string.
         for I in Pat'Range loop
            if Pat (I) /= '*' then
               return False;
            end if;
         end loop;
         return True;
      end if;
      return Match_From (Pat, Pat'First, Str, Str'First);
   end Path_Match;

   --  True when the named pattern matches Rel as an unanchored rule, which
   --  compares the pattern with the base name only.
   function Base_Matches (Pat : Pattern; Rel : String) return Boolean
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        =>
       Pat.Len <= Max_Pattern_Len
       and then Rel'First >= 1
       and then Rel'Length <= Adacovex.Types.Max_Path
       and then Rel'Last <= Natural'Last - 2
   is
      Last : Natural;
   begin
      if Rel'Length = 0 then
         return False;
      end if;
      Last := Last_Slash (Rel);
      if Last >= Rel'Last then
         return False;
      end if;
      pragma Assert (Last < Rel'Last);
      return Path_Match (Pat.Text (1 .. Pat.Len), Rel (Last + 1 .. Rel'Last));
   end Base_Matches;

   --  True when the named pattern matches Rel.
   function Matches (Pat : Pattern; Rel : String) return Boolean
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        =>
       Pat.Len <= Max_Pattern_Len
       and then Rel'First >= 1
       and then Rel'Length <= Adacovex.Types.Max_Path
       and then Rel'Last <= Natural'Last - 2
   is
   begin
      if Pat.Len = 0 or else Rel'Length = 0 then
         return False;
      end if;
      if Pat.Anchored then
         return Path_Match (Pat.Text (1 .. Pat.Len), Rel);
      end if;
      return Base_Matches (Pat, Rel);
   end Matches;

   function Is_Empty (S : Pattern_Set) return Boolean is
   begin
      return S.Length = 0;
   end Is_Empty;

   --  Whether the patterns accept one path on its own, with the last match
   --  deciding. Callers pass the path, not one of its ancestors.
   function Matches_At
     (S : Pattern_Set; Rel_Path : String; Is_Dir : Boolean) return Boolean
   with
     SPARK_Mode => On,
     Global     => null,
     Pre        =>
       Rel_Path'Length > 0
       and then Rel_Path'First >= 1
       and then Rel_Path'Length <= Adacovex.Types.Max_Path
       and then Rel_Path'Last <= Natural'Last - 2
   is
      Result : Boolean := False;
   begin
      for I in 1 .. S.Length loop
         pragma Loop_Invariant (I in 1 .. S.Length);
         declare
            Pat : Pattern renames S.Items (I);
         begin
            if (not Pat.Dir_Only or else Is_Dir)
              and then Matches (Pat, Rel_Path)
            then
               Result := not Pat.Negated;
            end if;
         end;
      end loop;
      return Result;
   end Matches_At;

   function Ignored
     (S : Pattern_Set; Rel_Path : String; Is_Dir : Boolean) return Boolean is
   begin
      if Rel_Path'Length = 0 then
         return False;
      end if;
      if Matches_At (S, Rel_Path, Is_Dir) then
         return True;
      end if;
      --  A path below an ignored directory is ignored too, and no negation
      --  can re-include it. The walk prunes the directory before it asks
      --  about a child, so this loop only matters to a direct caller.
      for I in Rel_Path'Range loop
         pragma Loop_Invariant (I in Rel_Path'Range);
         if I > Rel_Path'First and then Rel_Path (I) = '/' then
            if Matches_At (S, Rel_Path (Rel_Path'First .. I - 1), True) then
               return True;
            end if;
         end if;
      end loop;
      return False;
   end Ignored;

   --  Add one non-empty pattern line to the set. The caller has already
   --  stripped the CR of a CRLF file.
   procedure Add_Line (Set : in out Pattern_Set; Raw : String) is
      Start : Natural := Raw'First;
      Fin   : Natural := Raw'Last;
      Neg   : Boolean := False;
      Dir_O : Boolean := False;
      Anch  : Boolean := False;
      Len   : Natural;
   begin
      if Raw'Length = 0 then
         return;
      end if;

      --  A trailing run of spaces is not part of the pattern.
      while Fin >= Start and then Raw (Fin) = ' ' loop
         if Fin = Start then
            return;
         end if;
         Fin := Fin - 1;
      end loop;

      if Raw (Start) = '#' then
         return;
      end if;

      if Raw (Start) = '!' then
         Neg := True;
         Start := Start + 1;
         if Start > Fin then
            return;
         end if;
      end if;

      --  A backslash escapes a leading `!` or `#`, so the rule names that
      --  character instead of starting a negation or a comment.
      if Raw (Start) = '\'
        and then Start < Fin
        and then (Raw (Start + 1) = '!' or else Raw (Start + 1) = '#')
      then
         Start := Start + 1;
      end if;

      if Raw (Fin) = '/' then
         Dir_O := True;
         if Fin = Start then
            return;
         end if;
         Fin := Fin - 1;
      end if;

      if Raw (Start) = '/' then
         Anch := True;
         Start := Start + 1;
         if Start > Fin then
            return;
         end if;
      end if;

      for I in Start .. Fin loop
         if Raw (I) = '/' then
            Anch := True;
            exit;
         end if;
      end loop;

      Len := Fin - Start + 1;
      if Len > Max_Pattern_Len then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "Warning: .gitignore rule longer than "
            & Natural'Image (Max_Pattern_Len)
            & " characters ignored: "
            & Raw (Start .. Fin));
         return;
      end if;
      if Set.Length >= Max_Patterns then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "Warning: .gitignore rule beyond "
            & Natural'Image (Max_Patterns)
            & " patterns ignored: "
            & Raw (Start .. Fin));
         return;
      end if;

      Set.Length := Set.Length + 1;
      declare
         Pat : Pattern renames Set.Items (Set.Length);
      begin
         Pat.Len := Len;
         Pat.Negated := Neg;
         Pat.Dir_Only := Dir_O;
         Pat.Anchored := Anch;
         for I in 1 .. Len loop
            Pat.Text (I) := Raw (Start + I - 1);
         end loop;
      end;
   end Add_Line;

   function Load (Target_Dir : String) return Pattern_Set is
      use Ada.Text_IO;
      Path : constant String := Adacovex.Paths.Join (Target_Dir, ".gitignore");
      Set  : Pattern_Set;
      F    : File_Type;
   begin
      if not Ada.Directories.Exists (Path) then
         return Set;
      end if;
      begin
         Open (F, In_File, Path);
      exception
         when others =>
            return Set;
      end;
      while not End_Of_File (F) loop
         declare
            Raw  : constant String := Get_Line (F);
            Line : constant String :=
              (if Raw'Length > 0 and then Raw (Raw'Last) = ASCII.CR
               then Raw (Raw'First .. Raw'Last - 1)
               else Raw);
         begin
            Add_Line (Set, Line);
         end;
      end loop;
      Close (F);
      return Set;
   exception
      when others =>
         if Is_Open (F) then
            Close (F);
         end if;
         return Set;
   end Load;

end Adacovex.Gitignore;
