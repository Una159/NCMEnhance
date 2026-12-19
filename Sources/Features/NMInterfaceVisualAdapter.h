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
// Start/stop use the generation from the UI's last snapshot (initially zero).
FOUNDATION_EXPORT NSNotificationName const NMVisualPreviewDidChangeNotification;
FOUNDATION_EXPORT BOOL NMInterfaceVisualPreviewStart(NSString *identifier, NSUInteger generation);
FOUNDATION_EXPORT BOOL NMInterfaceVisualPreviewStop(NSUInteger generation);
FOUNDATION_EXPORT NSDictionary *NMInterfaceVisualPreviewSnapshot(void);
