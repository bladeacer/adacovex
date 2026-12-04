# prove_diag_unreachable_statement_broken

The broken variant of the `unreachable_statement` fixture. The `case` covers
all three colours and still carries an `others` branch, so that branch can
never run. It carries its own Alire manifest and GNAT project file, so
`adacovex prove` can run over it as a standalone project.
