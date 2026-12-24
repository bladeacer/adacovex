# Tutorial

<!-- Rewrite notes: keep the intent, rewrite the words, then delete this block.
- ¬ Diataxis kind: tutorial.
- ¬ Entry door for a reader who is new to adacovex and learns by doing.
- ¬ Guided path: install, prepare a target, run one assessment, then open the result.
- ¬ Links to how-to instructions and reference pages after the first run.
-->

Hi there :D. This part of the documentation is meant to be a guide/reference
on how to get adacovex running. We do not assume prior knowledge
of command line interfaces, though a lot of it would not make sense without
context in what adacovex itself does, as well as who it is for.

> For that, the [repository README](https://github.com/bladeacer/adacovex) is your best friend.

## Start here

1. [Install adacovex](../how-to/installation.md) with Alire, the release
   bundle, or the source build.
2. Read the [target project requirements](../reference/target-projects.md).
   A target needs Ada/SPARK source today.
3. Run `adacovex init` to write a sample `adacovex.toml`, then
   `adacovex --target=.` to assess the project.
4. Start the [web dashboard](../how-to/dashboard.md) with `adacovex --serve`
   to read the result.

## Where to go next

- [How-to guides](../how-to/index.md) -- one page per task: install and set
  up, assess a project, prove and diagnose, read the results, publish in CI,
  and contribute.
- [Reference](../reference/index.md) -- commands, flags, keys, levels, and
  limits to look up.
- [Explanation](../explanation/index.md) -- design background, architecture,
  and proof records.
- [STE100 Technical Names](../glossary/ste100/index.md) -- the controlled
  glossary the manual uses.
