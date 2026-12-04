package body Prove_Diag_Unreachable_Statement_Fixed
  with SPARK_Mode => On
is

   function Value (C : Colour) return Integer is
   begin
      case C is
         when Red => return 1;
         when Green => return 2;
         when Blue => return 3;
      end case;
   end Value;
end Prove_Diag_Unreachable_Statement_Fixed;
