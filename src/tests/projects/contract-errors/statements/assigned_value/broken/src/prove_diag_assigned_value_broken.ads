--  Prove diagnostics end-to-end fixture: call-shape warnings.
package Prove_Diag_Assigned_Value_Broken
  with SPARK_Mode => On
is
   --  Write both outputs.
   --  @param X  Value the caller initialises.
   --  @param Y  Value the caller reads.
   procedure Set_Value (X : in out Integer; Y : out Integer)
     with Post => X = 1 and Y = 2;

   --  Call the writer without reading its first output.
   --  @param Result  The second output.
   procedure Call_It (Result : out Integer);
end Prove_Diag_Assigned_Value_Broken;
