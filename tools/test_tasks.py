"""Task-runner, check-phase, and metric-sync tests."""

from testsupport import *  # noqa: F401,F403


class TestCoverageGate(unittest.TestCase):
    def setUp(self) -> None:
        self._orig_root = coverage_gate.ROOT
        self._tmp = tempfile.TemporaryDirectory()
        self._root = Path(self._tmp.name)

    def tearDown(self) -> None:
        coverage_gate.ROOT = self._orig_root
        self._tmp.cleanup()

    def test_tags_sorted_and_filtered(self) -> None:
        repo = make_git_repo(self._root / "repo", ["v1.0.0", "v1.5.0", "v2", "misc"])
        coverage_gate.ROOT = repo
        self.assertEqual(coverage_gate.release_tags(), ["v1.5.0", "v1.0.0"])

    def test_latest_two(self) -> None:
        self.assertEqual(coverage_gate.latest_two(["v1.5.0", "v1.0.0"]),
                         ("v1.5.0", "v1.0.0"))

    def test_requires_two_tags(self) -> None:
        repo = make_git_repo(self._root / "repo", ["v1.0.0"])
        coverage_gate.ROOT = repo
        self.assertIsNone(coverage_gate.latest_two(coverage_gate.release_tags()))

class BenchCloneTests(unittest.TestCase):
    """Pure-logic tests for the cold-clone benchmark shape (tools/bench.py)."""

    def test_make_clone_strips_build_and_vcs_state(self) -> None:
        # The clone carries sources and manifests but none of the state the
        # cold-clone scenario must not start with: obj/ (gnatprove session),
        # bin/ (build output), .git, and .adacovex (result-cache state).
        import bench
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "proj"
            (src / "src").mkdir(parents=True)
            (src / "obj" / "gnatprove").mkdir(parents=True)
            (src / "bin").mkdir()
            (src / ".git").mkdir()
            (src / ".adacovex" / "cache").mkdir(parents=True)
            (src / "src" / "main.adb").write_text("procedure M is\n"
                                                   "begin null; end M;\n",
                                                   encoding="utf-8")
            (src / "alire.toml").write_text('name = "p"\n', encoding="utf-8")
            (src / "obj" / "gnatprove" / "gnatprove.out").write_text(
                "summary\n", encoding="utf-8")
            clone = bench.make_clone(src)
            try:
                self.assertTrue((clone / "src" / "main.adb").is_file())
                self.assertTrue((clone / "alire.toml").is_file())
                self.assertFalse((clone / "obj").exists())
                self.assertFalse((clone / "bin").exists())
                self.assertFalse((clone / ".git").exists())
                self.assertFalse((clone / ".adacovex").exists())
            finally:
                shutil.rmtree(clone.parent, ignore_errors=True)

    def test_load_avg_reads_proc_loadavg(self) -> None:
        # Every scenario banner carries the load it was measured under, so a
        # reader can tell a real difference from a sequence artefact: the
        # scenarios run in order and each loads the box.
        import bench
        reading = bench.load_avg()
        if Path("/proc/loadavg").is_file():
            expected = Path("/proc/loadavg").read_text().split()[0]
            self.assertEqual(reading, expected)
            # The first field is the 1-minute average: a bare decimal number.
            float(reading)
        else:
            # A machine without /proc/loadavg reports "unknown" rather than
            # failing the whole bench.
            self.assertEqual(reading, "unknown")

    def test_announce_reports_label_and_load(self) -> None:
        import bench
        with contextlib.redirect_stdout(io.StringIO()) as out:
            bench.announce("Prove cold clone")
        line = out.getvalue()
        self.assertIn("Prove cold clone", line)
        self.assertIn("load", line)

    def test_make_clone_copies_the_tree_not_a_link(self) -> None:
        import bench
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "proj"
            src.mkdir()
            (src / "a.txt").write_text("x", encoding="utf-8")
            clone = bench.make_clone(src)
            try:
                self.assertTrue(clone.is_dir())
                self.assertNotEqual(clone, src)
                self.assertEqual(clone.name, "proj")
                # Mutating the clone never touches the source tree.
                (clone / "a.txt").write_text("y", encoding="utf-8")
                self.assertEqual((src / "a.txt").read_text(encoding="utf-8"),
                                 "x")
            finally:
                shutil.rmtree(clone.parent, ignore_errors=True)

