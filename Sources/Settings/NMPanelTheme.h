#import <UIKit/UIKit.h>

FOUNDATION_EXPORT NSDictionary *NMPanelThemeSaved(void);

// Explicit scope: only plugin-owned controllers inherit this class. No host hooks.
@interface NMPanelTableController : UITableViewController
@property(nonatomic,copy) NSDictionary *nm_themeDraft;
- (void)nm_refreshPanelTheme;
- (void)nm_setPanelOverlay:(UIView *)overlay;
@end
