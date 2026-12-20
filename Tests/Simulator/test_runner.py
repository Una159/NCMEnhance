"""No SDK or simulator required. Real UIKit assertions run in the next job step."""
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch

import run_simulator as runner


class RunnerTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.tmp = Path(folder.name)
        output = redirect_stdout(io.StringIO())
        output.__enter__()
        self.addCleanup(output.__exit__, None, None, None)

    def test_all_source_units_link_exactly_once_after_warmup(self):
        compiled = []
        linked = []
        lock = threading.Lock()

        def compiler(*args, **kwargs):
            if args[0] == "xcrun":
                return "clang" if "--find" in args else "/fake/sdk"
            if args[0] == "codesign":
                self.assertEqual(len(linked), len(compiled))
                return ""
            self.assertEqual(args[0], "clang")
            target = Path(args[args.index("-o") + 1])
            if "-c" in args:
                name = args[args.index("-c") + 1]
                with lock:
                    compiled.append(name)
                target.write_text(name)
            else:
                objects = [v for v in args if isinstance(v, Path) and v.suffix == ".o"]
                linked.extend(v.read_text() for v in objects)
                target.write_bytes(b"linked")
            return ""

        sources = runner.production_sources()
        with patch.object(runner, "run", side_effect=compiler), patch.object(runner.os, "cpu_count", return_value=9):
            app, metrics = runner.build_app(self.tmp)
        self.assertTrue((app / runner.NAME).exists())
        self.assertEqual(compiled[0], runner.HARNESS)
        self.assertCountEqual(compiled, sources + [runner.HARNESS])
        self.assertEqual(linked, sources + [runner.HARNESS])
        self.assertLessEqual(metrics["workers"], 3)
        self.assertEqual(metrics["objectCount"], len(sources) + 1)
        self.assertEqual(set(metrics["secondsBySource"]), set(compiled))
        self.assertNotIn("Tweak.xm", linked)
        self.assertFalse(any(p.startswith("experimental/") for p in linked))

    def test_names_in_different_folders_never_overwrite(self):
        def compile_unit(*args, **kwargs):
            Path(args[-1]).write_text(args[args.index("-c") + 1])

        sources = ["One/A.m", "Two/A.m"]
        with patch.object(runner, "run", side_effect=compile_unit):
            paths, metrics = runner.compile_objects(self.tmp, "clang", [], sources)
        self.assertEqual(len(set(paths)), 3)
        self.assertEqual([p.read_text() for p in paths], sources + [runner.HARNESS])

    def test_timeout_names_the_failed_source(self):
        def timeout(*args, **kwargs):
            if runner.HARNESS in args:
                Path(args[-1]).write_text("harness")
                return ""
            raise subprocess.TimeoutExpired("clang", 150)

        with patch.object(runner, "run", side_effect=timeout):
            with self.assertRaisesRegex(RuntimeError, "timed out compiling Test.m"):
                runner.compile_objects(self.tmp, "clang", [], ["Test.m"])

    def test_missing_object_and_duplicates_fail_closed(self):
        for sources in ([], ["A.m", "A.m"], [runner.HARNESS]):
            with self.assertRaisesRegex(RuntimeError, "unique production"):
                runner.compile_objects(self.tmp, "clang", [], sources)
        with patch.object(runner, "run", return_value=""):
            with self.assertRaisesRegex(RuntimeError, "No object produced"):
                runner.compile_objects(self.tmp, "clang", [], ["A.m"])

    def invoke(self, build, sim):
        with patch.object(sys, "argv", ["test", "--output", str(self.tmp)]), \
             patch.object(runner, "select_runtime", return_value=("runtime", "phone")), \
             patch.object(runner, "build_app", side_effect=build), \
             patch.object(runner, "sim", side_effect=sim):
            runner.main()

    def test_build_failure_leaves_no_simulator(self):
        with self.assertRaisesRegex(RuntimeError, "build failed"):
            self.invoke(RuntimeError("build failed"), AssertionError("unexpected simulator command"))
        evidence = json.loads((self.tmp / "build.json").read_text())
        self.assertEqual(evidence["phase"], "build")

    def test_only_the_new_device_is_removed_after_boot_failure(self):
        calls = []
        device = "AA123456-1111-4444-9999-A10123456789"

        def simulate(command, *args, **kwargs):
            calls.append((command, *args))
            if command == "create":
                return device
            if command == "bootstatus":
                raise RuntimeError("boot failed")

        with self.assertRaisesRegex(RuntimeError, "boot failed"):
            self.invoke(lambda tmp: (tmp / "app", {}), simulate)
        self.assertEqual([args[0] for args in calls], ["create", "boot", "bootstatus", "shutdown", "delete"])
        self.assertTrue(all(args[1] == device for args in calls[1:]))
        self.assertEqual(json.loads((self.tmp / "build.json").read_text())["phase"], "boot")

    def test_require_actual_deadline_review_and_layout_evidence(self):
        stages = re.findall(r'\[self add:@"([^"]+)"', (runner.ROOT / runner.HARNESS).read_text())
        sample = dict(status="passed", stage="finished", error="", checks=300, passed=stages,
                      timeoutCheckedAfterSeconds=61,
                      layoutBurst=dict(requested=256, stable=256, reused=255, policyChecks=1))
        runner.validate_result(sample)
        for override in (dict(status="failed"), dict(checks=0), dict(stage="unfinished"),
                         dict(passed=stages[:-1]), dict(passed=stages + stages),
                         dict(timeoutCheckedAfterSeconds=59.99), dict(layoutBurst={}),
                         dict(layoutBurst=dict(requested=256, stable=256, reused=250, policyChecks=6))):
            with self.assertRaises(RuntimeError):
                runner.validate_result(dict(sample, **override))

    def test_each_comparison_stage_is_required(self):
        source = (runner.ROOT / runner.HARNESS).read_text()
        stages = re.findall(r'\[self add:@"([^"]+)"', source)
        comparison = source.split("- (void)planScopedReviews {", 1)[1].split("\n}\n", 1)[0]
        required = re.findall(r'\[self add:@"([^"]+)"', comparison)
        self.assertIn("partially mounted group cannot be marked normal", required)
        self.assertIn("coverage refreshes while evidence remains mounted", required)
        self.assertIn("empty filter disables sharing without deleting other rows", required)
        result = dict(status="passed", stage="finished", error="", checks=300, passed=stages,
                      timeoutCheckedAfterSeconds=61,
                      layoutBurst=dict(requested=256, stable=256, reused=255, policyChecks=1))
        runner.validate_result(result)
        for omitted in required:
            with self.subTest(omitted=omitted), self.assertRaisesRegex(RuntimeError, re.escape(omitted)):
                runner.validate_result(dict(result, passed=[stage for stage in stages if stage != omitted]))

    def test_all_ui_captures_are_required_once(self):
        source = (runner.ROOT / runner.HARNESS).read_text()
        captures = re.findall(r'Capture\(app\.window,@"([^"]+\.png)"\)', source)
        self.assertCountEqual(captures, runner.SCREENS)
        self.assertEqual(len(captures), len(set(captures)))
        self.assertTrue({"review-scopes.png", "review-issues-dark.png", "targets-reviewed.png"}.issubset(captures))

    def test_home_and_inline_stages_are_mandatory(self):
        source = (runner.ROOT / runner.HARNESS).read_text()
        stages = re.findall(r'\[self add:@"([^"]+)"', source)
        section = source.split("- (void)planNativeSurfaces {", 1)[1].split("\n}\n", 1)[0]
        native = re.findall(r'\[self add:@"([^"]+)"', section)
        self.assertIn("unapproved single test leaves ad switches unchanged", native)
        self.assertIn("capsule material uses safe area and retains button hits", native)
        self.assertIn("inline header preserves rows and opens exactly one plugin", native)
        self.assertIn("[self planNativeSurfaces];", source)
        self.assertTrue({"inline-settings.png", "home-glass.png"}.issubset(runner.SCREENS))
        result = dict(status="passed", stage="finished", error="", checks=300, passed=stages,
                      timeoutCheckedAfterSeconds=61,
                      layoutBurst=dict(requested=256, stable=256, reused=255, policyChecks=1))
        runner.validate_result(result)
        for missing in native:
            with self.subTest(missing=missing), self.assertRaisesRegex(RuntimeError, re.escape(missing)):
                runner.validate_result(dict(result, passed=[stage for stage in stages if stage != missing]))


if __name__ == "__main__":
    unittest.main()