class CheckGateOrderTests(unittest.TestCase):
    """The `check` gate order: `fmt` must come before anything that reads the
    Ada sources.

    The order now lives in `tools/tasks.py` (`CHECK_GATES`), so this reads it
    from there rather than parsing a Makefile recipe -- the Makefile is a thin
    shim that delegates to the same Python tasks.  gnatdoc renders
    `docs/api-docs/` from the sources and gnatprove analyses them, so both
    read formatting that `fmt` owns; anything downstream of `fmt` therefore
    has to run after it.
    """

    def _check_gate_order(self) -> List[str]:
        return tasks.check_gate_labels()

    def test_fmt_is_a_gate(self) -> None:
        gates = self._check_gate_order()
        self.assertTrue(any(g == "fmt" for g in gates),
                        f"check no longer runs fmt: {gates}")

    def test_fmt_runs_before_the_gates_that_read_sources(self) -> None:
        gates = self._check_gate_order()
        fmt = gates.index("fmt")
        # `doc` renders the API docs from the Ada sources and `prove` analyses
        # them, so both must see the formatted tree.  `build` compiles it.
        for label in ("build", "native tests", "SPARK proof + badges",
                      "API docs"):
            self.assertIn(label, gates, f"gate missing: {label}")
            self.assertLess(fmt, gates.index(label),
                            f"fmt must run before '{label}': {gates}")

    def test_fmt_runs_first(self) -> None:
        # Nothing may precede fmt: a gate that ran earlier would have judged
        # the tree before the formatter visited it.
        gates = self._check_gate_order()
        self.assertEqual(gates[0], "fmt", f"expected fmt first: {gates}")

    def test_fmt_excludes_every_generated_spec(self) -> None:
        # gnatformat and the generators disagree on layout, so formatting a
        # generated spec makes it fail the generator's byte comparison and get
        # rewritten, and the next fmt mangles it again.  That ping-pong is
        # what stopped `check` reaching a fixed point.
        root = Path(__file__).resolve().parent.parent
        names = set(tasks.GENERATED_SPECS)
        # Every spec a generator writes must be named, and each must exist.
        for spec in sorted(root.glob("src/adacovex*_template.ads")) + \
                sorted(root.glob("src/adacovex_version_info.ads")):
            self.assertIn(spec.name, names,
                          f"generated spec not excluded from fmt: {spec.name}")

    def test_fmt_excludes_fixture_projects(self) -> None:
        # A fixture is a standalone project with its own GPR, so the root
        # project cannot see it; formatting one printed the "not visible to
        # the provided project" warning and touched a file the build never
        # compiles.
        sources = set(tasks.fmt_sources())
        self.assertTrue(sources, "fmt would format nothing")
        for source in sources:
            self.assertFalse(source.startswith(tuple(tasks.FIXTURE_ROOTS)),
                             f"fixture source handed to gnatformat: {source}")
        self.assertIn("src/tests/adacovex-test_support.ads", sources)
        self.assertNotIn("src/tests/fixtures/ecosystems/ada/src/mini.ads",
                         sources)

class CheckParallelPhaseTests(unittest.TestCase):
    """Every gate runs exactly once, and the writers stay in serial phases."""

    def test_phases_partition_the_gate_list(self) -> None:
        gates = tasks.check_gate_labels()
        phases = (tasks.CHECK_SERIAL_HEAD + tasks.CHECK_SERIAL_MID
                  + [g for g in gates if g not in tasks.CHECK_SERIAL_HEAD
                     and g not in tasks.CHECK_SERIAL_MID
                     and g not in tasks.CHECK_SERIAL_TAIL]
                  + tasks.CHECK_SERIAL_TAIL)
        self.assertEqual(sorted(phases), sorted(gates))
        self.assertEqual(len(phases), len(set(phases)),
                         "a gate is scheduled in more than one phase")

    def test_fmt_and_build_lead_and_syncs_trail(self) -> None:
        self.assertEqual(tasks.CHECK_SERIAL_HEAD[:2], ["fmt", "build"])
        self.assertEqual(tasks.CHECK_SERIAL_TAIL[-4:],
                         ["test counts in sync", "proof metrics in sync",
                          "description sync", "requirements sync"])

    def test_every_named_parallel_process_is_a_gate(self) -> None:
        gates = set(tasks.check_gate_labels())
        for label in tasks.CHECK_PARALLEL_PROCESS:
            self.assertIn(label, gates)
            self.assertNotIn(label, tasks.CHECK_SERIAL_HEAD)
            self.assertNotIn(label, tasks.CHECK_SERIAL_MID)

class LiveFilePruneTests(unittest.TestCase):
    """The metric-sync scan prunes build and vendored trees while walking."""

    def test_generated_and_vendored_trees_are_not_yielded(self) -> None:
        yielded = {p.relative_to(live_files.ROOT).as_posix()
                   for p in live_files.iter_live_files()}
        self.assertIn("AGENTS.md", yielded)
        for prefix in ("obj/", "bin/", ".git/", "node_modules/",
                       "docs/_build/", "docs/api-docs/", "tools/"):
            self.assertFalse(any(p.startswith(prefix) for p in yielded),
                             f"live scan yielded a {prefix} file")

    def test_past_changelogs_are_historical_but_the_dev_one_is_live(self) -> None:
        yielded = {p.name for p in live_files.iter_live_files()
                   if p.parent.name == "changelogs"}
        self.assertIn(live_files.current_changelog().name, yielded)

