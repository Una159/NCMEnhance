#import "NMSettingsEntry.h"
#import "NMInterfaceHierarchyObserver.h"
#import "NMInterfaceVisualAdapter.h"
#import "NMSettingsHostAdapter.h"
#import "NMNativeSettingsBridge.h"
#import "../Settings/NMEnhanceSettingsController.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMHostLifecycleMonitor.h"
#import "../Core/NMEventStore.h"
#import "NMNativeSettingsEvidenceCollector.h"
#import <objc/runtime.h>

static const void *NMFallbackTargetKey=&NMFallbackTargetKey;
static const void *NMFallbackItemKey=&NMFallbackItemKey;
static const void *NMNativeEntryAttachedKey=&NMNativeEntryAttachedKey;

@interface NMSettingsFallbackTarget : NSObject
@property(nonatomic,weak) UIViewController *host;
- (void)open:(id)sender;
- (void)close:(id)sender;
@end
@implementation NMSettingsFallbackTarget
- (void)open:(id)sender { NMSettingsEntryOpen(self.host); }
- (void)close:(id)sender {
    __weak UIViewController *origin=self.host.presentingViewController ?: self.host.navigationController.presentingViewController;
    [self.host dismissViewControllerAnimated:YES completion:^{
        NMInterfaceVisualAdapterHostAppeared(origin);
    }];
}
@end

