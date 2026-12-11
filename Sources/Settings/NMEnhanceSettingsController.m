#import "NMEnhanceSettingsController.h"
#import "NMSettingsDataSource.h"
#import "NMDiagnosticsViewController.h"
#import "NMRuntimeInspectorViewController.h"
#import "NMEventLogViewController.h"
#import "../Core/NMFeatureRegistry.h"
#import "../Core/NMDiagnosticSnapshot.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMEventStore.h"

@interface NMEnhanceSettingsController () <UISearchResultsUpdating>
@property(nonatomic,strong) NMSettingsDataSource *settingsDataSource;
@property(nonatomic,strong) UISearchController *settingsSearchController;
@end

@implementation NMEnhanceSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"NCMEnhance";
    self.settingsDataSource = [NMSettingsDataSource new];
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self configureSearch];
    NMEventRecord(NMEventLevelInfo, @"settings", @"settings controller opened", nil);
}
- (void)configureSearch {
    UISearchController *search = [[UISearchController alloc] initWithSearchResultsController:nil];
    search.obscuresBackgroundDuringPresentation = NO;
    search.searchResultsUpdater = self;
    search.searchBar.placeholder = @"搜索功能";
    self.settingsSearchController = search;
    self.navigationItem.searchController = search;
    self.navigationItem.hidesSearchBarWhenScrolling = YES;
    self.definesPresentationContext = YES;
}
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self.settingsDataSource applySearchQuery:searchController.searchBar.text ?: @""];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.settingsDataSource.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self.settingsDataSource sectionAtIndex:section].items.count;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return [self.settingsDataSource sectionAtIndex:section].title;
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return [self.settingsDataSource sectionAtIndex:section].footer;
}
- (UITableViewCell *)featureCellForTableView:(UITableView *)tableView item:(NMSettingsItem *)item {
    static NSString *identifier = @"NMFeatureCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
    NMFeatureDescriptor *feature = item.feature;
    cell.textLabel.text = item.title;
    cell.detailTextLabel.text = item.detail;
    cell.detailTextLabel.numberOfLines = 2;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.accessoryType = UITableViewCellAccessoryNone;
    UISwitch *toggle = [UISwitch new];
    toggle.on = NMFeatureIsEnabled(feature);
    toggle.enabled = feature.availability != NMFeatureAvailabilityUnavailable;
    toggle.accessibilityIdentifier = feature.identifier;
    [toggle addTarget:self action:@selector(featureSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    cell.textLabel.textColor = toggle.enabled ? UIColor.labelColor : UIColor.secondaryLabelColor;
    cell.detailTextLabel.textColor = toggle.enabled ? UIColor.secondaryLabelColor : UIColor.tertiaryLabelColor;
    return cell;
}
- (UITableViewCell *)actionCellForTableView:(UITableView *)tableView item:(NMSettingsItem *)item {
    static NSString *identifier = @"NMActionCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
    cell.textLabel.text = item.title;
    cell.detailTextLabel.text = item.detail;
    cell.detailTextLabel.numberOfLines = 2;
    cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NMSettingsItem *item = [self.settingsDataSource itemAtIndexPath:indexPath];
    return item.kind == NMSettingsItemKindFeature
        ? [self featureCellForTableView:tableView item:item]
        : [self actionCellForTableView:tableView item:item];
}
- (void)featureSwitchChanged:(UISwitch *)sender {
    NMFeatureDescriptor *feature = NMFeatureWithIdentifier(sender.accessibilityIdentifier);
    if (!feature) return;
    NMSetFeatureEnabled(feature, sender.on);
    NMEventRecord(NMEventLevelInfo, @"feature", @"preference changed",
                  @{@"identifier": feature.identifier, @"enabled": @(sender.on)});
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NMSettingsItem *item = [self.settingsDataSource itemAtIndexPath:indexPath];
    switch (item.kind) {
        case NMSettingsItemKindFeature: break;
        case NMSettingsItemKindDiagnostics: [self openDiagnostics]; break;
        case NMSettingsItemKindRuntimeInspector: [self openRuntimeInspector]; break;
        case NMSettingsItemKindEventLog: [self openEventLog]; break;
        case NMSettingsItemKindExportJSON: [self exportJSON]; break;
        case NMSettingsItemKindExportReport: [self exportReport]; break;
        case NMSettingsItemKindAbout: [self showAbout]; break;
    }
}
- (void)openDiagnostics {
    NMDiagnosticsViewController *controller = [[NMDiagnosticsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [self.navigationController pushViewController:controller animated:YES];
}
- (void)openRuntimeInspector {
    NMRuntimeInspectorViewController *controller = [[NMRuntimeInspectorViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [self.navigationController pushViewController:controller animated:YES];
}
- (void)openEventLog {
    NMEventLogViewController *controller = [[NMEventLogViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [self.navigationController pushViewController:controller animated:YES];
}
- (void)exportJSON {
    NSError *error = nil;
    NSString *path = NMDiagnosticWriteSnapshot([NMDiagnosticSnapshot capture], &error);
    [self presentExportAtPath:path error:error];
}
- (void)exportReport {
    NSError *error = nil;
    NSString *path = NMDiagnosticWriteCombinedReport([NMDiagnosticSnapshot capture], &error);
    [self presentExportAtPath:path error:error];
}
- (void)presentExportAtPath:(NSString *)path error:(NSError *)error {
    if (path.length == 0) {
        NMEventRecord(NMEventLevelError, @"export", @"diagnostic export failed",
                      @{@"error": error.localizedDescription ?: @"unknown"});
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"导出失败"
                                                                       message:error.localizedDescription ?: @"无法生成诊断文件"
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    NMEventRecord(NMEventLevelInfo, @"export", @"diagnostic export created", @{@"path": path});
    NSURL *url = [NSURL fileURLWithPath:path];
    UIActivityViewController *activity = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    if (activity.popoverPresentationController) {
        activity.popoverPresentationController.sourceView = self.view;
        activity.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    }
    [self presentViewController:activity animated:YES completion:nil];
    NMDiagnosticLog(@"diagnostic export path=%@", path);
}
- (void)showAbout {
    NSDictionary *info = NSBundle.mainBundle.infoDictionary ?: @{};
    NSString *hostVersion = [info[@"CFBundleShortVersionString"] description] ?: @"unknown";
    NSString *message = [NSString stringWithFormat:
        @"网易云音乐 %@\n\nNCMEnhance 采用模块化运行时适配。功能状态以当前宿主版本实际可用性为准。",
        hostVersion];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"NCMEnhance" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
