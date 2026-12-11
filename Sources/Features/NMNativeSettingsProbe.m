#import "NMNativeSettingsProbe.h"
#import "../Core/NMRuntimeIntrospection.h"
#import "../Core/NMEventStore.h"

@interface NMNativeSettingsProbeResult ()
@property(nonatomic,copy,readwrite) NSString *hostClass;
@property(nonatomic,copy,readwrite) NSString *containerClass;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *visibleCellClasses;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *candidateViews;
@property(nonatomic,assign,readwrite) NSUInteger viewCount;
@property(nonatomic,assign,readwrite) BOOL hasTableView;
@property(nonatomic,assign,readwrite) BOOL hasCollectionView;
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,id> *runtimeCapabilities;
@end

@implementation NMNativeSettingsProbeResult
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"hostClass": self.hostClass ?: @"",
        @"containerClass": self.containerClass ?: @"",
        @"visibleCellClasses": self.visibleCellClasses ?: @[],
        @"candidateViews": self.candidateViews ?: @[],
        @"viewCount": @(self.viewCount),
        @"hasTableView": @(self.hasTableView),
        @"hasCollectionView": @(self.hasCollectionView),
        @"runtimeCapabilities": self.runtimeCapabilities ?: @{}
    };
}
@end

NSArray<UIView *> *NMSettingsDescendantViews(UIView *root, NSUInteger maximumCount) {
    if (!root || maximumCount == 0) return @[];
    NSMutableArray<UIView *> *result = [NSMutableArray array];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    while (queue.count && result.count < maximumCount) {
        UIView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        [result addObject:view];
        for (UIView *child in view.subviews) {
            if (result.count + queue.count >= maximumCount) break;
            [queue addObject:child];
        }
    }
    return result;
}

NSString *NMSettingsDescribeView(UIView *view) {
    if (!view) return @"";
    NSString *className = NSStringFromClass(view.class);
    CGRect frame = view.frame;
    return [NSString stringWithFormat:@"%@ frame=(%.0f,%.0f,%.0f,%.0f) hidden=%d alpha=%.2f",
            className,
            frame.origin.x, frame.origin.y, frame.size.width, frame.size.height,
            view.hidden, view.alpha];
}

NMNativeSettingsProbeResult *NMProbeNativeSettingsHost(UIViewController *host) {
    NMNativeSettingsProbeResult *result = [NMNativeSettingsProbeResult new];
    result.hostClass = host ? NSStringFromClass(host.class) : @"";
    result.containerClass = host.viewIfLoaded ? NSStringFromClass(host.viewIfLoaded.class) : @"";
    NSArray<UIView *> *views = NMSettingsDescendantViews(host.viewIfLoaded, 600);
    result.viewCount = views.count;

    NSMutableOrderedSet *cellClasses = [NSMutableOrderedSet orderedSet];
    NSMutableArray *candidates = [NSMutableArray array];
    BOOL table = NO;
    BOOL collection = NO;

    for (UIView *view in views) {
        if ([view isKindOfClass:UITableView.class]) table = YES;
        if ([view isKindOfClass:UICollectionView.class]) collection = YES;
        if ([view isKindOfClass:UITableViewCell.class] ||
            [view isKindOfClass:UICollectionViewCell.class]) {
            [cellClasses addObject:NSStringFromClass(view.class)];
        }

        NSString *name = NSStringFromClass(view.class);
        NSString *lower = name.lowercaseString;
        if ([lower containsString:@"setting"] ||
            [lower containsString:@"brick"] ||
            [lower containsString:@"cell"]) {
            if (candidates.count < 80) [candidates addObject:NMSettingsDescribeView(view)];
        }
    }

    result.visibleCellClasses = cellClasses.array;
    result.candidateViews = candidates;
    result.hasTableView = table;
    result.hasCollectionView = collection;
    result.runtimeCapabilities = NMRuntimeSettingsCapabilitySnapshot();

    NMEventRecord(NMEventLevelInfo,
                  @"settings.probe",
                  @"native settings host probed",
                  [result dictionaryRepresentation]);
    return result;
}
