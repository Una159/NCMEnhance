#import <UIKit/UIKit.h>
#import "NMNativeSettingsTransaction.h"
@interface NMNativeSettingsMutationExecutor:NSObject
+ (instancetype)sharedExecutor;
- (BOOL)executeForHost:(UIViewController *)host transaction:(NMNativeSettingsTransaction *)transaction error:(NSError **)error;
- (NSDictionary *)diagnosticSnapshot;
@end
