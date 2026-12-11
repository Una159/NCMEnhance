#import "NMNativeSettingsBridgeEvidence.h"

static const NSUInteger kNMBridgeEvidenceLimit = 200;
static const void *kNMEvidenceQueueSpecific = &kNMEvidenceQueueSpecific;
static NSMutableArray<NMNativeSettingsBridgeEvidence *> *NMEvidenceItems(void) {
    static NSMutableArray *items;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ items=[NSMutableArray array]; });
    return items;
}
static dispatch_queue_t NMEvidenceQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{\n        queue=dispatch_queue_create("com.una159.ncmenhance.bridge-evidence", DISPATCH_QUEUE_SERIAL);\n        dispatch_queue_set_specific(queue, kNMEvidenceQueueSpecific, (void *)kNMEvidenceQueueSpecific, NULL);\n    });
    return queue;
}

static void NMEvidenceSync(dispatch_block_t block) {
    if(!block) return;
    if(dispatch_get_specific(kNMEvidenceQueueSpecific)) block();
    else dispatch_sync(NMEvidenceQueue(), block);
}

@interface NMNativeSettingsBridgeEvidence ()
@property(nonatomic,copy,readwrite) NSDate *timestamp;
@property(nonatomic,copy,readwrite) NSString *category;
@property(nonatomic,copy,readwrite) NSString *runtimeClass;
@property(nonatomic,copy,readwrite) NSString *selector;
@property(nonatomic,copy,readwrite) NSString *typeEncoding;
@property(nonatomic,copy,readwrite) NSDictionary *metadata;
@end

@implementation NMNativeSettingsBridgeEvidence
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"timestamp": @([self.timestamp timeIntervalSince1970]),
        @"category": self.category ?: @"",
        @"runtimeClass": self.runtimeClass ?: @"",
        @"selector": self.selector ?: @"",
        @"typeEncoding": self.typeEncoding ?: @"",
        @"metadata": self.metadata ?: @{}
    };
}
@end

void NMRecordSettingsBridgeEvidence(NSString *category,
                                    NSString *runtimeClass,
                                    NSString *selector,
                                    NSString *typeEncoding,
                                    NSDictionary *metadata) {
    NMNativeSettingsBridgeEvidence *item=[NMNativeSettingsBridgeEvidence new];
    item.timestamp=[NSDate date];
    item.category=category?:@"unknown";
    item.runtimeClass=runtimeClass?:@"";
    item.selector=selector?:@"";
    item.typeEncoding=typeEncoding?:@"";
    item.metadata=metadata?:@{};
    dispatch_async(NMEvidenceQueue(), ^{
        NSMutableArray *items=NMEvidenceItems();
        [items addObject:item];
        if(items.count>kNMBridgeEvidenceLimit)
            [items removeObjectsInRange:NSMakeRange(0,items.count-kNMBridgeEvidenceLimit)];
    });
}

NSArray<NMNativeSettingsBridgeEvidence *> *NMSettingsBridgeEvidenceRecent(NSUInteger limit) {
    __block NSArray *result=@[];
    NMEvidenceSync(^{
        NSArray *items=[NMEvidenceItems() copy];
        if(limit==0 || !items.count){result=@[];return;}
        NSUInteger count=MIN(limit,items.count);
        NSArray *slice=[items subarrayWithRange:NSMakeRange(items.count-count,count)];
        result=[[slice reverseObjectEnumerator] allObjects];
    });
    return result;
}

NSDictionary *NMSettingsBridgeEvidenceSummary(void) {
    __block NSDictionary *summary=@{};
    NMEvidenceSync(^{
        NSMutableDictionary *categories=[NSMutableDictionary dictionary];
        NSMutableSet *classes=[NSMutableSet set];
        NSMutableSet *selectors=[NSMutableSet set];
        for(NMNativeSettingsBridgeEvidence *item in NMEvidenceItems()){
            categories[item.category]=@([categories[item.category] unsignedIntegerValue]+1);
            if(item.runtimeClass.length)[classes addObject:item.runtimeClass];
            if(item.selector.length)[selectors addObject:item.selector];
        }
        summary=@{
            @"total":@(NMEvidenceItems().count),
            @"categories":categories,
            @"runtimeClasses":[[classes allObjects] sortedArrayUsingSelector:@selector(compare:)],
            @"selectors":[[selectors allObjects] sortedArrayUsingSelector:@selector(compare:)]
        };
    });
    return summary;
}

void NMSettingsBridgeEvidenceClear(void) {
    NMEvidenceSync(^{ [NMEvidenceItems() removeAllObjects]; });
}
