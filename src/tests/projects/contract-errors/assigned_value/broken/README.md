# prove_diag_assigned_value_broken

The broken variant of the `assigned_value` fixture. The call writes `Ctx`
through an `in out` parameter, and the caller never reads it back. It carries
its own Alire manifest and GNAT project file, so `adacovex prove` can run over
it as a standalone project.
