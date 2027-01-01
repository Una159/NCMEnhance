"""No SDK or simulator required. Real UIKit assertions run in the next job step."""
from contextlib import contextmanager, redirect_stdout
import io
import json
import plistlib
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import threading
import unittest
from unittest.mock import Mock, patch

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
                if "--show-sdk-version" in args:
                    return "18.5"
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
        self.assertEqual(plistlib.loads((app / "Info.plist").read_bytes())["DTSDKName"], "iphonesimulator18.5")
        self.assertEqual(metrics["hostSDK"], "iphonesimulator18.5")
        self.assertEqual(compiled[0], runner.HARNESS)
        self.assertCountEqual(compiled, sources + [runner.HARNESS])
        self.assertEqual(linked, sources + [runner.HARNESS])
        self.assertLessEqual(metrics["workers"], 3)
        self.assertEqual(metrics["objectCount"], len(sources) + 1)
        self.assertEqual(set(metrics["secondsBySource"]), set(compiled))
        self.assertNotIn("Tweak.xm", linked)
        self.assertNotIn("Sources/Settings/NMPanelThemeController.m", linked)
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

    def test_simulator_install_has_extended_timeout(self):
        device = "AA123456-1111-4444-9999-A10123456789"
        calls = []

        def simulate(command, *args, **kwargs):
            calls.append((command, args, kwargs))
            if command == "create":
                return device
            if command == "get_app_container":
                return str(self.tmp / device)
            return ""

        @contextmanager
        def launched(*args, **kwargs):
            yield

        evidence = {"launchAttempts": []}
        with patch.object(runner, "sim", side_effect=simulate), \
             patch.object(runner, "launched_fixture", side_effect=launched), \
             patch.object(runner, "wait_for_report", return_value=False):
            self.assertFalse(runner.run_on_new_device(
                 "app", self.tmp, "runtime", "phone", evidence, False))

        install = next(call for call in calls if call[0] == "install")
        self.assertEqual(install[2]["timeout"], 300)
        self.assertEqual(evidence["phase"], "finished")

    def test_pending_launcher_does_not_block_live_capture_or_mask_assertions(self):
        client = Mock()
        client.poll.return_value = None
        attempt = {}

        def launch(command, cwd):
            self.assertEqual(command, ["xcrun", "simctl", "launch", "device", runner.BUNDLE, "--nm-display"])
            (self.tmp / "launch.json").write_text('{"enteredMain":true}')
            (self.tmp / "progress.json").write_text('{"stage":"first"}')
            return client

        with patch.object(runner.subprocess, "Popen", side_effect=launch):
            with self.assertRaisesRegex(RuntimeError, "fixture assertion"):
                with runner.launched_fixture("device", ["--nm-display"], self.tmp, attempt, timeout=0):
                    client.kill.assert_not_called()
                    raise RuntimeError("fixture assertion")
        self.assertTrue(attempt["enteredMain"])
        self.assertEqual(attempt["status"], "fixture-ready")
        client.kill.assert_called_once()
        client.wait.assert_called_once()

    def test_only_unacknowledged_launch_is_retryable(self):
        for code, entered, status in [(None, False, "launcher-timeout"), (None, True, "fixture-timeout"),
                                      (0, False, "fixture-timeout"), (1, False, "command-failed")]:
            with self.subTest(code=code, entered=entered):
                entry = self.tmp / "launch.json"
                entry.unlink(missing_ok=True)
                client = Mock()
                client.poll.return_value = code
                attempt = {}

                def launch(*args, **kwargs):
                    if entered:
                        entry.write_text('{"enteredMain":true}')
                    return client

                with patch.object(runner.subprocess, "Popen", side_effect=launch):
                    with self.assertRaises(RuntimeError) as caught:
                        with runner.launched_fixture("device", [], self.tmp, attempt, timeout=0):
                            self.fail("Test cannot run without progress")
                self.assertEqual(attempt["status"], status)
                self.assertEqual(isinstance(caught.exception, runner.LauncherTimeout), status == "launcher-timeout")
                self.assertEqual(client.kill.called, code is None)

    def test_stale_container_is_rejected_before_launch(self):
        for name in ("launch.json", "progress.json", "result.json"):
            stale = self.tmp / name
            stale.write_text("{}")
            with patch.object(runner.subprocess, "Popen") as launch:
                with self.assertRaisesRegex(RuntimeError, "fresh simulator"):
                    with runner.launched_fixture("device", [], self.tmp, {}):
                        self.fail("stale report accepted")
                launch.assert_not_called()
            stale.unlink()

    def test_stuck_launch_retries_once_after_device_cleanup(self):
        ids = ["AA123456-1111-4444-9999-A10123456789", "BB123456-1111-4444-9999-B10123456789"]
        for recovered in (True, False):
            records = []
            devices = iter(ids)
            evidence = {}

            def simulate(command, *args, **kwargs):
                if command == "create":
                    current = next(devices)
                    records.append(("create", current))
                    return current
                if command == "delete":
                    records.append(("delete", args[0]))
                return str(self.tmp / args[0])

            def launch(command, cwd):
                client = Mock()
                client.poll.return_value = None
                if recovered and command[3] == ids[1]:
                    data = self.tmp / ids[1] / "Documents"
                    data.mkdir(parents=True)
                    (data / "result.json").write_text("{}")
                    client.poll.return_value = 0
                return client

            with patch.object(runner, "sim", side_effect=simulate), \
                 patch.object(runner.subprocess, "Popen", side_effect=launch), \
                 patch.object(runner.time, "monotonic", side_effect=range(0, 4000, 200)), \
                 patch.object(runner, "wait_for_report", return_value=False) as report:
                if recovered:
                    self.assertFalse(runner.run_fixture("app", self.tmp, "runtime", "phone", evidence))
                    report.assert_called_once()
                    (self.tmp / ids[1] / "Documents" / "result.json").unlink()
                else:
                    with self.assertRaises(runner.LauncherTimeout):
                        runner.run_fixture("app", self.tmp, "runtime", "phone", evidence)
                    report.assert_not_called()
            self.assertEqual(records, [(op, device) for device in ids for op in ("create", "delete")])
            self.assertEqual([a["status"] for a in evidence["launchAttempts"]],
                             ["launcher-timeout", "fixture-ready" if recovered else "launcher-timeout"])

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


    def test_native_runtime_selected_even_when_sdk_matches_legacy(self):
        def fixture(version, available=True):
            return dict(identifier="com.apple.CoreSimulator.SimRuntime.iOS-" + version.replace(".", "-"),
                        version=version, isAvailable=available, supportedDeviceTypes=[
                            dict(identifier="com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro-Max"),
                            dict(identifier="com.apple.CoreSimulator.SimDeviceType.iPhone-16")])

        def sim(command, kind, *args):
            return json.dumps({kind: [fixture("18.5"), fixture("26.2"), fixture("27.0", False)]
                               if kind == "runtimes" else {}})

        with patch.object(runner, "sim", side_effect=sim), patch.object(runner, "run", return_value="18.5"):
            self.assertEqual(runner.runtime_major(runner.select_runtime()[0]), 18)
            runtime, model = runner.select_runtime(minimum=26)
            self.assertEqual(runner.runtime_major(runtime), 26)
            self.assertTrue(model.endswith("iPhone-16-Pro-Max"))
            with self.assertRaises(RuntimeError):
                runner.select_runtime(minimum=27)

    def test_alternate_toolchains_are_stable_and_process_local(self):
        for bundle in ["Xcode_26.2.app", "Xcode_26.10.app", "Xcode_16.4.app", "Xcode_27_beta.app"]:
            (self.tmp / bundle / "Contents" / "Developer").mkdir(parents=True)
        (self.tmp / "Xcode_26.2.0.app").symlink_to(self.tmp / "Xcode_26.2.app", target_is_directory=True)
        paths = runner.glass_toolchains(self.tmp)
        self.assertEqual([p.parent.parent.name for p in paths], ["Xcode_26.10.app", "Xcode_26.2.app"])
        with patch.dict(runner.os.environ, {"DEVELOPER_DIR": "original"}):
            with self.assertRaisesRegex(RuntimeError, "boot"):
                with runner.simulator_tools(paths[0]):
                    self.assertEqual(runner.os.environ["DEVELOPER_DIR"], str(paths[0]))
                    raise RuntimeError("boot")
            self.assertEqual(runner.os.environ["DEVELOPER_DIR"], "original")

    @staticmethod
    def navigation_evidence(glass_only):
        routes = runner.EDITOR_ROUTES if glass_only else {**runner.EDITOR_ROUTES, **runner.SEARCH_ROUTES}
        return {stage: dict(controller=controller, depth=depth, search=search, seconds=0.35)
                for stage, (controller, depth, search) in routes.items()}

    def test_navigation_requires_exact_destination_and_dismissed_search(self):
        for glass_only in (True, False):
            evidence = self.navigation_evidence(glass_only)
            runner.validate_navigation(dict(navigationChecks=evidence), glass_only)
            for stage in evidence:
                missing = dict(evidence)
                missing.pop(stage)
                with self.subTest(stage=stage), self.assertRaisesRegex(RuntimeError, "Incomplete navigation"):
                    runner.validate_navigation(dict(navigationChecks=missing), glass_only)
                for invalid in (dict(depth=99), dict(search=not evidence[stage]["search"]),
                                dict(seconds=8), dict(seconds=-1), dict(controller="WrongPage")):
                    changed = {**evidence, stage: {**evidence[stage], **invalid}}
                    with self.subTest(stage=stage, invalid=invalid), self.assertRaisesRegex(RuntimeError, "Navigation"):
                        runner.validate_navigation(dict(navigationChecks=changed), glass_only)

    @staticmethod
    def native_result():
        return dict(status="passed", error="", stage="finished", checks=100, passed=list(runner.GLASS_STAGES),
                    navigationChecks=RunnerTest.navigation_evidence(True),
                    glassOnly=True, runtime="com.apple.CoreSimulator.SimRuntime.iOS-26-2", systemVersion="26.2",
                    barEvidence=dict(native=True, reducedTransparency=False, tabClass="UIGlassEffect",
                                     playbarClass="UIGlassEffect", nativeGlassMounted=2, blurMounted=0))

    def test_no_blur_or_short_run_can_be_reported_as_native(self):
        result = self.native_result()
        self.assertTrue(runner.validate_bar_evidence(result, True))
        for key, value in (("native", False), ("nativeGlassMounted", 1), ("blurMounted", 1),
                           ("reducedTransparency", True), ("tabClass", ""), ("playbarClass", None)):
            changed = dict(result, barEvidence={**result["barEvidence"], key: value})
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                runner.validate_bar_evidence(changed, True)
        for change in [dict(systemVersion="18.5"), dict(glassOnly=False), dict(status="failed")]:
            with self.assertRaises(RuntimeError):
                runner.validate_bar_evidence(dict(result, **change), True)
        for stage in runner.GLASS_STAGES:
            with self.assertRaises(RuntimeError):
                runner.validate_bar_evidence(dict(result, passed=list(runner.GLASS_STAGES - {stage})), True)
        legacy = dict(result, runtime="com.apple.CoreSimulator.SimRuntime.iOS-18-5", systemVersion="18.5",
                      barEvidence=dict(native=False, reducedTransparency=False, tabClass="UIBlurEffect",
                                       playbarClass="UIBlurEffect", nativeGlassMounted=0, blurMounted=2))
        with self.assertRaises(RuntimeError):
            runner.validate_bar_evidence(legacy, True)
        self.assertFalse(runner.validate_bar_evidence(dict(legacy, glassOnly=False)))

    def test_native_report_and_screens_do_not_replace_primary(self):
        result = self.native_result()
        raw = self.tmp / "app"
        raw.mkdir()
        (raw / "result.json").write_text(json.dumps(result))
        (self.tmp / "result.json").write_text("primary")
        for name in runner.GLASS_SCREENS:
            (self.tmp / name).write_text("primary")
            (raw / name).write_bytes(b"\x89PNG\r\n\x1a\nnative")
        self.assertTrue(runner.wait_for_report(raw, self.tmp, "iPhone", result["runtime"], True))
        self.assertEqual((self.tmp / "result.json").read_text(), "primary")
        self.assertTrue(json.loads((self.tmp / "native-result.json").read_text())["glassOnly"])
        for name in runner.GLASS_SCREENS:
            self.assertEqual((self.tmp / name).read_text(), "primary")
            self.assertTrue((self.tmp / ("native-" + name)).exists())

    def test_secondary_run_reuses_build_and_cleans_both_devices(self):
        primary = "com.apple.CoreSimulator.SimRuntime.iOS-18-5"
        newer = "com.apple.CoreSimulator.SimRuntime.iOS-26-2"
        ids = ["AA123456-1111-4444-9999-A10123456789", "BB123456-1111-4444-9999-B10123456789"]
        records = []

        def simulate(command, *args, **kwargs):
            records.append((command, *args))
            if command == "create":
                return ids[int(args[-1] == newer)]
            return str(self.tmp / args[0])

        def launch(command, cwd):
            records.append(tuple(command[2:]))
            data = self.tmp / command[3] / "Documents"
            data.mkdir(parents=True)
            (data / "progress.json").write_text('{"stage":"first"}')
            client = Mock()
            client.poll.return_value = 0
            return client

        with patch.object(sys, "argv", ["test", "--output", str(self.tmp), "--require-native"]), \
             patch.object(runner, "select_runtime", return_value=(primary, "phone")), \
             patch.object(runner, "build_app", return_value=(self.tmp / "app", {})) as build, \
             patch.object(runner, "find_glass_runtime", return_value=("alternate", newer, "phone")), \
             patch.object(runner.subprocess, "Popen", side_effect=launch), \
             patch.object(runner, "wait_for_report", side_effect=[False, True]), \
             patch.object(runner, "sim", side_effect=simulate):
            runner.main()
        build.assert_called_once()
        self.assertEqual([entry[1] for entry in records if entry[0] == "delete"], ids)
        launches = [entry for entry in records if entry[0] == "launch"]
        self.assertEqual(launches, [("launch", ids[0], runner.BUNDLE),
                                    ("launch", ids[1], runner.BUNDLE, "--nm-native-glass", "--nm-display")])
        evidence = json.loads((self.tmp / "build.json").read_text())
        self.assertEqual(evidence["nativeVerification"], "secondary")
        self.assertEqual(evidence["nativeRun"]["runtime"], newer)
        self.assertEqual(evidence["runtime"], primary)

    def test_display_captures_are_ordered_isolated_and_acknowledged(self):
        device = "AA123456-1111-4444-9999-A10123456789"
        root = self.tmp / "fixture"
        root.mkdir()
        request = root / "display.json"
        seen = set()

        def screenshot(command, udid, action, target, **kwargs):
            self.assertEqual((command, udid, action), ("io", device, "screenshot"))
            self.assertFalse(target.exists())
            target.write_bytes(b"\x89PNG\r\n\x1a\nfresh")

        with patch.object(runner, "sim", side_effect=screenshot) as sim, patch.object(runner.time, "sleep"):
            for mode in ("../outside", "blur"):
                request.write_text(json.dumps({"name": mode}))
                with self.assertRaises(RuntimeError):
                    runner.capture_display(root, self.tmp, device, seen)
            self.assertEqual(sim.call_count, 0)
            for mode in runner.DISPLAY_MODES:
                request.write_text(json.dumps({"name": mode}))
                runner.capture_display(root, self.tmp, device, seen)
                runner.capture_display(root, self.tmp, device, seen)
                self.assertTrue((self.tmp / f"display-{mode}.png").exists())
                self.assertEqual((root / f"{mode}.captured").read_bytes(),
                                 (self.tmp / f"display-{mode}.png").read_bytes())
                self.assertFalse((root / f"{mode}.pending").exists())
            self.assertEqual(seen, set(runner.DISPLAY_MODES))
            self.assertEqual(sim.call_count, len(seen))

    def test_live_modes_and_stages_match_fixture(self):
        section = (runner.ROOT / runner.HARNESS).read_text().split("- (void)planBarAppearance {", 1)[1]
        self.assertEqual(tuple(re.findall(r'\[app requestDisplay:@"([^"]+)"', section)), runner.DISPLAY_MODES)
        self.assertCountEqual(re.findall(r'\[self add:@"([^"]+)"', section), runner.GLASS_STAGES)

    @staticmethod
    def display_result():
        samples = {}
        for mode in runner.DISPLAY_MODES:
            bars = {}
            for name in ("tab", "playbar"):
                value = 80 if mode.endswith("-dark") else 180
                if mode in ("compatible-clear", "player-clear", "player-blur") and name == "tab":
                    value -= 20
                if name == "playbar" and mode == "player-clear":
                    value -= 25
                if name == "playbar" and mode == "player-blur":
                    value += 20
                bars[name] = [[value + d, value, value - d] for d in (10, 0, -10)]
                if mode in ("standard", "clear") or (mode == "blur" and name == "playbar"):
                    bars[name] = [[255] * 3 for _ in range(3)]
            samples[mode] = bars
        return dict(displaySamples=samples, displayContrast=runner.display_contrast(samples),
                    automaticEvidence=dict(native=False, metal=False, sdk=180500, hostSDK="iphonesimulator18.5",
                                           materials="no-metal=2",
                                           tabClass="UIBlurEffect", playbarClass="UIBlurEffect"))

    def test_no_metal_needs_working_automatic_and_compatible_bars(self):
        result = self.display_result()
        runner.validate_display(result)
        self.assertEqual(result["displayContrast"]["standard"]["tab"], 0)
        self.assertEqual(result["displayContrast"]["automatic"]["tab"], 40)
        for mode in ("compatible", "compatible-clear", "player-clear", "player-blur",
                     "compatible-dark", "automatic", "automatic-dark", "blur"):
            for name in ("tab", "playbar"):
                if mode == "blur" and name == "playbar":
                    continue
                for flat in ([255]*3, [0]*3, [92, 118, 210]):
                    result = self.display_result()
                    result["displaySamples"][mode][name] = [flat] * 3
                    result["displayContrast"] = runner.display_contrast(result["displaySamples"])
                    with self.subTest(mode=mode, name=name, flat=flat), self.assertRaisesRegex(RuntimeError, mode):
                        runner.validate_display(result)

    def test_report_rejects_stale_wrong_or_malformed_samples(self):
        for bad in ([], [[1, 2, 3]] * 2, [[1, True, 3]] * 3, [[256, 0, 0]] * 3, [[1, 2]] * 3, None):
            result = self.display_result()
            result["displaySamples"]["automatic"]["tab"] = bad
            self.assertEqual(runner.display_contrast(result["displaySamples"]), {})
        for first, second, name in (("compatible", "compatible-clear", "tab"),
                                    ("player-clear", "player-blur", "playbar"),
                                    ("compatible-clear", "player-clear", "playbar"),
                                    ("compatible", "player-clear", "tab"),
                                    ("compatible", "player-blur", "tab"),
                                    ("compatible-clear", "compatible-dark", "tab"),
                                    ("automatic", "automatic-dark", "playbar"),
                                    ("automatic-dark", "compatible-clear", "playbar")):
            result = self.display_result()
            result["displaySamples"][second][name] = result["displaySamples"][first][name]
            result["displayContrast"] = runner.display_contrast(result["displaySamples"])
            with self.assertRaises(RuntimeError):
                runner.validate_display(result)
        result = self.display_result()
        result["automaticEvidence"].update(native=True, materials="native=2")
        with self.assertRaisesRegex(RuntimeError, "evidence"):
            runner.validate_display(result)

    def test_old_sdk_with_metal_and_new_sdk_choose_different_renderers(self):
        legacy = self.display_result()
        legacy["automaticEvidence"].update(metal=True, materials="legacy-host-sdk=2")
        runner.validate_display(legacy)
        for override in (dict(metal=1), dict(metal=0), dict(native=0), dict(sdk=260200),
                         dict(hostSDK="iphoneos18.5"), dict(hostSDK="iphonesimulator18invalid"),
                         dict(native=True, materials="native=2")):
            with self.subTest(override=override), self.assertRaisesRegex(RuntimeError, "evidence"):
                runner.validate_display(dict(legacy, automaticEvidence={**legacy["automaticEvidence"], **override}))
        modern = self.display_result()
        modern["automaticEvidence"].update(metal=True, native=True, sdk=260200, hostSDK="iphonesimulator26.2",
                                            tabClass="UIGlassEffect", playbarClass="UIGlassEffect", materials="native=2")
        runner.validate_display(modern)
        modern["displaySamples"]["automatic"]["tab"] = [[255] * 3] * 3
        modern["displayContrast"] = runner.display_contrast(modern["displaySamples"])
        with self.assertRaisesRegex(RuntimeError, "automatic tab"):
            runner.validate_display(modern)

    def test_unknown_compiler_sdk_is_not_fabricated(self):
        with patch.object(runner, "run", return_value="bad SDK"):
            with self.assertRaisesRegex(RuntimeError, "Unrecognized simulator SDK"):
                runner.build_app(self.tmp)

    def test_automatic_fallback_has_to_match_visible_standard_material(self):
        for name in ("tab", "playbar"):
            result = self.display_result()
            result["displaySamples"]["automatic"][name][1][1] += 8
            result["displayContrast"] = runner.display_contrast(result["displaySamples"])
            with self.subTest(name=name), self.assertRaisesRegex(RuntimeError, "Automatic fallback"):
                runner.validate_display(result)

    def test_stale_display_cannot_satisfy_new_capture(self):
        (self.tmp / "display.json").write_text('{"name":"standard"}')
        (self.tmp / "display-standard.png").write_bytes(b"\x89PNG\r\n\x1a\nstale")
        with patch.object(runner, "sim", return_value=""), patch.object(runner.time, "sleep"):
            with self.assertRaisesRegex(RuntimeError, "Missing live"):
                runner.capture_display(self.tmp, self.tmp, "AA123456-1111-4444-9999-A10123456789", set())
        self.assertFalse((self.tmp / "standard.captured").exists())

    def test_skipped_native_is_explicit_and_strict_mode_fails(self):
        for required in (False, True):
            arguments = ["test", "--output", str(self.tmp)] + (["--require-native"] if required else [])
            with patch.object(sys, "argv", arguments), \
                 patch.object(runner, "select_runtime", return_value=("old", "phone")), \
                 patch.object(runner, "build_app", return_value=(self.tmp / "app", {})), \
                 patch.object(runner, "run_fixture", return_value=False), \
                 patch.object(runner, "find_glass_runtime", return_value=None):
                if required:
                    with self.assertRaisesRegex(RuntimeError, "unverified"):
                        runner.main()
                else:
                    runner.main()
            self.assertEqual(json.loads((self.tmp / "build.json").read_text())["nativeVerification"], "unavailable")


