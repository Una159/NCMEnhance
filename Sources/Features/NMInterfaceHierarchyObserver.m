#import "NMInterfaceHierarchyObserver.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMVisualSession.h"
#import <objc/runtime.h>
#include <string.h>

static const void *NMHierarchyObservedKey=&NMHierarchyObservedKey;
static const NSUInteger NMObservationLimit=120;

// Weak references, used only on the main thread. These sets are independent:
// clearing a sample cannot make the plugin's own controls eligible.
static NSHashTable<UIView *> *settingsRoots;
static NSHashTable<UIView *> *liveSamples;
static NSObject *observationToken;

// Only this concrete app class is eligible for single-instance review.
// Do not retain the host, use a class-name substring, walk a window or
// collect a general observation when the observer switch is off.
static NSMapTable<UIView *,NSNumber *> *homeBars;
static NSUInteger homeSerial;

static NSHashTable<UIView *> *hostContainers;

BOOL NMIsHomeTabBar(UIView *view) {
    // The host can load its UI module after our first UIView callback.
    return view && !strcmp(class_getName(object_getClass(view)),"NMHomeTabbarView");
}

NSString *NMHostRoleForView(UIView *view) {
    if (!view) return nil;
    Class cls=object_getClass(view);
    const char *name=class_getName(cls);
    if (strncmp(name,"NM",2) && strcmp(name,"UITabBar")) return nil;
    return NMHostContainerRole(NSStringFromClass(cls));
}

BOOL NMHostTrackContainer(UIView *view) {
    if (!NSThread.isMainThread || !NMHostRoleForView(view)) return NO;
    if (NMIsHomeTabBar(view)) NMHomeTabBarTrackAttachment(view);
    BOOL known=[hostContainers containsObject:view];
    if (!view.window || NMInterfaceHierarchyIsSettingsView(view)) {
        [hostContainers removeObject:view];
        return known;
    }
    if (known) return NO;
    if (!hostContainers) hostContainers=NMVisualWeakIndex();
    [hostContainers addObject:view];
    return YES;
}

NSArray<UIView *> *NMHostAttachedContainers(void) {
    if (!NSThread.isMainThread) return @[];
    return hostContainers.allObjects ?: @[];
}

void NMHomeTabBarTrackAttachment(UIView *view) {
    if (!NMIsHomeTabBar(view) || !NSThread.isMainThread) return;
    if (!view.window || NMInterfaceHierarchyIsSettingsView(view)) {
        [homeBars removeObjectForKey:view];
        return;
    }
    if (!homeBars) homeBars=[NSMapTable mapTableWithKeyOptions:
        NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality
        valueOptions:NSPointerFunctionsStrongMemory];
    if (![homeBars objectForKey:view]) [homeBars setObject:@(++homeSerial) forKey:view];
}

NSArray<UIView *> *NMHomeTabBarAttachments(void) {
    if (!NSThread.isMainThread) return @[];
    return homeBars.keyEnumerator.allObjects ?: @[];
}

// A stock UITabBar is eligible only when it is the actual public tabBar
// of the music app's controller. A matching size in another tab controller
// (or an unrelated sheet) cannot authorize it.
static BOOL NMHasHostController(UIView *view, NSString *name, BOOL requireTab) {
    UIResponder *responder=view.nextResponder;
    for (NSUInteger hop=0; responder && hop<32; hop++,responder=responder.nextResponder) {
        if (![NSStringFromClass(object_getClass(responder)) isEqual:name]) continue;
        if (![responder isKindOfClass:UIViewController.class]) return NO;
        if (!requireTab) return YES;
        if (![responder isKindOfClass:UITabBarController.class]) return NO;
        UITabBarController *tabs=(UITabBarController *)responder;
        return tabs.isViewLoaded && tabs.tabBar==view;
    }
    return NO;
}

