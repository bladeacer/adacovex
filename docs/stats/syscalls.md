# Syscall profile

`strace -c` counts the syscalls of one warm pipeline run. strace serialises the workload, so the table is for counts, never for wall time. The profile follows child processes (`strace -f`); this run spawned none (`execve` is 1), so every call belongs to adacovex. A host without strace writes no table and says so.

<!-- perf-report:begin -->
Measured on adacovex `1.79.0` on 2026-12-05.

| Syscall | Calls |
|---------|-------|
| `newfstatat` | 20133 |
| `read` | 4786 |
| `openat` | 1326 |
| `execve` | 1 |
| `write` | 340 |
| `total` | 31181 |
<!-- perf-report:end -->

The path-level profile behind the count, with the hot paths and the four
places to look next, is on [the detailed syscall profile](syscall-detail.md).

The `newfstatat` count is the directory-walk cost. The figure fell from 282 020 to about 19 000 when the debt D16 fix made every walker share one directory snapshot, so the count is now the tree's own size rather than a repeat of it. The cache design is on [Configuration state and environment](../usage/configuration-state.md), and the fix is on [the debt register](../contributing/debt.md).
