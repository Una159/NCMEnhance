"""Build and exercise the plugin UI in a throwaway iPhone simulator.

No third-party app, Logos source, device package, or user simulator is used.
Run on a Mac with Xcode and an installed iOS runtime:
    python3 Tests/Simulator/run_simulator.py --output /tmp/NCMEnhance-UIKit
"""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import json
import os
from pathlib import Path
import platform
import plistlib
import re
import shutil
import subprocess
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[2]
BUNDLE = "com.una159.ncmenhance.visualtests"
NAME = "NMVisualTests"
SCREENS = (
    "home-light.png", "interface-light.png", "interface-dark.png", "interface-status.png",
    "interface-large.png", "diagnostics-light.png", "preview-options.png", "review-results.png",
    "components-scoped.png", "components.png",
    "targets-light.png", "targets-dark.png", "target-preview.png",
    "review-scopes.png", "review-issues-dark.png", "targets-reviewed.png",
    "inline-settings.png", "home-glass.png",
)


def run(*args, timeout=120):
    result = subprocess.run(
        list(map(str, args)), check=False, timeout=timeout, cwd=ROOT,
        stdout=subprocess.PIPE, text=True,
    )
    if result.returncode:
        print(result.stdout, flush=True)
        raise RuntimeError(f"{args[0]} {args[1]} failed ({result.returncode})")
    return result.stdout.strip()


def sim(*args, timeout=120):
    return run("xcrun", "simctl", *args, timeout=timeout)


def select_runtime():
    entries = json.loads(sim("list", "runtimes", "-j"))["runtimes"]
    devices = json.loads(sim("list", "devices", "-j"))["devices"]
    sdk = run("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version")
    choices = []
    for item in entries:
        identifier = item["identifier"]
        if not item.get("isAvailable") or ".iOS-" not in identifier:
            continue
        version = tuple(int(part) for part in item["version"].split("."))
        if version[0] < 15:
            continue
        models = []
        for device in devices.get(identifier, []):
            model = device.get("deviceTypeIdentifier", "")
            if ".iPhone-" in model and device.get("isAvailable", True):
                models.append(model)
        for device in item.get("supportedDeviceTypes", []):
            model = device.get("identifier", "")
            if ".iPhone-" in model:
                models.append(model)
        if not models:
            continue
        # Prefer the user's form factor, then another installed iPhone. Use
        # device type identifiers only, never an existing device's UDID.
        model = max(models, key=lambda m: (
            m.endswith(".iPhone-16-Pro-Max"), m.endswith("-Pro-Max"),
            tuple(map(int, re.findall(r"\d+", m))),
        ))
        priority = (item["version"] == sdk, model.endswith(".iPhone-16-Pro-Max"), version)
        choices.append((priority, identifier, model))
    if not choices:
        raise RuntimeError("No available iPhone runtime. Install an iOS Simulator runtime in Xcode.")
    _, identifier, model = max(choices)
    return identifier, model


def production_sources():
    # Match only the Objective-C files compiled into the main target. Exclude
    # the host entry point, experimental target, and all third-party binaries.
    makefile = (ROOT / "Makefile").read_text()
    block = makefile.split("NeteaseCloudMusicTweak_FILES =", 1)[1].split("\n\n", 1)[0]
    paths = re.findall(r"Sources/(?:Core|Features|Settings)/[a-zA-Z0-9_]+\.m\b", block)
    required = {
        "Sources/Features/NMInterfaceVisualAdapter.m",
        "Sources/Settings/NMEnhanceSettingsController.m",
        "Sources/Settings/NMVisualPreviewViewController.m",
        "Sources/Settings/NMVisualTargetViewController.m",
        "Sources/Core/NMFeatureRegistry.m",
        "Sources/Core/NMVisualReview.m",
        "Sources/Core/NMInterfaceComponentContract.m",
        "Sources/Core/NMInterfaceVerificationStore.m",
        "Sources/Features/NMInterfaceHierarchyObserver.m",
        "Sources/Features/NMSettingsEntry.m",
        "Sources/Features/NMSettingsInlineEntry.m",
        "Sources/Settings/NMInterfaceVerificationViewController.m",
        "Sources/Settings/NMVisualReviewViewController.m",
    }
    if not required.issubset(paths) or len(paths) != len(set(paths)):
        raise RuntimeError("Missing or duplicated main-target simulator sources")
    return paths


