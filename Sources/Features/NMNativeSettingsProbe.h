#import <UIKit/UIKit.h>

@interface NMNativeSettingsProbeResult : NSObject
@property(nonatomic,copy,readonly) NSString *hostClass;
@property(nonatomic,copy,readonly) NSString *containerClass;
@property(nonatomic,copy,readonly) NSArray<NSString *> *visibleCellClasses;
@property(nonatomic,copy,readonly) NSArray<NSString *> *candidateViews;
@property(nonatomic,assign,readonly) NSUInteger viewCount;
@property(nonatomic,assign,readonly) BOOL hasTableView;
@property(nonatomic,assign,readonly) BOOL hasCollectionView;
@property(nonatomic,copy,readonly) NSDictionary<NSString *,id> *runtimeCapabilities;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT NMNativeSettingsProbeResult *NMProbeNativeSettingsHost(UIViewController *host);
FOUNDATION_EXPORT NSArray<UIView *> *NMSettingsDescendantViews(UIView *root, NSUInteger maximumCount);
FOUNDATION_EXPORT NSString *NMSettingsDescribeView(UIView *view);
