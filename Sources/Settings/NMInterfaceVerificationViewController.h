#import <UIKit/UIKit.h>
@interface NMInterfaceVerificationViewController : UITableViewController
// Restrict the list to surfaces used by one preview, not the global observer.
- (instancetype)initForEffectIdentifier:(NSString *)identifier;
@end