HARNESS = "Tests/Simulator/NMVisualSimulator.m"


def compile_objects(tmp, compiler, target_flags, sources):
    """Warm the module cache once, then compile independent units in parallel.

    Keep a stable order for linking and never use an old object after failure.
    The source names may overlap across directories, so index object files.
    """
    if not sources or len(set(sources)) != len(sources) or HARNESS in sources:
        raise RuntimeError("Expected unique production sources without the test harness")
    objects = tmp / "objects"
    objects.mkdir()
    modules = tmp / "modules"
    modules.mkdir()
    units = [*sources, HARNESS]
    paths = [objects / f"{i:03d}-{Path(name).stem}.o" for i, name in enumerate(units)]
    flags = [*target_flags, "-fobjc-arc", "-fblocks", "-fmodules", f"-fmodules-cache-path={modules}"]
    workers = min(3, os.cpu_count() or 1, len(sources))
    start = time.monotonic()

    def compile_one(i):
        tick = time.monotonic()
        try:
            run(compiler, *flags, "-c", units[i], "-o", paths[i], timeout=150)
        except subprocess.TimeoutExpired as exc:
            raise RuntimeError(f"Clang timed out compiling {units[i]} after {exc.timeout}s") from exc
        except RuntimeError as exc:
            raise RuntimeError(f"Clang failed compiling {units[i]}") from exc
        if not paths[i].is_file() or not paths[i].stat().st_size:
            raise RuntimeError(f"No object produced for {units[i]}")
        return round(time.monotonic() - tick, 3)

    # The harness imports UIKit and the settings headers. Let one compiler
    # populate the Apple modules before other workers contend for their locks.
    print(f"Compiling {HARNESS} first; {workers} production workers", flush=True)
    timings = {HARNESS: compile_one(len(sources))}
    with ThreadPoolExecutor(max_workers=workers) as pool:
        jobs = {pool.submit(compile_one, i): name for i, name in enumerate(sources)}
        try:
            for completed, job in enumerate(as_completed(jobs), 1):
                timings[jobs[job]] = job.result()
                if completed % 10 == 0 or completed == len(sources):
                    elapsed = time.monotonic() - start
                    print(f"Compiled {completed}/{len(sources)} main sources in {elapsed:.1f}s", flush=True)
        except BaseException:
            for job in jobs:
                job.cancel()
            raise
    return paths, {
        "workers": workers, "productionSources": len(sources), "objectCount": len(paths),
        "compileSeconds": round(time.monotonic() - start, 3),
        "secondsBySource": dict(sorted(timings.items())),
    }


def build_app(tmp):
    app = tmp / (NAME + ".app")
    app.mkdir()
    with (app / "Info.plist").open("wb") as file:
        plistlib.dump({
            "CFBundleIdentifier": BUNDLE, "CFBundleExecutable": NAME,
            "CFBundleName": NAME, "CFBundlePackageType": "APPL",
            "CFBundleDisplayName": "NCM Visual Tests", "CFBundleVersion": "1",
            "CFBundleShortVersionString": "1.0", "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleSupportedPlatforms": ["iPhoneSimulator"],
            "LSRequiresIPhoneOS": True, "MinimumOSVersion": "15.0",
            "UIDeviceFamily": [1], "UILaunchScreen": {},
            "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"],
        }, file)
    sdk = run("xcrun", "--sdk", "iphonesimulator", "--show-sdk-path")
    compiler = run("xcrun", "--sdk", "iphonesimulator", "--find", "clang")
    target_flags = ["-target", f"{platform.machine()}-apple-ios15.0-simulator", "-isysroot", sdk]
    sources = production_sources()
    print(f"Building standalone simulator app from {len(sources)} main-target .m files", flush=True)
    paths, metrics = compile_objects(tmp, compiler, target_flags, sources)
    tick = time.monotonic()
    print(f"Linking {len(paths)} objects", flush=True)
    run(compiler, *target_flags, "-fobjc-arc", "-fblocks",
        "-framework", "UIKit", "-framework", "QuartzCore", "-framework", "Foundation",
        "-framework", "CoreGraphics", "-framework", "UniformTypeIdentifiers",
        "-framework", "CoreFoundation", *paths, "-o", app / NAME, timeout=120)
    run("codesign", "--force", "--sign", "-", "--timestamp=none", app)
    metrics["linkAndSignSeconds"] = round(time.monotonic() - tick, 3)
    return app, metrics


