with Ada.Directories;
with Ada.Text_IO;
with Adacovex.Paths;

package body Adacovex.Prover_Version is

   --  The strategy tokens are lowercase by design: the value is compared
   --  exactly, so a typo such as `AUTO` fails the command line instead of
   --  silently choosing the automatic resolution.

   function Bare (Value : String) return String with SPARK_Mode => On is
      Start : Natural := Value'First;
   begin
      --  Skip a leading operator or blank, so `^16.1.0`, `=16.1.0`,
      --  `~16.1.0`, and `16.1.0` all report the same bare version.
      while Start <= Value'Last and then Value (Start) not in '0' .. '9' loop
         pragma Loop_Invariant (Start in Value'First .. Value'Last + 1);
         pragma Loop_Variant (Decreases => Value'Last - Start + 1);
         Start := Start + 1;
      end loop;
      if Start > Value'Last then
         return "";
      end if;
      declare
         Stop : Natural := Start;
         --  The loop keeps Stop at the last accepted character, so the
         --  slice below never passes Value'Last.
      begin
         for Index in Start .. Value'Last loop
            pragma
              Loop_Invariant
                (Start >= Value'First and then Stop in Start .. Value'Last);
            if Index > Start then
               exit when
                 Value (Index) not in '0' .. '9' and then Value (Index) /= '.';
               Stop := Index;
            end if;
         end loop;
         return Value (Start .. Stop);
      end;
   end Bare;

   function Is_Valid (Value : String) return Boolean with SPARK_Mode => On is
   begin
      if Value'Length = 0
        or else Value = "auto"
        or else Value = "latest-major"
        or else Value = "latest-minor"
        or else Value = "latest-patch"
      then
         return True;
      end if;
      --  Anything else must carry a version number; an unknown word such as
      --  `nightly` fails here rather than at deploy time.
      return Bare (Value)'Length > 0;
   end Is_Valid;

   function Kind (Value : String) return Strategy with SPARK_Mode => On is
   begin
      if Value'Length = 0 or else Value = "auto" then
         return Auto;
      elsif Value = "latest-major" then
         return Latest_Major;
      elsif Value = "latest-minor" then
         return Latest_Minor;
      elsif Value = "latest-patch" then
         return Latest_Patch;
      else
         return Pinned;
      end if;
   end Kind;

   function Baseline (Declared : String) return String with SPARK_Mode => On is
      B : constant String := Bare (Declared);
   begin
      if B'Length > 0 then
         return B;
      end if;
      return Min_Supported;
   end Baseline;

   function Alr_Selector (Value : String; Base : String) return String
   with SPARK_Mode => On
   is
   begin
      case Kind (Value) is
         when Auto         =>
            return "";

         when Latest_Major =>
            return "gnatprove";

         when Latest_Minor =>
            return "gnatprove^" & Base;

         when Latest_Patch =>
            return "gnatprove~" & Base;

         when Pinned       =>
            return "gnatprove=" & Bare (Value);
      end case;
   end Alr_Selector;

   function Rule (Value : String; Base : String) return String
   with SPARK_Mode => On
   is
   begin
      case Kind (Value) is
         when Auto         =>
            return "";

         when Latest_Major =>
            return "latest major";

         when Latest_Minor =>
            return "latest minor of " & Base;

         when Latest_Patch =>
            return "latest patch of " & Base;

         when Pinned       =>
            return "pinned " & Bare (Value);
      end case;
   end Rule;

   function Resolved_Version (Show_Output : String) return String
   with SPARK_Mode => On
   is
      --  The first line of `alr show gnatprove` output opens with
      --  `gnatprove=` and reports the resolved release before its colon.
      Prefix : constant String := "gnatprove=";
      Start  : Natural;
      Stop   : Natural;
   begin
      if Show_Output'Length <= Prefix'Length
        or else Show_Output
                  (Show_Output'First .. Show_Output'First + Prefix'Length - 1)
                /= Prefix
      then
         return "";
      end if;
      Start := Show_Output'First + Prefix'Length;
      if Start > Show_Output'Last then
         return "";
      end if;
      Stop := Start;
      while Stop <= Show_Output'Last
        and then Show_Output (Stop) /= ':'
        and then Show_Output (Stop) /= ASCII.LF
        and then Show_Output (Stop) /= ASCII.CR
        and then Show_Output (Stop) /= ' '
      loop
         pragma Loop_Invariant (Stop in Start .. Show_Output'Last + 1);
         pragma Loop_Variant (Decreases => Show_Output'Last - Stop + 1);
         Stop := Stop + 1;
      end loop;
      if Stop = Start then
         return "";
      end if;
      return Show_Output (Start .. Stop - 1);
   end Resolved_Version;

   --  The state record the SBOM reads: <data>/toolkit/prover-state.txt.
   function State_Path return String is
   begin
      return Adacovex.Paths.Data_Root & "/toolkit/prover-state.txt";
   end State_Path;

   procedure Write_State (Version : String; Rule : String) is
      use Ada.Text_IO;
      Path : constant String := State_Path;
      F    : File_Type;
   begin
      if Version'Length = 0 then
         return;
      end if;
      Ada.Directories.Create_Path (Adacovex.Paths.Data_Root & "/toolkit");
      begin
         Create (F, Out_File, Path);
      exception
         when others =>
            return;
      end;
      begin
         Put_Line
           (F,
            (if Version'Length > Max_Version
             then Version (Version'First .. Version'First + Max_Version - 1)
             else Version));
         Put_Line
           (F,
            (if Rule'Length > Max_Rule
             then Rule (Rule'First .. Rule'First + Max_Rule - 1)
             else Rule));
         Close (F);
      exception
         when others =>
            if Is_Open (F) then
               Close (F);
            end if;
      end;
   end Write_State;

   procedure Read_State
     (Version     : out String;
      Version_Len : out Natural;
      Rule        : out String;
      Rule_Len    : out Natural)
   is
      use Ada.Text_IO;
      Path : constant String := State_Path;
      F    : File_Type;

      --  Copy one line into a bounded buffer, dropping a CR line end and
      --  keeping at most the buffer's width.
      procedure Read_Line (Buf : out String; Len : out Natural) is
         Raw  : constant String := Get_Line (F);
         Last : Natural := Raw'Last;
      begin
         Len := 0;
         if Raw'Length > 0 and then Raw (Raw'Last) = ASCII.CR then
            Last := Raw'Last - 1;
         end if;
         if Raw'Length > 0 then
            for I in Raw'First .. Last loop
               exit when Len >= Buf'Length;
               Len := Len + 1;
               Buf (Buf'First + Len - 1) := Raw (I);
            end loop;
         end if;
      end Read_Line;
   begin
      Version_Len := 0;
      Rule_Len := 0;
      if not Ada.Directories.Exists (Path) then
         return;
      end if;
      begin
         Open (F, In_File, Path);
      exception
         when others =>
            return;
      end;
      begin
         if not End_Of_File (F) then
            Read_Line (Version, Version_Len);
         end if;
         if not End_Of_File (F) then
            Read_Line (Rule, Rule_Len);
         end if;
         Close (F);
      exception
         when others =>
            if Is_Open (F) then
               Close (F);
            end if;
            Version_Len := 0;
            Rule_Len := 0;
      end;
   end Read_State;

end Adacovex.Prover_Version;
