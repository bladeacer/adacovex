package body Prove_Diag_Statement_No_Effect_Broken
  with SPARK_Mode => On
is

   function Check (Sig : Signature) return Boolean is
   begin
      --  Sig'Length is statically four, so this branch does nothing.
      if Sig'Length = 4 then
         null;
      end if;
      return True;
   end Check;
end Prove_Diag_Statement_No_Effect_Broken;
