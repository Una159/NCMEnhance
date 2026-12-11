#import <UIKit/UIKit.h>

@interface NMHostLifecycleSnapshot : NSObject
@property(nonatomic,strong,readonly) NSDate *date;
@property(nonatomic,copy,readonly) NSString *controllerClass;
@property(nonatomic,copy,readonly) NSString *event;
@property(nonatomic,assign,readonly) BOOL visible;
@property(nonatomic,assign,readonly) BOOL hasNavigationController;
@property(nonatomic,assign,readonly) NSUInteger childControllerCount;
@property(nonatomic,assign,readonly) NSUInteger descendantViewCount;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT void NMHostLifecycleRecord(UIViewController *controller, NSString *event);
FOUNDATION_EXPORT NSArray<NMHostLifecycleSnapshot *> *NMHostLifecycleRecent(NSUInteger limit);
FOUNDATION_EXPORT NSDictionary *NMHostLifecycleSummary(void);
FOUNDATION_EXPORT void NMHostLifecycleClear(void);
