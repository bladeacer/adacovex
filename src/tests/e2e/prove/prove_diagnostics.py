#!/usr/bin/env python3
"""End-to-end checks for the `prove` output modes and the diagnostics block.

1.65.0 made a local `prove` run quiet: it captures the gnatprove stream and
replays one framed block without the `Phase N of M:` banners or the
suppressed notice blocks.  1.66.0 added a diagnostics block after that
replay: the prover identity, the source location and check kind of every
unproved finding, and a fix hint.

Every case is a real project tree under
`src/tests/projects/contract-errors/<family>/<class>/`: a **broken** variant
and a **fixed** counterpart that differ in one contract line.  The broken
variant is the mistake a contract writer makes, and the fixed variant proves,
so the before and after are one command apart.  `case.toml` states the check
the diagnostics block must name.  The family groups the cases that cover one
kind of contract, and `tools/gen-contract-fixtures.py` writes every tree from
`fixtures.toml`.

The cases cover the mistakes that dominate contract writing:

* `index` -- an index bound that does not imply the table bounds;
* `overflow` -- a bound too wide for the arithmetic in the body;
* `division` -- a divisor the precondition does not exclude as zero;
* `precondition` -- a caller that cannot establish the callee's contract;
* `invariant` -- a loop without the invariant its postcondition needs;
* `invariant_entry` -- a loop invariant the body keeps but the first
  iteration does not hold yet;
* `termination` -- a loop variant that moves away from the loop exit;
* `flow` -- an object read before it is written;
* `typo_attribute` -- a misspelled attribute in a postcondition;
* `typo_identifier` -- a misspelled name in a precondition.

The last two are compile errors, so the check pins the opposite behaviour: the
replay keeps the error with its location, the run fails loudly, and no
diagnostics block appears.  A finding is not an error.

Each case is also compared with its worked example on
`docs/reference/prove-diagnostics.md`, so the page a reader sees is the output the
fixtures produce.  The same run renders one counterexample block per contract
kind on `docs/how-to/prove-counterexamples.md`.  `--write-examples` rewrites
both sections from a real run.

  python3 src/tests/e2e/prove/prove_diagnostics.py
  python3 src/tests/e2e/prove/prove_diagnostics.py --keep
      # stage the project copies in obj/prove-diagnostics/
  python3 src/tests/e2e/prove/prove_diagnostics.py --case=index --debug
      # one case, full output
  python3 src/tests/e2e/prove/prove_diagnostics.py --write-examples
      # rewrite the examples on docs/reference/prove-diagnostics.md and
      # docs/how-to/prove-counterexamples.md

The fixture pins gnatprove in its own `alire.toml` (the same version
`alire-dev.toml` pins), so a host that ran `just prove` already holds the
deployment and no check downloads a toolkit.  The check skips itself when
no gnatprove is resolvable.

Exit code 0 when every check passes, 1 otherwise.
"""

import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Dict, List, NamedTuple, Optional, Tuple

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from lib.e2e_support import (  # noqa: E402  (path set above)
    BIN, ROOT, Results, base_env,
)

GPR: str = """\
project {project} is
   for Source_Dirs use ("src");
   for Object_Dir use "obj";
end {project};
"""

ALIRE: str = """\
name = "{crate}"
version = "0.1.0"
project-files = ["{crate}.gpr"]

[[depends-on]]
gnatprove = "^{pin}"
"""


CASES_DIR: Path = ROOT / "src" / "tests" / "projects" / "contract-errors"

#  The warning kinds `prove --fix` edits; every other kind is reported but
#  never changed.
FIXABLE_KINDS: Tuple[str, ...] = ("statement has no effect",
                                  "unreachable statement")

#  The worked examples live in one generated section of this page.
EXAMPLES_PAGE: Path = ROOT / "docs" / "reference" / "prove-diagnostics.md"
EXAMPLES_BEGIN: str = "<!-- diagnostics-examples:begin -->"
EXAMPLES_END: str = "<!-- diagnostics-examples:end -->"

#  The counterexample page prints one block per contract kind, from the case
#  that is the representative of that kind in the diagnostics matrix.
COUNTEREXAMPLE_PAGE: Path = ROOT / "docs" / "how-to" / "prove-counterexamples.md"
CE_BEGIN: str = "<!-- counterexample-examples:begin -->"
CE_END: str = "<!-- counterexample-examples:end -->"
COUNTEREXAMPLE_KINDS: Tuple[Tuple[str, str], ...] = (
    ("array index check", "index"),
    ("overflow check", "overflow"),
    ("divide by zero", "division"),
    ("range check", "range"),
    ("discriminant check", "discriminant"),
    ("precondition", "precondition"),
    ("postcondition", "postcondition"),
    ("assertion", "assertion"),
    ("loop invariant", "invariant_entry"),
    ("loop variant", "termination"),
    ("pointer dereference check", "access"),
    ("range check (subtype conversion)", "subtype_conversion"),
    ("predicate check", "predicate"),
    ("postcondition (lemma)", "ghost_lemma"),
    ("range check (modular narrowing)", "modular"),
    ("float overflow check", "floating_point"),
)

