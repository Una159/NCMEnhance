#import "NMPanelTheme.h"
@interface NMInterfaceVerificationViewController : NMPanelTableController
// Restrict the list to surfaces used by one preview, not the global observer.
- (instancetype)initForEffectIdentifier:(NSString *)identifier;
@end