class CliShardTests(unittest.TestCase):
    """Every CLI check group runs in at least one shard, and none twice."""

    def test_shards_partition_the_check_groups(self) -> None:
        e2e = (Path(__file__).resolve().parent.parent
               / "src" / "tests" / "e2e" / "cli")
        sys.path.insert(0, str(e2e))
        try:
            cli_flags = importlib.import_module("cli_flags")
        finally:
            sys.path.remove(str(e2e))
        names = [name for name, _ in cli_flags.CHECKS]
        self.assertEqual(len(names), len(set(names)))
        for shard in range(4):
            selected = names[shard::4]
            self.assertTrue(selected,
                            f"shard {shard}/4 selects no check group")
        self.assertEqual(sorted(names), sorted(set(names)))

class CheckReuseTests(unittest.TestCase):
    """One build, one docs bundle, and one proof run per `check`.

    A later gate must reuse the product an earlier gate made: no gate
    recompiles the tree, re-bundles the offline manual, or re-runs
    gnatprove.  The memos in `tools/tasks.py` carry that rule, so this
    counts the generator invocations instead of timing them.
    """

    def setUp(self) -> None:
        self._saved = (task_common._BUILD_DONE, task_common._BOOK_DONE,
                       task_common._PROVE_DONE)
        task_common._BUILD_DONE = False
        task_common._BOOK_DONE = False
        task_common._PROVE_DONE = False
        self.calls: List[Tuple[str, ...]] = []

    def tearDown(self) -> None:
        (task_common._BUILD_DONE, task_common._BOOK_DONE,
         task_common._PROVE_DONE) = self._saved

    def _fake_py(self, *args: str) -> int:
        self.calls.append(tuple(args))
        return 0

    def test_later_gates_reuse_the_build_docs_and_proof(self) -> None:
        with mock.patch.object(task_build_module, "py", self._fake_py), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(tasks.task_build(), 0)
            self.assertEqual(tasks.task_book(), 0)
            self.assertEqual(tasks.task_prove(), 0)
            self.assertEqual(tasks.task_prove(), 0)
            self.assertEqual(tasks.task_build(), 0)
        self.assertEqual(self.calls.count(("tools/build.py",)), 1,
                         f"build ran more than once: {self.calls}")
        self.assertEqual(
            [c for c in self.calls if c[0] == "tools/gen-docs.py"], [],
            "the build already bundled the manual; task_book re-bundled it")
        self.assertEqual(self.calls.count(("tools/run.py", "prove")), 1,
                         f"proof ran more than once: {self.calls}")

    def test_book_runs_the_bundle_once_without_a_build(self) -> None:
        with mock.patch.object(task_build_module, "py", self._fake_py), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(tasks.task_book(), 0)
            self.assertEqual(tasks.task_book(), 0)
        self.assertEqual(
            self.calls.count(("tools/gen-docs.py",)), 1,
            f"the manual was bundled more than once: {self.calls}")

    def test_a_failed_build_rebuilds_on_the_next_gate(self) -> None:
        def failing_py(*args: str) -> int:
            self.calls.append(tuple(args))
            return 1
        with mock.patch.object(task_build_module, "py", failing_py), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(tasks.task_build(), 1)
            self.assertEqual(tasks.task_build(), 1)
        self.assertEqual(self.calls.count(("tools/build.py",)), 2,
                         "a failed build must not be memoised as a product")

class DiagnosticCoverageTests(unittest.TestCase):
    """The diagnostics matrix, Fix_Hint branches, and fixtures agree."""

    def test_matrix_parses_and_has_supported_rows(self) -> None:
        rows = diagnostic_coverage.matrix_rows()
        self.assertTrue(rows, "the diagnostics matrix is empty")
        cases = {row["case"] for row in rows}
        self.assertIn("index", cases)
        self.assertTrue(any(row["status"].startswith("Supported")
                            for row in rows))

    def test_fix_hint_keywords_are_documented(self) -> None:
        rows = diagnostic_coverage.matrix_rows()
        documented = {
            keyword.strip("`")
            for row in rows
            for keyword in row["keywords"].replace(",", " ").split()
        }
        for keyword in diagnostic_coverage.fix_hint_keywords():
            self.assertIn(keyword, documented,
                          f"Fix_Hint keyword not documented: {keyword}")

    def test_fixtures_have_rows(self) -> None:
        cases = {row["case"] for row in diagnostic_coverage.matrix_rows()}
        for name in diagnostic_coverage.fixture_names():
            self.assertIn(name, cases, f"fixture has no matrix row: {name}")

    def test_a_proven_pair_reads_supported(self) -> None:
        for row in diagnostic_coverage.matrix_rows():
            if row["fixture"] == "-":
                continue
            self.assertTrue(
                row["status"].startswith("Supported"),
                f"row {row['case']!r} names a fixture but reads"
                f" {row['status']!r}")

    def test_every_case_has_a_worked_example(self) -> None:
        cases = {row["case"] for row in diagnostic_coverage.matrix_rows()}
        self.assertEqual(cases, diagnostic_coverage.example_cases(),
                         "the matrix and the worked-example page list"
                         " different cases")

    def test_every_counterexample_kind_has_a_block(self) -> None:
        kinds = diagnostic_coverage.counterexample_kinds()
        self.assertTrue(kinds, "no matrix kind can print a counterexample")
        sections = diagnostic_coverage.counterexample_sections()
        self.assertEqual(list(sections), kinds,
                         "the counterexample page and the matrix list"
                         " different kinds")
        for kind, block in sections.items():
            self.assertIn("counterexample:", block,
                          f"counterexample block {kind!r} prints no input")

