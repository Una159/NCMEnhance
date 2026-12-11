#import <UIKit/UIKit.h>
@class NMNativeSettingsProbeResult;
@interface NMSettingsProbeViewController : UITableViewController
- (instancetype)initWithProbeResult:(NMNativeSettingsProbeResult *)result;
@end
