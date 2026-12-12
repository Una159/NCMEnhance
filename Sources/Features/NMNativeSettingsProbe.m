#import "NMNativeSettingsProbe.h"
#import "../Core/NMRuntimeIntrospection.h"
#import "../Core/NMEventStore.h"

static dispatch_queue_t NMProbeStateQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ queue=dispatch_queue_create("com.una159.ncmenhance.settings-probe", DISPATCH_QUEUE_SERIAL); });
    return queue;
}
static NMNativeSettingsProbeResult *gLatestProbe;

@interface NMNativeSettingsProbeResult ()
@property(nonatomic,copy,readwrite) NSDate *capturedAt;
@property(nonatomic,copy,readwrite) NSString *hostClass;
@property(nonatomic,copy,readwrite) NSString *containerClass;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *visibleCellClasses;
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,NSNumber *> *cellClassCounts;
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,NSNumber *> *viewClassHistogram;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *candidateViews;
@property(nonatomic,copy,readwrite) NSArray<NSDictionary *> *listContainers;
@property(nonatomic,assign,readwrite) NSUInteger viewCount;
@property(nonatomic,assign,readwrite) NSUInteger visibleViewCount;
@property(nonatomic,assign,readwrite) NSUInteger sectionCount;
@property(nonatomic,assign,readwrite) NSUInteger itemCount;
@property(nonatomic,assign,readwrite) BOOL hasTableView;
@property(nonatomic,assign,readwrite) BOOL hasCollectionView;
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,id> *runtimeCapabilities;
@end

@implementation NMNativeSettingsProbeResult
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"capturedAt": @([self.capturedAt timeIntervalSince1970]),
        @"hostClass": self.hostClass ?: @"",
        @"containerClass": self.containerClass ?: @"",
        @"visibleCellClasses": self.visibleCellClasses ?: @[],
        @"cellClassCounts": self.cellClassCounts ?: @{},
        @"viewClassHistogram": self.viewClassHistogram ?: @{},
        @"candidateViews": self.candidateViews ?: @[],
        @"listContainers": self.listContainers ?: @[],
        @"viewCount": @(self.viewCount),
        @"visibleViewCount": @(self.visibleViewCount),
        @"sectionCount": @(self.sectionCount),
        @"itemCount": @(self.itemCount),
        @"hasTableView": @(self.hasTableView),
        @"hasCollectionView": @(self.hasCollectionView),
        @"runtimeCapabilities": self.runtimeCapabilities ?: @{}
    };
}
@end

NSArray<UIView *> *NMSettingsDescendantViews(UIView *root, NSUInteger maximumCount) {
    if(!root || maximumCount==0) return @[];
    NSMutableArray<UIView *> *result=[NSMutableArray array];
    NSMutableArray<UIView *> *queue=[NSMutableArray arrayWithObject:root];
    while(queue.count && result.count<maximumCount) {
        UIView *view=queue.firstObject;
        [queue removeObjectAtIndex:0];
        [result addObject:view];
        for(UIView *child in view.subviews) {
            if(result.count+queue.count>=maximumCount) break;
            [queue addObject:child];
        }
    }
    return result;
}

NSString *NMSettingsDescribeView(UIView *view) {
    if(!view) return @"";
    CGRect frame=view.frame;
    return [NSString stringWithFormat:@"%@ frame=(%.0f,%.0f,%.0f,%.0f) hidden=%d alpha=%.2f window=%d",
            NSStringFromClass(view.class),frame.origin.x,frame.origin.y,
            frame.size.width,frame.size.height,view.hidden,view.alpha,view.window!=nil];
}

static BOOL NMViewVisible(UIView *view) {
    if(!view || view.hidden || view.alpha<=0.01) return NO;
    if(CGRectIsEmpty(view.bounds)) return NO;
    return YES;
}
static void NMIncrement(NSMutableDictionary<NSString *,NSNumber *> *dictionary, NSString *key) {
    if(!key.length) return;
    dictionary[key]=@([dictionary[key] unsignedIntegerValue]+1);
}
static NSDictionary *NMTableSnapshot(UITableView *table) {
    NSInteger sections=[table numberOfSections];
    NSUInteger items=0;
    NSMutableArray *counts=[NSMutableArray array];
    for(NSInteger section=0;section<sections;section++) {
        NSInteger rows=[table numberOfRowsInSection:section];
        if(rows<0) rows=0;
        items+=(NSUInteger)rows;
        [counts addObject:@(rows)];
    }
    return @{@"class":NSStringFromClass(table.class)?:@"",
             @"kind":@"table",@"sections":@(MAX(sections,0)),@"items":@(items),
             @"counts":counts,@"visibleCells":@(table.visibleCells.count)};
}
static NSDictionary *NMCollectionSnapshot(UICollectionView *collection) {
    NSInteger sections=[collection numberOfSections];
    NSUInteger items=0;
    NSMutableArray *counts=[NSMutableArray array];
    for(NSInteger section=0;section<sections;section++) {
        NSInteger count=[collection numberOfItemsInSection:section];
        if(count<0) count=0;
        items+=(NSUInteger)count;
        [counts addObject:@(count)];
    }
    return @{@"class":NSStringFromClass(collection.class)?:@"",
             @"kind":@"collection",@"sections":@(MAX(sections,0)),@"items":@(items),
             @"counts":counts,@"visibleCells":@(collection.visibleCells.count)};
}

