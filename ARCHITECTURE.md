# NCMEnhance Architecture

Objective-C / Theos. The following is the target architecture, not a claim that migration is complete.

## Ownership

| Module | Responsibility |
| --- | --- |
| Core | Preferences, feature descriptors, shared contracts |
| App | Lifecycle composition and settings presentation |
| Native | Host-specific component adapters |
| Features | Independently reversible presentation enhancements |
| Settings | Native UIKit control center |
| Diagnostics | Explicitly requested inspection and reports |

Core must not depend on presentation controllers. Settings consumes feature descriptors and preferences rather than host implementation details. Diagnostics must not be required for ordinary settings navigation or rendering.

## Feature contract

Optional features default to disabled. Existing saved choices are retained. Settings access remains independent of optional features. Each visual feature owns its original-state restoration and must preserve original controls and navigation. Unsupported component structures retain the original presentation.

## Settings design

Use native navigation, reusable list cells, self-sizing rows, system colors, and independent feature categories. Keep engineering diagnostics separate from everyday controls. Expensive reports and self-checks are explicitly requested. Show version, contributors, license and source information in About.

## Migration

1. Establish module ownership and inventory existing dependencies.
2. Isolate settings presentation and preference access from diagnostic collection.
3. Separate lifecycle composition from feature implementation.
4. Consolidate independently reversible visual modules.
5. Validate compilation and packaging after each meaningful change.
6. Verify settings navigation and disabled-feature baseline on device before enabling features individually.

Existing source locations remain valid during incremental migration. Do not move files solely to match the target tree. Avoid combining broad runtime changes with settings redesign in one unvalidated release.

## Release gates

Compilation, packaging and on-device validation are separate outcomes. A successful build is not evidence of runtime correctness. White screens, navigation stalls, and persistent visual changes after disabling a feature block stable release.

## Current implementation: panel theme slice
A scoped plugin presentation base, local theme policy, draft editor and Lab routing extend the existing registry instead of replacing it. See DESIGN_SYSTEM.md and MODULE_CONTRACTS.md. Host-side glass geometry and native entry lifecycle remain under the existing adapters. Additional platform contracts and device verification are incremental work, not declared complete.
