#import "NMSettingsHostAdapter.h"
#import "NMSettingsEntry.h"
#import "NMNativeSettingsProbe.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMEventStore.h"
#import "../Core/NMRuntimeIntrospection.h"
#import <objc/runtime.h>

static char kNMHostAdapterAttachedKey;
static char kNMHostAdapterProbeKey;
static char kNMSettingsHostDetectionKey;
static char kNMSettingsHostDetectionSignatureKey;
static char kNMSettingsHostNegativeCacheHitsKey;
static NSUInteger NMSettingsGateRejectedCount=0,NMSettingsHierarchyScanCount=0,NMSettingsDetectedCount=0,NMSettingsCacheHitCount=0;

static BOOL NMClassNameIsSettingsEvidence(NSString *name) {
    if(!name.length)return NO;
    static NSSet *exact; static dispatch_once_t once;
    dispatch_once(&once,^{ exact=[NSSet setWithArray:@[
        @"BNUser.SettingViewController",@"_TtC6BNUser21SettingViewController",@"SettingViewController",
        @"NMSettingTabViewController",@"BNUser.SettingArrowCell",@"_TtC6BNUser16SettingArrowCell",
        @"SettingArrowCell",@"BNUser.BNSettingFrameView",@"_TtC6BNUser18BNSettingFrameView",
        @"BNUser.SettingFrameView",@"_TtC6BNUser16SettingFrameView",@"SettingFrameView"
    ]];});
    return [exact containsObject:name];
}

BOOL NMSettingsHostMayContainSettingsEvidence(UIViewController *host) {
    if(!host || !host.viewIfLoaded.window)return NO;
    NSString *name=NSStringFromClass(host.class);
    if(NMClassNameIsSettingsEvidence(name))return YES;
    NSString *lower=name.lowercaseString;
    if([lower containsString:@"setting"] || [lower containsString:@"preference"])return YES;
    NSString *title=host.title.lowercaseString;
    NSString *navTitle=host.navigationItem.title.lowercaseString;
    // Recognize both Simplified and Traditional Chinese settings titles.
    // Some host builds localize the navigation item independently.
    if([title containsString:@"setting"] || [title containsString:@"设置"] ||
       [title containsString:@"設定"] || [title containsString:@"偏好"] ||
       [navTitle containsString:@"setting"] || [navTitle containsString:@"设置"] ||
       [navTitle containsString:@"設定"] || [navTitle containsString:@"偏好"])return YES;
    return NO;
}

