#import "NMInterfaceHierarchyObserver.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMVisualSession.h"
#import <objc/runtime.h>

static const void *NMHierarchyObservedKey=&NMHierarchyObservedKey;
static const NSUInteger NMObservationLimit=120;
static dispatch_queue_t observationQueue;
static NSMutableDictionary *counts;
static NSMutableOrderedSet *samples;
static NSHashTable<UIView *> *liveSamples;

static void NMEnsure(void) {
    static dispatch_once_t once;
    dispatch_once(&once,^{
        observationQueue=dispatch_queue_create("com.una159.ncmenhance.interface-observer",DISPATCH_QUEUE_SERIAL);
        counts=[NSMutableDictionary dictionary];
        samples=[NSMutableOrderedSet orderedSet];
    });
}

void NMInterfaceHierarchyObserveView(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    if (!view.window) {
        [liveSamples removeObject:view];
        return;
    }
    if (!NMPreferenceBool(NMPreferenceInterfaceHierarchyObserver,NO)) return;
    NSString *name=NSStringFromClass(view.class);
    NSString *lower=name.lowercaseString;
    if (!([lower containsString:@"tab"] || [lower containsString:@"navigation"] ||
          [lower containsString:@"search"] || [lower containsString:@"player"] ||
          [lower containsString:@"playbar"])) return;

    // Re-attachment can make a previously counted view available again.
    // Observation still counts distinct instances, not layout/attachment calls.
    if (NMVisualRoleForClassName(name)) {
        if (!liveSamples) liveSamples=NMVisualWeakIndex();
        NMVisualRemember(liveSamples,view,NMObservationLimit);
    }
    if (objc_getAssociatedObject(view,NMHierarchyObservedKey)) return;
    objc_setAssociatedObject(view,NMHierarchyObservedKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NMEnsure();
    dispatch_async(observationQueue,^{
        counts[name]=@([counts[name] unsignedIntegerValue]+1);
        if (samples.count<NMObservationLimit) [samples addObject:name];
    });
}

NSArray<UIView *> *NMInterfaceHierarchyLiveSamples(void) {
    if (!NSThread.isMainThread) return @[];
    return liveSamples.allObjects ?: @[];
}

NSDictionary *NMInterfaceHierarchySnapshot(void) {
    NMEnsure();
    __block NSDictionary *result;
    dispatch_sync(observationQueue,^{
        result=@{@"counts":[counts copy],@"samples":samples.array ?: @[]};
    });
    return result;
}
