#import "NMPanelTheme.h"
#import "../Core/NMPanelThemePolicy.h"
#import "../Features/NMInterfaceHierarchyObserver.h"

// Legacy preferences remain read-only for migration and report compatibility.
// Do not load, write or delete old wallpaper files during plugin navigation.
NSDictionary *NMPanelThemeSaved(void) {
    return NMPanelThemeNormalize([NSUserDefaults.standardUserDefaults dictionaryForKey:@"NCMEnhance.panelTheme.v1"]);
}

// Plugin UI is intentionally plain. Legacy wallpaper/theme preferences are
// retained for compatibility but never applied to the settings interface.
@implementation NMPanelTableController
- (instancetype)initWithStyle:(UITableViewStyle)style {
    (void)style;
    return [super initWithStyle:UITableViewStylePlain];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    NMInterfaceHierarchyMarkSettingsRoot(self.tableView);
    [self nm_refreshPanelTheme];
}
- (void)nm_refreshPanelTheme {
    if (!self.isViewLoaded) return;
    self.tableView.backgroundColor=UIColor.systemBackgroundColor;
    self.tableView.separatorStyle=UITableViewCellSeparatorStyleSingleLine;
    self.tableView.separatorColor=UIColor.separatorColor;
}
- (void)nm_setPanelOverlay:(UIView *)overlay {
    self.tableView.backgroundView=overlay;
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self nm_refreshPanelTheme];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self nm_refreshPanelTheme];
}
- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    // Native table cells retain their normal system backgrounds and selection.
}
@end
