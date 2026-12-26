# NCMEnhance Design System
## Ownership
PanelThemePolicy defines bounded configuration values and valid local asset IDs; PanelTheme owns local image preparation, cache, backdrop and cell treatment. PanelThemeController edits a draft and applies through a compare-and-save transaction. All plugin table controllers inherit a scoped presentation base; host settings and host visual switches are not themed.
## Settings semantics
- Off by default; explicit draft preview, apply and cancel.
- Shared image with optional per-appearance overrides; photo picker accesses only explicitly picked items. Source files are downsampled to 1600 px and JPEG stored inside the app container, excluded from device backup. No cloud upload.
- Brightness is a tint overlay; blur is a system material blend, not a numeric blur radius. Cards use semantic translucent surfaces, not a separate native glass effect for every cell. Sample reports native vs compatible material using existing renderer.
- Continuous preview radius 12–36 pt; opacity floor 0.55 for card readability. Align with native navigation and system accessibility semantics.
- Existing switch-only export does not include wallpaper images or theme parameters; no misleading backup claims.
## Verification
Foundation policy tests check defaults, bounds, invalid paths and appearance fallback. CI packaging proves compilation; only real device tests confirm visibility, image cropping, transitions and performance. Test off/on, cancellation, applying, light/dark, re-entry, search empty state, reset, memory pressure and all secondary pages. Existing host visual/advertising code is not altered.
