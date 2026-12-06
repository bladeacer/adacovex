--  Prove diagnostics end-to-end fixture: call-shape warnings.
package Prove_Diag_Statement_No_Effect_Broken
  with SPARK_Mode => On
is
   --  A fixed-size signature.
   type Signature is array (1 .. 4) of Integer;

   --  Check the signature length.
   --  @param Sig  Signature to check.
   --  @return True when the length is the expected one.
   function Check (Sig : Signature) return Boolean;
end Prove_Diag_Statement_No_Effect_Broken;
