"""ASCII, developer-command, docs-watch, GNATprove-pin, run, and SPARK-off tests."""

import functools
import http.client
import http.server
import threading

from testsupport import *  # noqa: F401,F403


class TestAsciiCheck(unittest.TestCase):
    def test_repo_is_clean(self) -> None:
        self.assertEqual(ascii_check.bad_files(ascii_check.ROOT), [])

    def test_ascii_file_passes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            #  Write bytes, not text: Path.write_text translates \n to \r\n on
            #  Windows, and a carriage return is a violation by design.
            Path(tmp, "a.md").write_bytes(b"pure ascii\n")
            self.assertEqual(ascii_check.bad_files(Path(tmp)), [])

    def test_non_ascii_detected(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "b.md").write_bytes(b"caf\xc3\xa9\n")
            bad = ascii_check.bad_files(Path(tmp))
            self.assertEqual(len(bad), 1)
            self.assertEqual(bad[0].name, "b.md")

    def test_rewrite_marker_allowed_in_markdown(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "page.md").write_text("- \u00ac key point\n",
                                              encoding="utf-8")
            self.assertEqual(ascii_check.bad_files(Path(tmp)), [])

    def test_rewrite_marker_rejected_outside_markdown(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "page.py").write_text("# \u00ac key point\n",
                                              encoding="utf-8")
            self.assertEqual(len(ascii_check.bad_files(Path(tmp))), 1)

    def test_crlf_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "c.md").write_bytes(b"line1\r\nline2\r\n")
            self.assertEqual(len(ascii_check.bad_files(Path(tmp))), 1)

    def test_skipped_dirs_ignored(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for skipped in ("playwright-report", "test-results", "node_modules"):
                d = root / skipped
                d.mkdir()
                (d / "x.md").write_bytes(b"caf\xc3\xa9\n")
            # The repo root itself also has a bad file, so the scan must
            # only report that one -- not the skipped-dir contents.
            (root / "bad.md").write_bytes(b"caf\xc3\xa9\n")
            bad = ascii_check.bad_files(root)
            self.assertEqual([p.name for p in bad], ["bad.md"])

    def test_unsupported_extension_ignored(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "img.svg").write_bytes(b"caf\xc3\xa9\n")
            self.assertEqual(ascii_check.bad_files(Path(tmp)), [])


class DocsWatchTests(unittest.TestCase):
    """The watch helper reloads the browser after each successful rebuild."""

    def test_reload_script_polls_the_version_endpoint(self) -> None:
        script = docs_watch.RELOAD_SCRIPT
        self.assertIn(docs_watch.RELOAD_ENDPOINT, script)
        self.assertIn("no-store", script)
        self.assertIn("window.location.reload()", script)

    def test_inject_reload_is_idempotent(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            page = root / "index.html"
            page.write_text("<html><body>Hi</body></html>\n", encoding="utf-8")
            self.assertEqual(docs_watch.inject_reload(root), 1)
            once = page.read_text(encoding="utf-8")
            self.assertIn(docs_watch.RELOAD_MARKER, once)
            self.assertIn(docs_watch.RELOAD_ENDPOINT, once)
            self.assertEqual(docs_watch.inject_reload(root), 0)
            self.assertEqual(page.read_text(encoding="utf-8"), once)

    def test_inject_reload_skips_non_html_and_body_less_pages(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "app.css").write_text("body{}", encoding="utf-8")
            (root / "empty.html").write_text("<html></html>", encoding="utf-8")
            self.assertEqual(docs_watch.inject_reload(root), 0)

    def test_handler_serves_the_current_build_version(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            handler = functools.partial(docs_watch.WatchHandler, directory=tmp)
            server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                docs_watch.BUILD_VERSION[0] = 7
                conn = http.client.HTTPConnection(*server.server_address,
                                                  timeout=5)
                conn.request("GET", docs_watch.RELOAD_ENDPOINT)
                response = conn.getresponse()
                self.assertEqual(response.status, 200)
                self.assertEqual(response.read().decode("ascii"), "7")
                self.assertEqual(response.getheader("Cache-Control"),
                                 "no-store")
                conn.close()
            finally:
                server.shutdown()
                server.server_close()
                thread.join(timeout=5)


class DevSiblingsTests(unittest.TestCase):
    """`adacovex-dev.toml`: the empty default, the parser, and the skip."""

    def test_committed_manifest_names_the_known_siblings(self) -> None:
        manifest = dev_siblings.manifest_path(dev_siblings.ROOT)
        self.assertTrue(manifest.is_file(),
                        "the repository ships adacovex-dev.toml")
        siblings = dev_siblings.load_siblings(dev_siblings.ROOT)
        self.assertEqual(
            [s.name for s in siblings],
            ["polars", "playwright", "opencv", "lccst", "numpy", "yams"],
            "the shipped manifest lists the known sibling projects")
        self.assertEqual([s.path for s in siblings],
                         [f"../{s.name}" for s in siblings])

    def test_an_empty_manifest_lists_no_sibling(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / dev_siblings.MANIFEST_NAME).write_text(
                "# no sibling checkout here\n", encoding="utf-8")
            self.assertEqual(dev_siblings.load_siblings(root), ())
            self.assertEqual(dev_siblings.load_siblings(Path(tmp) / "nope"),
                             ())

    def test_entries_parse_in_file_order(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / dev_siblings.MANIFEST_NAME).write_text(
                '[[siblings]]\n'
                'name = "polars"\n'
                'path = "../polars"\n'
                'ecosystem = ["cargo", "pkg:pypi/"]\n'
                '\n'
                '[[siblings]]\n'
                'name = "yams"\n'
                'path = "../yams"\n'
                'ecosystem = "github"\n',
                encoding="utf-8")
            siblings = dev_siblings.load_siblings(root)
        self.assertEqual([s.name for s in siblings], ["polars", "yams"])
        self.assertEqual([s.path for s in siblings],
                         ["../polars", "../yams"])
        self.assertEqual(dev_siblings.ecosystem_prefixes(siblings[0]),
                         ("pkg:cargo/", "pkg:pypi/"))
        self.assertEqual(dev_siblings.ecosystem_prefixes(siblings[1]),
                         ("pkg:github/",))

    def test_absent_path_is_skipped_with_its_reason(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / dev_siblings.MANIFEST_NAME).write_text(
                '[[siblings]]\n'
                'name = "polars"\n'
                'path = "../polars"\n'
                'ecosystem = ["cargo"]\n',
                encoding="utf-8")
            sibling = dev_siblings.load_siblings(root)[0]
            reason = dev_siblings.missing_reason(root, sibling)
            self.assertIn(dev_siblings.MANIFEST_NAME, reason)
            self.assertIn("../polars", reason)
            self.assertIn("polars", reason)
            (root / "checkout").mkdir()
            present = sibling._replace(path="checkout")
            self.assertEqual(dev_siblings.missing_reason(root, present), "")
            self.assertEqual(dev_siblings.resolve(root, present),
                             root / "checkout")

    def test_a_malformed_entry_is_rejected(self) -> None:
        for body in (
            '[[siblings]]\nname = "polars"\necosystem = ["cargo"]\n',
            '[[siblings]]\nname = "polars"\npath = "../polars"\n',
            '[[siblings]]\nname = ""\npath = "../polars"\n'
            'ecosystem = ["cargo"]\n',
            '[[siblings]]\nname = "polars"\npath = "../polars"\n'
            'ecosystem = []\n',
        ):
            with tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                (root / dev_siblings.MANIFEST_NAME).write_text(
                    body, encoding="utf-8")
                with self.assertRaises(ValueError):
                    dev_siblings.load_siblings(root)

    def test_a_repeated_name_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            entry = ('[[siblings]]\nname = "polars"\npath = "{0}"\n'
                     'ecosystem = ["cargo"]\n')
            (root / dev_siblings.MANIFEST_NAME).write_text(
                entry.format("../polars") + "\n" + entry.format("../other"),
                encoding="utf-8")
            with self.assertRaises(ValueError):
                dev_siblings.load_siblings(root)


class TestDevCmd(unittest.TestCase):
    def setUp(self) -> None:
        self._orig_root = dev_cmd.ROOT
        self._tmp = tempfile.TemporaryDirectory()
        self._root = Path(self._tmp.name)
        dev_cmd.ROOT = self._root

    def tearDown(self) -> None:
        dev_cmd.ROOT = self._orig_root
        self._tmp.cleanup()

    def _seed(self) -> None:
        (self._root / "alire.toml").write_text("regular\n", encoding="utf-8")
        (self._root / "alire-dev.toml").write_text("dev\n", encoding="utf-8")
        alire = self._root / "alire"
        alire.mkdir()
        (alire / "settings.toml").write_text("old\n", encoding="utf-8")

    def _helper(self, body: str) -> str:
        """A Python one-shot the platform shell can run on any host."""
        helper = self._root / "helper.py"
        helper.write_text(body, encoding="utf-8")
        return f'"{sys.executable}" "{helper}"'

    def test_swap_and_restore(self) -> None:
        self._seed()
        out = self._root / "seen.txt"
        # Drive the command through Python: swap_and_run uses the platform
        # shell, and a `cat`/`>` chain is POSIX-only -- the test must mean
        # the same thing on Windows and on Linux.
        rc = dev_cmd.swap_and_run(
            self._helper(
                "from pathlib import Path\n"
                "Path('seen.txt').write_text("
                "Path('alire.toml').read_text(encoding='utf-8'), "
                "encoding='utf-8')\n"
                "Path('alire/settings.toml').write_text('changed\\n', "
                "encoding='utf-8')\n"
                "Path('alire/new.txt').write_text('extra\\n', encoding='utf-8')\n"
            ))
        self.assertEqual(rc, 0)
        # The command saw the dev manifest...
        self.assertEqual(out.read_text(encoding="utf-8"), "dev\n")
        # ...and everything was restored afterwards.
        self.assertEqual((self._root / "alire.toml").read_text(encoding="utf-8"),
                         "regular\n")
        self.assertEqual((self._root / "alire" / "settings.toml")
                         .read_text(encoding="utf-8"), "old\n")
        self.assertFalse((self._root / "alire" / "new.txt").exists())

    def test_failure_still_restores(self) -> None:
        self._seed()
        rc = dev_cmd.swap_and_run(
            f'"{sys.executable}" -c "raise SystemExit(3)"')
        self.assertEqual(rc, 3)
        self.assertEqual((self._root / "alire.toml").read_text(encoding="utf-8"),
                         "regular\n")
        self.assertTrue((self._root / "alire" / "settings.toml").is_file())

    def test_created_alire_left_when_none_existed(self) -> None:
        (self._root / "alire.toml").write_text("regular\n", encoding="utf-8")
        (self._root / "alire-dev.toml").write_text("dev\n", encoding="utf-8")
        rc = dev_cmd.swap_and_run(
            f'"{sys.executable}" -c "from pathlib import Path; '
            "Path('alire').mkdir()\"")
        self.assertEqual(rc, 0)
        self.assertEqual((self._root / "alire.toml").read_text(encoding="utf-8"),
                         "regular\n")
        self.assertTrue((self._root / "alire").is_dir())

class TestGNATprovePin(unittest.TestCase):
    """The gnatprove pin is gated across the live CI/action sources (item 3)."""

    def setUp(self) -> None:
        self._orig = (check_version.ROOT, check_version.GNATPROVE_MANIFEST,
                      check_version.GATED_GNAT_FILES,
                      check_version.GNATPROVE_EXAMPLES)
        self._tmp = tempfile.TemporaryDirectory()
        check_version.ROOT = Path(self._tmp.name)
        check_version.GNATPROVE_MANIFEST = check_version.ROOT / "alire-dev.toml"
        check_version.GATED_GNAT_FILES = (
            check_version.ROOT / "action.yml",
            check_version.ROOT / ".github" / "workflows" / "ci.yml",
        )
        check_version.GNATPROVE_EXAMPLES = (
            check_version.ROOT / "src" / "core" / "adacovex-prove.ads",
            check_version.ROOT / "docs" / "api-docs" / "adacovex-prove.md",
        )
        self._seed()

    def tearDown(self) -> None:
        (check_version.ROOT, check_version.GNATPROVE_MANIFEST,
         check_version.GATED_GNAT_FILES,
         check_version.GNATPROVE_EXAMPLES) = self._orig
        self._tmp.cleanup()

    def _write(self, rel: str, text: str) -> None:
        path = check_version.ROOT / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def _seed(self, action: str = "16.1.0", workflow: str = "16.1.0",
              example: str = "^16.1.0") -> None:
        self._write("alire-dev.toml", 'gnatprove = "^16.1.0"\n')
        self._write("action.yml",
                    "  gnat-version:\n"
                    f"    default: '{action}'\n")
        self._write(".github/workflows/ci.yml",
                    f"          gnat-version: {workflow}\n")
        self._write("docs/explanation/proof/16.1.0-ledger.md", "# ledger\n")
        self._write("src/core/adacovex-prove.ads",
                    f"-- expression (`{example}`, `~16.1.0`)\n")
        self._write("docs/api-docs/adacovex-prove.md",
                    f"expression (``{example}``)\n")

    def test_consistent_pins_pass(self) -> None:
        self.assertEqual(check_version.check_gnatprove(), [])

    def test_tilde_pin_is_accepted(self) -> None:
        self._write("alire-dev.toml", 'gnatprove = "~16.1.0"\n')
        self.assertEqual(check_version.check_gnatprove(), [])

    def test_drifted_workflow_fails(self) -> None:
        self._seed(workflow="15.1.0")
        problems = check_version.check_gnatprove()
        self.assertTrue(any("ci.yml" in p and "15.1.0" in p for p in problems))

    def test_drifted_action_default_fails(self) -> None:
        self._seed(action="15.1.0")
        problems = check_version.check_gnatprove()
        self.assertTrue(any("action.yml" in p for p in problems))

    def test_missing_ledger_fails(self) -> None:
        (check_version.ROOT / "docs" / "explanation" / "proof" / "16.1.0-ledger.md").unlink()
        problems = check_version.check_gnatprove()
        self.assertTrue(any("no proof ledger" in p for p in problems))

    def test_stale_example_fails(self) -> None:
        self._seed(example="^15.1.0")
        problems = check_version.check_gnatprove()
        self.assertTrue(any("^16.1.0" in p for p in problems))

    def test_history_is_never_gated(self) -> None:
        # A 15.1.0 pin in a dated record is correct history: the live pin set
        # never includes it, so it can never be flagged.
        self._write("docs/changelogs/adacovex-1.6.0.md", "gnatprove 15.1.0\n")
        self._write("index/ad/covex/covex-1.5.0.toml", 'gnatprove = "^15.1.0"\n')
        gated = {str(p.relative_to(check_version.ROOT))
                 for p in check_version.GATED_GNAT_FILES}
        for path in ("docs/changelogs/adacovex-1.6.0.md",
                     "index/ad/covex/covex-1.5.0.toml"):
            self.assertNotIn(path, gated)
        self.assertEqual(check_version.check_gnatprove(), [])

    def test_no_pin_reports_loudly(self) -> None:
        (check_version.ROOT / "alire-dev.toml").write_text(
            'version = "1.2.3"\n', encoding="utf-8")
        problems = check_version.check_gnatprove()
        self.assertTrue(any("no gnatprove pin" in p for p in problems))

class TestRun(unittest.TestCase):
    def test_assess_args_are_flags(self) -> None:
        flags = run.self_assess_args().split()
        self.assertTrue(len(flags) >= 5)
        for flag in flags:
            # Single -flag=value words (long or shorthand), so the string can
            # be shell-split without a value-arity table.
            self.assertTrue(flag.startswith("-"))
            self.assertIn("=", flag)
        self.assertIn("--spark=Gold", flags)
        self.assertIn("--dal=C", flags)
        self.assertIn("-r=100", flags)
        self.assertIn("--docstrs=100", flags)
        # The test gate is derived from docs/test_result.md, never hardcoded.
        self.assertIn(f"--require-tests={run.native_test_count()}", flags)

    def test_every_prove_target_sends_level_4(self) -> None:
        calls = []

        def fake_adacovex(target, args):
            calls.append(list(args))
            return 0

        with mock.patch.object(run, "adacovex", fake_adacovex):
            for command in ("prove", "self", "ada-crdt"):
                self.assertEqual(run.run(command), 0)
        self.assertEqual(len(calls), 3)
        for args in calls:
            self.assertTrue(
                "-l=4" in args or "--level=4" in args,
                f"a prove target skipped level 4: {args}")

    def test_native_test_count_reads_the_result_file(self) -> None:
        self.assertGreater(run.native_test_count(), 0)
        self.assertIn(
            "--require-tests=", run.self_assess_args())

    def test_source_date_epoch(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = make_git_repo(Path(tmp) / "repo", ["v1.0.0"])
            stamp = run.source_date_epoch(repo)
            self.assertTrue(stamp.isdigit() and int(stamp) > 0)
            plain = Path(tmp) / "plain"
            plain.mkdir()
            self.assertEqual(run.source_date_epoch(plain), "0")

    def test_assess_args_command(self) -> None:
        result = subprocess.run(
            [sys.executable, str(TOOLS / "run.py"), "assess-args"],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout.strip(), run.self_assess_args())

class SparkOffCheckTests(unittest.TestCase):
    """Pure-logic tests for tools/spark-off-check.py (the SPARK_Mode gate).

    The gate matches only the code part of an Ada line, so a docstring that
    names the pragma to document it is not a violation, while a real pragma
    or aspect still is.
    """

    def test_code_part_keeps_code_and_drops_comments(self) -> None:
        self.assertEqual(
            spark_off.code_part("   pragma SPARK_Mode (Off);"),
            "   pragma SPARK_Mode (Off);")
        self.assertEqual(
            spark_off.code_part("   pragma SPARK_Mode (Off);  --  why"),
            "   pragma SPARK_Mode (Off);  ")
        self.assertEqual(
            spark_off.code_part("   --  prose (SPARK_Mode => Off)"), "   ")

    def test_code_part_tracks_string_literals(self) -> None:
        # A `--` inside a literal is not a comment, so the pragma after it
        # is still code; the literal's contents are data and are dropped.
        self.assertEqual(
            spark_off.code_part('   S : constant String := "a--b";'),
            '   S : constant String := "";')
        self.assertEqual(
            spark_off.code_part('   X := "a--b"; pragma SPARK_Mode (Off);'),
            '   X := ""; pragma SPARK_Mode (Off);')
        # A fixture that only quotes the pragma is data, not a violation.
        self.assertNotIn(
            "pragma",
            spark_off.code_part('         ("   pragma SPARK_Mode (Off);"),'))
        # A doubled quote escapes one quote and the literal stays open.
        self.assertEqual(
            spark_off.code_part('   S : constant String := "a""--b";  --  x'),
            '   S : constant String := "";  ')

    def test_violations_flags_code_and_not_prose(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            core = root / "src" / "core"
            core.mkdir(parents=True)
            (core / "probe_prag.ads").write_text(
                "package P is\n"
                "   pragma SPARK_Mode (Off);\n"
                "end P;\n", encoding="utf-8")
            (core / "probe_aspect.ads").write_text(
                "package Q with SPARK_Mode => Off is\n"
                "end Q;\n", encoding="utf-8")
            (core / "probe_prose.ads").write_text(
                "package R is\n"
                "   --  the skipped line carries (SPARK_Mode => Off)\n"
                "end R;\n", encoding="utf-8")
            with mock.patch.object(spark_off, "ROOT", root), \
                 mock.patch.object(spark_off, "SRC", root / "src"):
                found = {(rel, int(lineno))
                         for rel, lineno, _ in spark_off.violations()}
        self.assertEqual(found,
                         {("src/core/probe_prag.ads", 2),
                          ("src/core/probe_aspect.ads", 1)})

    def test_exempt_packages_are_never_reported(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            core = root / "src" / "core"
            core.mkdir(parents=True)
            for name in ("adacovex-types.ads", "adacovex-complexity.ads"):
                (core / name).write_text(
                    "package X is\n   pragma SPARK_Mode (Off);\nend X;\n",
                    encoding="utf-8")
            with mock.patch.object(spark_off, "ROOT", root), \
                 mock.patch.object(spark_off, "SRC", root / "src"):
                self.assertEqual(spark_off.violations(), [])

    def test_repo_tree_is_clean(self) -> None:
        # The gate must pass on the tree it guards, prose included.
        self.assertEqual([f"{rel}:{line}" for rel, line, _ in
                          spark_off.violations()], [])