#  The documented order keeps the index case first (the output-mode checks
#  prove it) and the typo cases last.
CASE_ORDER: Tuple[str, ...] = (
    "index", "overflow", "division", "range", "discriminant",
    "precondition", "postcondition", "assertion", "invariant",
    "invariant_entry", "termination", "flow", "access", "predicate",
    "floating_point", "subtype_conversion", "modular", "ghost_lemma",
    "aliasing", "typo_attribute", "typo_identifier",
    "assigned_value", "statement_no_effect", "unreachable_statement",
)


class Case(NamedTuple):
    """One contract-writing mistake with its fixture project pair."""

    name: str
    #  The check kind the block must name, or "" for a case with no block.
    kind: str
    compile_error: bool
    broken: Path
    fixed: Path
    #  How a no-block case stops the run, for example "flow error".
    shape: str = "compile error"
    #  True when the case is a proof warning: the broken variant proves and
    #  prints a `warning:` finding instead of an `error:` one.
    warning: bool = False


def _case_metadata(path: Path) -> Tuple[str, bool, str, bool]:
    """Read the expected kind and shape from a case's `case.toml`.

    @param path  The case metadata file.
    @return The check kind (empty when no block appears), the compile flag,
    the stop shape a no-block case prints, and the warning flag.
    """
    kind: str = ""
    compile_error: bool = False
    shape: str = ""
    warning: bool = False
    for raw in path.read_text(encoding="utf-8").splitlines():
        line: str = raw.split("#", 1)[0].strip()
        if not line or "=" not in line:
            continue
        key, value = (part.strip() for part in line.split("=", 1))
        if key == "kind":
            kind = value.strip().strip('"')
        elif key == "compile_error":
            compile_error = value.lower() == "true"
        elif key == "warning":
            warning = value.lower() == "true"
        elif key == "shape":
            shape = value.strip().strip('"')
    return kind, compile_error, shape or "compile error", warning


def load_cases() -> Tuple[Case, ...]:
    """Load every committed contract-error fixture pair.

    @return The cases in documented order, then any newer case by name.
    """
    if not CASES_DIR.is_dir():
        raise SystemExit(f"error: fixture root missing: {CASES_DIR}")
    #  A case sits one family down, so its metadata file is the entry point.
    found: Dict[str, Path] = {
        meta.parent.name: meta.parent
        for meta in CASES_DIR.rglob("case.toml")
    }
    ordered: List[str] = [name for name in CASE_ORDER if name in found]
    ordered += sorted(name for name in found if name not in CASE_ORDER)
    cases: List[Case] = []
    for name in ordered:
        base: Path = found[name]
        meta: Path = base / "case.toml"
        broken: Path = base / "broken"
        fixed: Path = base / "fixed"
        if not meta.is_file() or not broken.is_dir() or not fixed.is_dir():
            raise SystemExit(
                f"error: {base} needs case.toml, broken/, and fixed/")
        kind, compile_error, shape, warning = _case_metadata(meta)
        cases.append(
            Case(name, kind, compile_error, broken, fixed, shape, warning))
    return tuple(cases)


CASES: Tuple[Case, ...] = load_cases()


def stage_project(root: Path, case: Case, fixed: bool) -> Path:
    """Copy one fixture variant into the run's scratch root.

    @param root  Parent directory of the staged projects.
    @param case  Case whose fixture pair to copy.
    @param fixed  True for the fixed counterpart, False for the broken one.
    @return The staged project directory.
    """
    source: Path = case.fixed if fixed else case.broken
    crate: str = f"prove_diag_{case.name}_{'fixed' if fixed else 'broken'}"
    project: Path = root / crate
    if project.exists():
        shutil.rmtree(project)
    shutil.copytree(source, project)
    return project


