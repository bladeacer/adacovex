--  Prove diagnostics end-to-end fixture: call-shape warnings.
package Prove_Diag_Statement_No_Effect_Fixed
  with SPARK_Mode => On
is
   --  A fixed-size signature.
   type Signature is array (1 .. 4) of Integer;

   --  Read the signature and return a result.
   --  @param Sig  Signature to read.
   --  @return True when the first element equals itself.
   function Check (Sig : Signature) return Boolean;
end Prove_Diag_Statement_No_Effect_Fixed;
