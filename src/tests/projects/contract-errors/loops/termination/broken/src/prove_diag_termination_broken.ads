--  Prove diagnostics end-to-end fixture: checks that a loop carries.
package Prove_Diag_Termination_Broken
  with SPARK_Mode => On
is
   type Counter is range 0 .. 100;

   --  Raise a counter to the last value.
   --  @param X  Counter to raise.
   procedure Count_Up (X : in out Counter)
     with Pre => X < Counter'Last,
          Post => X = Counter'Last;
end Prove_Diag_Termination_Broken;
