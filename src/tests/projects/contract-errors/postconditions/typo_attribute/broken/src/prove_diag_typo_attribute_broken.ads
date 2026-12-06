--  Prove diagnostics end-to-end fixture: checks on a postcondition, an assertion in a body, and a misspelled attribute inside one.
package Prove_Diag_Typo_Attribute_Broken
  with SPARK_Mode => On
is
   --  Double a bounded value.
   --  @param X  Value to double.
   --  @return Twice X.
   function Doubled (X : Integer) return Integer
     with Pre  => X in 0 .. 1_000,
          Post => Doubled'Resul = 2 * X;
end Prove_Diag_Typo_Attribute_Broken;
