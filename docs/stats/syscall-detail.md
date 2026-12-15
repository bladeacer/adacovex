# Detailed syscall profile

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: reference.
- ¬ Raw syscall evidence for a warm pipeline run on the development build (-O1 -gnatn, checks on).
- ¬ Full strace -f -c profile; where the newfstatat stats land, with counts and distinct paths.
- ¬ openat opens and reads, and the prove warm profile with its floor.
- ¬ Next steps list where repeated platform probes and per-directory repeats still sit; keep this evidence tied to the syscall stats page.
-->

This page keeps the raw syscall evidence for a warm pipeline run. It is a
working record for the proof-performance item, not a release figure. The
[measured figures](index.md) stay the release record, and this page exists so a
later session can start from the evidence instead of re-measuring.

## Host and shape

The numbers come from the development build (`-O1 -gnatn`, runtime checks on)
on the same host as the stats pages: a 12-core `i5-1255U` at load 0.47 to 3.77.
The command is `./bin/covex --target=.` after one warm run, with the result
cache, the stat-stamp index, and the directory snapshots already populated.
`strace` serialises the workload, so read the counts, never the wall time.

| Shape | Wall | Calls | Errors |
|-------|------|-------|--------|
| pipeline warm | 354--374 ms | 30 144 | 1 267 |
| prove warm (result-cache hit) | 692--730 ms | 39 976 | 1 508 |

Five pipeline runs read 354, 355, 359, 372, and 374 ms. Three `--no-progress`
runs read 373, 382, and 384 ms, so the progress line costs nothing measurable.

## Full profile, pipeline warm

`strace -f -c ./bin/covex --target=.` reports every syscall the process makes.
The run spawned no child (`execve` is 1).

| Syscall | Calls | Errors | Seconds |
|---------|-------|--------|---------|
| `newfstatat` | 19 426 | 1 183 | 0.018218 |
| `getdents64` | 974 | 0 | 0.001490 |
| `openat` | 1 280 | 21 | 0.001265 |
| `read` | 4 665 | 0 | 0.001134 |
| `fstat` | 2 026 | 0 | 0.000928 |
| `close` | 1 259 | 0 | 0.000865 |
| `write` | 335 | 0 | 0.000253 |
| `munmap` | 10 | 0 | 0.000175 |
| `brk` | 17 | 0 | 0.000159 |
| `execve` | 1 | 0 | 0.000157 |
| `mmap` | 28 | 0 | 0.000082 |
| `readlink` | 60 | 60 | 0.000065 |
| `mprotect` | 3 | 0 | 0.000020 |
| `rt_sigaction` | 10 | 0 | 0.000019 |
| `lseek` | 18 | 0 | 0.000017 |
| `readlinkat` | 1 | 0 | 0.000016 |
| `getpid` | 11 | 0 | 0.000012 |
| `rt_sigprocmask` | 4 | 0 | 0.000008 |
| other | 39 | 3 | 0.000031 |
| **total** | **30 144** | **1 267** | **0.024911** |

With `-w` the same run attributes 54.4 percent of the syscall wall to
`newfstatat`, 18.8 percent to `read`, and 7.6 percent to one `futex` pair. The
count is the comparable figure across sessions; the wall depends on the host.

## Where the stats land

`strace -f -e trace=newfstatat` produced 19 426 calls over 2 534 distinct
paths. These are the busiest outcomes, with the count and the path.

| Calls | Path | Note |
|-------|------|------|
| 535 | `/System/Library/CoreServices` | macOS probe, always `ENOENT` here |
| 27 | `<target>/resources` | one per document walk |
| 27 | `<target>/resources/js` | one per document walk |
| 27 | `<target>/resources/css` | one per document walk |
| 27 | `<target>/src/tests/e2e/dashboard/node_modules/@playwright` | one per graph walk |
| 26 | `<target>/requirements.txt` | re-stat on every manifest probe |
| 25 | `<target>/docs` | one per document walk |
| 25 | `<target>/docs/badges` | one per document walk |
| 23 | `<target>/.github/workflows` | one per workflow walk |
| 22 | `<target>` | the target root itself |
| 22 | `<target>/src/tests/e2e/lib/__pycache__` | one per source walk |
| 21 | `<target>/alire.toml` | re-stat on every manifest probe |
| 21 | each of `src`, `tools`, `skills`, `.github`, `index` | one per walker, per entry |

The shape is one stat per directory entry, repeated for each walker that opens
the same directory. The `21` counts are the 21 entries of a directory seen once
by each consumer, not 21 separate files.

The top failing paths are the 535 macOS probes, then `gnatprove` candidates on
`PATH` (6 each for the pnpm, Android SDK, and platform-tools entries) and four
`~`-prefixed candidates that `Expand_User` probes before the home-relative
form. `readlink` fails 60 times for the same reason: the `PATH` probe asks
whether a candidate is a link before it stats it.

## Opens and reads

`strace -f -e trace=openat` saw 1 280 calls over 797 distinct paths.

| Opens | Path | Note |
|-------|------|------|
| 16 | `<target>/src/tests/e2e/dashboard/node_modules/@playwright` | directory open, once per graph walk |
| 11 | `<data>/cache/stamps/index.bin` | stamp index reopened per consumer |
| 9 | `<target>/src/tests/e2e/lib/__pycache__` | directory open per source walk |
| 5 | `<target>` | root reopened per walker |
| 3 | each `src/**/*.ads` file | source, docs, and proof-input walkers |
| 3 | `/sys/devices/system/cpu/online` | CPU probe, once per count query |

The 4 665 `read` calls are the file loads, the directory enumerations, and
the stamp index. No file is read more than three
times, so the remaining cost is the repeated stat, not the repeated load.

## Prove warm

`strace -f -c ./bin/covex prove` serves the stored proof, so the figure is the
startup, the input hash, and the cache lookup.

| Syscall | Calls | Errors |
|---------|-------|--------|
| `newfstatat` | 22 923 | 1 424 |
| `read` | 8 658 | 0 |
| `getdents64` | 1 022 | 0 |
| `openat` | 1 849 | 21 |
| `fstat` | 3 140 | 0 |
| `close` | 1 828 | 0 |
| `write` | 360 | 0 |
| **total** | **39 976** | **1 508** |

The proof shape adds about 3 500 stats and 4 000 reads over the pipeline. That
is the proof-input walk over every source and the replay read, and it is the
same work the pipeline repeats, so the two walkers are a shared target.

## Where to look next

1. **Memoise `Detect_Platform`.** The macOS marker is probed 535 times, once
   per path query, and every answer is `ENOENT` on Linux. One memo removes
   535 stats and the directory lookup behind each one.
2. **Share one stat set per directory across walkers.** The 21 counts show
   that the document, source, manifest, and workflow walkers each stat the
   same entries. `Adacovex.Dir_Cache` already holds the snapshot; the walkers
   still ask for a fresh stat.
3. **Hold `requirements.txt`, `alire.toml`, and `stamps/index.bin` open, or
   read them once.** They are stat'ed 26, 21, and 11 times and opened as often.
4. **Drop the `~`-prefixed `PATH` candidates.** `Expand_User` supplies the
   home-relative form, so the literal `~/...` probe can only fail.

A change that moves the count must record the new figure here and on
[the syscall profile](syscalls.md), and the debt register stays the owner of any
fix that ships without the others.
