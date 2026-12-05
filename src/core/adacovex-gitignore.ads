with Adacovex.Types;

--  Reader and matcher for a project's root `.gitignore`.
--  A generated or dependency tree that git already ignores is not project
--  source, so the source walk skips it by default. The walker reads
--  `<target>/.gitignore` once and asks `Ignored` for every directory and
--  `.ads` file it meets, with the path relative to the target root.
--
--  The accepted grammar is the gitignore subset a project file uses in
--  practice:
--
--  - a blank line is ignored, and a line whose first character is `#` is a
--    comment;
--  - a leading `!` negates the pattern, so the last matching pattern decides;
--  - a trailing `/` makes the pattern match directories only;
--  - a leading `/`, or a `/` inside the pattern, anchors it to the target
--    root; a pattern without a slash matches a base name at any depth;
--  - `*` matches any run of characters except `/`, `?` matches one character
--    except `/`, and `**` matches any run of characters including `/`.
--
--  A `!` negation cannot re-include a file below an ignored directory,
--  because the walk never descends into that directory. This is the same rule
--  git applies.
--
--  The loader keeps at most Max_Patterns patterns, each at most
--  Max_Pattern_Len characters wide. A file with more patterns, or a longer
--  pattern, is not applied in full; the loader prints the rule it dropped on
--  standard error, so a skipped rule never passes silently.
--  HLR-SCAN: Source scanning

package Adacovex.Gitignore is

   --  Largest number of patterns one file can apply.
   Max_Patterns : constant := 128;

   --  Widest pattern the loader accepts.
   Max_Pattern_Len : constant := 128;

   --  The patterns a project file supplies, in file order.
   type Pattern_Set is private;

   --  A set with no patterns. `Ignored` is always False for it, so a walk
   --  with gitignore support turned off can pass this value instead of
   --  branching at every entry.
   Empty : constant Pattern_Set;

   --  Read `<Target_Dir>/.gitignore`. A missing or unreadable file returns
   --  `Empty`. Trailing spaces and a CRLF line end are stripped before the
   --  pattern is parsed.
   --  @param Target_Dir  Project root that carries the file.
   --  @return The patterns the file lists, in file order.
   function Load (Target_Dir : String) return Pattern_Set
   with Pre => Target_Dir'Length > 0;

   --  True when the set carries no pattern.
   --  @param S  Pattern set.
   --  @return True when no pattern was loaded.
   function Is_Empty (S : Pattern_Set) return Boolean
   with Global => null;

   --  Whether a path relative to the target root is ignored. Evaluate every
   --  pattern in order, so the last one that matches decides: a negated match
   --  re-includes the path, and a positive match ignores it.
   --  @param S  Pattern set.
   --  @param Rel_Path  Path relative to the target root, with '/' separators.
   --  @param Is_Dir  True when the path names a directory.
   --  @return True when the path is ignored.
   function Ignored
     (S : Pattern_Set; Rel_Path : String; Is_Dir : Boolean) return Boolean
   with
     Global => null,
     Pre    =>
       Rel_Path'Length = 0
       or else (Rel_Path'First >= 1
                and Rel_Path'Length <= Adacovex.Types.Max_Path
                and Rel_Path'Last <= Natural'Last - 2);

private

   --  One parsed rule: its text, its length, and the three flags that decide
   --  how it matches.
   type Pattern is record
      Text     : String (1 .. Max_Pattern_Len) := (others => ' ');
      Len      : Natural range 0 .. Max_Pattern_Len := 0;
      Negated  : Boolean := False;
      Dir_Only : Boolean := False;
      Anchored : Boolean := False;
   end record;

   --  The fixed rule store, one slot per parsed line.
   type Pattern_Array is array (Positive range 1 .. Max_Patterns) of Pattern;

   --  The rules one file supplies, in file order, and how many it supplies.
   type Pattern_Set is record
      Items  : Pattern_Array;
      Length : Natural range 0 .. Max_Patterns := 0;
   end record;

   Empty : constant Pattern_Set :=
     (Items  =>
        (others =>
           (Text     => (others => ' '),
            Len      => 0,
            Negated  => False,
            Dir_Only => False,
            Anchored => False)),
      Length => 0);

end Adacovex.Gitignore;