def run_prove(project: Path, verbose: bool = False,
              extra: Optional[List[str]] = None,
              env_extra: Optional[dict] = None,
              cwd: Optional[Path] = None) -> subprocess.CompletedProcess:
    """Run `prove` over one fixture project and capture everything.

    @param project  Project directory to prove.
    @param verbose  True for the raw prover stream, False for the concise mode.
    @param extra  Additional CLI arguments appended after the base ones.
    @param env_extra  Extra environment variables (for example a simulated
    GitHub Actions run).
    @param cwd  Working directory to run from (the project when omitted).
    @return The completed process, with stdout and stderr combined.
    """
    argv: List[str] = [
        BIN, "prove", f"--target={project}", "--no-svg", "--no-sbom",
        "-j", "1",
    ]
    if verbose:
        argv.append("--verbose")
    argv.extend(extra or [])
    #  The checks assert on plain text, so opt out of ANSI colour. The
    #  binary honours NO_COLOR exactly as it does for a redirected log.
    return subprocess.run(
        argv, cwd=str(cwd if cwd is not None else project),
        capture_output=True, text=True,
        timeout=900, errors="replace",
        env=base_env(env_extra, no_color=True))


def diagnostics_block(text: str) -> str:
    """Return the rendered diagnostics block, or "" when there is none.

    @param text  Combined output of a `prove` run.
    @return The `proof:` line and the indented lines of every finding, up to
    the run's trailing help line.
    """
    lines: List[str] = text.splitlines()
    start: Optional[int] = None
    for index, line in enumerate(lines):
        if line.startswith("  proof:") and "unproved check(s)" in line:
            start = index
            break
    if start is None:
        return ""
    block: List[str] = [lines[start]]
    for line in lines[start + 1:]:
        #  Every finding line, solver line, source excerpt, and fix hint is
        #  indented four spaces.  The run's trailing help line is not a
        #  finding, and the next summary line ends the block.
        if not line.startswith("    ") or line.strip().startswith("help:"):
            break
        block.append(line)
    return "\n".join(block)


def finding_kinds(block: str) -> List[str]:
    """Return the check kind each finding line in a block names.

    @param block  The rendered diagnostics block, or "".
    @return Every kind after a `file:line:col: error: ` prefix.
    """
    kinds: List[str] = []
    for line in block.splitlines():
        for marker in (": error: ", ": warning: "):
            if marker in line:
                kinds.append(line.split(marker, 1)[1])
                break
    return kinds


def repeated_findings(block: str) -> List[str]:
    """Return the finding lines a diagnostics block prints more than once.

    @param block  The rendered diagnostics block, or "".
    @return Every repeated finding line, in the order it repeats.
    """
    seen: List[str] = []
    repeats: List[str] = []
    for line in block.splitlines():
        if not line.startswith("    ") or line.startswith("    ..."):
            continue
        #  Only a finding header repeats a finding. The solver, source, and
        #  fix lines below it may legitimately repeat for two findings.
        if ": error: " not in line:
            continue
        if line in seen:
            repeats.append(line)
        else:
            seen.append(line)
    return repeats


def repeated_diagnostics(text: str) -> List[str]:
    """Return diagnostic lines (a location plus a severity) printed twice.

    @param text  Combined output of a `prove` run.
    @return Every repeated diagnostic line, in the order it repeats.
    """
    seen: List[str] = []
    repeats: List[str] = []
    for line in text.splitlines():
        stripped: str = line.strip()
        if ": warning:" not in stripped and ": error:" not in stripped:
            continue
        if stripped in seen:
            repeats.append(stripped)
        else:
            seen.append(stripped)
    return repeats


def compile_error_excerpt(text: str) -> str:
    """Return the replay's compiler error with its location and source line.

    A contract typo stops gnatprove before the proof, so the replay carries a
    compiler message rather than a finding.  The excerpt is the message, the
    `-->` location, the source line, the caret ruler, and the sub-messages
    under it, up to the next non-error line.

    @param text  Combined output of a `prove` run.
    @return The error excerpt, or "" when the run has none.
    """
    lines: List[str] = text.splitlines()
    out: List[str] = []
    for index, line in enumerate(lines):
        if not line.startswith(" error:"):
            continue
        out.append(line)
        for extra in lines[index + 1:]:
            if (not extra.strip()
                    or extra.startswith("Summary")
                    or extra.startswith("gnatprove:")
                    or extra.startswith("  ERROR:")
                    or extra.startswith(" adacovex")):
                break
            if not extra.startswith(("-->", " ")):
                break
            out.append(extra)
        break
    return "\n".join(out)


