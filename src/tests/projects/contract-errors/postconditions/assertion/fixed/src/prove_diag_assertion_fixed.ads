--  Prove diagnostics end-to-end fixture: checks on a postcondition, an assertion in a body, and a misspelled attribute inside one.
package Prove_Diag_Assertion_Fixed
  with SPARK_Mode => On
is
   --  Halve X.
   --  @param X  Value to halve.
   --  @return Half of X.
   function Half (X : Integer) return Integer with Pre => X in 0 .. 100;
end Prove_Diag_Assertion_Fixed;