NMNativeSettingsProbeResult *NMProbeNativeSettingsHost(UIViewController *host) {
    NSCAssert(NSThread.isMainThread, @"settings hierarchy probe must run on main thread");
    NMNativeSettingsProbeResult *result=[NMNativeSettingsProbeResult new];
    result.capturedAt=[NSDate date];
    result.hostClass=host?NSStringFromClass(host.class):@"";
    UIView *root=host.viewIfLoaded;
    result.containerClass=root?NSStringFromClass(root.class):@"";

    NSArray<UIView *> *views=NMSettingsDescendantViews(root,1200);
    result.viewCount=views.count;
    NSMutableDictionary *histogram=[NSMutableDictionary dictionary];
    NSMutableDictionary *cellCounts=[NSMutableDictionary dictionary];
    NSMutableOrderedSet *cellClasses=[NSMutableOrderedSet orderedSet];
    NSMutableArray *candidates=[NSMutableArray array];
    NSMutableArray *containers=[NSMutableArray array];
    NSUInteger visible=0,sections=0,items=0;
    BOOL tableFound=NO,collectionFound=NO;

    for(UIView *view in views) {
        NSString *name=NSStringFromClass(view.class)?:@"";
        NMIncrement(histogram,name);
        if(NMViewVisible(view)) visible++;

        if([view isKindOfClass:UITableView.class]) {
            tableFound=YES;
            NSDictionary *snapshot=NMTableSnapshot((UITableView *)view);
            [containers addObject:snapshot];
            sections+=[snapshot[@"sections"] unsignedIntegerValue];
            items+=[snapshot[@"items"] unsignedIntegerValue];
        } else if([view isKindOfClass:UICollectionView.class]) {
            collectionFound=YES;
            NSDictionary *snapshot=NMCollectionSnapshot((UICollectionView *)view);
            [containers addObject:snapshot];
            sections+=[snapshot[@"sections"] unsignedIntegerValue];
            items+=[snapshot[@"items"] unsignedIntegerValue];
        }

        if([view isKindOfClass:UITableViewCell.class] || [view isKindOfClass:UICollectionViewCell.class]) {
            [cellClasses addObject:name];
            NMIncrement(cellCounts,name);
        }

        NSString *lower=name.lowercaseString;
        if(([lower containsString:@"setting"] || [lower containsString:@"brick"] ||
            [lower containsString:@"cell"] || [lower containsString:@"section"]) &&
           candidates.count<160) {
            [candidates addObject:NMSettingsDescribeView(view)];
        }
    }

    result.visibleCellClasses=cellClasses.array;
    result.cellClassCounts=[cellCounts copy];
    result.viewClassHistogram=[histogram copy];
    result.candidateViews=[candidates copy];
    result.listContainers=[containers copy];
    result.visibleViewCount=visible;
    result.sectionCount=sections;
    result.itemCount=items;
    result.hasTableView=tableFound;
    result.hasCollectionView=collectionFound;
    result.runtimeCapabilities=NMRuntimeSettingsCapabilitySnapshot();

    dispatch_async(NMProbeStateQueue(), ^{ gLatestProbe=result; });
    NMEventRecord(NMEventLevelInfo,@"settings.probe",@"native settings host probed",[result dictionaryRepresentation]);
    return result;
}

NMNativeSettingsProbeResult *NMLatestNativeSettingsProbeResult(void) {
    __block NMNativeSettingsProbeResult *result=nil;
    dispatch_sync(NMProbeStateQueue(), ^{ result=gLatestProbe; });
    return result;
}

NSDictionary *NMNativeSettingsProbeSummary(void) {
    NMNativeSettingsProbeResult *probe=NMLatestNativeSettingsProbeResult();
    if(!probe) return @{@"available":@NO};
    NSMutableDictionary *summary=[[probe dictionaryRepresentation] mutableCopy];
    summary[@"available"]=@YES;
    return summary;
}
