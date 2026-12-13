#import "NMHostLifecycleMonitor.h"
#import "NMEventStore.h"

static const NSUInteger NMHostLifecycleMaximumCount = 120;

@interface NMHostLifecycleSnapshot ()
@property(nonatomic,strong,readwrite) NSDate *date;
@property(nonatomic,copy,readwrite) NSString *controllerClass;
@property(nonatomic,copy,readwrite) NSString *event;
@property(nonatomic,assign,readwrite) BOOL visible;
@property(nonatomic,assign,readwrite) BOOL hasNavigationController;
@property(nonatomic,assign,readwrite) NSUInteger childControllerCount;
@property(nonatomic,assign,readwrite) NSUInteger descendantViewCount;
@end

@implementation NMHostLifecycleSnapshot
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"date": @([self.date timeIntervalSince1970]),
        @"controllerClass": self.controllerClass ?: @"",
        @"event": self.event ?: @"",
        @"visible": @(self.visible),
        @"hasNavigationController": @(self.hasNavigationController),
        @"childControllerCount": @(self.childControllerCount),
        @"descendantViewCount": @(self.descendantViewCount)
    };
}
@end

static dispatch_queue_t NMLifecycleQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        queue = dispatch_queue_create("com.una159.ncmenhance.lifecycle", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

static NSMutableArray<NMHostLifecycleSnapshot *> *NMLifecycleSnapshots(void) {
    static NSMutableArray *items;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ items = [NSMutableArray array]; });
    return items;
}

static NSUInteger NMCountViews(UIView *root, NSUInteger limit) {
    if (!root || !limit) return 0;
    NSUInteger count = 0;
    NSUInteger cursor = 0;
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    // Advance a cursor instead of removing index 0 on every iteration.
    // This keeps bounded breadth-first diagnostics linear in the view count.
    while (cursor < queue.count && count < limit) {
        UIView *view = queue[cursor++];
        count++;
        for (UIView *child in view.subviews) {
            if (queue.count >= limit) break;
            [queue addObject:child];
        }
    }
    return count;
}

void NMHostLifecycleRecord(UIViewController *controller, NSString *event) {
    if (!controller) return;
    NMHostLifecycleSnapshot *snapshot = [NMHostLifecycleSnapshot new];
    snapshot.date = [NSDate date];
    snapshot.controllerClass = NSStringFromClass(controller.class);
    snapshot.event = event ?: @"unknown";
    UIView *loadedView = controller.viewIfLoaded;
    snapshot.visible = loadedView.window != nil;
    snapshot.hasNavigationController = controller.navigationController != nil;
    snapshot.childControllerCount = controller.childViewControllers.count;
    // Hierarchy inspection is diagnostic only: never force view loading.
    // Avoid traversing offscreen trees during rapid navigation transitions.
    // Keep normal lifecycle callbacks lightweight; inspect the view tree
    // only for explicit diagnostic capture events.
    BOOL captureHierarchy = [event isEqualToString:@"diagnostic.snapshot"];
    snapshot.descendantViewCount = (snapshot.visible && captureHierarchy)
        ? NMCountViews(loadedView, 800) : 0;

    dispatch_async(NMLifecycleQueue(), ^{
        [NMLifecycleSnapshots() addObject:snapshot];
        if (NMLifecycleSnapshots().count > NMHostLifecycleMaximumCount) {
            NSUInteger overflow = NMLifecycleSnapshots().count - NMHostLifecycleMaximumCount;
            [NMLifecycleSnapshots() removeObjectsInRange:NSMakeRange(0, overflow)];
        }
    });

    NMEventRecord(NMEventLevelDebug, @"lifecycle", event ?: @"unknown",
                  @{@"controller": snapshot.controllerClass,
                    @"visible": @(snapshot.visible),
                    @"views": @(snapshot.descendantViewCount)});
}

NSArray<NMHostLifecycleSnapshot *> *NMHostLifecycleRecent(NSUInteger limit) {
    __block NSArray *result = nil;
    dispatch_sync(NMLifecycleQueue(), ^{
        NSUInteger count = MIN(limit ?: NMHostLifecycleMaximumCount, NMLifecycleSnapshots().count);
        if (!count) { result = @[]; return; }
        NSArray *slice = [NMLifecycleSnapshots() subarrayWithRange:
                          NSMakeRange(NMLifecycleSnapshots().count - count, count)];
        result = [[slice reverseObjectEnumerator] allObjects];
    });
    return result ?: @[];
}

NSDictionary *NMHostLifecycleSummary(void) {
    NSArray *items = NMHostLifecycleRecent(NMHostLifecycleMaximumCount);
    NSMutableDictionary *events = [NSMutableDictionary dictionary];
    NSMutableDictionary *controllers = [NSMutableDictionary dictionary];
    for (NMHostLifecycleSnapshot *snapshot in items) {
        events[snapshot.event] = @([events[snapshot.event] unsignedIntegerValue] + 1);
        controllers[snapshot.controllerClass] = @([controllers[snapshot.controllerClass] unsignedIntegerValue] + 1);
    }
    return @{@"total": @(items.count), @"events": events, @"controllers": controllers};
}

void NMHostLifecycleClear(void) {
    dispatch_sync(NMLifecycleQueue(), ^{ [NMLifecycleSnapshots() removeAllObjects]; });
}
