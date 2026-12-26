# Module contracts
## Feature registry and lifecycle
Use existing NMFeatureRegistry feature identifiers and preferences. Do not rename identifiers or auto-enable optional changes. Availability is class/configuration evidence, not acceptance. Ready routes to the normal group; observed/unavailable route to the Lab unless the item is an explicit diagnostic. All remain searchable. User-confirmed functionality is subject to device validation.
## Presentation
Only plugin-owned controllers inherit NMPanelTableController. No UIKit global hooks. Theme state is local; draft changes are reversible until apply. Restore the prior background and cell configuration when disabled.
## Host integration
Require a validated owner and model, idempotent mount, explicit ownership, bounded work, and restoration if a host reclaims ownership. Existing inline RN entry remains independent; settings access is default-on and existing switches are preserved.
## Gates
Policy tests, existing CI tests, compiler/linker, verified DEB/DYLIB, then real device checklist. Never mark a feature accepted based solely on build, class presence, or mount count.