class ConfigParityTests(unittest.TestCase):
    """The configuration keys, the CLI flags, and the docs agree."""

    def test_keys_flags_and_docs_parse(self) -> None:
        keys = config_parity.parser_keys()
        docs = config_parity.docs_keys()
        flags = config_parity.cli_flags()
        self.assertEqual(set(keys), set(docs),
                         "the docs key table and the parsers disagree")
        self.assertIn(("prove", "coverage"), keys)
        self.assertIn(("prove", "gnatprove-version"), keys)
        self.assertIn(("init", "scaffold"), keys)
        self.assertIn("target", flags)
        self.assertIn("coverage", flags)

    def test_every_flag_is_mapped_or_explained(self) -> None:
        flags = config_parity.cli_flags()
        for flag in flags:
            listed = (flag in config_parity.FLAG_TO_KEY
                      or flag in config_parity.FLAG_ONLY
                      or flag in config_parity.ALIAS_OF)
            self.assertTrue(listed, f"flag `--{flag}` is unclassified")
        for alias, target in config_parity.ALIAS_OF.items():
            self.assertIn(alias, flags)
            self.assertIn(target, flags)
            self.assertNotIn(target, config_parity.ALIAS_OF)

    def test_docs_rows_name_the_mirror_flag(self) -> None:
        docs = config_parity.docs_keys()
        for flag, key in config_parity.FLAG_TO_KEY.items():
            self.assertIn(flag, docs[key]["flags"],
                          f"{key} omits `--{flag}`")
        for key in config_parity.KEY_ONLY:
            self.assertEqual(docs[key]["flags"], set(),
                             f"{key} is key-only but names a flag")

    def test_samples_name_every_project_key(self) -> None:
        project = {key for key, row in config_parity.docs_keys().items()
                   if row["scope"] == "both"}
        self.assertEqual(config_parity.sample_keys(), project)
        self.assertEqual(config_parity.init_keys(), project)

    def test_check_passes_on_the_tree(self) -> None:
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(config_parity.check(), 0)

    def test_check_rejects_an_unmapped_flag(self) -> None:
        flags = config_parity.cli_flags() | {"brand-new"}
        with mock.patch.object(config_parity, "cli_flags",
                               lambda root=config_parity.ROOT: flags), \
                contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(config_parity.check(), 1)
        self.assertIn("--brand-new", out.getvalue())

    def test_check_rejects_a_keyed_flag_without_a_ci_row(self) -> None:
        module = config_parity._action_module()
        docs = module.docs_inputs() - {"no-gitignore"}
        with mock.patch.object(module, "docs_inputs", lambda: docs), \
                mock.patch.object(config_parity, "_action_module",
                                  lambda: module), \
                contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(config_parity.check(), 1)
        self.assertIn("no-gitignore", out.getvalue())

    def test_check_rejects_a_keyed_flag_without_an_action_input(self) -> None:
        module = config_parity._action_module()
        inputs = module.action_inputs() - {"no-gitignore"}
        with mock.patch.object(module, "action_inputs", lambda: inputs), \
                mock.patch.object(config_parity, "_action_module",
                                  lambda: module), \
                contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(config_parity.check(), 1)
        self.assertIn("no CLI_ONLY reason", out.getvalue())

    def test_check_rejects_an_undocumented_key(self) -> None:
        keys = dict(config_parity.parser_keys())
        keys[("prove", "mystery")] = "Adacovex.Config"
        with mock.patch.object(config_parity, "parser_keys",
                               lambda root=config_parity.ROOT: keys), \
                contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(config_parity.check(), 1)
        self.assertIn("mystery", out.getvalue())


