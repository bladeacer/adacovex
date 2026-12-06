package body Prove_Diag_Assigned_Value_Fixed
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
      Set_Value (Ctx, Result);
      --  Read the value back, so both outputs are used.
      pragma Assert (Ctx = 1);
   end Call_It;
end Prove_Diag_Assigned_Value_Fixed;
