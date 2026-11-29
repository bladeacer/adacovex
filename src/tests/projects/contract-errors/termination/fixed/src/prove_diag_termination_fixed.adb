package body Prove_Diag_Termination_Fixed
  with SPARK_Mode => On
is

   procedure Count_Up (X : in out Counter) is
   begin
      while X < Counter'Last loop
         pragma Loop_Variant (Increases => X);
         X := X + 1;
      end loop;
   end Count_Up;
end Prove_Diag_Termination_Fixed;
