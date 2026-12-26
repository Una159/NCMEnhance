"""Build and exercise the plugin UI in a throwaway iPhone simulator.

No third-party app, Logos source, device package, or user simulator is used.
Run on a Mac with Xcode and an installed iOS runtime:
    python3 Tests/Simulator/run_simulator.py --output /tmp/NCMEnhance-UIKit
"""
import argparse
from contextlib import contextmanager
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
GLASS_SCREENS = ("bar-editor-light.png", "bar-editor-dark.png", "bar-materials.png")
SIMULATOR_INSTALL_TIMEOUT = 300
DISPLAY_MODES = ("standard", "clear", "blur", "compatible", "compatible-clear", "player-clear", "player-blur",
                 "compatible-dark", "automatic", "automatic-dark")
GLASS_STAGES = {
    "style geometry remains bounded with extreme insets",
    "open interface for the home bar editor",
    "open bar appearance without granting a component",
    "draft drives the real material without saving sliders",
    "light editor renders the default style",
    "dark editor preserves the draft until back",
    "leaving the bar editor discards the draft",
    "saving appearance is independent of all switches",
    "prepare independent tab and playbar materials",
    "both mounted effects must agree with the selected runtime",
    "change only the home bar to clear",
    "clear glass retains the same hit areas",
    "force home blur while preserving playbar glass",
    "confirm home blur and playbar isolation",
    "select compatible rendering for both bars",
    "compatible rendering preserves both controls",
    "select thinner home material only",
    "compatible clear keeps the mini player unchanged",
    "set the mini player to clear independently",
    "sample clear mini and unchanged home",
    "force blur on the mini player alone",
    "sample blurred mini and unchanged home",
    "request native glass on the mini player alone",
    "verify independent renderer and restore compatible mini",
    "switch compatible bars to dark appearance",
    "sample dark compatible bars",
    "return both bars to automatic rendering",
    "verify automatic selection on both bars",
    "switch automatic bars to dark appearance",
    "sample dark automatic bars",
    "return to default material and geometry",
    "in-place style update preserves overlays and playback controls",
    "transparency refresh reuses the same two surfaces",
    "appearance cleanup restores the original host fill",
    "protect artwork and interactive playbar children",
    "relinquish repainted decorative fill without reverting it",
}
SCREENS = (
    *GLASS_SCREENS,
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


def select_runtime(minimum=15):
    entries = json.loads(sim("list", "runtimes", "-j"))["runtimes"]
    devices = json.loads(sim("list", "devices", "-j"))["devices"]
    sdk = run("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version")
    choices = []
    for item in entries:
        identifier = item["identifier"]
        if not item.get("isAvailable") or ".iOS-" not in identifier:
            continue
        version = tuple(int(part) for part in item["version"].split("."))
        if version[0] < minimum:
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


def runtime_major(runtime):
    match = re.search(r"\.iOS-(\d+)(?:-|$)", runtime)
    return int(match.group(1)) if match else 0


@contextmanager
def simulator_tools(developer):
    """Only this process and its simctl subprocesses use the alternate Xcode."""
    original = os.environ.get("DEVELOPER_DIR")
    try:
        if developer is not None:
            os.environ["DEVELOPER_DIR"] = str(developer)
        yield
    finally:
        if original is None:
            os.environ.pop("DEVELOPER_DIR", None)
        else:
            os.environ["DEVELOPER_DIR"] = original


def glass_toolchains(applications=Path("/Applications")):
    # Stable Xcode bundles only. Deduplicate the hosted image's symlinks.
    bundles = {}
    for path in applications.glob("Xcode*.app"):
        match = re.fullmatch(r"Xcode[_-](\d+(?:\.\d+)*)\.app", path.name)
        if not match:
            continue
        version = tuple(map(int, match.group(1).split(".")))
        developer = (path / "Contents" / "Developer").resolve()
        if version[0] >= 26 and developer.is_dir():
            bundles[developer] = max(bundles.get(developer, ()), version)
    return sorted(bundles, key=bundles.get, reverse=True)


def find_glass_runtime():
    # Prefer the matching newer simctl. The default developer directory can
    # also see a compatible runtime on machines with a single Xcode.app.
    for developer in [*glass_toolchains(), None]:
        try:
            with simulator_tools(developer):
                runtime, model = select_runtime(minimum=26)
            if runtime_major(runtime) >= 26:
                return developer, runtime, model
        except (RuntimeError, subprocess.TimeoutExpired, json.JSONDecodeError) as error:
            print(f"Simulator inventory ({developer or 'default'}): {error}", flush=True)
    return None


def production_sources():
    # Match only the Objective-C files compiled into the main target. Exclude
    # the host entry point, experimental target, and all third-party binaries.
    makefile = (ROOT / "Makefile").read_text()
    block = makefile.split("NeteaseCloudMusicTweak_FILES =", 1)[1].split("\n\n", 1)[0]
    paths = re.findall(r"Sources/(?:Core|Features|Settings)/[a-zA-Z0-9_]+\.m\b", block)
    required = {
        "Sources/Features/NMInterfaceVisualAdapter.m",
        "Sources/Features/NMStrongGlassAdapter.m",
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
        "Sources/Settings/NMHomeBarStyleViewController.m",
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
    # The standalone clang build does not run Xcode's plist processing.
    # Copy the SDK of the linked host into its bundle just as Xcode does.
    sdk_version = run("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version")
    if not re.fullmatch(r"[0-9]{1,3}(?:\.[0-9]{1,3}){0,2}", sdk_version):
        raise RuntimeError(f"Unrecognized simulator SDK: {sdk_version!r}")
    with (app / "Info.plist").open("wb") as file:
        plistlib.dump({
            "DTSDKName": "iphonesimulator" + sdk_version,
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
        "-framework", "CoreFoundation", "-framework", "Metal", "-framework", "PhotosUI", "-framework", "ImageIO", *paths, "-o", app / NAME, timeout=120)
    run("codesign", "--force", "--sign", "-", "--timestamp=none", app)
    metrics["linkAndSignSeconds"] = round(time.monotonic() - tick, 3)
    metrics["hostSDK"] = "iphonesimulator" + sdk_version
    return app, metrics


def validate_result(result):
    if result.get("status") != "passed" or result.get("stage") != "finished" or result.get("error"):
        raise RuntimeError(f"UIKit assertion failed at {result.get('stage')}: {result.get('error')}")
    stages = result.get("passed", [])
    required = {
        *GLASS_STAGES,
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
        "rejected restoration sheet offers no direct approval",
        "unobserved rejected component restores without enabling effects",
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
        "present RN settings fixture and settle navigation",
        "RN settings entry preserves nonzero native insets",
        "prepare live host components before opt in",
        "discover already attached media without approving any class",
        "all six saved effects use exact live host roles",
        "ambiguous media transition suspends both matching views",
        "floating media resumes and respects explicit refusal",
        "rejected floating media stays off with saved switches on",
        "live host cleanup keeps ads and original controls",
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
        "strong glass independent compatibility and visible recovery",
    }
    if not result.get("checks") or not required.issubset(stages) or len(set(stages)) != len(stages):
        raise RuntimeError(f"Incomplete or repeated UIKit stages, missing: {sorted(required - set(stages))}")
    if not 60 <= result.get("timeoutCheckedAfterSeconds", 0):
        raise RuntimeError("Real preview deadline was not exercised")
    burst = result.get("layoutBurst", {})
    if (burst.get("requested") != 256 or burst.get("stable", 0) < 256 or
            burst.get("reused", 0) < 255 or burst.get("policyChecks", 256) > 1):
        raise RuntimeError(f"Missing or regressed repeated layout counts: {burst}")


EDITOR_ROUTES = {
    "style geometry remains bounded with extreme insets": ("NMEnhanceSettingsController", 1, False),
    "open interface for the home bar editor": ("NMEnhanceSettingsController", 2, False),
    "open bar appearance without granting a component": ("NMHomeBarStyleViewController", 3, False),
    "dark editor preserves the draft until back": ("NMEnhanceSettingsController", 2, False),
    "leaving the bar editor discards the draft": ("NMHomeBarStyleViewController", 3, False),
    "saving appearance is independent of all switches": ("NMEnhanceSettingsController", 2, False),
}
SEARCH_ROUTES = {
    "present RN settings fixture and settle navigation": ("NMRCTPageViewController", 1, False),
    "start real home search": ("NMEnhanceSettingsController", 1, True),
    "select a search result twice with a different pending query": ("NMInterfaceVerificationViewController", 2, False),
}


def validate_navigation(result, glass_only):
    expected = EDITOR_ROUTES if glass_only else {**EDITOR_ROUTES, **SEARCH_ROUTES}
    observed = result.get("navigationChecks")
    if not isinstance(observed, dict) or set(observed) != set(expected):
        raise RuntimeError("Incomplete navigation evidence")
    for stage, (controller, depth, search) in expected.items():
        actual = observed[stage]
        if (not isinstance(actual, dict) or actual.get("controller") != controller
                or type(actual.get("depth")) is not int or actual["depth"] != depth
                or actual.get("search") is not search or type(actual.get("seconds")) not in (int, float)
                or not 0 <= actual["seconds"] < 8):
            raise RuntimeError(f"Navigation did not settle after {stage}: {actual}")


def validate_bar_evidence(result, glass_only=False):
    stages = result.get("passed", [])
    if (result.get("status") != "passed" or result.get("stage") != "finished" or result.get("error")
            or result.get("glassOnly") is not glass_only or not result.get("checks")
            or not GLASS_STAGES.issubset(stages) or len(set(stages)) != len(stages)):
        raise RuntimeError(f"Incomplete bar test at {result.get('stage')}: {result.get('error')}")
    version = str(result.get("systemVersion", "")).split(".")[0]
    major = runtime_major(result.get("runtime", ""))
    evidence = result.get("barEvidence") or {}
    reduced = evidence.get("reducedTransparency")
    if version != str(major) or major < 15 or not isinstance(reduced, bool):
        raise RuntimeError("Runtime and reported device version disagree or policy is missing")
    native = major >= 26 and not reduced
    if glass_only and not native:
        raise RuntimeError("A blur fallback cannot pass native glass verification")
    if (evidence.get("native") is not native or not evidence.get("tabClass")
            or not evidence.get("playbarClass") or evidence.get("nativeGlassMounted") != (2 if native else 0)
            or evidence.get("blurMounted") != (0 if native else 2)):
        raise RuntimeError(f"Wrong live bar materials on iOS {version}: {evidence}")
    return native


def capture_display(folder, output, udid, captured):
    request = folder / "display.json"
    if not request.is_file():
        return
    mode = json.loads(request.read_text()).get("name")
    if mode not in DISPLAY_MODES:
        raise RuntimeError("Unknown simulator display request")
    if mode in captured:
        return
    # Screenshots are always of the temporary UUID created by run_fixture.
    # No default device, user window, or file path supplied by the app.
    if str(uuid.UUID(udid)).upper() != udid or mode != DISPLAY_MODES[len(captured)]:
        raise RuntimeError("Unexpected simulator or display sequence")
    image = output / f"display-{mode}.png"
    time.sleep(0.35)
    with tempfile.TemporaryDirectory(prefix="NMDisplay-") as folder_name:
        fresh = Path(folder_name) / "display.png"
        sim("io", udid, "screenshot", fresh, timeout=20)
        if not fresh.is_file() or not fresh.read_bytes().startswith(b"\x89PNG\r\n\x1a\n"):
            raise RuntimeError(f"Missing live simulator capture for {mode}")
        shutil.copyfile(fresh, image)
        # Atomically return the exact archived pixels to the still-running
        # disposable fixture. It knows where its live material frames are.
        pending = folder / f"{mode}.pending"
        shutil.copyfile(fresh, pending)
        pending.replace(folder / f"{mode}.captured")
    captured.add(mode)
    print(f"Captured live simulator display: {mode}", flush=True)


def display_contrast(samples):
    """Measure the warm-to-cool change across the fixture gradient.

    A flat white/black fill and a uniform tint all score zero. Keep the
    actual triplets as well: contrast alone cannot establish refraction.
    """
    if not isinstance(samples, dict) or set(samples) != set(DISPLAY_MODES):
        return {}
    result = {}
    for mode, bars in samples.items():
        if not isinstance(bars, dict) or set(bars) != {"tab", "playbar"}:
            return {}
        result[mode] = {}
        for name, points in bars.items():
            if (not isinstance(points, list) or len(points) != 3 or
                    any(not isinstance(point, list) or len(point) != 3 or
                        any(type(c) is not int or not 0 <= c <= 255 for c in point) for point in points)):
                return {}
            left, _, right = points
            result[mode][name] = (left[0] - left[2]) - (right[0] - right[2])
    return result


def validate_display(result):
    values = result.get("displayContrast")
    if not values:
        raise RuntimeError("Invalid or incomplete live pixel samples")
    auto = result.get("automaticEvidence") or {}
    tag = re.fullmatch(r"iphonesimulator([0-9]{1,3})(?:\.[0-9]{1,3}){0,2}", str(auto.get("hostSDK", "")))
    if (not tag or type(auto.get("sdk")) is not int or int(tag[1]) != auto["sdk"] // 10000
            or type(auto.get("native")) is not bool or type(auto.get("metal")) is not bool
            or not auto.get("tabClass") or not auto.get("playbarClass")):
        raise RuntimeError(f"Invalid automatic rendering evidence: {auto}")
    expected = "no-metal=2" if not auto["metal"] else "legacy-host-sdk=2" if int(tag[1]) < 26 else "native=2"
    if auto.get("materials") != expected or auto["native"] != (expected == "native=2"):
        raise RuntimeError(f"Unexpected automatic rendering evidence: {auto}")
    # The forced glass controls can be opaque even with two UIGlassEffect
    # instances. Keep this visible in the report and require an effective
    # automatic path, both compatibility styles and the explicit blur control.
    for mode in DISPLAY_MODES:
        for name in ("tab", "playbar"):
            if values[mode][name] >= 5:
                continue
            if mode in ("standard", "clear") or (mode == "blur" and name == "playbar"):
                print(f"::warning::Forced native {mode} {name} shows no gradient", flush=True)
                continue
            raise RuntimeError(f"Flat or reversed gradient in {mode} {name}: {values[mode]}")
    samples = result["displaySamples"]

    def distance(first, second, name):
        return max(abs(a - b) for p, q in zip(samples[first][name], samples[second][name])
                   for a, b in zip(p, q))

    if distance("compatible", "compatible-clear", "tab") < 4:
        raise RuntimeError("Compatible clear looks identical to standard")
    if distance("compatible", "compatible-clear", "playbar") > 4:
        raise RuntimeError("Home-only material change affected playbar pixels")
    if not auto["native"]:
        for name in ("tab", "playbar"):
            if distance("compatible", "automatic", name) > 4:
                raise RuntimeError(f"Automatic fallback differs from compatible standard on {name}")
    for mode in ("player-clear", "player-blur"):
        if distance("compatible-clear", mode, "tab") > 4:
            raise RuntimeError(f"{mode} affected home pixels")
        if distance("compatible-clear", mode, "playbar") < 4:
            raise RuntimeError(f"{mode} looks identical to standard mini player")
    if distance("player-clear", "player-blur", "playbar") < 4:
        raise RuntimeError("Mini player clear and blur look identical")
    for light, dark in (("compatible-clear", "compatible-dark"), ("automatic", "automatic-dark")):
        for name in ("tab", "playbar"):
            if distance(light, dark, name) < 4:
                raise RuntimeError(f"Dark appearance did not update {light} {name}")


def wait_for_report(folder, output, model, runtime, glass_only=False, display_udid=None):
    start = time.monotonic()
    progress = folder / "progress.json"
    report = folder / "result.json"
    last = None
    captured = set()
    while not report.is_file():
        if display_udid:
            capture_display(folder, output, display_udid, captured)
        if progress.is_file():
            current = json.loads(progress.read_text())["stage"]
            if current != last:
                print(f"UIKit: {current}", flush=True)
                last = current
        if time.monotonic() - start > (100 if glass_only else 185):
            raise RuntimeError(f"Simulator test timed out, last stage: {last or 'launch'}")
        time.sleep(0.5)
    result = json.loads(report.read_text())
    result.update(model=model, runtime=runtime, commit=os.environ.get("GITHUB_SHA", "local"))
    result["displayCaptures"] = [mode for mode in DISPLAY_MODES if mode in captured]
    if display_udid:
        result["displayContrast"] = display_contrast(result.get("displaySamples"))
    print(json.dumps(result, ensure_ascii=False, indent=2), flush=True)
    output.mkdir(parents=True, exist_ok=True)
    prefix = "native-" if glass_only else ""
    screens = GLASS_SCREENS if glass_only else SCREENS
    (output / (prefix + "result.json")).write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    try:
        if not glass_only:
            validate_result(result)
        native = validate_bar_evidence(result, glass_only)
        validate_navigation(result, glass_only)
        if display_udid and captured != set(DISPLAY_MODES):
            raise RuntimeError("Missing live material comparisons")
        if display_udid:
            validate_display(result)
    except RuntimeError:
        # Only synthetic test surfaces, never the host app or its container.
        for name in (*screens, "failed-stage.png"):
            capture = folder / name
            if capture.is_file():
                shutil.copyfile(capture, output / (prefix + name))
        raise
    for name in screens:
        image = folder / name
        if not image.is_file() or not image.read_bytes().startswith(b"\x89PNG\r\n\x1a\n"):
            raise RuntimeError(f"Missing simulator capture: {name}")
        shutil.copyfile(image, output / (prefix + name))
    print(f"UIKit simulator passed: {result['checks']} checks, {len(result['passed'])} stages")
    return native


class LauncherTimeout(RuntimeError):
    """simctl did not acknowledge launch and the fixture never reached main."""


@contextmanager
def launched_fixture(udid, flags, folder, attempt, timeout=150):
    # Wait for the fixture itself. A blocking communicate() on the launcher's
    # stdout can miss the fixture's 30-second live screenshot handshake.
    entry = folder / "launch.json"
    signals = [folder / name for name in ("progress.json", "result.json")]
    if any(path.exists() for path in (entry, *signals)):
        raise RuntimeError("Unexpected test output in a fresh simulator container")
    started = time.monotonic()
    process = subprocess.Popen(["xcrun", "simctl", "launch", udid, BUNDLE, *flags], cwd=ROOT)
    try:
        while True:
            code = process.poll()
            elapsed = time.monotonic() - started
            attempt.update(seconds=round(elapsed, 3), enteredMain=entry.is_file(), launcherExit=code)
            if code not in (None, 0):
                attempt["status"] = "command-failed"
                raise RuntimeError(f"simctl launch failed ({code})")
            if any(path.is_file() for path in signals):
                attempt["status"] = "fixture-ready"
                print(f"UIKit fixture ready in {elapsed:.1f}s (launcher exit: {code})", flush=True)
                break
            if elapsed >= timeout:
                # Only an unacknowledged launch is eligible for a fresh device.
                # A failed assertion, crash after main, or UI stall stays a failure.
                if code is None and not attempt["enteredMain"]:
                    attempt["status"] = "launcher-timeout"
                    raise LauncherTimeout(f"No simctl acknowledgement or fixture entry in {timeout}s")
                attempt["status"] = "fixture-timeout"
                raise RuntimeError(f"No UIKit test progress within {timeout}s of launch")
            time.sleep(0.25)
        yield
        if process.poll() not in (None, 0):
            attempt["status"] = "command-failed"
            raise RuntimeError(f"simctl launch failed ({process.returncode})")
    finally:
        # The fixture is an independent process inside the disposable device.
        # Reap only our command-line client after reading the real test report.
        if process.poll() is None:
            process.kill()
            process.wait(timeout=10)
            attempt["launcherReaped"] = True


def run_fixture(app, output, runtime, model, evidence, glass_only=False):
    evidence["launchAttempts"] = []
    for index in range(2):
        try:
            return run_on_new_device(app, output, runtime, model, evidence, glass_only)
        except LauncherTimeout as error:
            if index:
                raise
            print(f"::warning::{error}. Retrying once on a fresh simulator.", flush=True)


def run_on_new_device(app, output, runtime, model, evidence, glass_only):
    evidence.update(phase="create", runtime=runtime, model=model)
    new_name = f"NCM-Visual-{uuid.uuid4().hex[:10]}"
    udid = str(uuid.UUID(sim("create", new_name, model, runtime))).upper()
    try:
        evidence["phase"] = "boot"
        boot = time.monotonic()
        sim("boot", udid)
        sim("bootstatus", udid, "-b", timeout=240)
        evidence.update(bootSeconds=round(time.monotonic() - boot, 3), phase="install")
        sim("install", udid, app, timeout=SIMULATOR_INSTALL_TIMEOUT)
        data = Path(sim("get_app_container", udid, BUNDLE, "data")) / "Documents"
        evidence["phase"] = "launch"
        flags = ["--nm-native-glass"] if glass_only else []
        display_udid = udid if runtime_major(runtime) >= 26 else None
        if display_udid:
            flags.append("--nm-display")
        attempt = {"bootSeconds": evidence["bootSeconds"]}
        evidence["launchAttempts"].append(attempt)
        print(f"Launching {runtime} after {attempt['bootSeconds']}s boot", flush=True)
        with launched_fixture(udid, flags, data, attempt):
            evidence["phase"] = "assertions"
            native = wait_for_report(data, output, model, runtime, glass_only, display_udid)
        evidence.update(phase="finished", material="glass" if native else "blur")
        return native
    finally:
        for command in ("shutdown", "delete"):
            try:
                sim(command, udid, timeout=40)
            except (RuntimeError, subprocess.TimeoutExpired) as error:
                print(f"Temporary simulator cleanup: {error}", flush=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--require-native", action="store_true",
                        help="Fail if no installed runtime can exercise UIGlassEffect")
    args = parser.parse_args()
    output = args.output
    output.mkdir(parents=True, exist_ok=True)
    evidence = {"commit": os.environ.get("GITHUB_SHA", "local"), "phase": "select-runtime",
                "nativeVerification": "not-run"}
    started = time.monotonic()
    try:
        runtime, model = select_runtime()
        evidence.update(model=model, runtime=runtime)
        print(f"Fixture: {model}, {runtime}", flush=True)
        with tempfile.TemporaryDirectory(prefix="NMVisual-") as target:
            # Compile once with the same toolchain as the main build. Reuse
            # that signed app to exercise dynamic availability on a newer OS.
            evidence["phase"] = "build"
            app, metrics = build_app(Path(target))
            evidence.update(metrics)
            if run_fixture(app, output, runtime, model, evidence):
                evidence["nativeVerification"] = "primary"
            else:
                evidence["phase"] = "select-native-runtime"
                extra = find_glass_runtime()
                if extra is None:
                    evidence["nativeVerification"] = "unavailable"
                    message = "Native Liquid Glass unverified. No iOS 26+ simulator runtime found."
                    if args.require_native:
                        raise RuntimeError(message)
                    print(f"::warning::{message}", flush=True)
                else:
                    developer, extra_runtime, extra_model = extra
                    evidence["phase"] = "native-glass"
                    evidence["nativeRun"] = {"tools": str(developer or "default")}
                    print(f"Glass: {extra_model}, {extra_runtime} with {developer or 'default'}", flush=True)
                    with simulator_tools(developer):
                        if not run_fixture(app, output, extra_runtime, extra_model, evidence["nativeRun"], True):
                            raise RuntimeError("Native run did not demonstrate liquid glass")
                    evidence["nativeVerification"] = "secondary"
            evidence["phase"] = "finished"
    finally:
        evidence["totalSeconds"] = round(time.monotonic() - started, 3)
        (output / "build.json").write_text(json.dumps(evidence, indent=2) + "\n")
        print(f"Simulator phase: {evidence['phase']}, total: {evidence['totalSeconds']}s", flush=True)


if __name__ == "__main__":
    main()
