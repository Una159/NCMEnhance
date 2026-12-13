#import "NMSettingsEntry.h"
#import "NMSettingsHostAdapter.h"
#import "NMNativeSettingsBridge.h"
#import "../Settings/NMEnhanceSettingsController.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMHostLifecycleMonitor.h"
#import "../Core/NMEventStore.h"
#import "NMNativeSettingsEvidenceCollector.h"
#import <objc/runtime.h>

static const void *NMFallbackTargetKey=&NMFallbackTargetKey;
static const void *NMFallbackItemKey=&NMFallbackItemKey;\nstatic const void *NMFallbackContainerKey=&NMFallbackContainerKey;

@interface NMSettingsFallbackTarget : NSObject
@property(nonatomic,weak) UIViewController *host;
- (void)open:(id)sender;
@end
@implementation NMSettingsFallbackTarget
- (void)open:(id)sender { NMSettingsEntryOpen(self.host); }
@end

void NMSettingsEntryOpen(UIViewController *host) {
    if (!host) return;
    NMHostLifecycleRecord(host, @"openEnhanceSettings");
    NMEnhanceSettingsController *controller =
        [[NMEnhanceSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *navigation = host.navigationController;
    if (navigation) {
        [navigation pushViewController:controller animated:YES];
        return;
    }
    UINavigationController *wrapper =
        [[UINavigationController alloc] initWithRootViewController:controller];
    wrapper.modalPresentationStyle = UIModalPresentationPageSheet;
    [host presentViewController:wrapper animated:YES completion:nil];
}

static void NMSettingsEntryInstallFallback(UIViewController *host) {
    if(!host || objc_getAssociatedObject(host,NMFallbackItemKey)) return;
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
    if (!host || !host.viewIfLoaded.window) return;
    NMHostLifecycleRecord(host, @"settingsHostVisible");

    NMSettingsHostAdapter *adapter = [NMSettingsHostAdapter adapterForHost:host];
    if (![adapter isSupportedHost]) {
        NMEventRecord(NMEventLevelWarning, @"settings.host", @"unsupported settings host",
                      @{@"class": NSStringFromClass(host.class)});
        return;
    }

    if (![adapter isAttached]) {
        [adapter markAttached];
        NMDiagnosticLog(@"settings host attached class=%@ details=%@",
                        NSStringFromClass(host.class),
                        [adapter diagnosticDictionary]);
    }

    if (!adapter.lastProbeResult) [adapter probeNativeSettings];
    [[NMNativeSettingsEvidenceCollector sharedCollector] observeSettingsHost:host];

    BOOL nativeAttached=[[NMNativeSettingsBridge sharedBridge] attachToHostIfVerified:host];
    if(nativeAttached){
        NMSettingsEntryDetachFallback(host);
        NMEventRecord(NMEventLevelInfo,@"settings.entry",@"verified native entry attached",
                      @{@"host":NSStringFromClass(host.class)?:@""});
    }else{
        NMSettingsEntryInstallFallback(host);
    }
}
