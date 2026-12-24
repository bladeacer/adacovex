# Tutorial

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

- [How-to guides](../how-to/index.md): installation, set up,
assess projects, prove and diagnose, dashboard, etc.
- [Reference](../reference/index.md): commands, flags, reference for different use cases
and nuances to note.
- [Explanations](../explanation/index.md): proof records, performance, how things work under the hood.
- [STE100 Technical Names](../glossary/ste100/index.md): glossary of technical terms the documentation uses.
