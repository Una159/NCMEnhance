#import "NMSettingsRuntimeInventory.h"
#import "NMRuntimeIntrospection.h"
#import "NMSettingsContractValidator.h"
#import "../Features/NMNativeSettingsProbe.h"

static const NSUInteger NMSettingsInventoryLimit=40;
static dispatch_queue_t NMSettingsInventoryQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        queue=dispatch_queue_create("com.una159.ncmenhance.settings-inventory",DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}
static NSMutableArray<NMSettingsRuntimeInventory *> *NMSettingsInventoryStorage(void) {
    static NSMutableArray *storage;
    static dispatch_once_t once;
    dispatch_once(&once,^{storage=[NSMutableArray array];});
    return storage;
}

@interface NMSettingsRuntimeInventory ()
@property(nonatomic,copy,readwrite) NSDate *capturedAt;
@property(nonatomic,copy,readwrite) NSString *captureReason;
@property(nonatomic,copy,readwrite) NSString *hostClassName;
@property(nonatomic,copy,readwrite) NSString *containerClassName;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *visibleCellClasses;
@property(nonatomic,copy,readwrite) NSArray<NSDictionary *> *runtimeClasses;
@property(nonatomic,copy,readwrite) NSArray<NSDictionary *> *candidateViews;
@property(nonatomic,assign,readwrite) NSUInteger descendantViewCount;
@property(nonatomic,assign,readwrite) BOOL hasTableView;
@property(nonatomic,assign,readwrite) BOOL hasCollectionView;
@property(nonatomic,copy,readwrite) NSDictionary *contractValidation;
@end

@implementation NMSettingsRuntimeInventory
+ (instancetype)captureFromHost:(UIViewController *)host reason:(NSString *)reason {
    NMSettingsRuntimeInventory *inventory=[NMSettingsRuntimeInventory new];
    inventory.capturedAt=[NSDate date];
    inventory.captureReason=reason.length ? [reason copy] : @"unspecified";
    inventory.hostClassName=host ? NSStringFromClass(host.class) : @"";

    NMNativeSettingsProbeResult *probe=host ? NMProbeNativeSettingsHost(host) : nil;
    inventory.containerClassName=probe.containerClass ?: @"";
    inventory.visibleCellClasses=probe.visibleCellClasses ?: @[];
    inventory.candidateViews=probe.candidateViews ?: @[];
    inventory.descendantViewCount=probe.viewCount;
    inventory.hasTableView=probe.hasTableView;
    inventory.hasCollectionView=probe.hasCollectionView;
    inventory.contractValidation=NMSettingsContractValidationSnapshot();

    NSMutableOrderedSet *names=[NSMutableOrderedSet orderedSet];
    [names addObjectsFromArray:NMRuntimeClassCandidatesForSettings()];
    [names addObjectsFromArray:NMRuntimeClassCandidatesForSettingsCell()];
    [names addObjectsFromArray:NMRuntimeClassCandidatesForSettingsFrame()];
    [names addObjectsFromArray:inventory.visibleCellClasses];

    NSMutableArray *classes=[NSMutableArray array];
    for(NSString *name in names) {
        if(!name.length) continue;
        NMRuntimeClassInfo *info=[NMRuntimeClassInfo inspectClassNamed:name];
        if(!info.available && ![name hasPrefix:@"BNUser"] && ![name hasPrefix:@"_Tt"]) continue;
        [classes addObject:[info dictionaryRepresentation]];
    }
    inventory.runtimeClasses=classes;
    return inventory;
}

- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"capturedAt": @([self.capturedAt timeIntervalSince1970]),
        @"captureReason": self.captureReason ?: @"",
        @"hostClass": self.hostClassName ?: @"",
        @"containerClass": self.containerClassName ?: @"",
        @"visibleCellClasses": self.visibleCellClasses ?: @[],
        @"runtimeClasses": self.runtimeClasses ?: @[],
        @"candidateViews": self.candidateViews ?: @[],
        @"descendantViewCount": @(self.descendantViewCount),
        @"hasTableView": @(self.hasTableView),
        @"hasCollectionView": @(self.hasCollectionView),
        @"contractValidation": self.contractValidation ?: @{}
    };
}
@end

