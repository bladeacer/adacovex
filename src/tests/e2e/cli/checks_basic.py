"""Version, help, completion, rejection, and tier-token checks."""

from cli_support import *  # noqa: F401,F403


def check_version(r: Results) -> None:
    proc = run(["--version"])
    r.check(proc.returncode == 0, "--version exits 0")
    r.check(
        re.fullmatch(r"adacovex v\d+\.\d+\.\d+\s*", proc.stdout) is not None,
        "--version prints the bundled version",
    )

def check_help(r: Results) -> None:
    proc = run(["--help"])
    r.check(proc.returncode == 0, "--help exits 0")
    r.check("--target" in proc.stdout, "--help lists --target")
    lines = proc.stdout.splitlines()
    r.check(
        len(lines) <= 55,
        "--help fits one 50-line screen plus its wrapped tagline",
    )
    for group in ("Assess:", "Report:", "Prove:", "Cache and scope:",
                  "CI gates:", "Differential and SBOM:", "More detail:"):
        r.check(lines.count(group) == 1,
                f"--help shows the {group} group heading once")
    r.check(
        "adacovex help TOPIC" in proc.stdout and "man" in proc.stdout,
        "--help points to contextual help and the man page",
    )
    r.check(run(["-h"]).stdout == proc.stdout, "-h prints the same usage")
    r.check(run(["help"]).stdout == proc.stdout,
            "--help and help print the same usage")
    for topic, needle in HELP_TOPICS:
        topic_proc = run(["help", topic])
        r.check(
            topic_proc.returncode == 0 and needle in topic_proc.stdout,
            f"help {topic} prints the {needle} section",
        )
    for topic, usage in HELP_FRAMES:
        text = run(["help", topic]).stdout
        r.check(
            text.startswith("adacovex v")
            and "Usage:" in text
            and f"  {usage}" in text
            and "Options:" in text
            and "Examples:" in text
            and "See also:" in text
            and "Run 'adacovex man' for the full reference" in text,
            f"help {topic} renders the --help frame",
        )
        r.check(
            "just " not in text and "alr build" not in text,
            f"help {topic} names no developer-only command",
        )
    r.check(run(["help", "serve"]).stdout == run(["--serve", "help"]).stdout,
            "--serve help equals help serve")

    #  A bare invocation asks for a flag: it prints the usage, names the
    #  exact replacement for the old bare form, and exits 0 (R5).
    bare = run([])
    r.check(
        bare.returncode == 0 and bare.stdout.startswith("adacovex v"),
        "a bare invocation prints the usage and exits 0",
    )
    r.check(
        "No arguments given" in bare.stdout
        and "adacovex --target=." in bare.stdout,
        "a bare invocation hints at --target=.",
    )
    prove_help = run(["prove", "help"]).stdout
    r.check(prove_help == run(["prove", "--help"]).stdout,
            "prove --help equals prove help")
    r.check(all(flag in prove_help
                for flag in ("-j", "-l", "--args", "--suppress-warnings",
                             "--counterexamples")),
            "prove help lists the prove flags")
    r.check("default: 4" in prove_help,
            "prove help states that level 4 is the default")
    near = run(["help", "statu"])
    r.check(
        "unknown help topic 'statu'" in near.stdout
        and "(did you mean --status?)" in near.stdout
        and "Valid topics:" in near.stdout
        and "complexity" in near.stdout,
        "an unknown help topic suggests the nearest topic and lists them",
    )
    far = run(["help", "zzzzzz"])
    r.check(
        "unknown help topic 'zzzzzz'" in far.stdout
        and "Valid topics:" in far.stdout
        and "did you mean" not in far.stdout,
        "a distant help topic gets no suggestion but still lists them",
    )
    typo = run(["--standrd=all"])
    r.check("(did you mean --standard?)" in typo.stderr,
            "the flag suggestion closes its parenthesis")

def check_completion(r: Results) -> None:
    for shell in ("bash", "fish", "zsh", "pwsh"):
        proc = run(["completion", shell])
        missing = [name for name in ALIAS_NAMES if name not in proc.stdout]
        r.check(
            proc.returncode == 0 and not missing,
            f"completion {shell} advertises every alias"
            + (f" (missing: {', '.join(missing)})" if missing else ""),
        )