def render_example(case: Case, text: str) -> str:
    """Render one case's worked example from its broken run.

    @param case  Case whose broken variant was proved.
    @param text  Combined output of that run.
    @return The Markdown section for the case, heading included.
    """
    label: str = case.kind if case.kind else case.shape
    if case.kind:
        body = diagnostics_block(text)
        lead = ("The broken variant proves, but it prints a proof warning."
                if case.warning else
                "The broken variant fails the check.")
    else:
        body = compile_error_excerpt(text)
        lead = "The broken variant stops before the proof, so it prints no block."
    lines: List[str] = [f"### `{case.name}` -- {label}", ""]
    lines.append(
        f"{lead} The fixed variant, `prove_diag_{case.name}_fixed`, proves"
        " every check.")
    lines.append("")
    lines.extend(["```", body, "```"])
    return "\n".join(lines) + "\n"


def examples_body(text: str) -> str:
    """Return the generated section between the examples markers.

    @param text  Full page content.
    @return The Markdown between the markers, or "" when they are absent.
    """
    begin: int = text.find(EXAMPLES_BEGIN)
    end: int = text.find(EXAMPLES_END)
    if begin < 0 or end < begin:
        return ""
    return text[begin + len(EXAMPLES_BEGIN):end]


def load_examples() -> Dict[str, str]:
    """Read every worked example on the page, keyed by case name.

    @return Case name to rendered section, in page order.
    """
    if not EXAMPLES_PAGE.is_file():
        return {}
    body: str = examples_body(EXAMPLES_PAGE.read_text(encoding="utf-8"))
    sections: Dict[str, str] = {}
    current: str = ""
    buffer: List[str] = []
    for line in body.splitlines():
        if line.startswith("### `"):
            if current:
                sections[current] = "\n".join(buffer).strip("\n")
            current = line[len("### `"):].split("`", 1)[0]
            buffer = [line]
        elif current:
            buffer.append(line)
    if current:
        sections[current] = "\n".join(buffer).strip("\n")
    return sections


def check_example(r: Results, case: Case, sections: Dict[str, str],
                  text: str) -> None:
    """Check one case's worked example against its broken run.

    @param r  Check recorder.
    @param case  Case whose broken variant was proved.
    @param sections  Worked examples read from the page.
    @param text  Combined output of the broken run.
    """
    if case.name not in sections:
        r.check(False,
                f"{case.name}: the worked example appears on"
                f" {EXAMPLES_PAGE.name}")
        return
    expected: str = render_example(case, text).strip("\n")
    r.check(sections[case.name] == expected,
            f"{case.name}: the worked example matches the fixture output")


def check_example_index(r: Results, sections: Dict[str, str]) -> None:
    """Check that the page and the fixtures name the same case set.

    @param r  Check recorder.
    @param sections  Worked examples read from the page.
    """
    fixtures: List[str] = [case.name for case in CASES]
    listed: List[str] = list(sections)
    r.check(listed == fixtures,
            "examples: the page lists every fixture once, in order")


def write_examples(sections: Dict[str, str]) -> None:
    """Rewrite the generated example section of the page.

    @param sections  Rendered case sections, keyed by case name.
    """
    text: str = EXAMPLES_PAGE.read_text(encoding="utf-8")
    begin: int = text.find(EXAMPLES_BEGIN)
    end: int = text.find(EXAMPLES_END)
    if begin < 0 or end < begin:
        raise SystemExit(f"error: {EXAMPLES_PAGE} is missing the examples"
                         " markers")
    body: List[str] = ["", "## The cases", ""]
    for name in (case.name for case in CASES):
        body.append(sections[name])
    replacement: str = "\n".join(body) + "\n"
    updated: str = (text[:begin + len(EXAMPLES_BEGIN)] + replacement
                    + text[end:])
    if updated != text:
        EXAMPLES_PAGE.write_text(updated, encoding="utf-8")


def render_counterexample(kind: str, case: Case, text: str) -> str:
    """Render one contract kind's counterexample block.

    @param kind  The contract kind heading the block sits under.
    @param case  The case whose broken run prints the block.
    @param text  Combined output of that run.
    @return The Markdown section for the kind, heading included.
    """
    lines: List[str] = [f"### {kind}", ""]
    lines.append(f"The `{case.name}` fixture fails this check.")
    lines.append("")
    lines.extend(["```", diagnostics_block(text), "```"])
    return "\n".join(lines) + "\n"


def counterexample_sections() -> Dict[str, str]:
    """Read every generated counterexample section, keyed by its heading.

    @return Contract kind to rendered section, in page order.
    """
    if not COUNTEREXAMPLE_PAGE.is_file():
        return {}
    text: str = COUNTEREXAMPLE_PAGE.read_text(encoding="utf-8")
    begin: int = text.find(CE_BEGIN)
    end: int = text.find(CE_END)
    if begin < 0 or end < begin:
        return {}
    body: str = text[begin + len(CE_BEGIN):end]
    sections: Dict[str, str] = {}
    current: str = ""
    buffer: List[str] = []
    for line in body.splitlines():
        if line.startswith("### "):
            if current:
                sections[current] = "\n".join(buffer).strip("\n")
            current = line[len("### "):].strip()
            buffer = [line]
        elif current:
            buffer.append(line)
    if current:
        sections[current] = "\n".join(buffer).strip("\n")
    return sections


