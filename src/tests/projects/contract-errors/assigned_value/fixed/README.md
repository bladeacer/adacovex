# prove_diag_assigned_value_fixed

The fixed variant of the `assigned_value` fixture. The caller reads `Ctx`
after the call, so the written value is used and the proof stays green.
