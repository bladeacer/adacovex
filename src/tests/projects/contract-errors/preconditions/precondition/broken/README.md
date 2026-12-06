# prove_diag_precondition_broken

The broken variant of the `precondition` contract-error fixture. It carries its
own Alire manifest and GNAT project file, so `adacovex prove` can run over it
as a standalone project. The generator that writes it is
`tools/gen-contract-fixtures.py`; edit `fixtures.toml`, never this tree.