def write_counterexamples(texts: Dict[str, str]) -> None:
    """Rewrite the generated counterexample section of the page.

    @param texts  Combined output of every broken run, keyed by case name.
    """
    text: str = COUNTEREXAMPLE_PAGE.read_text(encoding="utf-8")
    begin: int = text.find(CE_BEGIN)
    end: int = text.find(CE_END)
    if begin < 0 or end < begin:
        raise SystemExit(f"error: {COUNTEREXAMPLE_PAGE} is missing the"
                         " counterexample markers")
    by_name: Dict[str, Case] = {case.name: case for case in CASES}
    body: List[str] = [""]
    for kind, name in COUNTEREXAMPLE_KINDS:
        body.append(render_counterexample(kind, by_name[name], texts[name]))
    replacement: str = "\n".join(body) + "\n"
    updated: str = (text[:begin + len(CE_BEGIN)] + replacement
                    + text[end:])
    if updated != text:
        COUNTEREXAMPLE_PAGE.write_text(updated, encoding="utf-8")


def check_counterexample_examples(r: Results,
                                  texts: Dict[str, str]) -> None:
    """Check the counterexample page against the broken runs.

    @param r  Check recorder.
    @param texts  Combined output of every broken run, keyed by case name.
    """
    by_name: Dict[str, Case] = {case.name: case for case in CASES}
    sections: Dict[str, str] = counterexample_sections()
    r.check(list(sections) == [kind for kind, _ in COUNTEREXAMPLE_KINDS],
            "counterexamples: the page lists every contract kind once,"
            " in order")
    for kind, name in COUNTEREXAMPLE_KINDS:
        if kind not in sections:
            r.check(False,
                    f"counterexamples: {kind}: the block appears on"
                    f" {COUNTEREXAMPLE_PAGE.name}")
            continue
        expected: str = render_counterexample(kind, by_name[name],
                                              texts[name]).strip("\n")
        r.check(sections[kind] == expected,
                f"counterexamples: {kind}: the block matches the fixture"
                " output")


def _dump(case: Case, variant: str, text: str) -> None:
    """Print one run's full output (--debug)."""
    print("")
    print(f"--- {case.name} ({variant}) ---")
    print(text.strip())
    print("--- end ---")