def validate_result(result):
    if result.get("status") != "passed" or result.get("stage") != "finished" or result.get("error"):
        raise RuntimeError(f"UIKit assertion failed at {result.get('stage')}: {result.get('error')}")
    stages = result.get("passed", [])
    required = {
        "touch delivery, clipping and 256 stable layouts",
        "in-turn switch edits and verification revocation",
        "layout reuse expires on the next main-queue turn",
        "material removed immediately before stop without layout",
        "real 60-second timer, without a preview controller",
        "bounded review book and independent restoration",
        "open review list, verify six rows and pending state",
        "return to six choices and restart after clear",
        "return without stale navigation or preference writes",
        "multiline status fits without a full reload",
        "accessibility size preserves switch layout and scrolling",
        "search dismissed before one matching navigation",
        "plugin navigation preserves all switches and approvals",
        "prepare a fresh component observation round",
        "present plugin via the normal settings entry",
        "open preview in isolated settings sheet",
        "select tab glass with no saved approval",
        "scoped verification opens with observation still off",
        "settings subtree excluded from sampling and material placement",
        "collect distinct instances without table false positives",
        "single tab sample stays read only in filtered view",
        "stable component requires explicit confirmation sheet",
        "review sheet cannot silently approve or start preview",
        "open full component list including unrelated roles",
        "full review groups and explicit observation reset",
        "reset prompt is non-destructive until confirmed",
        "stale observation generation and stale saved decisions rejected",
        "saved component remains revocable after reset and opt out",
        "prepare two independently approved tab classes",
        "offer a component picker for multiple confirmed classes",
        "picker lists only eligible classes plus an explicit group",
        "single target confirmation names only the chosen class",
        "dark target picker and explicit group selection",
        "group preview requires its own confirmation",
        "stale picker after reapproval cannot act on the same row",
        "start one class over a saved multi-effect baseline",
        "same role siblings masked and same class instances included",
        "scoped stop restores all saved classes and redacts share text",
        "local review identifies the specific class that was exercised",
        "detached target cannot borrow an attached sibling as evidence",
        "group action intentionally reopens both eligible classes",
        "approval withdrawal ends a group without reactivating siblings",
        "one remaining class takes direct confirmation route",
        "single approval alert and stale target handling",
        "background restores an exact-class trial",
        "finish target isolation without preference or ownership residue",
        "reset local review with both tab targets available",
        "record first class issue without granting a pass",
        "reopen picker with a prior verdict for only one target",
        "picker annotates only the tested class",
        "new class confirmation does not warn about another record",
        "active second target cannot inherit a white screen finding",
        "start group with only the first class attached",
        "partially mounted group cannot be marked normal",
        "open scoped comparison after partial group",
        "three adjoining records with independent scope and status",
        "pending action sheet explains missing class and blocks pass",
        "issue filter shows and shares only the older first result",
        "older class can be edited without replacing the latest group",
        "empty filter disables sharing without deleting other rows",
        "retest picker presents independent class and group histories",
        "group warning preserves previous individual outcomes",
        "admit exact group retest with the second target detached",
        "attach second class after the first successful group mount",
        "coverage refreshes while evidence remains mounted",
        "scoped review cleanup restores controls and native surfaces",
        "present exact settings tab with a populated table",
        "inline header preserves rows and opens exactly one plugin",
        "honor reclaimed header and schedule a replacement table",
        "preserve native header and both occupied slots",
        "collection inset survives host takeover and late list changes",
        "only one visible home bar is eligible without general sampling",
        "unapproved single test leaves ad switches unchanged",
        "singleton verification appears without observer opt in",
        "navigate to optional home glass",
        "request home glass through the real switch",
        "home alert dismissal saves no approval or preference",
        "confirm current home instance with observation disabled",
        "capsule material uses safe area and retains button hits",
        "release home glass without reverting a host repaint",
        "revoke live approval while glass remains requested",
        "home cleanup leaves no overlay or fabricated samples",
    }
    if not result.get("checks") or not required.issubset(stages) or len(set(stages)) != len(stages):
        raise RuntimeError(f"Incomplete or repeated UIKit stages, missing: {sorted(required - set(stages))}")
    if not 60 <= result.get("timeoutCheckedAfterSeconds", 0):
        raise RuntimeError("Real preview deadline was not exercised")
    burst = result.get("layoutBurst", {})
    if (burst.get("requested") != 256 or burst.get("stable", 0) < 256 or
            burst.get("reused", 0) < 255 or burst.get("policyChecks", 256) > 1):
        raise RuntimeError(f"Missing or regressed repeated layout counts: {burst}")


