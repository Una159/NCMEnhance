#import <UIKit/UIKit.h>
typedef NS_ENUM(NSUInteger,NMSuppressionLifecyclePhase){NMSuppressionLifecyclePhaseWindowAttach=0,NMSuppressionLifecyclePhaseLayout,NMSuppressionLifecyclePhaseHierarchyChange};
@interface NMExperienceSuppressionEngine:NSObject
+ (instancetype)sharedEngine;
- (BOOL)suppressKnownAdView:(UIView *)view module:(NSString *)module allowlist:(NSSet<NSString *> *)allowlist phase:(NMSuppressionLifecyclePhase)phase;
- (BOOL)suppressView:(UIView *)view module:(NSString *)module allowlist:(NSSet<NSString *> *)allowlist phase:(NMSuppressionLifecyclePhase)phase;
- (void)reassertKnownAdSuppressionForView:(UIView *)view module:(NSString *)module allowlist:(NSSet<NSString *> *)allowlist phase:(NMSuppressionLifecyclePhase)phase;
- (void)reassertSuppressionForView:(UIView *)view module:(NSString *)module allowlist:(NSSet<NSString *> *)allowlist phase:(NMSuppressionLifecyclePhase)phase;
- (BOOL)isSuppressedView:(UIView *)view;
- (void)restoreViewIfSuppressed:(UIView *)view;
- (NSDictionary *)snapshot;
@end