def check_modes(r: Results, root: Path, debug: bool) -> None:
    """Pin the 1.65.0 replay and the 1.66.0 concise/verbose split.

    @param r  Check recorder.
    @param root  Fixture root directory.
    @param debug  True to dump each full run output.
    """
    case: Case = CASES[0]
    broken: Path = stage_project(root, case, fixed=False)
    proc = run_prove(broken)
    text: str = proc.stdout + proc.stderr
    block: str = diagnostics_block(text)
    if debug:
        _dump(case, "concise", text)
    r.check("Phase 1 of 3" not in text and "Phase 3 of 3" not in text,
            "concise: the replay drops the phase-progress banners")
    #  The prove bar is terminal-only: a captured proof log keeps the replay
    #  and the diagnostics block, so gnatprove's phase count never becomes a
    #  bar line (the assessment's own phase lines still follow the proof).
    r.check("\r" not in text
            and re.search(r"^\[[#-]+\] \d+/\d+ prove$", text,
                          re.MULTILINE) is None,
            "concise: no prove bar line reaches the captured proof log")
    r.check("filtered:" not in text,
            "concise: the filtered footer stays silent when nothing was hidden")
    r.check("ERROR: gnatprove exited" not in text,
            "concise: an unproved check is a finding, not a prover failure")
    r.check(block != "",
            "concise: the broken project renders a diagnostics block")
    r.check("unproved check(s)" in block,
            "concise: the block states how many checks are unproved")
    r.check("(prover " in block,
            "concise: the block names the prover identity")
    r.check(repeated_diagnostics(text) == [],
            "concise: a diagnostic the prover repeats is printed once")
    r.check(": error: array index check" in block,
            "concise: a finding reads as file:line:col: error: kind")
    r.check("solver: CVC5" in block,
            "concise: the block names the solver set behind the check")
    r.check("counterexample: when " in block,
            "concise: the block states the counterexample")

    #  The same facts are machine-readable as one JSON object.
    proc = run_prove(broken, extra=["--diagnostics=json"])
    json_text: str = proc.stdout + proc.stderr
    if debug:
        _dump(case, "json", json_text)
    r.check('"prover":"' in json_text,
            "json: the object names the prover")
    r.check('"kind":"array index check"' in json_text,
            "json: the object carries the check kind")
    r.check('"line": 7' in json_text,
            "json: the object carries the parsed line")
    r.check('"counterexample":"when ' in json_text,
            "json: the object carries the counterexample")
    #  Every structured shape carries the same schema (R12.5): the shared
    #  fields are present in the JSON object, in each JSON Lines record, and
    #  as the Markdown table's columns.
    schema: tuple = ("location", "file", "line", "column", "kind",
                     "category", "message", "solver", "counterexample",
                     "call_sites", "source", "fix")
    missing = [key for key in schema if f'"{key}":' not in json_text]
    r.check(not missing,
            "json: every schema field is present"
            + (f" (missing: {', '.join(missing)})" if missing else ""))

    proc = run_prove(broken, extra=["--diagnostics=jsonl"])
    jsonl_text: str = proc.stdout + proc.stderr
    if debug:
        _dump(case, "jsonl", jsonl_text)
    records: list = [line for line in jsonl_text.splitlines()
                     if line.startswith('{"prover":')]
    r.check(len(records) == 1, "jsonl: one finding is one line")
    missing = [key for key in schema
               if records and f'"{key}":' not in records[0]]
    r.check(bool(records) and not missing and records[0].endswith("}"),
            "jsonl: the line is one closed object with every schema field"
            + (f" (missing: {', '.join(missing)})" if missing else ""))

    proc = run_prove(broken, extra=["--diagnostics=md"])
    md_text: str = proc.stdout + proc.stderr
    if debug:
        _dump(case, "md", md_text)
    r.check("### Proof findings" in md_text,
            "md: the block is a Markdown section")
    r.check("| File | Line | Column | Check | Category | Message |"
            " Counterexample | Fix |" in md_text,
            "md: the table names every schema field")
    rows: list = [line for line in md_text.splitlines()
                  if line.startswith("| `prove_diag_index_broken.adb`")]
    r.check(len(rows) == 1
            and "| proof |" in rows[0]
            and "array index check" in rows[0],
            "md: the row carries the kind and category")

    #  Inside GitHub Actions the same finding is also an inline annotation.
    proc = run_prove(broken, env_extra={"GITHUB_ACTIONS": "true"})
    annotation_text: str = proc.stdout + proc.stderr
    if debug:
        _dump(case, "annotation", annotation_text)
    r.check("::error file=" in annotation_text
            and "line=7" in annotation_text
            and "title=SPARK proof failed::" in annotation_text,
            "ci: an unproved finding prints a GitHub Actions annotation")
    r.check(annotation_text.count("::error file=") == 1,
            "ci: one annotation per distinct finding")

    proc = run_prove(broken, verbose=True)
    text = proc.stdout + proc.stderr
    if debug:
        _dump(case, "verbose", text)
    r.check(diagnostics_block(text) == "",
            "verbose: the raw stream renders no diagnostics block")
    r.check("index check might fail" in text,
            "verbose: the raw prover finding is kept")
    r.check("filtered:" not in text,
            "verbose: the prover stream is never filtered")

    #  The page names the same cases as the fixture root, so a new case fails
    #  the gate before its own run can be waited for.
    check_example_index(r, load_examples())