def wait_for_report(folder, output, model, runtime):
    start = time.monotonic()
    progress = folder / "progress.json"
    report = folder / "result.json"
    last = None
    while not report.is_file():
        if progress.is_file():
            current = json.loads(progress.read_text())["stage"]
            if current != last:
                print(f"UIKit: {current}", flush=True)
                last = current
        if time.monotonic() - start > 145:
            raise RuntimeError(f"Simulator test timed out, last stage: {last or 'launch'}")
        time.sleep(0.5)
    result = json.loads(report.read_text())
    result.update(model=model, runtime=runtime, commit=os.environ.get("GITHUB_SHA", "local"))
    print(json.dumps(result, ensure_ascii=False, indent=2), flush=True)
    output.mkdir(parents=True, exist_ok=True)
    (output / "result.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    if result.get("status") != "passed":
        # Only synthetic test surfaces, never the host app or its container.
        for name in (*SCREENS, "failed-stage.png"):
            capture = folder / name
            if capture.is_file():
                shutil.copyfile(capture, output / name)
    validate_result(result)
    for name in SCREENS:
        image = folder / name
        if not image.is_file() or not image.read_bytes().startswith(b"\x89PNG\r\n\x1a\n"):
            raise RuntimeError(f"Missing simulator capture: {name}")
        shutil.copyfile(image, output / name)
    print(f"UIKit simulator passed: {result['checks']} checks, {len(result['passed'])} stages")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    output = args.output
    output.mkdir(parents=True, exist_ok=True)
    phase = "select-runtime"
    evidence = {"commit": os.environ.get("GITHUB_SHA", "local")}
    started = time.monotonic()
    try:
        runtime, model = select_runtime()
        evidence.update(model=model, runtime=runtime)
        print(f"Fixture: {model}, {runtime}", flush=True)
        with tempfile.TemporaryDirectory(prefix="NMVisual-") as target:
            # CoreSimulator startup competes heavily with Clang on small
            # runners. A compiler error must not create or boot any device.
            phase = "build"
            app, metrics = build_app(Path(target))
            evidence.update(metrics)
            phase = "create"
            new_name = f"NCM-Visual-{uuid.uuid4().hex[:10]}"
            udid = str(uuid.UUID(sim("create", new_name, model, runtime))).upper()
            try:
                phase = "boot"
                boot = time.monotonic()
                sim("boot", udid)
                sim("bootstatus", udid, "-b", timeout=240)
                evidence["bootSeconds"] = round(time.monotonic() - boot, 3)
                phase = "install"
                sim("install", udid, app)
                data = Path(sim("get_app_container", udid, BUNDLE, "data")) / "Documents"
                phase = "launch"
                print(sim("launch", udid, BUNDLE), flush=True)
                phase = "assertions"
                wait_for_report(data, output, model, runtime)
                phase = "finished"
            finally:
                for command in ("shutdown", "delete"):
                    try:
                        sim(command, udid, timeout=40)
                    except (RuntimeError, subprocess.TimeoutExpired) as error:
                        print(f"Temporary simulator cleanup: {error}", flush=True)
    finally:
        evidence.update(phase=phase, totalSeconds=round(time.monotonic() - started, 3))
        (output / "build.json").write_text(json.dumps(evidence, indent=2) + "\n")
        print(f"Simulator phase: {phase}, total: {evidence['totalSeconds']}s", flush=True)


if __name__ == "__main__":
    main()
