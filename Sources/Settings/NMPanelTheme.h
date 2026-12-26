#import <UIKit/UIKit.h>

FOUNDATION_EXPORT NSDictionary *NMPanelThemeSaved(void);
FOUNDATION_EXPORT BOOL NMPanelThemeSave(NSDictionary *draft, NSDictionary *expected);
FOUNDATION_EXPORT void NMPanelThemeImportPhoto(NSURL *source, void (^completion)(NSString *name, NSError *error));
FOUNDATION_EXPORT void NMPanelThemeDiscardUnreferenced(NSArray<NSString *> *names);

// Explicit scope: only plugin-owned controllers inherit this class. No host hooks.
@interface NMPanelTableController : UITableViewController
@property(nonatomic,copy) NSDictionary *nm_themeDraft;
- (void)nm_refreshPanelTheme;
- (void)nm_setPanelOverlay:(UIView *)overlay;
@end
