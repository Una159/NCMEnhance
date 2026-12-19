#import <UIKit/UIKit.h>
FOUNDATION_EXPORT void NMInterfaceVisualAdapterApply(UIView *view);
FOUNDATION_EXPORT void NMInterfaceVisualAdapterRefresh(UIView *view);
FOUNDATION_EXPORT void NMInterfaceVisualAdapterRestore(UIView *view);
// Coalesces a batch of switch edits. Only revisits active and approved views.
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
FOUNDATION_EXPORT BOOL NMInterfaceVisualPreviewStop(NSUInteger generation);
FOUNDATION_EXPORT NSDictionary *NMInterfaceVisualPreviewSnapshot(void);

// The review book is deliberately not part of the diagnostic dump. It is
// only used by the review UI and its explicit, limited share action.
FOUNDATION_EXPORT NSDictionary *NMInterfaceVisualReviewSnapshot(void);
FOUNDATION_EXPORT BOOL NMInterfaceVisualRecordFinding(
    NSString *finding, NSString *identifier, NSUInteger generation, NSUInteger revision);
FOUNDATION_EXPORT BOOL NMInterfaceVisualClearReviews(NSUInteger revision);
