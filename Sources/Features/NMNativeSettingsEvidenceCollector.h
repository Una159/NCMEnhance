#import <UIKit/UIKit.h>
@interface NMNativeSettingsEvidenceCollector:NSObject
+ (instancetype)sharedCollector;
- (void)observeSettingsHost:(UIViewController *)host;
- (NSDictionary *)snapshot;
@end
