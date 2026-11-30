with Ada.Environment_Variables;
with Ada.Text_IO;
with System.CRTL;

package body Adacovex.Progress is
   use Ada.Text_IO;

   Cfg_Width : Natural := 80;

   --  True while a bar line is open on the terminal and needs its newline.
   Line_Open : Boolean := False;

   function Clamp_Width (Columns : Natural) return Natural is
   begin
      if Columns < Min_Width then
         return Min_Width;
      elsif Columns > Max_Width then
         return Max_Width;
      else
         return Columns;
      end if;
   end Clamp_Width;

   function Filled (Done, Total, Width : Natural) return Natural is
   begin
      return (Done * Width) / Total;
   end Filled;

   function Allowed
     (No_Progress  : Boolean;
      CI_Set       : Boolean;
      No_Color_Set : Boolean;
      Is_Terminal  : Boolean) return Boolean is
   begin
      return
        not No_Progress
        and then not CI_Set
        and then not No_Color_Set
        and then Is_Terminal;
   end Allowed;

   --  Standard output is file descriptor 1. isatty keeps the unit free of
   --  any POSIX shell probe: a redirected stream answers 0 on every host
   --  GNAT supports.
   function Is_Terminal return Boolean
   is (System.CRTL.isatty (1) /= 0);

   --  A natural without Natural'Image's leading space.
   function Img (N : Natural) return String is
      S : constant String := Natural'Image (N);
   begin
      if S'Length > 1 and then S (S'First) = ' ' then
         return S (S'First + 1 .. S'Last);
      end if;
      return S;
   end Img;

   --  Ada.Environment_Variables subprograms carry no Global contracts, so
   --  gnatprove 16 reports them with an assumed-global-null warning
   --  ("no Global contract available"); the pragma silences exactly that
   --  warning for the env-var reads here, matching Adacovex.Ansi.Init.
   pragma Warnings (Off, "no Global contract available");

   procedure Init (No_Progress : Boolean) is
      Columns : Natural := 80;
   begin
      if Ada.Environment_Variables.Exists ("COLUMNS") then
         begin
            Columns :=
              Natural'Value (Ada.Environment_Variables.Value ("COLUMNS"));
         exception
            when others =>
               Columns := 80;
         end;
      end if;
      Cfg_Width := Clamp_Width (Columns);
      Line_Open := False;
      Enabled :=
        Allowed
          (No_Progress,
           Ada.Environment_Variables.Exists ("CI"),
           Ada.Environment_Variables.Exists ("NO_COLOR"),
           Is_Terminal);
   end Init;

   pragma Warnings (On, "no Global contract available");

   function Render
     (Done, Total : Natural; Label : String; Width : Natural) return String
   is
      W         : constant Natural := Clamp_Width (Width);
      F         : constant Natural := Filled (Done, Total, W);
      Label_Len : constant Natural :=
        (if Label'Length > Max_Label then Max_Label else Label'Length);
      Name      : constant String :=
        (if Label_Len = 0
         then ""
         elsif Label'First = 1
         then Label (1 .. Label_Len)
         else Label (Label'First .. Label'First + Label_Len - 1));
      Bar       : String (1 .. W);
      Line      : String (1 .. Max_Line);
      Len       : Natural := 0;
   begin
      Bar := (others => '-');
      for I in 1 .. F loop
         Bar (I) := '#';
      end loop;

      --  Assemble "[" & bar & "] " & done & "/" & total & " " & label.
      Line (1) := '[';
      Len := 1;
      for I in Bar'Range loop
         Len := Len + 1;
         Line (Len) := Bar (I);
      end loop;
      Len := Len + 1;
      Line (Len) := ']';
      declare
         Tail : constant String :=
           " " & Img (Done) & "/" & Img (Total) & " " & Name;
      begin
         for I in Tail'Range loop
            Len := Len + 1;
            Line (Len) := Tail (I);
         end loop;
      end;
      return Line (1 .. Len);
   end Render;

   procedure Draw (Done, Total : Natural; Label : String) is
      Line : constant String := Render (Done, Total, Label, Cfg_Width);
      Pad  : String (1 .. Max_Line - Line'Length) := (others => ' ');
   begin
      if Enabled then
         Put (ASCII.CR & Line & Pad);
         Line_Open := True;
      else
         Put_Line (Line);
      end if;
   end Draw;

   procedure Finish is
   begin
      if Line_Open then
         New_Line;
         Line_Open := False;
      end if;
   end Finish;

end Adacovex.Progress;
