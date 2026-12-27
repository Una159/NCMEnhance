# NCMEnhance

[![Build](https://github.com/Una159/NCMEnhance/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/Una159/NCMEnhance/actions/workflows/build.yml) [![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

[简体中文](README.md) · **English**

NCMEnhance is an independent experience enhancement and interface research project for NetEase Cloud Music on iOS, built with Objective-C, Logos, and Theos. Its design emphasizes preserving existing interactions, runtime stability, and reversible appearance adjustments.

## Features

| Module | Scope | Verification |
| --- | --- | --- |
| Experience | Launch and promotional presentation controls | Device feedback for selected cases; ongoing regression checks |
| Liquid Glass | Tab bar, mini player, and other localized interface materials | Implemented and simulator-tested; host appearance requires further device checks |
| Settings entry | Embedded settings entry and fallback entry | Implemented; initial display timing, placement, and compatibility require verification |
| Settings panel | Categorized search, light/dark appearance, customization, and layout measurement | Implemented; ongoing UI regression checks |
| Configuration | Import, export, preview, and restore | Implemented; covered by regression testing |
| Diagnostics | Runtime status, compatibility reports, and user-initiated diagnostic export | Implemented; diagnostic accuracy is under continued review |

New optional features are off by default to prevent unsolicited interface changes in unverified environments. Unrecognized components are not treated as verified targets.

## Compatibility

| Item | Configuration |
| --- | --- |
| Current package version | 0.1.2 (development) |
| Minimum deployment target | iOS 15.0 |
| CPU architectures | arm64 / arm64e |
| Build environment | Theos / Xcode |
| Default packaging scheme | Rootless |

The minimum deployment target is a compiler setting, not a guarantee of support for every device, iOS release, or NetEase Cloud Music version. See the [compatibility record](Docs/COMPATIBILITY.md) for tested combinations and outstanding checks.

## Project structure

```text
Sources/
├── Core/       Configuration, status, compatibility, diagnostics
├── Features/   Feature modules and interface adaptation
└── Settings/   Plugin settings, appearance, diagnostic panels
Tests/          Unit tests and standalone UIKit regression
Docs/           Compatibility and release engineering
experimental/  Standalone experimental modules
```

## Builds and releases

See [GitHub Actions](https://github.com/Una159/NCMEnhance/actions) for commit-specific build records and archived artifacts. Main-project and experimental artifacts are archived separately; diagnostic output is not a release package.

Compilation, simulator verification, and device regression are separate milestones. Stable versions must satisfy the [release quality gates](Docs/RELEASE.md). One successful build does not establish complete compatibility.

## Feedback

When opening an [issue](https://github.com/Una159/NCMEnhance/issues), include the NetEase Cloud Music version, iOS version, NCMEnhance version or build number, reproduction steps, and relevant diagnostics. Remove account information, tokens, and other personal data first.

## License

[MIT License](LICENSE) · Maintained by Una159

An independent open-source project, not affiliated with NetEase Cloud Music. NetEase Cloud Music and related trademarks belong to their respective owners.