def check_case(r: Results, root: Path, case: Case, debug: bool,
               sections: Dict[str, str]) -> str:
    """Check one case's broken and fixed variants.

    A finding case must render a block that names the check kind and a source
    file. A compile-error case must stay an error: the replay keeps it with a
    location, the run exits non-zero, and no block appears. The fixed
    counterpart of every case proves and renders no block.

    @param r  Check recorder.
    @param root  Fixture root directory.
    @param case  Case to check.
    @param debug  True to dump each full run output.
    @param sections  Worked examples read from the page.
    @return The combined output of the broken run.
    """
    broken: Path = stage_project(root, case, fixed=False)
    proc = run_prove(broken)
    text: str = proc.stdout + proc.stderr
    broken_text: str = text
    block: str = diagnostics_block(text)
    if debug:
        _dump(case, "broken", text)
    check_example(r, case, sections, text)
    if case.kind:
        severity: str = "warning" if case.warning else "error"
        r.check(block != "",
                f"{case.name}: the broken variant renders a diagnostics block")
        r.check(any(case.kind in kind for kind in finding_kinds(block)),
                f"{case.name}: the block names the {case.kind} kind")
        r.check("(prover " in block,
                f"{case.name}: the block names the prover identity")
        r.check(
            re.search(rf"prove_diag_{case.name}_broken\.[a-z]+:\d+:\d+:"
                      f" {severity}: ", block) is not None,
            f"{case.name}: the block states a file:line:col location")
        r.check(any(line.strip().startswith("fix:")
                    for line in block.splitlines()),
                f"{case.name}: the block carries a fix hint")
        r.check(f": {severity}: " in block,
                f"{case.name}: the block uses the {severity} severity prefix")
        if case.warning:
            r.check("unproved check(s)" in block and "warning(s)" in block,
                    f"{case.name}: the block counts the warning apart from"
                    " unproved checks")
            r.check(proc.returncode == 0,
                    f"{case.name}: a proof warning leaves the run green")
            r.check("all checks proved" in text,
                    f"{case.name}: the broken variant still proves")
        r.check(repeated_findings(block) == [],
                f"{case.name}: the block names each finding once")
        r.check(repeated_diagnostics(text) == [],
                f"{case.name}: the replay prints each diagnostic once")
        if block:
            print("")
            print(f"--- {case.name} ---")
            print(block)
    else:
        r.check(block == "",
                f"{case.name}: a run that stops early renders no block")
        r.check(f"prove_diag_{case.name}_broken." in text,
                f"{case.name}: the replay keeps the error location")
        r.check("error:" in text.lower(),
                f"{case.name}: the replay keeps the compiler error")
        r.check(proc.returncode != 0,
                f"{case.name}: the run exits non-zero")
        r.check("ERROR: gnatprove exited" in text,
                f"{case.name}: the failure line states the prover exit code")

    fixed: Path = stage_project(root, case, fixed=True)
    proc = run_prove(fixed)
    text = proc.stdout + proc.stderr
    if debug:
        _dump(case, "fixed", text)
    r.check(diagnostics_block(text) == "",
            f"{case.name}: the fixed variant renders no diagnostics block")
    r.check("all checks proved" in text,
            f"{case.name}: the fixed variant proves")
    r.check(proc.returncode == 0,
            f"{case.name}: the fixed variant exits 0")
    r.check("coverage:" in text and "statements" in text
            and "subprograms" in text and "VCs" in text,
            f"{case.name}: the run prints the proof-coverage summary")

    quiet = run_prove(fixed, extra=["--no-coverage"])
    quiet_text: str = quiet.stdout + quiet.stderr
    r.check("coverage:" not in quiet_text,
            f"{case.name}: --no-coverage hides the coverage summary")
    r.check(quiet.returncode == 0 and diagnostics_block(quiet_text) == "",
            f"{case.name}: --no-coverage leaves the proof unchanged")

    if case is CASES[0]:
        #  The proof key resolves the target and the root .gpr, so the same
        #  project proved from another working directory is a warm hit.
        elsewhere = run_prove(fixed, cwd=root)
        warm_text: str = elsewhere.stdout + elsewhere.stderr
        r.check("0 miss(es)" in warm_text,
                f"{case.name}: a run from another cwd is a warm cache hit")

    if case.kind in FIXABLE_KINDS:
        check_fix(r, root, case, debug)

    return broken_text


def check_fix(r: Results, root: Path, case: Case, debug: bool) -> None:
    """Check the --fix pass on one proof warning.

    A bare `--fix` reports the file and exits 1 without editing it. An
    opt-in `--fix=PATH` removes the statement, proves again, and reports the
    warning gone; the edit keeps no backup, and a later run is clean.

    @param r  Check recorder.
    @param root  Fixture root directory.
    @param case  Warning case to fix.
    @param debug  True to dump each full run output.
    """
    project: Path = stage_project(root, case, fixed=False)
    source: Path = project / "src" / f"prove_diag_{case.name}_broken.adb"
    before: str = source.read_text(encoding="utf-8")

    proc = run_prove(project, extra=["--fix"])
    text: str = proc.stdout + proc.stderr
    if debug:
        _dump(case, "fix-report", text)
    r.check(proc.returncode == 1,
            f"{case.name}: a bare --fix reports and exits 1")
    r.check("fixable warning(s)" in text,
            f"{case.name}: --fix names the fixable warnings")
    r.check(f"{source.name}:" in text,
            f"{case.name}: --fix names the file that holds one")
    r.check(source.read_text(encoding="utf-8") == before,
            f"{case.name}: a bare --fix edits nothing")

    proc = run_prove(project, extra=[f"--fix=src/{source.name}"])
    text = proc.stdout + proc.stderr
    if debug:
        _dump(case, "fix-apply", text)
    r.check(proc.returncode == 0,
            f"{case.name}: an opted-in --fix exits 0 once the warning is"
            " gone")
    r.check("the warning is gone" in text,
            f"{case.name}: the fix pass reports the warning gone")
    r.check(source.read_text(encoding="utf-8") != before,
            f"{case.name}: the opted-in --fix edits the source")
    r.check(not Path(str(source) + ".adacovex-fixbak").exists(),
            f"{case.name}: a fixed file keeps no backup")

    proc = run_prove(project)
    text = proc.stdout + proc.stderr
    if debug:
        _dump(case, "fix-second-run", text)
    r.check(proc.returncode == 0 and "fixable warning" not in text,
            f"{case.name}: a run after the fix reports no fixable warning")


