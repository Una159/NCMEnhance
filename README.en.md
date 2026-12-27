# NCMEnhance — iOS Interface & Experience Enhancements

[![Build](https://github.com/Una159/NCMEnhance/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/Una159/NCMEnhance/actions/workflows/build.yml) [![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

[简体中文](README.md) · **English**

NCMEnhance is an independent experience enhancement project for NetEase Cloud Music on iOS. It focuses on experience cleanup, interface appearance, settings personalization, and engineering diagnostics, emphasizing stable operation, existing interactions, opt-in behavior, and reversible changes.

Built with Objective-C, Logos, UIKit, and Theos. The project is in development and compatibility verification; experimental implementations are not presented as stable features.

## Features

### Experience

- Launch experience and presentation management for independent promotional surfaces.
- Separate controls for marketing pop-ups, feature prompts, and in-app notification prompts.
- Candidate coverage for home, feed, search, comments, podcast, and share surfaces; individual scenarios require device regression.
- Login, system permissions, payments, security prompts, and content access permissions are preserved. No membership unlocking, simulated rewards, or transaction-data modifications.

### Interface appearance

- Independent tab-bar and mini-player settings, including glass material, rounded corners, floating shadows, and appearance parameters.
- Background softening for full playback and optional material experiments for navigation, search, lists, and other localized components.
- Original interaction takes priority; the plugin is designed to restore its own changes when an effect is disabled.
- Native material and compatibility blur strategies are distinct. Compatibility blur is not native Liquid Glass; appearance requires device verification.

### Settings and personalization

- Categorized settings, global search, and dedicated detail pages.
- Adaptive light/dark appearance, dynamic row heights, and native-style navigation.
- Separate universal, light-mode, and dark-mode wallpaper selections, with universal fallback.
- Wallpaper blur, brightness, opacity, scale, position, panel material opacity, and continuous corner-radius adjustments.
- Draft, live preview, apply, cancel, and reset operations for plugin-panel appearance only.
- Embedded settings entry and fallback entry; first-display timing and consistency with the original settings interface remain acceptance priorities.

### Configuration and preview

- Configuration backup, import, export, and restore.
- Visual-parameter previews, component-effect review, preview records, and undo.
- Only confirmed configurations are applied; invalid inputs should not overwrite existing settings.
- Independent controls, with new optional features off by default. Updates do not automatically enable experiments.

### Diagnostics

- Runtime status, compatibility reports, self-checks, and event logs.
- Plugin-panel initialization, display, search, and table refresh measurements.
- Component-state review, visual verification, and a measurement grid for the plugin's own panel.
- User-initiated diagnostic export with summaries, events, and logs. Account and personal information are not required.
- Match counts, mount counts, and simulator screenshots are not substitutes for device-level visual acceptance.

## Development status

| Module | Status |
| --- | --- |
| Launch white-screen and lag issues | Device feedback received; regression required on subsequent builds |
| Launch and promotional cleanup | Device feedback for selected cases; new subcategories require individual verification |
| Embedded settings entry | Implemented with fallback; timing and visual consistency require further checking |
| Home tab-bar Liquid Glass | Implemented and covered by standalone UIKit verification; host appearance, layout, and original taps require device checks |
| Mini player and localized materials | Implemented or optional experiments; scenario-level verification pending |
| Plugin panel and wallpapers | UI, parameters, and persistence implemented; ongoing visual regression |
| Configuration and diagnostics | Implemented; ongoing accuracy and automated-test improvements |

Historical device feedback applies to the build and environment tested at that time, not automatically to the latest commit.

## Compatibility

| Item | Configuration |
| --- | --- |
| Package version | 0.1.2 · Development |
| Minimum deployment target | iOS 15.0 |
| CPU architectures | arm64 / arm64e |
| Build tools | Theos / Xcode |
| Default packaging scheme | Rootless |

The deployment target is a compiler setting, not a blanket compatibility promise. NetEase Cloud Music 9.6.43 (7886) with iOS 27.3 is a recorded device-test combination. Selected core scenarios have feedback while the settings entry and tab bar require further verification.

See the [compatibility matrix](Docs/COMPATIBILITY.md).

## Architecture

```text
NCMEnhance/
├── Sources/
│   ├── Core/       Configuration, registry, status, diagnostics
│   ├── Features/   Experience management and UI adaptation
│   └── Settings/   Settings, appearance, preview, diagnostics
├── Tests/          Unit tests, simulator and standalone UIKit regression
├── Docs/           Compatibility, experience modules, release policy
├── experimental/   Independent experimental modules
├── examples/       Examples
└── .github/        Automated builds and verification
```

Configuration, implementation, and presentation are maintained separately. Appearance policies are distinct from compatibility decisions, and optional components retain state and restoration paths. NaiWa is an independent experiment, not a main-plugin dependency.

## Builds and artifacts

[GitHub Actions](https://github.com/Una159/NCMEnhance/actions) provides commit-specific continuous integration records.

| Archive | Contents |
| --- | --- |
| `NCMEnhance-rootless` | Main project DEB |
| `NCMEnhance-injectable` | Main project dynamic library and corresponding configuration |
| `NaiWa-experimental-rootless` | Standalone experimental module DEB |
| `NCMEnhance-UIKit` | Standalone UIKit test results and screenshots (not an installation package) |

Compilation, packaging, and UIKit checks are separate tasks. An archived artifact does not mean all CI jobs or device tests have passed; check its commit and build number.

## Testing and releases

Verification combines unit tests, standalone UIKit simulator regression, and physical-device feedback:

- Configuration encoding, defaults, import/restore, and feature state.
- Settings navigation, search, Dynamic Type, and light/dark appearance.
- Independent visual controls, size changes, touch behavior, and restoration.
- Lifecycle, repeated interactions, performance, and diagnostic accuracy.

The standalone simulator uses self-contained synthetic interfaces, not the actual NetEase Cloud Music interface. Stable releases must pass compilation, static checks, runtime compatibility, launch stability, feature regression, performance, and release gates. See [release engineering](Docs/RELEASE.md).

## Known limitations and priorities

- Verify the embedded settings entry's display timing and consistency with the original interface.
- Prioritize the floating Liquid Glass home tab bar and original button interaction before expanding other components.
- Recheck wallpaper, corner-radius, and material appearance across light/dark modes and screen sizes.
- Correlate diagnostic records with actual onscreen behavior. Unknown components remain unverified.

## Documentation and feedback

- [Compatibility matrix](Docs/COMPATIBILITY.md)
- [Experience integration notes](Docs/AD_SURFACE_INTEGRATION.md)
- [Release engineering](Docs/RELEASE.md)
- [Standalone experiment](experimental/NaiWa/README.md)
- [Build history](https://github.com/Una159/NCMEnhance/actions)

When opening an [issue](https://github.com/Una159/NCMEnhance/issues), include the app version, iOS version, plugin build number, feature-toggle state, reproduction steps, and relevant diagnostics. Remove account information, tokens, and other personal data first.

## License and acknowledgements

[MIT License](LICENSE) · Maintained by Una159

The plugin-panel measurement component adapts MIT-licensed grid drawing from [DBDebugToolkit](https://github.com/dbukowski/DBDebugToolkit); its license notice is retained in the source.

NCMEnhance is an independent open-source project and is not affiliated with NetEase Cloud Music. It does not include the official client executable or music assets. All related trademarks belong to their respective owners.
