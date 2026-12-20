#import <UIKit/UIKit.h>

// Read-only, process-local evidence. Safe to export off the main thread.
FOUNDATION_EXPORT NSDictionary *NMInterfaceHierarchySnapshot(void);

// All view access and edits below are confined to the main thread.
FOUNDATION_EXPORT void NMInterfaceHierarchyMarkSettingsRoot(UIView *root);
FOUNDATION_EXPORT BOOL NMInterfaceHierarchyIsSettingsView(UIView *view);
FOUNDATION_EXPORT void NMInterfaceHierarchyObserveView(UIView *view);
FOUNDATION_EXPORT NSArray<UIView *> *NMInterfaceHierarchyLiveSamples(void);
// Reject a stale destructive action if even one new instance was counted.
FOUNDATION_EXPORT BOOL NMInterfaceHierarchyClearObservations(NSUInteger expectedRevision);
