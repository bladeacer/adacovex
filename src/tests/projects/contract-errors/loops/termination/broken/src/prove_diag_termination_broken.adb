package body Prove_Diag_Termination_Broken
  with SPARK_Mode => On
is

   procedure Count_Up (X : in out Counter) is
   begin
      while X < Counter'Last loop
         pragma Loop_Variant (Decreases => X);
         X := X + 1;
      end loop;
   end Count_Up;
end Prove_Diag_Termination_Broken;