def check_rejections(r: Results) -> None:
    cases: Tuple[Tuple[List[str], str, str], ...] = (
        (["--nope"], "unknown option", "an unknown option"),
        (["zzz"], "unknown argument", "an unknown bare word"),
        (["--standard=bogus"], "--standard must be",
         "an unknown --standard value"),
        (["-l", "2"], "require the prove subcommand",
         "the -l shorthand without the prove subcommand"),
        (["--workers=6"], "requires the serve subcommand",
         "--workers without --serve"),
    )
    for args, needle, label in cases:
        proc = run(args)
        r.check(
            proc.returncode == 1 and needle in proc.stderr,
            f"rejects {label} with '{needle}'",
        )

def check_tier_tokens(r: Results, tmp: Path) -> None:
    for token, standard, level in TIER_TOKENS:
        out = tmp / f"sbom-{token}.md"
        proc = run(["sbom", "-t", str(tmp), "--format=md",
                    f"--out={out}", f"--standard={token}"])
        text = out.read_text(encoding="utf-8") if out.is_file() else ""
        has_standard = f"| adacovex:standard | {standard} |" in text
        if level is None:
            ok = proc.returncode == 0 and has_standard \
                and "| adacovex:level |" not in text
            label = (f"--standard={token} selects {standard} with no level"
                     " row (no-safety-effect tier)")
        else:
            ok = proc.returncode == 0 and has_standard \
                and f"| adacovex:level | {level} |" in text
            label = f"--standard={token} selects {standard} at {level}"
        r.check(ok, label)


def check_progress(r: Results) -> None:
    """A piped run reads as plain lines, never as a carriage-return bar."""
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp) / "progress"
        write_documented_project(root, 2)
        proc = run(["--target", str(root), "--no-svg"])
        r.check("\r" not in proc.stdout,
                "a piped run emits no carriage return")
        phases = [line for line in proc.stdout.splitlines()
                  if re.match(r"^\[\S+\] \d+/\d+ ", line)]
        r.check(len(phases) >= 2,
                "a piped run prints one line per phase")
        r.check(any(line.endswith(" scan") for line in phases),
                "the first phase line names the scan")
        counters = [line.split("] ")[1].split()[0] for line in phases]
        r.check(len({c.split("/")[1] for c in counters}) == 1,
                "every phase line shares one phase total")
        r.check([int(c.split("/")[0]) for c in counters]
                == list(range(1, len(counters) + 1)),
                "the phase counter advances one step at a time")

        quiet = run(["--target", str(root), "--no-svg", "--no-progress"])
        r.check(quiet.returncode == proc.returncode,
                "--no-progress leaves the run's exit code alone")
        r.check("\r" not in quiet.stdout,
                "--no-progress keeps the output free of carriage returns")
        r.check(quiet.stdout.count("] 1/") == 1,
                "--no-progress starts the bar at phase 1 once")

def check_paths_and_rhythm(r: Results, tmp: Path) -> None:
    """One resolved path in the banner, and each phase groups its own detail."""
    root = tmp / "rhythm" / "project"
    write_documented_project(root, 2)
    typed = str(root / ".." / "project")
    proc = run(["--target", typed, "--no-svg", "--no-sbom", "--verbose"])
    lines = proc.stdout.splitlines()
    #  Strip any SGR sequence first: colour is off only when the environment
    #  says so, and a harness may leave TERM set.
    banner = re.sub(r"\x1b\[[0-9;]*m", "", lines[0]) if lines else ""
    r.check(banner.startswith("adacovex v") and ".." not in banner
            and banner.endswith(str(root)),
            "the banner names the target in one resolved spelling")
    r.check(f"given as: {typed}" in proc.stdout,
            "the banner keeps the spelling the caller typed")
    r.check("\r" not in proc.stdout,
            "--verbose keeps one line per phase")
    phases = [line for line in lines
              if re.match(r"^\[.*\] \d+/\d+ \S+$", line)]
    labels = [line.rsplit(" ", 1)[-1] for line in phases]
    r.check("scan" in labels and "render" in labels,
            "the phase labels start at scan and end at render")
    r.check(all(f"  {key}:" in proc.stderr
                for key in ("manifest", "result cache", "scope")),
            "--verbose groups the scan detail under the scan phase")