BOOL NMSettingsHostLooksLikeSettings(UIViewController *host) {
    if(!host || !host.viewIfLoaded.window)return NO;
    if (NMSettingsIsTabHost(host)) return YES;
    // Known settings controller classes are stable evidence. Skip signature
    // allocation, associated-object lookups and hierarchy traversal entirely.
    if ([[NMSettingsHostAdapter knownSettingsControllerClassNames]
            containsObject:NSStringFromClass(host.class)]) return YES;
    NSNumber *cached=objc_getAssociatedObject(host,&kNMSettingsHostDetectionKey);
    // A negative result must not outlive a rebuilt settings view or a title
    // update. Hosts often populate their settings hierarchy after first display.
    NSString *signature=[NSString stringWithFormat:@"%p:%lu:%@:%@",
        host.viewIfLoaded,(unsigned long)host.viewIfLoaded.subviews.count,
        host.title ?: @"",host.navigationItem.title ?: @""];
    NSString *previousSignature=objc_getAssociatedObject(host,&kNMSettingsHostDetectionSignatureKey);
    // Positive evidence is tied to the observed view hierarchy as well.
    // Revalidate after a host rebuild instead of trusting an obsolete YES.
    if (cached && cached.boolValue && [previousSignature isEqualToString:signature]) {
        // A reused host can replace nested content without changing the root
        // view count. Revalidate positive evidence periodically as well.
        NSUInteger hits=[objc_getAssociatedObject(host,&kNMSettingsHostNegativeCacheHitsKey) unsignedIntegerValue];
        if (hits<7) {
            objc_setAssociatedObject(host,&kNMSettingsHostNegativeCacheHitsKey,@(hits+1),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NMSettingsCacheHitCount++;
            return YES;
        }
    }
    if (cached && !cached.boolValue && [previousSignature isEqualToString:signature]) {
        NSUInteger hits=[objc_getAssociatedObject(host,&kNMSettingsHostNegativeCacheHitsKey) unsignedIntegerValue];
        // Nested settings cells may arrive without changing root subview count.
        // Retry every fourth observation, rather than caching a false result forever.
        if (hits<3) {
            objc_setAssociatedObject(host,&kNMSettingsHostNegativeCacheHitsKey,@(hits+1),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NMSettingsCacheHitCount++;
            return NO;
        }
    }
    objc_setAssociatedObject(host,&kNMSettingsHostNegativeCacheHitsKey,@0,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(host,&kNMSettingsHostDetectionSignatureKey,signature,OBJC_ASSOCIATION_COPY_NONATOMIC);
    NSString *controllerName=NSStringFromClass(host.class);
    if(NMClassNameIsSettingsEvidence(controllerName)){NMSettingsDetectedCount++;objc_setAssociatedObject(host,&kNMSettingsHostDetectionKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);return YES;}
    if(!NMSettingsHostMayContainSettingsEvidence(host)){NMSettingsGateRejectedCount++;objc_setAssociatedObject(host,&kNMSettingsHostDetectionKey,@NO,OBJC_ASSOCIATION_RETAIN_NONATOMIC);return NO;}
    NMSettingsHierarchyScanCount++;

    UIView *root=host.viewIfLoaded;
    NSMutableArray<UIView *> *queue=[NSMutableArray arrayWithObject:root];
    NSUInteger inspected=0;
    // Index-based breadth-first traversal avoids shifting the array for
    // every visited view (removeObjectAtIndex:0 was quadratic).
    for (NSUInteger cursor=0; cursor<queue.count && inspected<500; cursor++) {
        UIView *view=queue[cursor];
        inspected++;
        if (NMClassNameIsSettingsEvidence(NSStringFromClass(view.class))) {
            NMSettingsDetectedCount++;
            objc_setAssociatedObject(host,&kNMSettingsHostDetectionKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return YES;
        }
        for (UIView *child in view.subviews) {
            if (queue.count>=500) break;
            [queue addObject:child];
        }
    }
    objc_setAssociatedObject(host,&kNMSettingsHostDetectionKey,@NO,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return NO;
}

NSDictionary *NMSettingsHostDiscoverySnapshot(void){return @{@"gateRejected":@(NMSettingsGateRejectedCount),@"hierarchyScans":@(NMSettingsHierarchyScanCount),@"detected":@(NMSettingsDetectedCount),@"cacheHits":@(NMSettingsCacheHitCount),@"scanLimit":@500,@"policy":@"candidate-gated-instance-cache"};}

@interface NMSettingsHostAdapter ()
@property(nonatomic,weak,readwrite) UIViewController *host;
@property(nonatomic,assign,readwrite) NMSettingsHostKind kind;
@property(nonatomic,copy,readwrite) NSString *runtimeClassName;
@end

@implementation NMSettingsHostAdapter
+ (NSArray<NSString *> *)knownSettingsControllerClassNames { return NMRuntimeClassCandidatesForSettings(); }
+ (Class)preferredSettingsControllerClass { return NMRuntimeResolveFirstClass([self knownSettingsControllerClassNames]); }
+ (instancetype)adapterForHost:(UIViewController *)host {
    NMSettingsHostAdapter *adapter=[NMSettingsHostAdapter new];
    adapter.host=host;
    adapter.runtimeClassName=host?NSStringFromClass(host.class):@"";
    // BNUser is a module namespace, not proof that the controller is
    // a settings screen. Treating every BNUser controller as settings
    // caused entry injection on unrelated profile and account pages.
    if ([adapter.runtimeClassName isEqualToString:@"NMSettingTabViewController"])
        adapter.kind=NMSettingsHostKindLegacy;
    else if ([[NMSettingsHostAdapter knownSettingsControllerClassNames]
                 containsObject:adapter.runtimeClassName])
        adapter.kind=NMSettingsHostKindBNUser;
    else if(NMSettingsHostLooksLikeSettings(host))
        adapter.kind=NMSettingsHostKindDetected;
    else adapter.kind=NMSettingsHostKindUnknown;
    return adapter;
}
- (BOOL)isSupportedHost {
    // Even an exact runtime-class match must be attached to a visible host.
    // Navigation transitions can deliver callbacks after a controller has
    // left the window; never insert controls into that detached hierarchy.
    if (!self.host || !self.host.viewIfLoaded.window) return NO;
    for(NSString *name in [NMSettingsHostAdapter knownSettingsControllerClassNames]) {
        Class cls=NSClassFromString(name);
        if(cls && [self.host isKindOfClass:cls])return YES;
    }
    // A detected host may be reused for another screen. Recheck its
    // current hierarchy instead of trusting the kind captured at init.
    return NMSettingsHostLooksLikeSettings(self.host);
}
- (void)markAttached {
    if(!self.host)return;
    objc_setAssociatedObject(self.host,&kNMHostAdapterAttachedKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NMEventRecord(NMEventLevelInfo,@"settings.host",@"settings host marked attached",@{@"class":self.runtimeClassName?:@""});
}
- (BOOL)isAttached { return [objc_getAssociatedObject(self.host,&kNMHostAdapterAttachedKey) boolValue]; }
- (void)openEnhanceSettings { if(self.host)NMSettingsEntryOpen(self.host); }
- (NMNativeSettingsProbeResult *)probeNativeSettings {
    if(!self.host)return nil;
    NMNativeSettingsProbeResult *result=NMProbeNativeSettingsHost(self.host);
    objc_setAssociatedObject(self.host,&kNMHostAdapterProbeKey,result,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}
- (NMNativeSettingsProbeResult *)lastProbeResult { return objc_getAssociatedObject(self.host,&kNMHostAdapterProbeKey); }
- (NSDictionary<NSString *,id> *)diagnosticDictionary {
    UIViewController *host=self.host;
    NSMutableDictionary *dictionary=[@{
        @"runtimeClass":self.runtimeClassName?:@"",@"kind":@(self.kind),@"supported":@([self isSupportedHost]),
        @"attached":@([self isAttached]),@"hasNavigationController":@(host.navigationController!=nil),
        @"visible":@(host.viewIfLoaded.window!=nil),@"detectedByHierarchy":@(NMSettingsHostLooksLikeSettings(host))
    } mutableCopy];
    if(self.lastProbeResult)dictionary[@"lastProbe"]=[self.lastProbeResult dictionaryRepresentation];
    return dictionary;
}
@end
