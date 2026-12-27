#import <UIKit/UIKit.h>
#import "../Core/NMPreferences.h"

// The editor renders a private sample with exactly the geometry and
// material used on an approved home bar. No sample enters the live index.
typedef struct {
    CGRect frame;
    CGFloat radius;
} NMHomeBarLayout;
FOUNDATION_EXPORT NMHomeBarLayout NMHomeBarLayoutForBounds(CGRect bounds, CGFloat safeBottom, NMHomeBarStyle style);
// Extend the capsule only as necessary to cover visible button artwork.
// Control frames, hit targets and the system gesture area are unchanged.
FOUNDATION_EXPORT NMHomeBarLayout NMHomeBarLayoutIncludingVisualBounds(CGRect bounds, CGFloat safeBottom,
    NMHomeBarStyle style, CGRect visuals);
FOUNDATION_EXPORT NMHomeBarLayout NMHomeBarLayoutForLiveControls(UIView *bar, CGRect bounds, NMHomeBarStyle style);
// Count occupied navigation slots and exact home-tab captions, without exporting text.
FOUNDATION_EXPORT NSUInteger NMHomeBarLiveControlCount(UIView *bar, CGRect bounds, NSUInteger *homeCaptions);
FOUNDATION_EXPORT void NMHomeBarRecordGeometry(UIView *bar, CGRect bounds, NMHomeBarStyle style,
    UIVisualEffectView *material, NSString *rendererReason);
FOUNDATION_EXPORT NSDictionary *NMHomeBarLastGeometryReport(void);
// Reasons describe how an effect was chosen. Only the simulator test
// measures rendered pixels, and only on its own synthetic surfaces.
FOUNDATION_EXPORT UIVisualEffect *NMCreateBarMaterial(NMBarMaterialMode mode, NMBarRenderer renderer,
                                                      NSString **reason);
FOUNDATION_EXPORT BOOL NMIsLiquidGlass(UIVisualEffect *effect);
FOUNDATION_EXPORT void NMInterfaceHomeBarStyleChanged(void);
FOUNDATION_EXPORT void NMInterfaceVisualAdapterApply(UIView *view);
FOUNDATION_EXPORT void NMInterfaceVisualAdapterRefresh(UIView *view);
FOUNDATION_EXPORT void NMInterfaceVisualAdapterRestore(UIView *view);
// Catch views created before the switch was enabled, including containers
// that never forward their UIView attachment callback.
FOUNDATION_EXPORT void NMInterfaceVisualAdapterHostAppeared(UIViewController *host);
// Coalesces a batch of switch edits.
FOUNDATION_EXPORT void NMInterfaceVisualAdapterSettingsChanged(void);
// A newly approved class can also use the opt-in observer's live samples.
FOUNDATION_EXPORT void NMInterfaceVisualAdapterApprovalsChanged(void);
// Live measurements are captured on the main thread, not by export workers.
FOUNDATION_EXPORT NSDictionary *NMInterfaceVisualAdapterSnapshot(void);

// The preview is scoped to this process, never to the saved configuration.
// Start with the generation from the review snapshot, including after a
// clear; stop using the live preview generation.
FOUNDATION_EXPORT NSNotificationName const NMVisualPreviewDidChangeNotification;
FOUNDATION_EXPORT BOOL NMInterfaceVisualPreviewStart(NSString *identifier, NSUInteger generation);
@class NMVisualPreviewSelection;
// Recheck the exact choice the user saw. No fallback from one stale class
// to the other approved classes of the same role.
FOUNDATION_EXPORT NMVisualPreviewSelection *NMInterfaceVisualPreviewChoices(NSString *identifier);
FOUNDATION_EXPORT BOOL NMInterfaceVisualPreviewChoicesCurrent(NMVisualPreviewSelection *selection);
FOUNDATION_EXPORT BOOL NMInterfaceVisualPreviewStartChoice(NMVisualPreviewSelection *selection, NSString *targetClass);
FOUNDATION_EXPORT BOOL NMInterfaceVisualPreviewStop(NSUInteger generation);
FOUNDATION_EXPORT NSDictionary *NMInterfaceVisualPreviewSnapshot(void);

// The review book is deliberately not part of the diagnostic dump. It is
// only used by the review UI and its explicit, limited share action.
FOUNDATION_EXPORT NSDictionary *NMInterfaceVisualReviewSnapshot(void);
FOUNDATION_EXPORT BOOL NMInterfaceVisualRecordFinding(
    NSString *finding, NSString *identifier, NSUInteger generation, NSUInteger revision);
FOUNDATION_EXPORT BOOL NMInterfaceVisualClearReviews(NSUInteger revision);
