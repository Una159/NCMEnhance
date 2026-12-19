"""Build and exercise the plugin UI in a throwaway iPhone simulator.

No third-party app, Logos source, device package, or user simulator is used.
Run on a Mac with Xcode and an installed iOS runtime:
    python3 Tests/Simulator/run_simulator.py --output /tmp/NCMEnhance-UIKit
"""
import argparse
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
SCREENS = ("interface-light.png", "interface-dark.png", "preview-options.png", "review-results.png")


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
        "Sources/Core/NMFeatureRegistry.m",
        "Sources/Core/NMVisualReview.m",
        "Sources/Settings/NMVisualReviewViewController.m",
    }
    if not required.issubset(paths) or len(paths) != len(set(paths)):
        raise RuntimeError("Missing or duplicated main-target simulator sources")
    return paths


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
    sources = production_sources()
    print(f"Building standalone simulator app from {len(sources)} main-target .m files", flush=True)
    run("xcrun", "--sdk", "iphonesimulator", "clang",
        "-target", f"{platform.machine()}-apple-ios15.0-simulator",
        "-isysroot", sdk, "-fobjc-arc", "-fblocks", "-fmodules",
        "-framework", "UIKit", "-framework", "QuartzCore", "-framework", "Foundation",
        "-framework", "CoreGraphics", "-framework", "UniformTypeIdentifiers",
        "-framework", "CoreFoundation", *sources, "Tests/Simulator/NMVisualSimulator.m",
        "-o", app / NAME, timeout=210)
    run("codesign", "--force", "--sign", "-", "--timestamp=none", app)
    return app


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
        if time.monotonic() - start > 125:
            raise RuntimeError(f"Simulator test timed out, last stage: {last or 'launch'}")
        time.sleep(0.5)
    result = json.loads(report.read_text())
    result.update(model=model, runtime=runtime, commit=os.environ.get("GITHUB_SHA", "local"))
    print(json.dumps(result, ensure_ascii=False, indent=2), flush=True)
    output.mkdir(parents=True, exist_ok=True)
    (output / "result.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    if result.get("status") != "passed" or not result.get("checks"):
        raise RuntimeError("UIKit assertions failed")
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
    runtime, model = select_runtime()
    print(f"Fixture: {model}, {runtime}", flush=True)
    with tempfile.TemporaryDirectory(prefix="NMVisual-") as target:
        new_name = f"NCM-Visual-{uuid.uuid4().hex[:10]}"
        udid = str(uuid.UUID(sim("create", new_name, model, runtime))).upper()
        try:
            sim("boot", udid)
            app = build_app(Path(target))
            sim("bootstatus", udid, "-b", timeout=195)
            sim("install", udid, app)
            data = Path(sim("get_app_container", udid, BUNDLE, "data")) / "Documents"
            print(sim("launch", udid, BUNDLE), flush=True)
            wait_for_report(data, args.output, model, runtime)
        finally:
            for command in ("shutdown", "delete"):
                try:
                    sim(command, udid, timeout=40)
                except (RuntimeError, subprocess.TimeoutExpired) as error:
                    print(f"Temporary simulator cleanup: {error}", flush=True)


if __name__ == "__main__":
    main()