def write_examples_from_runs(root: Path, debug: bool) -> int:
    """Prove every broken variant and rewrite the page's worked examples.

    @param root  Scratch directory for the staged fixture projects.
    @param debug  True to dump each full run output.
    @return 0 when the page was written, 1 when a run rendered nothing.
    """
    print("=== adacovex prove diagnostics: worked examples ===")
    sections: Dict[str, str] = {}
    texts: Dict[str, str] = {}
    for case in CASES:
        project: Path = stage_project(root, case, fixed=False)
        proc = run_prove(project)
        text: str = proc.stdout + proc.stderr
        if debug:
            _dump(case, "broken", text)
        section: str = render_example(case, text)
        if "```\n\n```" in section:
            print(f"error: {case.name}: the run rendered no output to show",
                  file=sys.stderr)
            return 1
        sections[case.name] = section
        texts[case.name] = text
        print(f"  {case.name}: rendered")
    write_examples(sections)
    write_counterexamples(texts)
    print(f"worked examples written to {EXAMPLES_PAGE}")
    print(f"counterexamples written to {COUNTEREXAMPLE_PAGE}")
    return 0


def main(argv: Optional[List[str]] = None) -> int:
    """Run the checks and return the exit code."""
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--keep", action="store_true",
        help="write the fixture projects to obj/prove-diagnostics/")
    parser.add_argument(
        "--case", default="",
        help="run only the named case (see the CASES table)")
    parser.add_argument(
        "--debug", action="store_true",
        help="print every full `prove` output")
    parser.add_argument(
        "--skip-modes", action="store_true",
        help="skip the output-mode checks (used when cases run in parallel)")
    parser.add_argument(
        "--modes-only", action="store_true",
        help="run only the output-mode checks")
    parser.add_argument(
        "--write-examples", action="store_true",
        help="rewrite the worked examples in docs/reference/prove-diagnostics.md")
    args = parser.parse_args(argv)
    if not Path(BIN).is_file():
        print(f"error: {BIN} not found; run `just build` first",
              file=sys.stderr)
        return 1

    selected: Tuple[Case, ...] = CASES
    if args.case:
        selected = tuple(c for c in CASES if c.name == args.case)
        if not selected:
            names = ", ".join(c.name for c in CASES)
            print(f"error: unknown case '{args.case}' (cases: {names})",
                  file=sys.stderr)
            return 2

    if args.write_examples:
        if args.case or args.modes_only:
            print("error: --write-examples renders every case and takes no"
                  " --case or --modes-only", file=sys.stderr)
            return 2
        with tempfile.TemporaryDirectory(
                prefix="adacovex-prove-examples-") as scratch:
            return write_examples_from_runs(Path(scratch), args.debug)

    r = Results()
    print("=== adacovex prove diagnostics end-to-end checks ===")
    keep_dir: Path = ROOT / "obj" / "prove-diagnostics"
    cleanup: Optional[tempfile.TemporaryDirectory] = None
    if args.keep:
        shutil.rmtree(keep_dir, ignore_errors=True)
        keep_dir.mkdir(parents=True, exist_ok=True)
        root: Path = keep_dir
    else:
        cleanup = tempfile.TemporaryDirectory(prefix="adacovex-prove-diag-")
        root = Path(cleanup.name)

    try:
        if not args.skip_modes:
            check_modes(r, root, args.debug)
        if not args.modes_only:
            sections: Dict[str, str] = load_examples()
            texts: Dict[str, str] = {}
            for case in selected:
                print("")
                texts[case.name] = check_case(r, root, case, args.debug,
                                              sections)
            if selected == CASES:
                check_counterexample_examples(r, texts)
    finally:
        if cleanup is not None:
            cleanup.cleanup()
    if args.keep:
        print(f"fixture projects kept at {keep_dir}")
    return r.report("PROVE DIAGNOSTICS")


if __name__ == "__main__":
    sys.exit(main())