class NativeDockSourceContractTest(unittest.TestCase):
    """Static UI consistency checks, executed even with simulator validation off."""

    root = Path(__file__).resolve().parents[2]

    def source(self, path):
        return (self.root / path).read_text(encoding="utf-8")

    def test_four_visible_tabs_match_component_readiness_count(self):
        swift = self.source("Sources/Core/NMSystemDock.swift")
        tabs = re.findall(r'Tab\("([^"]+)",\s*systemImage:\s*"[^"]+",\s*value:\s*(\d+)\)', swift)
        self.assertEqual(tabs, [("首页", "0"), ("关注", "1"), ("我的", "2"), ("简易云", "3")])
        declared = re.search(r"static let expectedTabCount = (\d+)", swift)
        self.assertIsNotNone(declared)
        self.assertEqual(int(declared.group(1)), len(tabs))
        self.assertIn("tab.items?.count == NMHomeTabs.expectedTabCount", swift)
        self.assertIn("NMCloudSettingsSheet(close:", swift)
        self.assertIn("NMEnhanceSettingsController(style:", swift)

    def test_display_name_keeps_existing_storage_and_package_identity(self):
        self.assertIn("Name: 简易云\n", self.source("control"))
        self.assertIn("Package: com.una159.neteasecloudmusic-tweak\n", self.source("control"))
        self.assertIn('self.title=@"简易云";',
                      self.source("Sources/Settings/NMEnhanceSettingsController.m"))
        self.assertIn('initWithTitle:@"简易云"',
                      self.source("Sources/Features/NMSettingsEntry.m"))
        inline = self.source("Sources/Features/NMSettingsInlineEntry.m")
        self.assertIn('self.accessibilityLabel=@"简易云";', inline)
        self.assertIn('self.accessibilityIdentifier=@"NCMEnhance.inlineEntry";', inline)

    def test_fallback_cloud_entry_precedes_background_only_return(self):
        swift = self.source("Sources/Core/NMSystemDock.swift")
        fallback = swift.split("materialItems = sorted", 1)[1].split("private func reconcile", 1)[0]
        self.assertLess(fallback.index("installCloudButton(in:"), fallback.index("仅背景"))
        self.assertIn("button.addTarget(self, action: #selector(openCloud)", swift)
        self.assertIn("cloudButton?.removeFromSuperview()", swift)
        self.assertIn("view.transform = original", swift)
        panel = swift.split("private func openCloud()", 1)[1].split("private func installCloudButton", 1)[0]
        self.assertIn("NMEnhanceSettingsController(style:", panel)
        self.assertNotIn("selectedIndex =", panel)

    def test_native_row_reserves_player_and_checks_visible_platter(self):
        swift = self.source("Sources/Core/NMSystemDock.swift")
        self.assertIn("media.maxY + 4", swift)
        self.assertIn("preferred: CGFloat = 83", swift)
        self.assertNotIn("min(72, bounds.maxY", swift)
        self.assertIn("intersection(child.view.bounds).height >= 62", swift)
        self.assertIn("tab.items?.count != NMHomeTabs.expectedTabCount", swift)

    def test_backdrop_is_reversible_and_only_applied_to_verified_native_tabs(self):
        swift = self.source("Sources/Core/NMSystemDock.swift")
        cleanup = swift.split("private func clearBackdrop", 1)[1].split("private func detach()", 1)[0]
        for guard in ("systemTab?.items?.count == NMHomeTabs.expectedTabCount",
                      "view.layer.mask == nil", "player.isDescendant(of: view)",
                      "overlay.isDescendant(of: view)", "HintContainer",
                      "rect.intersection(row)", "NMClipThemeBackgroundView"):
            self.assertIn(guard, cleanup)
        self.assertNotIn(".isHidden = true", cleanup)
        self.assertIn("view.layer.mask === mask", swift)
        self.assertIn("private func detach() {\n        restoreBackdrop()", swift)
        self.assertLess(swift.index("self.systemTab = found"), swift.index("self.refreshBackdrop(in: v,"))

    def test_nested_background_scan_is_bounded_and_status_is_refreshed(self):
        swift = self.source("Sources/Core/NMSystemDock.swift")
        for rule in ("depth < 5", "queue.count < 96", "if !compact { break }",
                     "inspected.insert(ObjectIdentifier(view))", "kind.contains(\"TabBarMedia\")",
                     "refreshBackdrop(in: bar, overlay: host.view)", "backdropDetail = evidence.isEmpty"):
            self.assertIn(rule, swift)

    def test_retired_gesture_has_no_remaining_compiled_source(self):
        for name in ("NMUniversalSettingsGesture.h", "NMUniversalSettingsGesture.m"):
            self.assertFalse((self.root / "Sources/Features" / name).exists(), name)
        for path in ("Tweak.xm", "Makefile", "Sources/Core/NMDiagnosticSnapshot.m"):
            self.assertNotIn("NMUniversalSettingsGesture", self.source(path), path)



if __name__ == "__main__":
    unittest.main()