class TestLayoutTests(unittest.TestCase):
    """The layout and portability gates keep their documented shape."""

    def test_inline_project_heredoc_is_detected(self) -> None:
        line = "          cat > alire.toml <<'FIXTURE'"
        match = test_layout.INLINE_TARGET.search(line)
        self.assertIsNotNone(match)
        self.assertEqual(match.group("target"), "alire.toml")
        self.assertIsNone(test_layout.INLINE_TARGET.search("cp fixture.gpr ."))

    def test_inline_check_ignores_a_non_project_target(self) -> None:
        match = test_layout.INLINE_TARGET.search("cat > notes.txt <<'EOF'")
        self.assertIsNotNone(match)
        self.assertFalse(match.group("target").endswith(
            test_layout.INLINE_SUFFIXES))

    def test_ada_comment_text_is_not_scanned(self) -> None:
        path = Path("x.adb")
        self.assertEqual(test_portability._code_text(path, "  --  use /tmp"),
                         "  ")
        self.assertIn("/tmp", test_portability._code_text(
            path, '  X : String := "/tmp";'))

    def test_unused_gate_reports_a_declared_but_uncalled_subprogram(
            self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            unit = root / "src" / "core"
            unit.mkdir(parents=True)
            (root / "tools").mkdir()
            (unit / "demo.ads").write_text(
                "package Demo is\n"
                "   procedure Used;\n"
                "   procedure Orphan;\n"
                "end Demo;\n", encoding="utf-8")
            (unit / "demo.adb").write_text(
                "package body Demo is\n"
                "   procedure Used is\n"
                "   begin\n"
                "      null;\n"
                "   end Used;\n"
                "   procedure Orphan is\n"
                "   begin\n"
                "      null;\n"
                "   end Orphan;\n"
                "end Demo;\n", encoding="utf-8")
            (unit / "caller.adb").write_text(
                "package body Caller is\n"
                "   procedure Go is\n"
                "   begin\n"
                "      Demo.Used;\n"
                "   end Go;\n"
                "end Caller;\n", encoding="utf-8")
            names = [name for _, name in unused_subs.unused(root)]
        self.assertEqual(names, ["Orphan"])

    def test_unused_gate_counts_a_comment_as_no_use(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            unit = root / "src" / "core"
            unit.mkdir(parents=True)
            (root / "tools").mkdir()
            (unit / "demo.ads").write_text(
                "package Demo is\n"
                "   procedure Orphan;\n"
                "end Demo;\n", encoding="utf-8")
            (unit / "demo.adb").write_text(
                "package body Demo is\n"
                "   --  Orphan is documented here.\n"
                "   procedure Orphan is\n"
                "   begin\n"
                "      null;\n"
                "   end Orphan;\n"
                "end Demo;\n", encoding="utf-8")
            names = [name for _, name in unused_subs.unused(root)]
        self.assertEqual(names, ["Orphan"])

    def test_allow_list_entries_carry_a_reason(self) -> None:
        self.assertTrue(test_portability.ALLOW)
        for path, rule, reason in test_portability.ALLOW:
            self.assertTrue(path and rule and reason.strip())

    def test_ecosystem_fixture_and_table_row_must_agree(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            fixtures = root / "ecosystems"
            (fixtures / "npm").mkdir(parents=True)
            (fixtures / "npm" / "README.md").write_text(
                "npm fixture", encoding="utf-8")
            (fixtures / "cargo").mkdir()
            (fixtures / "cargo" / "README.md").write_text(
                "cargo fixture", encoding="utf-8")
            doc = root / "sbom.md"
            doc.write_text("| `package.json` | `ecosystems/npm` |\n"
                           "| `gone.toml` | `ecosystems/gone` |\n",
                           encoding="utf-8")
            with mock.patch.object(test_layout, "ECOSYSTEMS_ROOT", fixtures), \
                    mock.patch.object(test_layout, "SBOM_DOC", doc):
                problems = test_layout._ecosystem_gaps()
        joined = "\n".join(problems)
        self.assertIn("ecosystems/gone", joined)
        self.assertIn("cargo is not named", joined)

    def test_ecosystem_check_accepts_a_matched_table(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            fixtures = root / "ecosystems"
            (fixtures / "npm").mkdir(parents=True)
            (fixtures / "npm" / "README.md").write_text(
                "npm fixture", encoding="utf-8")
            doc = root / "sbom.md"
            doc.write_text("| `package.json` | `ecosystems/npm` |\n",
                           encoding="utf-8")
            with mock.patch.object(test_layout, "ECOSYSTEMS_ROOT", fixtures), \
                    mock.patch.object(test_layout, "SBOM_DOC", doc):
                self.assertEqual(test_layout._ecosystem_gaps(), [])

class ProofStatusSyncTests(unittest.TestCase):
    """Metric sync rewrites status lines, not measured campaign notes."""

    METRICS: dict = {
        "total": 1058, "proved": 1058, "flow": 196, "justified": 0,
        "unproved": 0, "units": 77, "level": "Gold",
    }

    def _apply(self, line: str) -> str:
        for pattern, replacement in update_proof_status.replacements(self.METRICS):
            line = pattern.sub(replacement, line)
        return line

    def test_a_measured_campaign_note_keeps_its_unit_count(self) -> None:
        line = "196 flow and 858 provers across 76 analysed units and 0 unproved"
        self.assertEqual(self._apply(line), line)

    def test_a_ledger_sample_takes_the_current_counts(self) -> None:
        self.assertEqual(
            self._apply("GNATprove: Gold (1054 VCs), 75 analysed units"),
            "GNATprove: Gold (1058 VCs), 77 analysed units")

    def test_vc_phrases_still_track_the_current_proof(self) -> None:
        self.assertEqual(self._apply("Gold, 1054 VCs, 2 unproved"),
                         "Gold, 1058 VCs, 0 unproved")


class TaskkitLayoutTests(unittest.TestCase):
    """The task runner stays split into one module per responsibility."""

    MODULES: tuple = ("common", "build", "gates", "e2e", "release",
                      "checks")

    def test_every_taskkit_module_imports(self) -> None:
        for name in self.MODULES:
            module = importlib.import_module(f"taskkit.{name}")
            self.assertTrue(module.__doc__, f"taskkit.{name} has no docstring")

    def test_the_entry_point_owns_the_registry_and_gate_order(self) -> None:
        from taskkit import checks
        self.assertEqual(tasks.TASKS["check"], checks.task_check)
        self.assertIs(tasks.CHECK_GATES, checks.CHECK_GATES)
        self.assertEqual(len(tasks.CHECK_GATES), 37)

    def test_gates_task_is_registered_and_covers_check_gates(self) -> None:
        self.assertIn("gates", tasks.TASKS)
        gates = set(tasks.check_gate_labels())
        self.assertTrue(tasks.CHEAP_GATE_LABELS)
        for label in tasks.CHEAP_GATE_LABELS:
            self.assertIn(label, gates, f"gates names an unknown gate: {label}")
        self.assertEqual(len(tasks.CHEAP_GATE_LABELS),
                         len(set(tasks.CHEAP_GATE_LABELS)))

    def test_justfile_groups_the_main_targets_and_hides_the_gates(self) -> None:
        text = (Path(__file__).resolve().parent.parent /
                "justfile").read_text(encoding="utf-8")
        for group in ("core", "docs", "quality", "performance", "release"):
            self.assertIn(f"[group('{group}')]", text)
        for recipe in ("gates:", "check-lite:", "docs: doc book"):
            self.assertIn(recipe, text)
        self.assertIn("[private]\ndocs-check:", text)
        for visible in ("complexity-check:", "rewrite-check:"):
            self.assertNotIn("[private]\n" + visible, text)
            self.assertIn("[group('quality')]\n" + visible, text)

    def test_task_groups_cover_the_visible_tasks(self) -> None:
        listed = [name for _, names in tasks.TASK_GROUPS for name in names]
        self.assertEqual(len(listed), len(set(listed)))
        for name in listed:
            self.assertIn(name, tasks.TASKS, f"grouped task is unknown: {name}")
        for group in ("core", "docs", "quality", "performance", "release"):
            self.assertIn(group, [name for name, _ in tasks.TASK_GROUPS])
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(tasks.main(["--list"]), 0)
        text = out.getvalue()
        self.assertIn("[core]", text)
        self.assertIn("check-lite", text)
        self.assertIn("rewrite-check", text)
        self.assertNotIn("docs-check", text)

    def test_docs_watch_is_registered_and_visible(self) -> None:
        self.assertIn("docs-watch", tasks.TASKS)
        self.assertIn("docs-watch",
                      dict(tasks.TASK_GROUPS)["docs"])
        root = Path(__file__).resolve().parent.parent
        self.assertTrue((root / "tools" / "docs-watch.py").is_file())
        justfile = (root / "justfile").read_text(encoding="utf-8")
        self.assertIn("[group('docs')]\ndocs-watch:", justfile)
        makefile = (root / "Makefile").read_text(encoding="utf-8")
        self.assertIn("docs-watch:", makefile)

    def test_docs_serve_renders_the_manual_and_stops_cleanly(self) -> None:
        root = Path(__file__).resolve().parent.parent
        self.assertIn("docs-serve", tasks.TASKS)
        self.assertIn("docs-serve", dict(tasks.TASK_GROUPS)["docs"])
        script = (root / "tools" / "docs-serve.py").read_text(encoding="utf-8")
        gates = (root / "tools" / "taskkit" / "gates.py").read_text(
            encoding="utf-8")
        self.assertIn('py("tools/docs-serve.py")', gates)
        self.assertNotIn('"--directory", "docs"', gates)
        self.assertIn('"-m", "sphinx"', script)
        self.assertIn('"html"', script)
        self.assertIn("SIGINT", script)
        self.assertIn("SIGTERM", script)
        self.assertIn("isatty()", script)
        self.assertIn("server.shutdown", script)
        justfile = (root / "justfile").read_text(encoding="utf-8")
        self.assertIn("[group('docs')]\ndocs-serve: docs-venv", justfile)
        self.assertIn('PATH="{{venv-bin}}:$PATH" python3 tools/tasks.py '
                      'docs-serve', justfile)

    def test_check_lite_skips_build_and_proof_gates(self) -> None:
        self.assertIn("check-lite", tasks.TASKS)
        gates = set(tasks.check_gate_labels())
        for label in tasks.CHECK_LITE_SKIP_LABELS:
            self.assertIn(label, gates, f"check-lite skips an unknown gate: {label}")
        for label in ("build", "SPARK proof + badges"):
            self.assertIn(label, tasks.CHECK_LITE_SKIP_LABELS)
        makefile = (Path(__file__).resolve().parent.parent /
                    "Makefile").read_text(encoding="utf-8")
        for target in ("check-lite:", "gates:", "docs:", "docs-watch:",
                       "rewrite-check:", "unused-check:"):
            self.assertIn(target, makefile)
        self.assertIn("docs:\n\tdoc book", makefile)

    def test_each_cli_check_group_has_a_module(self) -> None:
        cli = Path(__file__).resolve().parent.parent / "src" / "tests" / "e2e" / "cli"
        for name in ("cli_support", "checks_basic", "checks_sbom",
                     "checks_serve", "checks_config", "checks_prove"):
            self.assertTrue((cli / f"{name}.py").is_file(), name)
        registry = (cli / "cli_flags.py").read_text(encoding="utf-8")
        self.assertIn("CHECKS = [", registry)
        self.assertIn('("tldr install", check_tldr_install)', registry)

class RewriteStatusTests(unittest.TestCase):
    """The docs rewrite checker reports due pages and never fails on them."""

    def test_scan_splits_due_and_done_and_skips_generated(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "docs" / "usage").mkdir(parents=True)
            (root / "docs" / "api-docs").mkdir(parents=True)
            (root / "docs" / "usage" / "due.md").write_text(
                "- \u00ac key point\n", encoding="utf-8")
            (root / "docs" / "usage" / "done.md").write_text(
                "# Done\n", encoding="utf-8")
            (root / "docs" / "api-docs" / "api.md").write_text(
                "- \u00ac excluded\n", encoding="utf-8")
            (root / "docs" / "test_result.md").write_text(
                "- \u00ac generated\n", encoding="utf-8")
            (root / "README.md").write_text(
                "- \u00ac readme point\n", encoding="utf-8")
            due, done = check_rewrite_status.scan(root)
            self.assertEqual(due, ["README.md", "docs/usage/due.md"])
            self.assertEqual(done, ["docs/usage/done.md"])

    def test_main_prints_due_pages_and_counts_with_exit_zero(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "docs").mkdir()
            (root / "docs" / "due.md").write_text(
                "- \u00ac key point\n", encoding="utf-8")
            (root / "docs" / "done.md").write_text(
                "# Done\n", encoding="utf-8")
            (root / "README.md").write_text("# Readme\n", encoding="utf-8")
            with mock.patch.object(check_rewrite_status, "ROOT", root), \
                    contextlib.redirect_stdout(io.StringIO()) as out:
                self.assertEqual(check_rewrite_status.main(), 0)
            text = out.getvalue()
            self.assertIn("docs/due.md", text)
            self.assertIn("1 due, 2 done", text)

    def test_main_fails_when_the_page_set_cannot_be_scanned(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            with mock.patch.object(check_rewrite_status, "ROOT", Path(tmp)), \
                    contextlib.redirect_stderr(io.StringIO()) as err:
                self.assertEqual(check_rewrite_status.main(), 1)
            self.assertIn("ERROR", err.getvalue())

    def test_gate_is_wired_into_tasks_and_the_check_list(self) -> None:
        self.assertIn("rewrite-check", tasks.TASKS)
        self.assertIn("rewrite status", tasks.check_gate_labels())

    def test_every_hand_written_page_has_a_well_formed_block(self) -> None:
        """Each page carries the hidden block the maintainer rewrites from.

        The checker only searches for the marker, so this test pins the shape
        the maintainer relies on: a block at the top, a Diataxis kind first,
        at least one key point, and no marker outside the block.
        """
        for path in check_rewrite_status.hand_written_pages():
            rel = path.relative_to(check_rewrite_status.ROOT).as_posix()
            text = path.read_text(encoding="utf-8")
            start = text.find("<!-- Rewrite notes:")
            self.assertNotEqual(start, -1, f"{rel} has no rewrite-notes block")
            end = text.find("-->", start)
            self.assertNotEqual(end, -1, f"{rel} has no block end")
            block = text[start:end]
            self.assertIn("- \u00ac Diataxis kind:", block, rel)
            bullets = [line for line in block.splitlines()
                       if line.startswith("- \u00ac")]
            self.assertGreaterEqual(len(bullets), 2, rel)
            outside = text[:start] + text[end + 3:]
            self.assertNotIn("\u00ac", outside,
                             f"{rel} has a marker outside the block")

class PerfReportTests(unittest.TestCase):
    """`just perf-report` renders measured values, never remembered ones.

    The measurement itself is a timing loop, so the tests pin the pure parts:
    the formatter, the marked-region rewrite, the missing-tool fallbacks, and
    the no-op write.  A report row without a measurement still renders with
    an explicit "not measured" cell instead of a blank.
    """

    REPORT: dict = {
        "version": "9.9.9",
        "host": {"cpu": "Test CPU", "cores": 8, "kernel": "6.0.0",
                 "platform": "Linux x86_64", "filesystem": "ext4",
                 "compiler": "gnatmake 16.1.0", "gnatprove": "gnatprove 16.1.0",
                 "build_profile": "covex=DEVELOPMENT",
                 "hyperfine": "hyperfine 1.19.0", "strace": "strace 6.9",
                 "load_average": "0.42"},
        "scenarios": [
            {"label": "pipeline warm", "command": "./bin/adacovex",
             "runs": 10, "warmup": 2, "mean_s": 0.0482, "stddev_s": 0.0012,
             "tool": "hyperfine"},
            {"label": "pipeline cold", "command": "./bin/adacovex",
             "runs": 5, "warmup": 0, "mean_s": 0.0771, "stddev_s": 0.0030,
             "tool": "hyperfine"},
        ],
        "cache": {"hits": 49, "misses": 0, "evicted": 0},
        "syscalls": [{"syscall": "newfstatat", "calls": 7924},
                     {"syscall": "total", "calls": 20000}],
        "binary": {"raw": 2100000, "stripped": 1500000},
        "docs": {"spec_bytes": 640000, "assets": 91,
                 "fingerprint": "abc123"},
        "tests": {"passed": 2489, "failed": 0},
    }

    def test_seconds_are_formatted_with_a_unit(self) -> None:
        self.assertEqual(perf_report.fmt_seconds(0.0482), "48.2 ms")
        self.assertEqual(perf_report.fmt_seconds(1.234), "1.23 s")
        self.assertEqual(perf_report.fmt_seconds(12.34), "12.3 s")
        self.assertEqual(perf_report.fmt_seconds(None), "not measured")

    def test_bytes_are_formatted_with_a_unit(self) -> None:
        self.assertIn("2.0 MiB", perf_report.fmt_bytes(2097152))
        self.assertIn("512.0 KiB", perf_report.fmt_bytes(524288))
        self.assertIn("12 bytes", perf_report.fmt_bytes(12))

    def test_block_replaces_only_the_marked_region(self) -> None:
        page = "# Title\n\nhand-written prose\n\n<!-- perf-report:begin -->\nold\n<!-- perf-report:end -->\n\ntail prose\n"
        updated = perf_report.replace_block(page, ["new"])
        self.assertIn("hand-written prose", updated)
        self.assertIn("tail prose", updated)
        self.assertIn("new", updated)
        self.assertNotIn("\nold\n", updated)

    def test_block_is_appended_when_the_markers_are_missing(self) -> None:
        updated = perf_report.replace_block("# Title\n\nprose\n", ["value"])
        self.assertTrue(updated.index("prose") < updated.index(perf_report.BEGIN))
        self.assertIn("value", updated)
        self.assertTrue(updated.endswith(perf_report.END + "\n"))

    def test_timings_table_names_each_scenario_and_tool(self) -> None:
        lines = "\n".join(perf_report.timings_block(self.REPORT))
        self.assertIn("| pipeline warm | 48.2 ms |", lines)
        self.assertIn("| pipeline cold | 77.1 ms |", lines)
        self.assertIn("Measured with: hyperfine.", lines)
        self.assertIn("9.9.9", lines)

    def test_missing_strace_reports_the_reason(self) -> None:
        report = dict(self.REPORT, syscalls=[])
        lines = "\n".join(perf_report.syscalls_block(report))
        self.assertIn("strace", lines)
        self.assertIn("not installed", lines)

    def test_cache_rate_is_computed_from_the_counts(self) -> None:
        lines = "\n".join(perf_report.cache_block(self.REPORT))
        self.assertIn("| cache hits | 49 |", lines)
        self.assertIn("| hit rate | 100.0% |", lines)

    def test_bundle_block_lists_the_fingerprint_and_both_shapes(self) -> None:
        report = dict(self.REPORT, scenarios=self.REPORT["scenarios"] + [
            {"label": "docs fresh", "command": "gen-docs --fresh", "runs": 2,
             "warmup": 0, "mean_s": 9.5, "stddev_s": 0.1, "tool": "hyperfine"},
        ])
        lines = "\n".join(perf_report.bundle_block(report))
        self.assertIn("abc123", lines)
        self.assertIn("| docs fresh | 9.50 s |", lines)

    def test_render_writes_every_page_and_is_idempotent(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            self.assertEqual(perf_report.render_pages(self.REPORT, out), 7)
            first = (out / "timings.md").read_text(encoding="utf-8")
            self.assertEqual(perf_report.render_pages(self.REPORT, out), 0,
                             "a second render must not rewrite a page")
            self.assertEqual((out / "timings.md").read_text(encoding="utf-8"),
                             first)
            self.assertEqual(perf_report.check_pages(out), [])

    def test_check_reports_a_page_without_markers(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            for name in perf_report.PAGES:
                (out / name).write_text("# no markers\n", encoding="utf-8")
            problems = perf_report.check_pages(out)
            self.assertEqual(len(problems), len(perf_report.PAGES))

    def test_measure_falls_back_to_a_wall_clock_loop(self) -> None:
        with mock.patch.object(bench, "hyperfine_available", return_value=False):
            row = bench.measure("noop", f"{sys.executable} -c pass", 1,
                                warmup=0)
        self.assertEqual(row["tool"], "time")
        self.assertGreaterEqual(row["mean_s"], 0.0)
        self.assertEqual(row["runs"], 1)
