#import <UIKit/UIKit.h>
FOUNDATION_EXPORT void NMInterfaceVisualAdapterApply(UIView *view);
FOUNDATION_EXPORT void NMInterfaceVisualAdapterRefresh(UIView *view);
FOUNDATION_EXPORT void NMInterfaceVisualAdapterRestore(UIView *view);
// Coalesces a batch of switch edits. Only revisits existing plugin state.
FOUNDATION_EXPORT void NMInterfaceVisualAdapterSettingsChanged(void);
FOUNDATION_EXPORT NSDictionary *NMInterfaceVisualAdapterSnapshot(void);
