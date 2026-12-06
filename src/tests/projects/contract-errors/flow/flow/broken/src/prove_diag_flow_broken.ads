--  Prove diagnostics end-to-end fixture: contracts the flow analysis checks, where an object is read before it is written.
package Prove_Diag_Flow_Broken
  with SPARK_Mode => On
is
   --  Add an offset to a value.
   --  @param X  Value to offset.
   --  @return X plus the offset.
   function Offset_Of (X : Integer) return Integer
     with Pre => X in 0 .. 1_000;
end Prove_Diag_Flow_Broken;
