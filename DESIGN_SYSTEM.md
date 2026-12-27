# NCMEnhance Design System

## Plugin settings
- Native UIKit plain tables, semantic foreground/background colors, system separators and Dynamic Type.
- Full-screen opaque navigation, an uncluttered home, and global search on the home only.
- No plugin wallpaper, glass panel background, custom card corners or theme editor. Historical theme preferences are read-only.
- Five destinations: ad settings, bottom-bar appearance, playback appearance, advanced settings and project information.
- Advanced settings owns diagnostics, configuration and one native debug menu. Layout measurement and single-feature tests are explicit actions; tests follow the same focused feature list as search.

## Host appearance
Host visual settings remain separate from plugin presentation. The focused development profile can expose and preview bottom-bar features, and retains the separate playback page. Other registered visual switches remain paused for compatibility. Preview does not persist switch changes, and native host controls must retain their own actions and accessibility.

## Verification
Source checks and compilation are distinct from UIKit simulator or device verification. Validate light/dark, large text, repeat navigation, active-search dismissal, menu reachability and preview restoration. On-device acceptance must confirm the actual bottom-bar and playback appearance without broken interaction or regression.
