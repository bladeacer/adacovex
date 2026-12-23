[![covex Alire crate badge](https://img.shields.io/endpoint?url=https://alire.ada.dev/badges/covex.json)](https://alire.ada.dev/crates/covex) [![SPARK](https://adacovex.readthedocs.io/en/latest/_images/spark.svg)](https://adacovex.readthedocs.io/en/latest/badges/index.html) [![DO-178C](https://adacovex.readthedocs.io/en/latest/_images/do178c.svg)](https://adacovex.readthedocs.io/en/latest/badges/index.html) [![Tests](https://adacovex.readthedocs.io/en/latest/_images/tests.svg)](https://adacovex.readthedocs.io/en/latest/badges/index.html)

# adacovex

## What is adacovex

If I were to put it succinctly, "adacovex is an Ada/SPARK formal verification and compliance toolkit".

### On naming and context

Ada is the programming language adacovex is written in. It might be not be the most popular but the language has aged like fine wine. It also helps that the community is rather welcoming and supportive.
> You can look up how other languages (Rust and friends) are only beginning to make their foray into formal verification. As well as similar efforts with C++ 26. 

SPARK is the strict dialect of Ada, that lets you write contracts/proofs for... *formal verification*.

Formal verification is this entire umbrella term used where the consistency and correctness
is formally verified with the use of mathematical solvers. What these solvers specifically do is a rabbit hole I have yet to explore.

> Specifically satisfiability modulo theories (SMT) solvers. 
> The tool used to check proofs for SPARK is known as gnatprove.
> gnatprove uses a combination of Z3, Alt-Ergo and cvc5 under the hood.

If used properly, this lets you "guarantee absence of runtime errors (AoRTE)". This is nice to have for most,
but necessary in mission critical contexts (or core hardware/software infrastructure).
> At the risk of oversimplification, it is a bit like providing mathematical assertions for how the code should behave, then letting the solvers identify if there are possible scenarios where the assertions fail.

The compliance toolkit part is what makes adacovex not just "a gnatprove wrapper". It provides additional context, adding and extending related features for a more cohesive *Developer Experience* (DX).
> "Developer experience" is a gap within Ada's ecosystem that I believe needs to be addressed, aside from the lack of "marketing" (yes this plays a bigger role than most think) and resources available. 
>
> It might be a chicken and egg problem but less developers (compared to other programming languages) does not mean we cannot improve and build upon existing tooling. One of the main appeals of popular programming languages is that they are a joy to work with.

Put together, we have `ada`, `cov` for code coverage related functionality and `ex` is me wanting to extend aand build upon. Thus the name `adacovex`.
> EX is also a nod to what enhanced versions of certain special moves in fighting games are called.

## Features

This is a non-exhaustive list of what adacovex offers:

- Shields.io style Status badges (test, docstring coverage)
- Evaluate SPARK levels (Silver to Platinum)[^1]
- Write proof patches on top of vendored Ada code
- CycloneDX/SPDX Software Bill of Materials a.k.a SBOM (system binaries in $PATH, language specific lockfiles, syft parity)
- UNIX-isms (generate and use man, tldr page, plenty of flags)
- Bundled offline manual
- Dashboard with useful information (along with a http server for querying project metrics)
- Configuration file (TOML, respect platform conventions for file location)
- Check coverage across versions (versio control system/VCS agnostic)
- Compiler like proof diagnostics (providing better error messages, counterexamples and suggested fixes)

For more details, refer to the documentation.

## Target Audience

I initially started making adacovex because I just wanted nice status badges for my Ada projects.
However it has grown beyond just that. I think it will be helpful to have for various groups, such as: 

- Developers who care about code quality (cyclomatic complexity checker, badges etc)
- Ada developers who want better developer experience 
- Those preparing their codebase for DO-178C certification or its equivalent in other industries 

To be clear, adacovex is not associated nor endorsed by AdaCore (they maintain a lot of cool stuff). I personally avoid capitalising it,
as I prefer to think of it as between a single-purpose utility and a entire toolchain. There are ideas to learn from both UNIX command line programmes as well as modern developer tooling. Avoiding dependency bloat should not mean sacrificing feature depth.

## Resources

If you plan to use the latest version of adacovex, the documentation is your best friend.

For dated versions of adacovex, the bundled offline manual (documentation tied to that version) is a better source of truth. Prior versions may have less or incomplete versions of features than the latest version,
though rest assured that available versions are tested extensively before release on GitHub and Alire.

The documentation lives at [adacovex.readthedocs.io](https://adacovex.readthedocs.io/en/latest/)

There is Goatcounter, so I will leave the [site transparency
page](https://adacovex.readthedocs.io/en/latest/site-transparency.html) here.

If you are interested in contributing, the details are in the documentation.

## FAQ

Q: Why should I trust your code?

A: I try not to reinvent the wheel, because there is a lot that can be learnt from other implementations. 

I spend quite a bit of time planning, deciding which features are necessary and which need more polish. 
I tend not to rush implementation despite using AI assistance. Code being implemented without sufficient
understanding will be tedious to maintain, especially where trade-offs and project-specific nuances are
considered. The non technical aspects of a codebase can easily be overlooked.

If you are reading this, I am in the process of rewriting the user facing documentation as well as README
in my own words. LLMs tend to be overtly verbose and are not the best at conveying my intent. API documentation generated from documentation strings (docstrings) as well as changelogs will still be LLM generated, primarily because there are less downsides of being monotonous there.

Q: Why does this README read more like an opinion piece than the typical README? This might come off
as unprofessional to some readers. The prose you use here is also very different from the documentation.

A: I am of the opinion that good software has intent behind it. Opinionated intent most of the time. Intent which LLMs are not very good at conveying. I also took it upon myself to to rewrite the README to the current version you see now, because the former felt too verbose and impersonal. That might work for documentation, but it does not translate well here.

It is also important to me that I trust my own voice, and if I cannot communicate what this piece of software does to another human being then I do not actually understand it. As an end user it would also not feel great to sift through the wall of AI generated text, when a decent human written README is increasingly rare these days.
> Much like the Feynman technique: what one cannot explain (without overcomplicating things), one does not truly understand. 

The documentation is intentionally "boring" as it should be, it is where people go to get information and would not expect fancy prose or filler words.

## Quick start

```bash
# Install (pick one)
alr install covex gnatprove       # Alire: binary on ~/.local/bin
# or the release bundle:
# curl -fsSL https://raw.githubusercontent.com/bladeacer/adacovex/main/install.sh | bash

# Assess a project (strict mode; DAL-C by default)
adacovex --target=.

# Toolkit + platform report
adacovex status --target=.

# Web dashboard at http://localhost:8080
adacovex --target=. --serve
```

`alr` here refers to [Alire](https://alire.ada.dev/), which lets one install Ada/SPARK libraries from the Alire community index. 
> Much like Rust's `cargo`

The index entry for `adacovex` is `covex`. [You can find it here](https://alire.ada.dev/crates/covex.html).

## Platform support

adacovex should run on any platform Alire supports.

Relevant documentation pages:

- [on platforms](https://adacovex.readthedocs.io/en/latest/reference/platforms.html),
- [on GNATprove resolution](https://adacovex.readthedocs.io/en/latest/explanation/architecture-dependencies.html),
- [on VCS](https://adacovex.readthedocs.io/en/latest/how-to/vcs.html).

## Requirements

### Prebuilts

- Alire (call gnatprove at runtime, can use crate or prebuilt binary)

### Build from Source

- just/make: Task runner (optional)
- Python 3: bundle the offline manual, is used in scripts called by task runner
- Alire

## Swapping the GNAT compiler (LLVM backend)

See [swapping the GNAT compiler](https://adacovex.readthedocs.io/en/latest/explanation/architecture.html#swapping-the-gnat-compiler-llvm-backend)
for Alire-managed and system-installed GNAT LLVM options and caveats.

## Credits

Third-party attributions, licences, and bundled-asset notices: 

- [Credits section](https://adacovex.readthedocs.io/en/latest/CREDITS.html)
- [On third-party notices](https://adacovex.readthedocs.io/en/latest/THIRD_PARTY_NOTICES.html).

## License

Apache-2.0. See [LICENSE](https://github.com/bladeacer/adacovex/blob/main/LICENSE) for details.

[^1]: https://docs.adacore.com/spark2014-docs/html/ug/en/usage_scenarios.html