void NMRecordSettingsRuntimeInventory(UIViewController *host, NSString *reason) {
    if(!host) return;
    NMSettingsRuntimeInventory *inventory=[NMSettingsRuntimeInventory captureFromHost:host reason:reason];
    dispatch_async(NMSettingsInventoryQueue(),^{
        NSMutableArray *storage=NMSettingsInventoryStorage();
        [storage addObject:inventory];
        while(storage.count>NMSettingsInventoryLimit) [storage removeObjectAtIndex:0];
    });
}

NMSettingsRuntimeInventory *NMLatestSettingsRuntimeInventory(void) {
    __block NMSettingsRuntimeInventory *result=nil;
    dispatch_sync(NMSettingsInventoryQueue(),^{
        result=NMSettingsInventoryStorage().lastObject;
    });
    return result;
}

NSArray<NMSettingsRuntimeInventory *> *NMRecentSettingsRuntimeInventories(NSUInteger limit) {
    __block NSArray *result=@[];
    dispatch_sync(NMSettingsInventoryQueue(),^{
        NSArray *storage=[NMSettingsInventoryStorage() copy];
        NSUInteger count=MIN(limit,storage.count);
        if(!count) return;
        result=[[storage subarrayWithRange:NSMakeRange(storage.count-count,count)] reverseObjectEnumerator].allObjects;
    });
    return result;
}

static NSSet *NMStringSet(NSArray<NSString *> *items) {
    return [NSSet setWithArray:items ?: @[]];
}
static NSArray *NMSortedDifference(NSSet *left, NSSet *right) {
    NSMutableSet *difference=[left mutableCopy];
    [difference minusSet:right];
    return [[difference allObjects] sortedArrayUsingSelector:@selector(compare:)];
}

NSDictionary *NMSettingsRuntimeInventoryDiff(
    NMSettingsRuntimeInventory *older,
    NMSettingsRuntimeInventory *newer
) {
    if(!older || !newer) return @{};
    NSSet *oldCells=NMStringSet(older.visibleCellClasses);
    NSSet *newCells=NMStringSet(newer.visibleCellClasses);

    NSMutableSet *oldClasses=[NSMutableSet set];
    for(NSDictionary *item in older.runtimeClasses) {
        NSString *name=item[@"resolvedName"];
        if(name.length) [oldClasses addObject:name];
    }
    NSMutableSet *newClasses=[NSMutableSet set];
    for(NSDictionary *item in newer.runtimeClasses) {
        NSString *name=item[@"resolvedName"];
        if(name.length) [newClasses addObject:name];
    }

    return @{
        @"captureReasonChanged": @(![older.captureReason isEqualToString:newer.captureReason]),
        @"hostChanged": @(![older.hostClassName isEqualToString:newer.hostClassName]),
        @"containerChanged": @(![older.containerClassName isEqualToString:newer.containerClassName]),
        @"addedVisibleCells": NMSortedDifference(newCells,oldCells),
        @"removedVisibleCells": NMSortedDifference(oldCells,newCells),
        @"addedRuntimeClasses": NMSortedDifference(newClasses,oldClasses),
        @"removedRuntimeClasses": NMSortedDifference(oldClasses,newClasses),
        @"viewCountDelta": @((NSInteger)newer.descendantViewCount-(NSInteger)older.descendantViewCount),
        @"tableViewChanged": @(older.hasTableView!=newer.hasTableView),
        @"collectionViewChanged": @(older.hasCollectionView!=newer.hasCollectionView)
    };
}

NSDictionary *NMSettingsRuntimeInventorySummary(void) {
    NSArray *recent=NMRecentSettingsRuntimeInventories(2);
    NMSettingsRuntimeInventory *latest=recent.firstObject;
    NMSettingsRuntimeInventory *previous=recent.count>1 ? recent[1] : nil;
    if(!latest) {
        return @{
            @"count": @0,
            @"latest": @{},
            @"diffFromPrevious": @{}
        };
    }
    __block NSUInteger total=0;
    dispatch_sync(NMSettingsInventoryQueue(),^{total=NMSettingsInventoryStorage().count;});
    return @{
        @"count": @(total),
        @"latest": [latest dictionaryRepresentation],
        @"diffFromPrevious": previous ? NMSettingsRuntimeInventoryDiff(previous,latest) : @{}
    };
}
