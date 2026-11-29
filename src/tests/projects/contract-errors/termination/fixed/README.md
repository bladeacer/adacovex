# prove_diag_termination_fixed

The fixed variant of the `termination` contract-error fixture. The loop
variant moves towards the loop exit, so gnatprove proves that the loop ends.
It carries its own Alire manifest and GNAT project file, so `adacovex prove`
can run over it as a standalone project.