void NMSettingsEntryOpen(UIViewController *host) {
    if (!host) return;
    if (![NSThread isMainThread]) {
        __weak UIViewController *weakHost=host;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIViewController *strongHost=weakHost;
            if (strongHost) NMSettingsEntryOpen(strongHost);
        });
        return;
    }
    if (!host.isViewLoaded || !host.view.window) return;
    UINavigationController *navigation = host.navigationController;
    // A second tap during a push/presentation must not create another
    // settings controller or interrupt an ongoing transition.
    if (host.presentedViewController || host.transitionCoordinator ||
        navigation.transitionCoordinator) return;
    if ([host isKindOfClass:NMEnhanceSettingsController.class]) return;
    if (navigation) {
        if (navigation.topViewController != host) {
            if (!NMSettingsIsTabHost(host)) return;
            UIViewController *owner=host.parentViewController;
            while (owner && owner!=navigation && owner!=navigation.topViewController)
                owner=owner.parentViewController;
            if (!owner || owner!=navigation.topViewController || owner.presentedViewController) return;
        }
        // A gesture inside any plugin page must not open another plugin sheet.
        if ([navigation.viewControllers.firstObject isKindOfClass:NMEnhanceSettingsController.class]) return;
    }
    NMInterfaceVisualAdapterHostAppeared(host);
    NMHostLifecycleRecord(host, @"openEnhanceSettings");
    NMEnhanceSettingsController *controller =
        [[NMEnhanceSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    controller.settingsOriginHost=host;
    // Keep plugin navigation independent of the host's hidden/custom bar.
    UINavigationController *wrapper =
        [[UINavigationController alloc] initWithRootViewController:controller];
    wrapper.modalPresentationStyle = UIModalPresentationFullScreen;
    UINavigationBarAppearance *appearance=[UINavigationBarAppearance new];
    [appearance configureWithOpaqueBackground];
    appearance.backgroundColor=UIColor.systemBackgroundColor;
    appearance.shadowColor=UIColor.separatorColor;
    wrapper.navigationBar.standardAppearance=appearance;
    wrapper.navigationBar.scrollEdgeAppearance=appearance;
    wrapper.navigationBar.compactAppearance=appearance;
    wrapper.navigationBar.translucent=NO;
    [wrapper setNavigationBarHidden:NO animated:NO];
    // A standalone modal has no host navigation back button.
    NMSettingsFallbackTarget *closeTarget=[NMSettingsFallbackTarget new];
    closeTarget.host=controller;
    controller.navigationItem.leftBarButtonItem=
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                    target:closeTarget
                                                    action:@selector(close:)];
    objc_setAssociatedObject(controller,NMFallbackTargetKey,closeTarget,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // Mark just this sheet before any of its navigation or search views attach.
    // The host's own settings controller and window remain outside the boundary.
    NMInterfaceHierarchyMarkSettingsRoot(wrapper.view);
    [host presentViewController:wrapper animated:YES completion:nil];
}

static void NMSettingsEntryInstallFallback(UIViewController *host) {
    if (!host) return;
    // The host may rebuild its navigation items while the controller survives.
    // Reinsert the existing item rather than leaving a stale attachment marker.
    UIBarButtonItem *existing=objc_getAssociatedObject(host,NMFallbackItemKey);
    if (existing) {
        NSArray<UIBarButtonItem *> *items=host.navigationItem.rightBarButtonItems ?: @[];
        if (![items containsObject:existing]) {
            NSMutableArray<UIBarButtonItem *> *updated=[items mutableCopy];
            [updated addObject:existing];
            host.navigationItem.rightBarButtonItems=updated;
            NMEventRecord(NMEventLevelInfo,@"settings.entry",@"fallback entry restored after host navigation rebuild",nil);
        }
        return;
    }
    NMSettingsFallbackTarget *target=[NMSettingsFallbackTarget new];
    target.host=host;
    UIBarButtonItem *item=[[UIBarButtonItem alloc] initWithTitle:@"NCMEnhance"
                                                           style:UIBarButtonItemStylePlain
                                                          target:target
                                                          action:@selector(open:)];
    NSMutableArray<UIBarButtonItem *> *items=[host.navigationItem.rightBarButtonItems mutableCopy] ?: [NSMutableArray array];
    [items addObject:item];
    host.navigationItem.rightBarButtonItems=items;
    objc_setAssociatedObject(host,NMFallbackTargetKey,target,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(host,NMFallbackItemKey,item,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NMEventRecord(NMEventLevelInfo,@"settings.entry",@"safe fallback entry installed",
                  @{@"host":NSStringFromClass(host.class)?:@""});
}

void NMSettingsEntryDetachFallback(UIViewController *host) {
    if(!host)return;
    // Detachment can be requested by a background diagnostics callback.
    // Mutating UINavigationItem off-main risks intermittent UIKit crashes.
    if (![NSThread isMainThread]) {
        __weak UIViewController *weakHost=host;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIViewController *strongHost=weakHost;
            if (strongHost) NMSettingsEntryDetachFallback(strongHost);
        });
        return;
    }
    UIBarButtonItem *item=objc_getAssociatedObject(host,NMFallbackItemKey);
    if(item){
        NSMutableArray *items=[host.navigationItem.rightBarButtonItems mutableCopy] ?: [NSMutableArray array];
        [items removeObject:item];
        host.navigationItem.rightBarButtonItems=items;
    }
    objc_setAssociatedObject(host,NMFallbackItemKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(host,NMFallbackTargetKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void NMSettingsEntryAttach(UIViewController *host) {
    if (!host) return;
    // Host navigation and UIKit hierarchy inspection must run on the main queue.
    // Never block a background caller waiting for the UI thread.
    if (![NSThread isMainThread]) {
        __weak UIViewController *weakHost=host;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIViewController *strongHost=weakHost;
            if (strongHost) NMSettingsEntryAttach(strongHost);
        });
        return;
    }
    if (!host.viewIfLoaded.window) return;
    // Check before lifecycle logging and adapter discovery: either can
    // synchronously cause another host appearance callback.
    static const void *NMEntryAttachInProgressKey=&NMEntryAttachInProgressKey;
    if ([objc_getAssociatedObject(host,NMEntryAttachInProgressKey) boolValue]) return;
    objc_setAssociatedObject(host,NMEntryAttachInProgressKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try {
    if (NMSettingsIsTabHost(host)) {
        if (objc_getAssociatedObject(host,NMFallbackItemKey)) NMSettingsEntryDetachFallback(host);
        NMSettingsInlineAttach(host);
        return;
    }
    // Only settings hosts belong in the settings lifecycle stream.
    // Avoid collecting lifecycle diagnostics for every unrelated controller.
    NMSettingsHostAdapter *adapter = [NMSettingsHostAdapter adapterForHost:host];
    if (![adapter isSupportedHost]) {
        // Remove any stale fallback from a controller whose role changed.
        // Avoid recording the same warning on every appearance callback.
        UIBarButtonItem *staleItem=objc_getAssociatedObject(host,NMFallbackItemKey);
        if (staleItem) {
            NMSettingsEntryDetachFallback(host);
            NMEventRecord(NMEventLevelWarning, @"settings.host",
                          @"stale settings fallback removed from unsupported host",
                          @{@"class": NSStringFromClass(host.class)});
        }
        // Reset native attachment state when the host leaves settings,
        // so a later successful reattachment is recorded correctly.
        objc_setAssociatedObject(host,NMNativeEntryAttachedKey,nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }

    NMHostLifecycleRecord(host, @"settingsHostVisible");

    if (![adapter isAttached]) {
        [adapter markAttached];
        NMDiagnosticLog(@"settings host attached class=%@ details=%@",
                        NSStringFromClass(host.class),
                        [adapter diagnosticDictionary]);
    }

    // Refresh evidence only if the host replaced its root view.
        static const void *NMEntryObservedViewKey=&NMEntryObservedViewKey;
        UIView *currentView=host.viewIfLoaded;
        NSValue *observedView=objc_getAssociatedObject(host,NMEntryObservedViewKey);
        BOOL rootViewChanged=!observedView || observedView.nonretainedObjectValue != currentView;
        // A new root hierarchy invalidates the previous native insertion.
        // Treat successful attachment in the rebuilt hierarchy as a fresh
        // transition rather than silently inheriting the old success flag.
        if (rootViewChanged) {
            objc_setAssociatedObject(host,NMNativeEntryAttachedKey,nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // A first probe may return no result while the host is still laying out.
        // Retry that incomplete probe on the next appearance, without repeating
        // the more expensive evidence traversal for an unchanged root view.
        if (rootViewChanged || !adapter.lastProbeResult) {
            [adapter probeNativeSettings];
        }
        if (rootViewChanged) {
            [[NMNativeSettingsEvidenceCollector sharedCollector] observeSettingsHost:host];
            objc_setAssociatedObject(host,NMEntryObservedViewKey,
                                     [NSValue valueWithNonretainedObject:currentView],
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        BOOL nativeAttached=[[NMNativeSettingsBridge sharedBridge] attachToHostIfVerified:host];
        // Record only attachment state transitions; repeated appearances
        // should not flood the event store with identical success messages.
        BOOL wasNativeAttached=[objc_getAssociatedObject(host,NMNativeEntryAttachedKey) boolValue];
        if(nativeAttached){
            NMSettingsEntryDetachFallback(host);
            if (!wasNativeAttached) {
                NMEventRecord(NMEventLevelInfo,@"settings.entry",@"verified native entry attached",
                              @{@"host":NSStringFromClass(host.class)?:@""});
            }
        }else{
            NMSettingsEntryInstallFallback(host);
        }
        objc_setAssociatedObject(host,NMNativeEntryAttachedKey,@(nativeAttached),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @finally {
        objc_setAssociatedObject(host,NMEntryAttachInProgressKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
