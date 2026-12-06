--  Prove diagnostics end-to-end fixture: call-shape warnings.
package Prove_Diag_Unreachable_Statement_Broken
  with SPARK_Mode => On
is
   --  The three colours the function names.
   type Colour is (Red, Green, Blue);

   --  The numeric value of a colour.
   --  @param C  Colour to read.
   --  @return Its value.
   function Value (C : Colour) return Integer;
end Prove_Diag_Unreachable_Statement_Broken;
