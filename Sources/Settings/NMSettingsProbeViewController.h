#import "NMPanelTheme.h"
@class NMNativeSettingsProbeResult;
@interface NMSettingsProbeViewController : NMPanelTableController
- (instancetype)initWithProbeResult:(NMNativeSettingsProbeResult *)result;
@end
