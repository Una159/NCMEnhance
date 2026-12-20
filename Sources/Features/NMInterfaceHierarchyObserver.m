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
