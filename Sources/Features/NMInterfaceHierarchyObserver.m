#import "NMInterfaceHierarchyObserver.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMVisualSession.h"
#import <objc/runtime.h>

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

BOOL NMIsHomeTabBar(UIView *view) {
    static Class homeClass;
    static dispatch_once_t once;
    dispatch_once(&once,^{ homeClass=NSClassFromString(@"NMHomeTabbarView"); });
    return homeClass && object_getClass(view)==homeClass;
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

BOOL NMHomeTabBarFitsWindow(UIView *view) {
    if (!NSThread.isMainThread || !NMIsHomeTabBar(view)) return NO;
    UIWindow *window=view.window;
    if (!window || !window.rootViewController || NMInterfaceHierarchyIsSettingsView(view)) return NO;
    for (UIView *node=view; node; node=node.superview) {
        if (node.hidden || node.alpha<=0.01) return NO;
        if (node==window) break;
    }
    // A page sheet can transform the entire presenting view. Use its local
    // coordinates for the bottom gap, then check actual screen intersection.
    UIView *root=window.rootViewController.viewIfLoaded;
    UIView *reference=root && [view isDescendantOfView:root] ? root : window;
    CGRect frame=[view convertRect:view.bounds toView:reference];
    CGRect bounds=reference.bounds;
    CGFloat width=CGRectGetWidth(bounds), height=CGRectGetHeight(bounds);
    CGFloat barHeight=CGRectGetHeight(frame);
    if (!isfinite(width) || !isfinite(height) || width<200 || height<200 ||
        !isfinite(barHeight) || barHeight<36 || barHeight>MIN(180,height*0.45)) return NO;
    CGRect visible=CGRectIntersection(frame,bounds);
    if (CGRectIsEmpty(visible) || CGRectGetWidth(visible)<width*0.60 ||
        CGRectGetHeight(visible)<barHeight*0.75) return NO;
    CGRect screen=[view convertRect:view.bounds toView:window];
    CGRect clip=window.bounds;
    for (UIView *parent=view.superview; parent && parent!=window; parent=parent.superview) {
        if (parent.clipsToBounds)
            clip=CGRectIntersection(clip,[parent convertRect:parent.bounds toView:window]);
    }
    CGRect shown=CGRectIntersection(clip,screen);
    if (CGRectIsEmpty(shown) || CGRectGetWidth(shown)<CGRectGetWidth(window.bounds)*0.55 ||
        CGRectGetHeight(shown)<CGRectGetHeight(screen)*0.75) return NO;
    CGFloat gap=CGRectGetMaxY(bounds)-CGRectGetMaxY(frame);
    return gap>=-2 && gap<=MAX(56,window.safeAreaInsets.bottom+24);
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