static NSString *NMHostGeometry(UIView *view, NSString *role) {
    UIWindow *window=view.window;
    if (!window || !window.rootViewController) return @"detached";
    if (NMInterfaceHierarchyIsSettingsView(view)) return @"settings";
    BOOL player=[role isEqual:@"player"], mini=[role isEqual:@"playbar"];
    if ([view isKindOfClass:UITabBar.class] &&
        !NMHasHostController(view,@"NMTabBarController",YES)) return @"owner";
    if (player && !NMHasHostController(view,@"NMPlayViewController",NO)) return @"owner";
    for (UIView *node=view; node; node=node.superview) {
        if (node.hidden || node.alpha<=0.01) return @"hidden";
        if (node==window) break;
    }
    // A page sheet can transform the entire presenting view. Use its local
    // coordinates for the bottom gap, then check actual screen intersection.
    UIView *root=window.rootViewController.viewIfLoaded;
    UIView *reference=root && [view isDescendantOfView:root] ? root : window;
    CGRect frame=[view convertRect:view.bounds toView:reference];
    CGRect bounds=reference.bounds;
    CGFloat width=CGRectGetWidth(bounds), height=CGRectGetHeight(bounds);
    CGFloat h=CGRectGetHeight(frame), w=CGRectGetWidth(frame);
    if (!isfinite(width) || !isfinite(height) || width<200 || height<200 ||
        !isfinite(h) || !isfinite(w) || !isfinite(frame.origin.x) || !isfinite(frame.origin.y))
        return @"size";
    if (player) {
        if (w<width*0.80 || h<height*0.55 || w>width*1.10 || h>height*1.10) return @"size";
    } else {
        CGFloat maxHeight=mini ? MIN(124,height*0.34) : MIN(180,height*0.45);
        if (h<36 || h>maxHeight || w<width*0.60 || w>width*1.10) return @"size";
        CGFloat gap=CGRectGetMaxY(bounds)-CGRectGetMaxY(frame);
        CGFloat maxGap=mini ? MIN(height*0.32,window.safeAreaInsets.bottom+162) :
            MAX(56,window.safeAreaInsets.bottom+24);
        if (gap < -2 || gap>maxGap) return @"position";
    }
    CGRect visible=CGRectIntersection(frame,bounds);
    if (CGRectIsEmpty(visible) || CGRectGetWidth(visible)<width*0.60 ||
        CGRectGetHeight(visible)<h*0.75) return @"clipped";
    CGRect screen=[view convertRect:view.bounds toView:window];
    CGRect clip=window.bounds;
    for (UIView *parent=view.superview; parent && parent!=window; parent=parent.superview) {
        if (parent.clipsToBounds)
            clip=CGRectIntersection(clip,[parent convertRect:parent.bounds toView:window]);
    }
    CGRect shown=CGRectIntersection(clip,screen);
    if (CGRectIsEmpty(shown) || CGRectGetWidth(shown)<CGRectGetWidth(window.bounds)*0.55 ||
        CGRectGetHeight(shown)<CGRectGetHeight(screen)*0.75) return @"clipped";
    return @"ready";
}

BOOL NMHomeTabBarFitsWindow(UIView *view) {
    return NSThread.isMainThread && NMIsHomeTabBar(view) && [NMHostGeometry(view,@"tab") isEqual:@"ready"];
}

NSString *NMHostContainerStatus(UIView *view) {
    if (!NSThread.isMainThread || ![hostContainers containsObject:view]) return @"detached";
    NSString *role=NMHostRoleForView(view);
    if (!role) return @"unknown";
    NSString *status=NMHostGeometry(view,role);
    if (![status isEqual:@"ready"]) return status;
    for (UIView *peer in hostContainers) {
        if (peer==view || peer.window!=view.window || ![NMHostRoleForView(peer) isEqual:role]) continue;
        if ([NMHostGeometry(peer,role) isEqual:@"ready"]) return @"ambiguous";
    }
    return status;
}

// Emit only scoped type names, coarse geometry and the failed check. No
// titles, song data, UI text, object addresses or view references escape.
NSDictionary *NMHostContainerReport(NSDictionary *records) {
    if (!NSThread.isMainThread) return @{};
    NSMutableArray *details=[NSMutableArray array];
    NSMutableDictionary *byRole=[NSMutableDictionary dictionary];
    for (UIView *view in NMHostAttachedContainers()) {
        NSString *role=NMHostRoleForView(view);
        if (!view.window || !role || NMInterfaceHierarchyIsSettingsView(view)) continue;
        NSString *name=NSStringFromClass(object_getClass(view));
        NSString *status=NMHostContainerStatus(view);
        if ([status isEqual:@"ready"] && !NMHostContainerCanMatch(records,name,role) &&
            !NMVisualApprovalMatches(records[NMVisualRecordKey(name,role)],name,role)) status=@"blocked";
        if (![byRole[role] isEqual:@"ready"] && ![byRole[role] isEqual:@"ambiguous"] &&
            (![status isEqual:@"owner"] || !byRole[role])) byRole[role]=status;
        CGRect frame=[view convertRect:view.bounds toView:view.window];
        // Preserve rejection evidence: an off-screen media view must not be
        // force-mounted merely because its class name matches.
        CGRect windowBounds=view.window.bounds;
        CGRect intersection=CGRectIntersection(frame,windowBounds);
        CGFloat visibleHeight=CGRectIsEmpty(intersection) ? 0 :
            CGRectGetHeight(intersection)/MAX(1,CGRectGetHeight(frame));
        CGFloat bottomGap=CGRectGetMaxY(windowBounds)-CGRectGetMaxY(frame);
        if (details.count<16) [details addObject:[NSString stringWithFormat:
            @"%@ %@ frame=%.0f,%.0f %.0fx%.0f status=%@ bottomGap=%.0f visibleHeight=%.2f window=%.0fx%.0f",
            role,name,frame.origin.x,frame.origin.y,frame.size.width,frame.size.height,
            status,bottomGap,visibleHeight,CGRectGetWidth(windowBounds),CGRectGetHeight(windowBounds)]];
    }
    return @{@"checks":[details sortedArrayUsingSelector:@selector(compare:)],@"byRole":[byRole copy]};
}

