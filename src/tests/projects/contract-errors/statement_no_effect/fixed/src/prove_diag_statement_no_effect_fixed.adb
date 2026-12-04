package body Prove_Diag_Statement_No_Effect_Fixed
  with SPARK_Mode => On
is

   function Check (Sig : Signature) return Boolean is
   begin
      return Sig (1) = Sig (1);
   end Check;
end Prove_Diag_Statement_No_Effect_Fixed;
