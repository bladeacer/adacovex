package body Prove_Diag_Assigned_Value_Broken
  with SPARK_Mode => On
is

   procedure Set_Value (X : in out Integer; Y : out Integer) is
   begin
      X := 1;
      Y := 2;
   end Set_Value;

   procedure Call_It (Result : out Integer) is
      Ctx : Integer := 0;
   begin
      --  Ctx is written here and never read again, so the compiler reports
      --  the assigned value as dead.
      Set_Value (Ctx, Result);
   end Call_It;
end Prove_Diag_Assigned_Value_Broken;
