#import "NMHostSurfaceDiagnostics.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMVisualSession.h"
#import <objc/runtime.h>
static const void *NMHostSurfaceObservedKey=&NMHostSurfaceObservedKey;

static dispatch_queue_t NMSurfaceQueue(void) {
    static dispatch_queue_t queue; static dispatch_once_t once;
    dispatch_once(&once,^{queue=dispatch_queue_create("com.una159.ncmenhance.host-surfaces",DISPATCH_QUEUE_SERIAL);});
    return queue;
}
static NSMutableDictionary *NMSurfaceCounts(void) {
    static NSMutableDictionary *counts; static dispatch_once_t once;
    dispatch_once(&once,^{counts=[NSMutableDictionary dictionary];});
    return counts;
}
static NSMutableOrderedSet *NMSurfaceSamples(void) {
    static NSMutableOrderedSet *samples; static dispatch_once_t once;
    dispatch_once(&once,^{samples=[NSMutableOrderedSet orderedSet];});
    return samples;
}
static NSString *NMSurfaceRole(NSString *name, BOOL navigation, BOOL playback) {
    NSString *role=NMVisualRoleForClassName(name);
    if (navigation && ([role isEqual:@"tab"] || [role isEqual:@"navigation"] || [role isEqual:@"search"]))
        return role;
    if (playback && ([role isEqual:@"playbar"] || [role isEqual:@"player"] || [role isEqual:@"playback"]))
        return role;
    // Useful hints on a new app build. These labels never authorize styling.
    if (navigation && [name isEqual:@"NMFlatTabBarHostView"]) return @"tabContainer";
    if (playback && ([name isEqual:@"NMDuoMediaHostView"] || [name.lowercaseString containsString:@"minibar"]))
        return @"miniCandidate";
    return nil;
}
void NMHostSurfaceDiagnosticsObserveView(UIView *view) {
    if(!view||!view.window||objc_getAssociatedObject(view,NMHostSurfaceObservedKey))return;
    BOOL navigation=NMPreferenceBool(NMPreferenceHostNavigationDiagnostics,YES);
    BOOL playback=NMPreferenceBool(NMPreferencePlaybackSurfaceDiagnostics,YES);
    if(!navigation && !playback)return;
    NSString *name=NSStringFromClass(view.class);
    NSString *role=NMSurfaceRole(name,navigation,playback);
    if(!role)return;
    objc_setAssociatedObject(view,NMHostSurfaceObservedKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    dispatch_async(NMSurfaceQueue(),^{
        NSString *key=[NSString stringWithFormat:@"%@:%@",role,name];
        NMSurfaceCounts()[key]=@([NMSurfaceCounts()[key] unsignedIntegerValue]+1);
        if(NMSurfaceSamples().count<160)[NMSurfaceSamples() addObject:key];
    });
}
NSDictionary *NMHostSurfaceDiagnosticsSnapshot(void) {
    __block NSDictionary *snapshot;
    dispatch_sync(NMSurfaceQueue(),^{
        snapshot=@{
            @"navigationEnabled":@(NMPreferenceBool(NMPreferenceHostNavigationDiagnostics,YES)),
            @"playbackEnabled":@(NMPreferenceBool(NMPreferencePlaybackSurfaceDiagnostics,YES)),
            @"counts":[NMSurfaceCounts() copy],
            @"samples":NMSurfaceSamples().array,
            @"policy":@"observe-only"
        };
    });
    return snapshot;
}