NSNumber *NMHomeTabBarTicket(void) {
    if (!NSThread.isMainThread) return nil;
    NSNumber *ticket=nil;
    for (UIView *view in NMHomeTabBarAttachments()) {
        if (!NMHomeTabBarFitsWindow(view)) continue;
        if (ticket) return nil;
        ticket=[homeBars objectForKey:view];
    }
    return ticket;
}

// Lock only the small, bounded metadata index. Never call UIKit, read
// preferences or synchronously dispatch to the main queue under this lock.
static NSMutableDictionary<NSString *,NSNumber *> *counts;
static NSMutableArray<NSString *> *samples;
static NSUInteger revision;
static NSUInteger generation=1;

static void NMEnsureIndex(void) {
    static dispatch_once_t once;
    dispatch_once(&once,^{
        counts=[NSMutableDictionary dictionary];
        samples=[NSMutableArray array];
        observationToken=[NSObject new];
    });
}

void NMInterfaceHierarchyMarkSettingsRoot(UIView *root) {
    if (!root || !NSThread.isMainThread) return;
    if (!settingsRoots) settingsRoots=NMVisualWeakIndex();
    [settingsRoots addObject:root];
}

BOOL NMInterfaceHierarchyIsSettingsView(UIView *view) {
    if (!view || !NSThread.isMainThread) return NO;
    for (UIView *root in settingsRoots) {
        if (view==root || [view isDescendantOfView:root]) return YES;
    }
    return NO;
}

void NMInterfaceHierarchyObserveView(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    if (!view.window) {
        [liveSamples removeObject:view];
        return;
    }
    if (!NMPreferenceBool(NMPreferenceInterfaceHierarchyObserver,NO)) return;
    NSString *name=NSStringFromClass(view.class);
    if (!NMVisualRoleForClassName(name) || NMInterfaceHierarchyIsSettingsView(view)) return;

    NMEnsureIndex();
    // A token survives a detach without retaining the view. A fresh round
    // replaces the token, so the next attachment can be counted once again.
    if (objc_getAssociatedObject(view,NMHierarchyObservedKey)!=observationToken) {
        @synchronized (counts) {
            if (!NMVisualRecordObservation(counts,samples,name,NMObservationLimit)) return;
            revision++;
        }
        objc_setAssociatedObject(view,NMHierarchyObservedKey,observationToken,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // Re-attaching an existing sample may make it available for an approval
    // refresh, but must never be enough to meet the two-instance threshold.
    if (!liveSamples) liveSamples=NMVisualWeakIndex();
    NMVisualRemember(liveSamples,view,NMObservationLimit);
}

NSArray<UIView *> *NMInterfaceHierarchyLiveSamples(void) {
    if (!NSThread.isMainThread) return @[];
    NSMutableArray *attached=[NSMutableArray array];
    for (UIView *view in liveSamples.allObjects) {
        if (view.window && !NMInterfaceHierarchyIsSettingsView(view)) [attached addObject:view];
    }
    return [attached copy];
}

NSDictionary *NMInterfaceHierarchySnapshot(void) {
    NMEnsureIndex();
    @synchronized (counts) {
        return @{@"counts":[counts copy],@"samples":[samples copy],
                 @"revision":@(revision),@"generation":@(generation),
                 @"classLimit":@(NMObservationLimit),@"limitReached":@(counts.count>=NMObservationLimit)};
    }
}

BOOL NMInterfaceHierarchyClearObservations(NSUInteger expectedRevision) {
    if (!NSThread.isMainThread) return NO;
    NMEnsureIndex();
    @synchronized (counts) {
        if (revision!=expectedRevision || !counts.count) return NO;
        [counts removeAllObjects];
        [samples removeAllObjects];
        generation++;
        revision++;
    }
    observationToken=[NSObject new];
    [liveSamples removeAllObjects];
    return YES;
}
