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

// The app can reuse one home bar for its entire lifetime. This weak attachment
// index is separate from opt-in sampling and cannot grant an approval.
FOUNDATION_EXPORT BOOL NMIsHomeTabBar(UIView *view);
FOUNDATION_EXPORT void NMHomeTabBarTrackAttachment(UIView *view);
FOUNDATION_EXPORT NSNumber *NMHomeTabBarTicket(void);
FOUNDATION_EXPORT NSArray<UIView *> *NMHomeTabBarAttachments(void);
FOUNDATION_EXPORT BOOL NMHomeTabBarFitsWindow(UIView *view);

// Known host containers are weak, short-lived candidates. Never count them
// as observations or save them as manual approvals.
FOUNDATION_EXPORT NSString *NMHostRoleForView(UIView *view);
FOUNDATION_EXPORT BOOL NMHostTrackContainer(UIView *view);
FOUNDATION_EXPORT NSArray<UIView *> *NMHostAttachedContainers(void);
FOUNDATION_EXPORT NSString *NMHostContainerStatus(UIView *view);
FOUNDATION_EXPORT NSDictionary *NMHostContainerReport(NSDictionary *records);
