# prove_diag_termination_broken

The broken variant of the `termination` contract-error fixture. The loop
variant moves away from the loop exit, so gnatprove cannot show that the loop
ends. It carries its own Alire manifest and GNAT project file, so
`adacovex prove` can run over it as a standalone project.
