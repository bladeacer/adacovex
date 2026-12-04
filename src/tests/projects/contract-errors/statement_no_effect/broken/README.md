# prove_diag_statement_no_effect_broken

The broken variant of the `statement_no_effect` fixture. A fixed-size array's
length is compared with a constant, so the `if` can never do anything and its
`null` body is redundant. It carries its own Alire manifest and GNAT project
file, so `adacovex prove` can run over it as a standalone project.
