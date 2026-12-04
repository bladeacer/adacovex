with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings.Fixed;
with Ada.Text_IO;
with Adacovex.Ansi;
with Adacovex.Cache;

package body Adacovex.Prove_Output is

   use Ada.Strings.Fixed;

   --  A natural without Natural'Image's leading space.
   --  @param N  Number to render.
   --  @return Its decimal digits.
   function Img (N : Natural) return String is
      S : constant String := Natural'Image (N);
   begin
      if S'Length > 1 and then S (S'First) = ' ' then
         return S (S'First + 1 .. S'Last);
      end if;
      return S;
   end Img;

   --  First non-blank character of S (' ' when S is blank).
   function Head (S : String) return Character is
   begin
      for I in S'Range loop
         if S (I) not in ' ' | ASCII.HT then
            return S (I);
         end if;
      end loop;
      return ' ';
   end Head;

   --  True when S (trimmed) starts with Prefix.
   function Starts (S : String; Prefix : String) return Boolean is
      T : constant String := Trim (S, Ada.Strings.Both);
   begin
      return
        T'Length >= Prefix'Length
        and then T (T'First .. T'First + Prefix'Length - 1) = Prefix;
   end Starts;

   --  True when L names an error in any of the shapes gnatprove prints.
   --  Used only to pick a colour.
   function Is_Error_Line (L : String) return Boolean is
      T : constant String := Trim (L, Ada.Strings.Both);
   begin
      return
        Starts (T, "error:")
        or else Starts (T, "gnatprove: error")
        or else Index (L, ": error:") > 0;
   end Is_Error_Line;

   --  True when L names a warning in the same three shapes.
   function Is_Warning_Line (L : String) return Boolean is
      T : constant String := Trim (L, Ada.Strings.Both);
   begin
      return
        Starts (T, "warning:")
        or else Starts (T, "gnatprove: warning")
        or else Index (L, ": warning:") > 0;
   end Is_Warning_Line;

   --  True when the run is inside GitHub Actions, where a finding should
   --  also appear as an inline annotation on the pull request.
   --  A fix hint derived from a check kind: what a developer most often
   --  changes to make that class of check provable. It never claims the
   --  finding is fixed; it names the contract shape the check needs.
   --  @param Kind  Check kind, as Collect_Failures derived it.
   --  @return One-line guidance for that kind of check.
   function Fix_Hint (Kind : String) return String is
   begin
      if Index (Kind, "divide") > 0 or else Index (Kind, "division") > 0 then
         return
           "state the divisor is non-zero as a precondition, so the"
           & " division check follows";
      elsif Index (Kind, "range") > 0
        or else Index (Kind, "index") > 0
        or else Index (Kind, "overflow") > 0
        or else Index (Kind, "division") > 0
        or else Index (Kind, "discriminant") > 0
      then
         return
           "state the bound as a subtype constraint or a precondition, so"
           & " the check follows from the contracts";
      elsif Index (Kind, "precondition") > 0 then
         return
           "establish the caller's precondition at the call site, or relax"
           & " it to what the body needs";
      elsif Index (Kind, "postcondition") > 0
        or else Index (Kind, "contract") > 0
      then
         return
           "add the missing fact to the loop invariant or the postcondition"
           & " it derives from";
      elsif Index (Kind, "assert") > 0 then
         return
           "add the assertion's fact as a loop invariant, or state it where"
           & " the body makes it true";
      elsif Index (Kind, "invariant") > 0 then
         return
           "move the fact into the loop invariant, where the loop preserves"
           & " it";
      elsif Index (Kind, "termination") > 0 or else Index (Kind, "variant") > 0
      then
         return
           "add a Loop_Variant that moves towards the loop exit on every"
           & " iteration";
      elsif Index (Kind, "assigned") > 0 then
         return
           "read the value the call writes; an out parameter whose result"
           & " nothing reads is dead, so use it or make the parameter in";
      elsif Index (Kind, "effect") > 0 then
         return
           "remove the statement, or make it change a value the code reads;"
           & " the compiler inlined it away";
      elsif Index (Kind, "unreachable") > 0 then
         return
           "remove the unreachable statement, or change the condition above"
           & " it so the branch can run";
      elsif Index (Kind, "initializ") > 0 then
         return
           "initialise the object before its first read, and declare its"
           & " Global aspect";
      elsif Index (Kind, "access") > 0 or else Index (Kind, "pointer") > 0 then
         return
           "state that the access value is not null as a precondition, or"
           & " guard the dereference";
      elsif Index (Kind, "subtype") > 0 then
         return
           "state the source value's range as a precondition, so the"
           & " conversion cannot fail";
      elsif Index (Kind, "predicate") > 0 then
         return
           "establish the subtype predicate at the call site, or weaken it";
      elsif Index (Kind, "ghost") > 0 or else Index (Kind, "lemma") > 0 then
         return
           "prove the lemma's precondition at every call site; a lemma with"
           & " no postcondition proves nothing";
      elsif Index (Kind, "modular") > 0 then
         return
           "state the intended range as a precondition; a modular operation"
           & " wraps by definition";
      elsif Index (Kind, "floating") > 0 or else Index (Kind, "float") > 0 then
         return
           "state the value bounds as a precondition, because a"
           & " floating-point proof needs a range";
      elsif Index (Kind, "aliasing") > 0 or else Index (Kind, "ownership") > 0
      then
         return "give the object one owner, or state the ownership invariant";
      else
         return
           "add the precondition, loop invariant, or postcondition that"
           & " establishes the check (--verbose shows the raw prover lines)";
      end if;
   end Fix_Hint;

   --  The gnatprove summary row a check kind belongs to: gnatprove groups
   --  its checks by category, and the summary attributes a prover set to
   --  each category rather than to each check.
   --  @param Kind  Check kind (for example "array index check").
   --  @return The summary row name, or "" when the kind has no category.
   function Category_Of (Kind : String) return String is
   begin
      if Index (Kind, "index") > 0
        or else Index (Kind, "range") > 0
        or else Index (Kind, "overflow") > 0
        or else Index (Kind, "divide") > 0
        or else Index (Kind, "division") > 0
        or else Index (Kind, "discriminant") > 0
        or else Index (Kind, "access") > 0
        or else Index (Kind, "length") > 0
        or else Index (Kind, "predicate") > 0
      then
         return "Run-time Checks";
      elsif Index (Kind, "precondition") > 0
        or else Index (Kind, "postcondition") > 0
        or else Index (Kind, "contract") > 0
      then
         return "Functional Contracts";
      elsif Index (Kind, "assert") > 0 or else Index (Kind, "invariant") > 0
      then
         return "Assertions";
      elsif Index (Kind, "termination") > 0 or else Index (Kind, "variant") > 0
      then
         return "Termination";
      elsif Index (Kind, "initializ") > 0 then
         return "Initialization";
      elsif Index (Kind, "ghost") > 0 or else Index (Kind, "lemma") > 0 then
         return "Assertions";
      elsif Index (Kind, "modular") > 0
        or else Index (Kind, "floating") > 0
        or else Index (Kind, "aliasing") > 0
        or else Index (Kind, "ownership") > 0
      then
         return "Functional Contracts";
      end if;
      return "";
   end Category_Of;

   --  The prover names the summary lists for one category, for example
   --  `CVC5, Z3` from the cell `599 (CVC5 100%, Z3 0%)`. gnatprove 16.1
   --  records solvers per summary row, not per SARIF result.
   --  @param Summary_Path  gnatprove.out to read ("" yields "").
   --  @param Row  Summary row name, as Category_Of returns it.
   --  @return Comma-separated prover names, or "" when the row names none.
   function Provers_Of (Summary_Path : String; Row : String) return String is
      use Ada.Text_IO;
      use Ada.Strings.Unbounded;

      F     : File_Type;
      Found : Boolean := False;
      Inner : Unbounded_String := Null_Unbounded_String;
   begin
      if Summary_Path'Length = 0 or else Row'Length = 0 then
         return "";
      end if;
      if not Ada.Directories.Exists (Summary_Path) then
         return "";
      end if;
      Open (F, In_File, Summary_Path);
      while not End_Of_File (F) and then not Found loop
         declare
            L : constant String := Trim (Get_Line (F), Ada.Strings.Both);
            P : constant Natural := Index (L, "(");
            Q : Natural := 0;
         begin
            if Starts (L, Row) and then P > 0 then
               Q := Index (L (P + 1 .. L'Last), ")");
               if Q > P + 1 then
                  Inner := To_Unbounded_String (L (P + 1 .. Q - 1));
                  Found := True;
               end if;
            end if;
         end;
      end loop;
      Close (F);
      if not Found then
         return "";
      end if;
      --  Strip each entry's share (`100%`) and join the prover names.
      declare
         T     : constant String := To_String (Inner);
         Start : Natural := T'First;
         R     : Unbounded_String := Null_Unbounded_String;
      begin
         for I in T'First .. T'Last + 1 loop
            if I > T'Last or else T (I) = ',' then
               declare
                  Item : constant String :=
                    Trim (T (Start .. I - 1), Ada.Strings.Both);
                  Name : constant String := Trim (Item, Ada.Strings.Right);
                  Sp   : constant Natural := Index (Name, " ");
                  N    : constant String :=
                    (if Sp > 0 then Name (Name'First .. Sp - 1) else Name);
               begin
                  if N'Length > 0 then
                     if Length (R) > 0 then
                        Append (R, ", ");
                     end if;
                     Append (R, N);
                  end if;
               end;
               Start := I + 1;
            end if;
         end loop;
         return To_String (R);
      end;
   exception
      when others =>
         if Is_Open (F) then
            Close (F);
         end if;
         return "";
   end Provers_Of;

   --  Attribute each named finding to the prover set of its summary
   --  category. A missing summary leaves every Solver empty.
   --  @param Stats  Findings gathered by Collect_Failures.
   --  @param Summary_Path  gnatprove.out to read.
   procedure Attach_Solvers
     (Stats : in out Failure_Stats; Summary_Path : String) is
   begin
      if Summary_Path'Length = 0 then
         return;
      end if;
      for I in 1 .. Stats.Count loop
         declare
            Row : constant String :=
              Category_Of
                (Ada.Strings.Unbounded.To_String (Stats.Items (I).Kind));
         begin
            if Row'Length > 0 then
               Stats.Items (I).Solver :=
                 Ada.Strings.Unbounded.To_Unbounded_String
                   (Provers_Of (Summary_Path, Row));
            end if;
         end;
      end loop;
   end Attach_Solvers;

   procedure Collect_Failures
     (Path : String; Stats : out Failure_Stats; Summary_Path : String := "")
   is
      use Ada.Strings.Unbounded;
      use Ada.Text_IO;

      F : File_Type;

      --  The distinct findings already recorded, keyed by `location|kind` and
      --  preceded by a line feed so a match is a whole-key match. A repeated
      --  finding is not counted again. The blob is bounded: past the cap the
      --  pass stops remembering, so a later repeat is kept (the count can be
      --  larger, never wrong).
      Max_Seen_Chars : constant := 1_000_000;
      Seen           : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.To_Unbounded_String (String'(1 => ASCII.LF));

      --  The finding being read. gnatprove starts a message block with the
      --  message and its severity, names the location on a `-->` line, and
      --  continues with the code excerpt, the caret ruler, and the `+`
      --  sub-messages. The block stays open until the next one starts, so a
      --  `+` line that says the provers gave up can still attach to it.
      Have_Cand    : Boolean := False;
      Cand_Kind    : Unbounded_String := Null_Unbounded_String;
      Cand_Loc     : Unbounded_String := Null_Unbounded_String;
      Cand_Flow    : Boolean := False;
      Cand_Warning : Boolean := False;
      Cand_Budget  : Boolean := False;
      --  The counterexample phrase gnatprove printed for the open finding,
      --  assembled from its `+ e.g. when ...` first line and the `and ...`
      --  continuation lines that follow it.
      Cand_CE      : Unbounded_String := Null_Unbounded_String;
      Cand_CE_Open : Boolean := False;

      --  True when S starts with Prefix.
      function Starts (S : String; Prefix : String) return Boolean is
      begin
         return
           S'Length >= Prefix'Length
           and then S (S'First .. S'First + Prefix'Length - 1) = Prefix;
      end Starts;

      --  Index of the ':' that ends a `file:line:column` prefix in L, or 0
      --  when L does not carry one. The scan tries every colon, so a path
      --  that itself holds digits and colons is still handled from the
      --  left-most shape that is followed by a line and a column number.
      function Location_End (L : String) return Natural is
      begin
         for C in L'First .. L'Last loop
            if L (C) = ':' then
               declare
                  Ln : Natural := C + 1;
                  Cl : Natural;
               begin
                  while Ln <= L'Last and then L (Ln) in '0' .. '9' loop
                     Ln := Ln + 1;
                  end loop;
                  if Ln > C + 1 and then Ln <= L'Last and then L (Ln) = ':'
                  then
                     Cl := Ln + 1;
                     while Cl <= L'Last and then L (Cl) in '0' .. '9' loop
                        Cl := Cl + 1;
                     end loop;
                     if Cl > Ln + 1 and then Cl <= L'Last and then L (Cl) = ':'
                     then
                        return Cl;
                     end if;
                  end if;
               end;
            end if;
         end loop;
         return 0;
      end Location_End;

      --  M with gnatprove's optional severity word (`low:`, `medium: `,
      --  `high:`, `info:`, `warning:`, `error:`) removed and both ends
      --  trimmed.
      function Without_Severity (M : String) return String is
         Levels : constant array (1 .. 6) of String (1 .. 8) :=
           ("low:    ",
            "medium: ",
            "high:   ",
            "info:   ",
            "warning:",
            "error:  ");
         Lens   : constant array (1 .. 6) of Natural := (4, 7, 5, 5, 8, 6);
         T      : constant String := Trim (M, Ada.Strings.Both);
      begin
         for K in Levels'Range loop
            if Starts (T, Levels (K) (1 .. Lens (K))) then
               if T'Length = Lens (K) then
                  return "";
               end if;
               return
                 Trim (T (T'First + Lens (K) .. T'Last), Ada.Strings.Both);
            end if;
         end loop;
         return T;
      end Without_Severity;

      --  The text of Msg before the first Marker, trimmed.
      function Before (Msg : String; Marker : String) return String is
         P : constant Natural := Index (Msg, Marker);
      begin
         if P = 0 then
            return Trim (Msg, Ada.Strings.Both);
         elsif P = Msg'First then
            return "";
         else
            return Trim (Msg (Msg'First .. P - 1), Ada.Strings.Both);
         end if;
      end Before;

      --  M with a trailing `, in call inlined at <location>` phrase removed
      --  and both ends trimmed. The phrase names a call site, not another
      --  failure: the same check inlined at several sites is one finding.
      --  @param M  Finding message to strip.
      --  @return The message without its inlined-call-site suffix.
      function Without_Inlined (M : String) return String is
         T : constant String := Trim (M, Ada.Strings.Both);
         P : constant Natural := Index (T, ", in call inlined at ");
      begin
         if P > T'First then
            return Trim (T (T'First .. P - 1), Ada.Strings.Both);
         end if;
         return T;
      end Without_Inlined;

      --  True when Msg carries the warning severity word, before the word is
      --  stripped for the kind match.
      --  @param Msg  Message text as the stream printed it.
      --  @return True for a `warning:` message.
      function Is_Warning_Message (Msg : String) return Boolean is
         T : constant String := Trim (Msg, Ada.Strings.Both);
      begin
         return Starts (T, "warning:");
      end Is_Warning_Message;

      --  The check kind when Msg reports an unproved check, a flow finding,
      --  or a proof warning, and "" when it reports something else. Flow is
      --  set for an object that is read before its first write, and Warning
      --  for a call-shape warning that is classified but proves nothing.
      function Failure_Kind
        (Msg : String; Flow : out Boolean; Warning : out Boolean) return String
      is
         M : constant String := Without_Inlined (Without_Severity (Msg));
      begin
         Flow := False;
         Warning := False;
         if Is_Warning_Message (Msg) then
            if Index (M, "is set by") > 0
              and then Index (M, "but not used") > 0
            then
               Warning := True;
               return "assigned value never read";
            elsif Index (M, "statement has no effect") > 0 then
               Warning := True;
               return "statement has no effect";
            elsif Index (M, "never reached") > 0
              or else Index (M, "unreachable") > 0
            then
               Warning := True;
               return "unreachable statement";
            end if;
            return "";
         end if;
         if Index (M, "might fail") > 0 then
            return Before (M, "might fail");
         elsif Index (M, "cannot be proved") > 0 then
            return Before (M, "cannot be proved");
         elsif Index (M, "cannot prove") > 0 then
            return Before (M, "cannot prove");
         elsif Index (M, "not initialized") > 0
           or else Index (M, "uninitialized") > 0
         then
            Flow := True;
            return "initialization";
         end if;
         return "";
      end Failure_Kind;

      --  The index of the recorded finding with this location and kind, or 0
      --  when it is new (then it is recorded). The compare and the store use
      --  the same `location|kind` key, so a repeated finding is recognised
      --  exactly and its call-site count can be raised.
      --  @param Loc  Source location of the finding (may be empty).
      --  @param Kind  Check kind of the finding.
      --  @return 1-based index of the matching named finding, or 0 when new.
      function Seen_Index (Loc : String; Kind : String) return Natural is
         Key : constant String := ASCII.LF & Loc & "|" & Kind;
      begin
         for I in 1 .. Stats.Count loop
            if To_String (Stats.Items (I).Location) = Loc
              and then To_String (Stats.Items (I).Kind) = Kind
            then
               return I;
            end if;
         end loop;
         if Ada.Strings.Unbounded.Index (Seen, Key) > 0 then
            --  A repeat of a finding past the named cap: counted, not named.
            return Natural'Last;
         elsif Ada.Strings.Unbounded.Length (Seen) < Max_Seen_Chars then
            Ada.Strings.Unbounded.Append (Seen, Key);
         end if;
         return 0;
      end Seen_Index;

      --  Record the open finding, if there is one, and close the block. A
      --  finding whose location and kind are already recorded is dropped, so
      --  one check reported per inlined call site counts once.
      procedure Finalize is
         Loc  : constant String := To_String (Cand_Loc);
         Kind : constant String :=
           (if Length (Cand_Kind) = 0
            then "unproved check"
            else To_String (Cand_Kind));
         Idx  : Natural := 0;
      begin
         if Have_Cand then
            Idx := Seen_Index (Loc, Kind);
            if Idx = 0 then
               if Cand_Warning then
                  Stats.Warnings := Stats.Warnings + 1;
               else
                  Stats.Unproved := Stats.Unproved + 1;
               end if;
               if Stats.Count < Max_Failure_Items then
                  Stats.Count := Stats.Count + 1;
                  Stats.Items (Stats.Count) :=
                    (Location       => Cand_Loc,
                     Kind           => To_Unbounded_String (Kind),
                     Flow           => Cand_Flow,
                     Warning        => Cand_Warning,
                     --  A counterexample is proof that the solver
                     --  completed this check: the `+ provers gave up` line
                     --  that follows it belongs to a sibling sub-block of
                     --  the same message (typically the subprogram that
                     --  needs the precondition), so it never turns this
                     --  finding into a budget failure.
                     Budget         =>
                       (not Cand_Warning)
                       and then Cand_Budget
                       and then Length (Cand_CE) = 0,
                     Solver         => Null_Unbounded_String,
                     Counterexample => Cand_CE,
                     Call_Sites     => 1);
               end if;
            elsif Idx /= Natural'Last then
               --  The same check reported once more for an inlined call
               --  site: one finding, several call sites.
               Stats.Items (Idx).Call_Sites :=
                 Stats.Items (Idx).Call_Sites + 1;
               if Length (Stats.Items (Idx).Counterexample) = 0
                 and then Length (Cand_CE) > 0
               then
                  Stats.Items (Idx).Counterexample := Cand_CE;
                  --  A repeated finding that now carries a counterexample is
                  --  a solved check, not a budget failure.
                  Stats.Items (Idx).Budget := False;
               end if;
            end if;
         end if;
         Have_Cand := False;
         Cand_Kind := Null_Unbounded_String;
         Cand_Loc := Null_Unbounded_String;
         Cand_Flow := False;
         Cand_Warning := False;
         Cand_Budget := False;
         Cand_CE := Null_Unbounded_String;
         Cand_CE_Open := False;
      end Finalize;

      --  Start a finding from a line that carries both its location and its
      --  message (the single-line shape gnatprove uses for flow findings).
      procedure Add_Line (Loc : String; Msg : String) is
         Flow : Boolean;
         Warn : Boolean;
         Kind : constant String := Failure_Kind (Msg, Flow, Warn);
      begin
         if Kind'Length > 0 then
            Finalize;
            Have_Cand := True;
            Cand_Kind := To_Unbounded_String (Kind);
            Cand_Loc := To_Unbounded_String (Loc);
            Cand_Flow := Flow;
            Cand_Warning := Warn;
            Cand_Budget := False;
            Cand_CE := Null_Unbounded_String;
            Cand_CE_Open := False;
         end if;
      end Add_Line;
   begin
      Stats :=
        (Unproved => 0,
         Warnings => 0,
         Count    => 0,
         Items    =>
           (others =>
              (Location       => Null_Unbounded_String,
               Kind           => Null_Unbounded_String,
               Flow           => False,
               Warning        => False,
               Budget         => False,
               Solver         => Null_Unbounded_String,
               Counterexample => Null_Unbounded_String,
               Call_Sites     => 1)));
      if not Ada.Directories.Exists (Path) then
         return;
      end if;
      Open (F, In_File, Path);
      while not End_Of_File (F) loop
         declare
            L : constant String := Get_Line (F);
            T : constant String := Trim (L, Ada.Strings.Both);
         begin
            if T'Length = 0 then
               Finalize;
            elsif Starts (T, "-->") then
               --  The location line of the open block.
               if Have_Cand and then Length (Cand_Loc) = 0 then
                  if T'Length > 3 then
                     declare
                        Sp      : constant String :=
                          Trim (T (T'First + 3 .. T'Last), Ada.Strings.Both);
                        End_Pos : constant Natural := Location_End (Sp);
                     begin
                        if End_Pos > 0 then
                           Cand_Loc :=
                             To_Unbounded_String
                               (Sp (Sp'First .. End_Pos - 1));
                        else
                           Cand_Loc := To_Unbounded_String (Sp);
                        end if;
                     end;
                  end if;
               end if;
            elsif Have_Cand and then Cand_CE_Open and then Starts (T, "and ")
            then
               --  A continuation of the counterexample phrase
               --  (`+ e.g. when I = 1` / `and T = (2 => 2)`): it starts
               --  with a letter, but it is not a new message block.
               Append (Cand_CE, " " & T);
            elsif T (T'First) in 'A' .. 'Z' | 'a' .. 'z' then
               --  A line that starts with a letter opens a message block or
               --  carries unrelated output such as the run summary.
               declare
                  Loc_End : constant Natural := Location_End (L);
               begin
                  if Loc_End > 0 and then Loc_End < L'Last then
                     Add_Line
                       (L (L'First .. Loc_End - 1), L (Loc_End + 1 .. L'Last));
                  else
                     Finalize;
                     declare
                        Flow : Boolean;
                        Warn : Boolean;
                        Kind : constant String := Failure_Kind (L, Flow, Warn);
                     begin
                        if Kind'Length > 0 then
                           Have_Cand := True;
                           Cand_Kind := To_Unbounded_String (Kind);
                           Cand_Loc := Null_Unbounded_String;
                           Cand_Flow := Flow;
                           Cand_Warning := Warn;
                           Cand_Budget := False;
                           Cand_CE := Null_Unbounded_String;
                           Cand_CE_Open := False;
                        end if;
                     end;
                  end if;
               end;
            else
               --  A continuation of the open block: the code excerpt, the
               --  caret ruler, or a `+` sub-message. A sub-message that says
               --  the provers gave up states the reason: the proof ran out
               --  of budget, so no counterexample was found either.
               if Have_Cand and then Starts (T, "+") then
                  if Index (T, "gave up") > 0 then
                     Cand_Budget := True;
                  end if;
                  --  A counterexample opens with `+ e.g. when ...`; the
                  --  `and ...` lines that follow extend the same phrase.
                  if Index (T, "e.g. when ") > 0 then
                     declare
                        P : constant Natural := Index (T, "when ");
                     begin
                        Cand_CE :=
                          To_Unbounded_String
                            (Trim (T (P .. T'Last), Ada.Strings.Both));
                        Cand_CE_Open := True;
                     end;
                  elsif Cand_CE_Open then
                     Cand_CE_Open := False;
                  end if;
               elsif Have_Cand then
                  Cand_CE_Open := False;
               end if;
            end if;
         end;
      end loop;
      Finalize;
      Close (F);
      Attach_Solvers (Stats, Summary_Path);
   end Collect_Failures;

   --  Split a `file:line:column` location into its parts. A location
   --  without a column leaves Col at 0; a location without a line leaves
   --  both numbers at 0 and the whole string as the file.
   --  @param Loc  Location as Collect_Failures recorded it.
   --  @param File_Part  File path without the line and column fields.
   --  @param Line  One-based source line, or 0 when absent.
   --  @param Col  One-based source column, or 0 when absent.
   procedure Split_Location
     (Loc       : String;
      File_Part : out Ada.Strings.Unbounded.Unbounded_String;
      Line      : out Natural;
      Col       : out Natural)
   is
      use Ada.Strings.Unbounded;

      L : constant String := Trim (Loc, Ada.Strings.Both);

      --  True when S is a non-empty run of decimal digits.
      function All_Digits (S : String) return Boolean is
      begin
         if S'Length = 0 then
            return False;
         end if;
         for I in S'Range loop
            if S (I) not in '0' .. '9' then
               return False;
            end if;
         end loop;
         return True;
      end All_Digits;

      Last_Colon : Natural := 0;
   begin
      File_Part := To_Unbounded_String (L);
      Line := 0;
      Col := 0;
      --  The rightmost colon must introduce a line or a column number.
      for I in reverse L'Range loop
         if L (I) = ':' then
            Last_Colon := I;
            exit;
         end if;
      end loop;
      if Last_Colon = 0
        or else Last_Colon = L'Last
        or else not All_Digits (L (Last_Colon + 1 .. L'Last))
      then
         return;
      end if;
      --  A second colon whose following field is a number makes the pair
      --  `file:line:column`; otherwise the shape is `file:line`.
      for I in reverse L'First .. Last_Colon - 1 loop
         if L (I) = ':'
           and then I < Last_Colon - 1
           and then All_Digits (L (I + 1 .. Last_Colon - 1))
         then
            Line := Natural'Value (L (I + 1 .. Last_Colon - 1));
            Col := Natural'Value (L (Last_Colon + 1 .. L'Last));
            File_Part := To_Unbounded_String (L (L'First .. I - 1));
            return;
         end if;
      end loop;
      Line := Natural'Value (L (Last_Colon + 1 .. L'Last));
      File_Part := To_Unbounded_String (L (L'First .. Last_Colon - 1));
   exception
      when others =>
         File_Part := To_Unbounded_String (L);
         Line := 0;
         Col := 0;
   end Split_Location;

   --  The source line a finding points at, followed by a caret ruler for
   --  its column. Used to render the finding like a compiler diagnostic.
   --  The excerpt is capped at 200 characters; a longer line is shortened
   --  rather than wrapped.
   --  @param Root  Directory the finding location is relative to.
   --  @param Loc  Location as Collect_Failures recorded it.
   --  @return Two lines separated by a line feed, or "" when unavailable.
   function Source_Excerpt (Root : String; Loc : String) return String is
      use Ada.Text_IO;
      use Ada.Strings.Unbounded;

      File_Part : Unbounded_String;
      Line      : Natural;
      Col       : Natural;
      Path      : Unbounded_String;
      F         : File_Type;
      Text      : Unbounded_String := Null_Unbounded_String;
      Nr        : Natural := 0;
   begin
      if Root'Length = 0 then
         return "";
      end if;
      Split_Location (Loc, File_Part, Line, Col);
      if Line = 0 or else Length (File_Part) = 0 then
         return "";
      end if;
      --  gnatprove names the file relative to the project source dir. Try the
      --  target root first (a project whose Source_Dirs is the root), then
      --  the conventional src/ child.
      Path := To_Unbounded_String (Root & "/" & To_String (File_Part));
      if not Ada.Directories.Exists (To_String (Path)) then
         Path := To_Unbounded_String (Root & "/src/" & To_String (File_Part));
         if not Ada.Directories.Exists (To_String (Path)) then
            return "";
         end if;
      end if;
      Open (F, In_File, To_String (Path));
      while not End_Of_File (F) loop
         Nr := Nr + 1;
         declare
            L : constant String := Get_Line (F);
         begin
            if Nr = Line then
               Text :=
                 To_Unbounded_String
                   (Trim
                      (L (L'First .. Natural'Min (L'Last, 200)),
                       Ada.Strings.Right));
               exit;
            end if;
         end;
      end loop;
      Close (F);
      if Length (Text) = 0 then
         return "";
      end if;
      declare
         Pad   : constant Natural := (if Col > 1 then Col - 1 else 0);
         Caret : constant String := (1 .. Pad => ' ') & "^";
      begin
         return To_String (Text) & ASCII.LF & Caret;
      end;
   exception
      when others =>
         if Is_Open (F) then
            Close (F);
         end if;
         return "";
   end Source_Excerpt;

   --  Append one indented excerpt line to R.
   --  @param R  Destination text.
   --  @param Excerpt  Excerpt text (one or two lines).
   procedure Append_Excerpt
     (R : in out Ada.Strings.Unbounded.Unbounded_String; Excerpt : String)
   is
      use Ada.Strings.Unbounded;
      Start : Positive := Excerpt'First;
   begin
      if Excerpt'Length = 0 then
         return;
      end if;
      for I in Excerpt'Range loop
         if Excerpt (I) = ASCII.LF then
            Append (R, "      " & Excerpt (Start .. I - 1) & ASCII.LF);
            Start := I + 1;
         end if;
      end loop;
      if Start <= Excerpt'Last then
         Append (R, "      " & Excerpt (Start .. Excerpt'Last) & ASCII.LF);
      end if;
   end Append_Excerpt;

   --  Why a finding carries no counterexample, stated plainly so a reader
   --  never mistakes an absent input for a missing line.
   --  @param It  Finding.
   --  @return The reason phrase for the `counterexample: none` line.
   function No_Counterexample_Reason (It : Prove_Failure) return String is
   begin
      if It.Warning then
         return "a proof warning names no failing input";
      elsif It.Budget then
         return "the provers gave up before searching";
      elsif It.Flow then
         return "flow analysis names no failing input";
      else
         return "the prover supplied none";
      end if;
   end No_Counterexample_Reason;

   function Diagnostics_Text
     (Prover : String; Stats : Failure_Stats; Source_Root : String := "")
      return String
   is
      use Ada.Strings.Unbounded;

      R : Unbounded_String := Null_Unbounded_String;
   begin
      if Stats.Unproved = 0 and then Stats.Warnings = 0 then
         return "";
      end if;
      Append
        (R,
         "  proof:     "
         & Natural'Image (Stats.Unproved)
         & " unproved check(s)");
      if Stats.Warnings > 0 then
         Append (R, ";" & Natural'Image (Stats.Warnings) & " warning(s)");
      end if;
      if Prover'Length > 0 then
         Append (R, " (prover " & Prover & ")");
      end if;
      Append (R, ASCII.LF);
      for I in 1 .. Stats.Count loop
         declare
            It  : constant Prove_Failure := Stats.Items (I);
            Loc : constant String := To_String (It.Location);
         begin
            Append
              (R,
               "    "
               & Loc
               & (if It.Warning then ": warning: " else ": error: ")
               & To_String (It.Kind));
            if It.Budget then
               Append (R, " (provers gave up)");
            elsif It.Flow then
               Append (R, " (flow analysis)");
            end if;
            Append (R, ASCII.LF);
            if It.Call_Sites > 1 then
               Append
                 (R,
                  "      call sites:"
                  & Natural'Image (It.Call_Sites)
                  & " (the same check, inlined at several call sites)"
                  & ASCII.LF);
            end if;
            if Length (It.Solver) > 0 then
               Append (R, "      solver: " & To_String (It.Solver) & ASCII.LF);
            end if;
            Append
              (R,
               "      counterexample: "
               & (if Length (It.Counterexample) > 0
                  then To_String (It.Counterexample)
                  else "none (" & No_Counterexample_Reason (It) & ")")
               & ASCII.LF);
            Append_Excerpt (R, Source_Excerpt (Source_Root, Loc));
            Append
              (R,
               "      fix: "
               & (if It.Budget
                  then
                    "the provers gave up before completing the proof;"
                    & " raise the proof budget with --steps=<N>"
                    & " (10000 by default)"
                  else Fix_Hint (To_String (It.Kind)))
               & ASCII.LF);
         end;
      end loop;
      if Stats.Unproved + Stats.Warnings > Stats.Count then
         Append
           (R,
            "    ... "
            & Natural'Image (Stats.Unproved + Stats.Warnings - Stats.Count)
            & " more (--verbose lists every check)"
            & ASCII.LF);
      end if;
      return To_String (R);
   end Diagnostics_Text;

   --  One JSON string literal, with the quote, backslash, and control
   --  characters escaped. A newline becomes `\n`, so a value never breaks
   --  the enclosing object across lines.
   --  @param S  Text to encode.
   --  @return The quoted and escaped JSON string.
   function Json_String (S : String) return String is
      use Ada.Strings.Unbounded;

      Backslash : constant Character := Character'Val (92);
      Quote     : constant Character := '"';
      R         : Unbounded_String :=
        To_Unbounded_String (String'(1 => Quote));

      --  Append a backslash and the escape letter.
      --  @param C  Escape letter (`n`, `r`, or `t`).
      procedure Escape (C : Character) is
      begin
         Append (R, Backslash);
         Append (R, C);
      end Escape;
   begin
      for I in S'Range loop
         case S (I) is
            when '"'      =>
               Append (R, Backslash);
               Append (R, Quote);

            when '\'      =>
               Append (R, Backslash);
               Append (R, Backslash);

            when ASCII.LF =>
               Escape ('n');

            when ASCII.CR =>
               Escape ('r');

            when ASCII.HT =>
               Escape ('t');

            when others   =>
               Append (R, S (I));
         end case;
      end loop;
      Append (R, Quote);
      return To_String (R);
   end Json_String;

   --  The first line of a multi-line text, or "" when it is empty.
   --  @param S  Text to read.
   --  @return The text before its first line feed.
   function First_Line (S : String) return String is
      P : constant Natural := Index (S, String'(1 => ASCII.LF));
   begin
      if S'Length = 0 then
         return "";
      elsif P = 0 then
         return S;
      elsif P = S'First then
         return "";
      end if;
      return S (S'First .. P - 1);
   end First_Line;

   --  The category a finding belongs to: a proof check, a flow finding, or a
   --  check the provers gave up on. Every structured format carries it, so a
   --  script can filter without reading the kind text.
   --  @param It  Finding.
   --  @return "proof", "flow", or "budget".
   function Category_Of (It : Prove_Failure) return String is
   begin
      if It.Warning then
         return "warning";
      elsif It.Budget then
         return "budget";
      elsif It.Flow then
         return "flow";
      else
         return "proof";
      end if;
   end Category_Of;

   --  One sentence for a finding: the `message` field every structured
   --  format carries beside the bare check kind.
   --  @param It  Finding.
   --  @return The message text.
   function Message_Of (It : Prove_Failure) return String is
      use Ada.Strings.Unbounded;
      K : constant String := To_String (It.Kind);
   begin
      if It.Warning then
         return K & " (proof warning)";
      elsif It.Budget then
         return K & " (the provers gave up)";
      elsif It.Flow then
         return K;
      else
         return K & " might fail";
      end if;
   end Message_Of;

   --  The fix hint for a finding: the budget advice when the provers gave
   --  up, otherwise the hint for the check kind. Every format prints it.
   --  @param It  Finding.
   --  @return The fix hint text.
   function Fix_Of (It : Prove_Failure) return String is
      use Ada.Strings.Unbounded;
   begin
      if It.Budget then
         return
           "the provers gave up before completing the proof; raise the proof"
           & " budget with --steps=<N> (10000 by default)";
      else
         return Fix_Hint (To_String (It.Kind));
      end if;
   end Fix_Of;

   --  The counterexample a structured format carries. A finding with none
   --  states the same reason the text block prints, so no format leaves the
   --  field silent.
   --  @param It  Finding.
   --  @return The counterexample phrase, or `none (<reason>)`.
   function Counterexample_Of (It : Prove_Failure) return String is
      use Ada.Strings.Unbounded;
   begin
      if Length (It.Counterexample) > 0 then
         return To_String (It.Counterexample);
      end if;
      return "none (" & No_Counterexample_Reason (It) & ")";
   end Counterexample_Of;

   --  One Markdown table cell: a pipe is escaped so it cannot split the row,
   --  and a line break becomes a space so the row stays on one line.
   --  @param S  Cell text.
   --  @return Cell text safe for a table row.
   function Md_Cell (S : String) return String is
      use Ada.Strings.Unbounded;
      R : Unbounded_String := Null_Unbounded_String;
   begin
      for I in S'Range loop
         case S (I) is
            when '|'                 =>
               Append (R, "\\|");

            when ASCII.LF | ASCII.CR =>
               Append (R, ' ');

            when others              =>
               Append (R, S (I));
         end case;
      end loop;
      return To_String (R);
   end Md_Cell;

   --  Append the shared finding fields as JSONL keys to R. The `location`,
   --  file, line, column, kind, category, message, solver, counterexample,
   --  call-site count, source excerpt, and fix hint are the same keys the
   --  single-object form carries, so one schema reads both.
   --  @param R  Destination text.
   --  @param It  Finding.
   --  @param Source_Root  Directory the location is relative to.
   procedure Append_Json_Finding
     (R           : in out Ada.Strings.Unbounded.Unbounded_String;
      It          : Prove_Failure;
      Source_Root : String)
   is
      use Ada.Strings.Unbounded;
      Loc       : constant String := To_String (It.Location);
      File_Part : Unbounded_String;
      Line      : Natural;
      Col       : Natural;
      Excerpt   : constant String := Source_Excerpt (Source_Root, Loc);
   begin
      Split_Location (Loc, File_Part, Line, Col);
      Append (R, "{""location"":");
      Append (R, Json_String (Loc));
      Append (R, ",""file"":");
      Append (R, Json_String (To_String (File_Part)));
      Append (R, ",""line"":" & Natural'Image (Line));
      Append (R, ",""column"":" & Natural'Image (Col));
      Append (R, ",""kind"":" & Json_String (To_String (It.Kind)));
      Append (R, ",""category"":" & Json_String (Category_Of (It)));
      Append (R, ",""message"":" & Json_String (Message_Of (It)));
      Append (R, ",""solver"":" & Json_String (To_String (It.Solver)));
      Append (R, ",""counterexample"":");
      Append (R, Json_String (Counterexample_Of (It)));
      Append (R, ",""flow"":" & (if It.Flow then "true" else "false"));
      Append (R, ",""budget"":" & (if It.Budget then "true" else "false"));
      Append (R, ",""call_sites"":" & Natural'Image (It.Call_Sites));
      Append (R, ",""source"":" & Json_String (First_Line (Excerpt)));
      Append (R, ",""fix"":" & Json_String (Fix_Of (It)));
      Append (R, "}");
   end Append_Json_Finding;

   function Diagnostics_Json
     (Prover : String; Stats : Failure_Stats; Source_Root : String := "")
      return String
   is
      use Ada.Strings.Unbounded;

      R : Unbounded_String := Null_Unbounded_String;
   begin
      if Stats.Unproved = 0 and then Stats.Warnings = 0 then
         return "";
      end if;
      Append (R, "{""prover"":");
      Append (R, Json_String (Prover));
      Append (R, ",""unproved"":");
      Append (R, Natural'Image (Stats.Unproved));
      Append (R, ",""warnings"":" & Natural'Image (Stats.Warnings));
      Append (R, ",""findings"":[");
      for I in 1 .. Stats.Count loop
         if I > 1 then
            Append (R, ",");
         end if;
         Append_Json_Finding (R, Stats.Items (I), Source_Root);
      end loop;
      Append (R, "]}");
      return To_String (R);
   end Diagnostics_Json;

   function Diagnostics_Jsonl
     (Prover : String; Stats : Failure_Stats; Source_Root : String := "")
      return String
   is
      use Ada.Strings.Unbounded;

      R : Unbounded_String := Null_Unbounded_String;
   begin
      if Stats.Unproved = 0 and then Stats.Warnings = 0 then
         return "";
      end if;
      for I in 1 .. Stats.Count loop
         --  One self-contained line: the run metadata followed by the
         --  finding's own keys. The opening brace of the finding is dropped
         --  so both land in the same object.
         declare
            Inner : Unbounded_String := Null_Unbounded_String;
         begin
            Append_Json_Finding (Inner, Stats.Items (I), Source_Root);
            declare
               One : constant String := To_String (Inner);
            begin
               Append (R, "{""prover"":");
               Append (R, Json_String (Prover));
               Append (R, ",""unproved"":" & Img (Stats.Unproved));
               Append (R, ",""warnings"":" & Img (Stats.Warnings));
               Append (R, ",");
               Append (R, One (One'First + 1 .. One'Last));
            end;
            Append (R, ASCII.LF);
         end;
      end loop;
      return To_String (R);
   end Diagnostics_Jsonl;

   function Diagnostics_Markdown
     (Prover : String; Stats : Failure_Stats; Source_Root : String := "")
      return String
   is
      use Ada.Strings.Unbounded;

      R : Unbounded_String := Null_Unbounded_String;
   begin
      if Stats.Unproved = 0 and then Stats.Warnings = 0 then
         return "";
      end if;
      Append (R, "### Proof findings" & ASCII.LF & ASCII.LF);
      Append (R, "**" & Img (Stats.Unproved) & " unproved check(s)**");
      if Stats.Warnings > 0 then
         Append (R, " and " & Img (Stats.Warnings) & " warning(s)");
      end if;
      if Prover'Length > 0 then
         Append (R, " (prover " & Prover & ")");
      end if;
      Append (R, ASCII.LF & ASCII.LF);
      Append
        (R,
         "| File | Line | Column | Check | Category | Message |"
         & " Counterexample | Fix |"
         & ASCII.LF);
      Append
        (R,
         "|------|------|--------|-------|----------|---------|----------------|"
         & "-----|"
         & ASCII.LF);
      for I in 1 .. Stats.Count loop
         declare
            It        : constant Prove_Failure := Stats.Items (I);
            Loc       : constant String := To_String (It.Location);
            File_Part : Unbounded_String;
            Line      : Natural;
            Col       : Natural;
         begin
            Split_Location (Loc, File_Part, Line, Col);
            Append (R, "| `" & Md_Cell (To_String (File_Part)) & "` ");
            Append (R, "| " & Img (Line) & " ");
            Append (R, "| " & Img (Col) & " ");
            Append (R, "| " & Md_Cell (To_String (It.Kind)) & " ");
            Append (R, "| " & Category_Of (It) & " ");
            Append (R, "| " & Md_Cell (Message_Of (It)) & " ");
            Append (R, "| " & Md_Cell (Counterexample_Of (It)) & " ");
            Append (R, "| " & Md_Cell (Fix_Of (It)) & " |" & ASCII.LF);
         end;
      end loop;
      if Stats.Unproved + Stats.Warnings > Stats.Count then
         Append
           (R,
            ASCII.LF
            & "... "
            & Img (Stats.Unproved + Stats.Warnings - Stats.Count)
            & " more (--verbose lists every check)"
            & ASCII.LF);
      end if;
      return To_String (R);
   end Diagnostics_Markdown;

   --  True when the run is inside GitHub Actions, where a finding should
   --  also appear as an inline annotation on the pull request.
   function In_GitHub_Actions return Boolean is
   begin
      return Ada.Environment_Variables.Exists ("GITHUB_ACTIONS");
   end In_GitHub_Actions;

   --  Build the GitHub Actions workflow command for one unproved finding:
   --  `::error file=...,line=...,col=...,title=SPARK proof failed::<kind>`.
   --  The location gnatprove prints is `file:line:column`, so the two
   --  trailing colon-separated fields are split off; a location without a
   --  column still yields an annotation, and anything else returns "" so a
   --  malformed line is never emitted as an empty file annotation.
   --  @param Location  Source location as Collect_Failures recorded it.
   --  @param Kind  Check kind (the message before "might fail").
   --  @return The workflow command, or "" when the location cannot be split.
   function Annotation_Line (Location : String; Kind : String) return String is
      use Ada.Strings.Unbounded;
      L : constant String := Trim (Location, Ada.Strings.Both);

      --  True when S is a non-empty run of decimal digits.
      function All_Digits (S : String) return Boolean is
      begin
         if S'Length = 0 then
            return False;
         end if;
         for I in S'Range loop
            if S (I) not in '0' .. '9' then
               return False;
            end if;
         end loop;
         return True;
      end All_Digits;

      Col_Colon  : Natural := 0;
      Line_Colon : Natural := 0;
      R          : Unbounded_String := Null_Unbounded_String;
   begin
      if L'Length = 0 or else Kind'Length = 0 then
         return "";
      end if;
      --  Rightmost shape: file:line:column.
      for I in reverse L'Range loop
         if L (I) = ':' and then I < L'Last then
            if Col_Colon = 0 and then All_Digits (L (I + 1 .. L'Last)) then
               Col_Colon := I;
            elsif Col_Colon > 0
              and then I + 1 <= Col_Colon - 1
              and then All_Digits (L (I + 1 .. Col_Colon - 1))
            then
               Line_Colon := I;
               exit;
            end if;
         end if;
      end loop;
      if Line_Colon = 0 then
         --  file:line without a column.
         for I in reverse L'Range loop
            if L (I) = ':'
              and then I < L'Last
              and then All_Digits (L (I + 1 .. L'Last))
              and then I > L'First
            then
               Line_Colon := I;
               exit;
            end if;
         end loop;
      end if;
      if Line_Colon = 0 or else Line_Colon = L'First then
         return "";
      end if;
      --  One colon only (a Windows drive letter or a bare file:line): the
      --  rightmost field is the line, not a column.
      if Col_Colon <= Line_Colon then
         Col_Colon := 0;
      end if;
      Append (R, "::error file=" & L (L'First .. Line_Colon - 1));
      Append
        (R,
         ",line="
         & L
             (Line_Colon
              + 1
              .. (if Col_Colon > 0 then Col_Colon - 1 else L'Last)));
      if Col_Colon > 0 then
         Append (R, ",col=" & L (Col_Colon + 1 .. L'Last));
      end if;
      Append (R, ",title=SPARK proof failed::" & Kind);
      return To_String (R);
   end Annotation_Line;

   --  Emit one annotation per distinct finding when running in GitHub
   --  Actions. A local run prints nothing here, so the diagnostics block
   --  stays the only failure detail.
   --  @param Stats  Findings gathered by Collect_Failures.
   procedure Emit_Annotations (Stats : Failure_Stats) is
      use Ada.Strings.Unbounded;
   begin
      if not In_GitHub_Actions then
         return;
      end if;
      for I in 1 .. Stats.Count loop
         declare
            L : constant String :=
              Annotation_Line
                (To_String (Stats.Items (I).Location),
                 To_String (Stats.Items (I).Kind));
         begin
            --  A warning is not a failed check, so it never becomes an
            --  error annotation on the pull request.
            if L'Length > 0 and then not Stats.Items (I).Warning then
               Ada.Text_IO.Put_Line (L);
            end if;
         end;
      end loop;
   end Emit_Annotations;

   --  Print one replay line with its severity colour.
   --  @param L  One line of the cached or fresh replay.
   procedure Print_Replay_Line (L : String) is
      T : constant String := Trim (L, Ada.Strings.Both);
   begin
      if Is_Error_Line (L) then
         Ada.Text_IO.Put_Line (Adacovex.Ansi.Red (L));
      elsif Is_Warning_Line (L) then
         Ada.Text_IO.Put_Line (Adacovex.Ansi.Yellow (L));
      elsif Starts (T, "Success:") then
         Ada.Text_IO.Put_Line (Adacovex.Ansi.Green (L));
      elsif Starts (T, "info:")
        or else Starts (T, "-->")
        or else Head (L) = '+'
      then
         Ada.Text_IO.Put_Line (Adacovex.Ansi.Dim (L));
      elsif Starts (T, "coverage:")
        or else Starts (T, "cache:")
        or else Starts (T, "proof:")
        or else Starts (T, "filtered:")
        or else Starts (T, "duplicates:")
      then
         Ada.Text_IO.Put_Line (Adacovex.Ansi.Bold (L));
      else
         Ada.Text_IO.Put_Line (L);
      end if;
   end Print_Replay_Line;

   procedure Print_Replay_Blob (S : String) is
      Start : Positive := S'First;
   begin
      if S'Length = 0 then
         return;
      end if;
      for I in S'Range loop
         if S (I) = ASCII.LF then
            Print_Replay_Line (S (Start .. I - 1));
            Start := I + 1;
         end if;
      end loop;
      if Start <= S'Last then
         Print_Replay_Line (S (Start .. S'Last));
      end if;
   end Print_Replay_Blob;

   procedure Print_Replay_File (Path : String) is
      F : Ada.Text_IO.File_Type;
   begin
      if not Ada.Directories.Exists (Path) then
         return;
      end if;
      Ada.Text_IO.Open (F, Ada.Text_IO.In_File, Path);
      while not Ada.Text_IO.End_Of_File (F) loop
         Print_Replay_Line (Ada.Text_IO.Get_Line (F));
      end loop;
      Ada.Text_IO.Close (F);
   exception
      when others =>
         if Ada.Text_IO.Is_Open (F) then
            Ada.Text_IO.Close (F);
         end if;
   end Print_Replay_File;

   procedure Append_Text (Path : String; Text : String) is
      F : Ada.Text_IO.File_Type;
   begin
      if Text'Length = 0 then
         return;
      end if;
      Ada.Text_IO.Open (F, Ada.Text_IO.Append_File, Path);
      Ada.Text_IO.Put (F, Text);
      Ada.Text_IO.New_Line (F);
      Ada.Text_IO.Close (F);
   end Append_Text;

   procedure Cache_Replay (Key : String; Path : String) is
      Buf     : String (1 .. Adacovex.Cache.Max_Cache_Blob);
      Len     : Natural := 0;
      OK      : Boolean;
      Too_Big : Boolean := False;
      F       : Ada.Text_IO.File_Type;
   begin
      if not Ada.Directories.Exists (Path) then
         return;
      end if;
      Ada.Text_IO.Open (F, Ada.Text_IO.In_File, Path);
      while not Ada.Text_IO.End_Of_File (F) and then not Too_Big loop
         declare
            L : constant String := Ada.Text_IO.Get_Line (F);
         begin
            --  Keep one line feed after every line but the last, so the
            --  cached text is byte-identical to the file.
            if Len + L'Length + 1 <= Buf'Length then
               for I in L'Range loop
                  Len := Len + 1;
                  Buf (Len) := L (I);
               end loop;
               if not Ada.Text_IO.End_Of_File (F) then
                  Len := Len + 1;
                  Buf (Len) := ASCII.LF;
               end if;
            else
               Too_Big := True;
            end if;
         end;
      end loop;
      Ada.Text_IO.Close (F);
      if not Too_Big and then Len > 0 then
         Adacovex.Cache.Store (Key, Buf (1 .. Len), OK);
      end if;
   exception
      when others =>
         if Ada.Text_IO.Is_Open (F) then
            Ada.Text_IO.Close (F);
         end if;
   end Cache_Replay;

   procedure Print_Cached_Replay (Key : String) is
      Buf   : String (1 .. Adacovex.Cache.Max_Cache_Blob);
      Len   : Natural := 0;
      Found : Boolean := False;
   begin
      Adacovex.Cache.Get_Cached (Key, Buf, Len, Found);
      if Found and then Len > 0 then
         Print_Replay_Blob (Buf (1 .. Len));
      end if;
   end Print_Cached_Replay;

end Adacovex.Prove_Output;
