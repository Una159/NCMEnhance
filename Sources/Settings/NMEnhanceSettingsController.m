#import "NMEnhanceSettingsController.h"
#import "NMSettingsDataSource.h"
#import "NMDiagnosticsViewController.h"
#import "NMExperienceStatisticsViewController.h"
#import "NMRuntimeInspectorViewController.h"
#import "NMEventLogViewController.h"
#import "NMSelfCheckViewController.h"
#import "NMSettingsProbeViewController.h"
#import "NMHostLifecycleViewController.h"
#import "NMBridgeEvidenceViewController.h"
#import "NMContractVerificationViewController.h"
#import "NMInterfaceVerificationViewController.h"
#import "NMProjectStatusViewController.h"
#import "../Core/NMNativeSettingsVerificationReport.h"
#import "../Core/NMFeatureRegistry.h"
#import "../Core/NMDiagnosticSnapshot.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMEventStore.h"
#import "../Core/NMPreferences.h"
#import "../Features/NMNativeSettingsProbe.h"

@interface NMEnhanceSettingsController () <UISearchResultsUpdating>
@property(nonatomic,strong) NMSettingsDataSource *settingsDataSource;
@property(nonatomic,strong) UISearchController *settingsSearchController;
@property(nonatomic,strong) UISegmentedControl *categoryControl;
@property(nonatomic,copy) NSString *lastSearchQuery;
@property(nonatomic,assign) NSUInteger searchGeneration;
@property(nonatomic,assign) BOOL adaptiveAppearance;
@property(nonatomic,strong) UILabel *emptyStateLabel;
@end

@implementation NMEnhanceSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"NCMEnhance";
    self.navigationItem.largeTitleDisplayMode=UINavigationItemLargeTitleDisplayModeNever;
    self.lastSearchQuery=@"";
    self.settingsDataSource=[NMSettingsDataSource new];
    UILabel *emptyState=[UILabel new];
    emptyState.text=@"没有找到匹配的功能";
    emptyState.textAlignment=NSTextAlignmentCenter;
    emptyState.textColor=UIColor.secondaryLabelColor;
    emptyState.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    emptyState.adjustsFontForContentSizeCategory=YES;
    self.emptyStateLabel=emptyState;
    self.tableView.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.tableView.keyboardDismissMode=UIScrollViewKeyboardDismissModeOnDrag;
    UISearchController *search=[[UISearchController alloc]initWithSearchResultsController:nil];
    search.obscuresBackgroundDuringPresentation=NO;
    search.searchResultsUpdater=self;
    search.searchBar.placeholder=@"搜索功能";
    self.settingsSearchController=search;
    self.navigationItem.searchController=search;
    UISegmentedControl *categories=[[UISegmentedControl alloc]initWithItems:@[@"体验",@"界面",@"诊断"]];
    categories.selectedSegmentIndex=0;
    [categories addTarget:self action:@selector(categoryChanged:) forControlEvents:UIControlEventValueChanged];
    self.categoryControl=categories;
    self.navigationItem.titleView=nil;
    UIView *categoryHeader=[[UIView alloc] initWithFrame:CGRectMake(0,0,self.tableView.bounds.size.width,56)];
    categories.translatesAutoresizingMaskIntoConstraints=NO;
    [categoryHeader addSubview:categories];
    [NSLayoutConstraint activateConstraints:@[
        [categories.leadingAnchor constraintEqualToAnchor:categoryHeader.leadingAnchor constant:20],
        [categories.trailingAnchor constraintEqualToAnchor:categoryHeader.trailingAnchor constant:-20],
        [categories.centerYAnchor constraintEqualToAnchor:categoryHeader.centerYAnchor]
    ]];
    self.tableView.tableHeaderView=categoryHeader;
    self.navigationItem.hidesSearchBarWhenScrolling=NO;
    self.definesPresentationContext=YES;
    [self applyAdaptiveAppearance];
    [self updateEmptyState];
    NMEventRecord(NMEventLevelInfo,@"settings",@"settings controller opened",nil);
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // A debounced search can be skipped while the page is offscreen.
    // Reconcile the displayed data when it becomes visible again.
    NSString *query=self.settingsSearchController.searchBar.text ?: @"";
    if (![self.settingsDataSource.query isEqualToString:query]) {
        self.searchGeneration++;
        self.lastSearchQuery=query;
        [self.settingsDataSource applySearchQuery:query];
        [self updateEmptyState];
        [self.tableView reloadData];
    }
}
- (void)applyAdaptiveAppearance {
    BOOL enabled=NMPreferenceBool(NMPreferenceAdaptiveSettingsAppearance,YES);
    self.adaptiveAppearance=enabled;
    self.view.backgroundColor=enabled?UIColor.systemGroupedBackgroundColor:UIColor.systemBackgroundColor;
    self.tableView.backgroundColor=enabled?UIColor.systemGroupedBackgroundColor:UIColor.systemBackgroundColor;
    self.tableView.separatorInset=enabled?UIEdgeInsetsMake(0,20,0,16):UIEdgeInsetsZero;
    self.tableView.estimatedRowHeight=64.0;
    self.tableView.rowHeight=UITableViewAutomaticDimension;
}
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if(previousTraitCollection.userInterfaceStyle!=self.traitCollection.userInterfaceStyle){[self applyAdaptiveAppearance];[self.tableView reloadData];}
}
- (void)updateEmptyState {
    BOOL hasItems=NO;
    for (NMSettingsSection *section in self.settingsDataSource.sections) {
        if (section.items.count) { hasItems=YES; break; }
    }
    self.tableView.backgroundView=hasItems ? nil : self.emptyStateLabel;
}
- (void)categoryChanged:(UISegmentedControl *)sender {
    self.searchGeneration++; // Invalidate queued search refreshes.
    NMFeatureCategory category=(NMFeatureCategory)MAX(0, sender.selectedSegmentIndex);
    if (category==self.settingsDataSource.selectedCategory) return;
    [self.settingsDataSource applyFeatureCategory:category];
    // A search update may still be waiting in the debounce queue.
    // Apply the latest text now so category switches never briefly show
    // results for the previous query.
    NSString *currentQuery=self.settingsSearchController.searchBar.text ?: @"";
    self.lastSearchQuery=currentQuery;
    [self.settingsDataSource applySearchQuery:currentQuery];
    [self updateEmptyState];
    [self.tableView reloadData];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    NSString *query=searchController.searchBar.text?:@"";
    if([self.lastSearchQuery isEqualToString:query])return;
    self.lastSearchQuery=query;
    NSUInteger generation=++self.searchGeneration;
    // Coalesce rapid typing into one table update. A stale queued update
    // must never replace the user's latest query or refresh a dismissed page.
    __weak typeof(self) weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        typeof(self) strongSelf=weakSelf;
        if (!strongSelf || !strongSelf.isViewLoaded ||
            !strongSelf.view.window || strongSelf.searchGeneration!=generation ||
            ![strongSelf.lastSearchQuery isEqualToString:query]) return;
        [strongSelf.settingsDataSource applySearchQuery:query];
        [strongSelf updateEmptyState];
        [strongSelf.tableView reloadData];
    });
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView{return self.settingsDataSource.sections.count;}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section{return [self.settingsDataSource sectionAtIndex:section].items.count;}
- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section { NMSettingsSection *s=[self.settingsDataSource sectionAtIndex:section]; if(s.items.count)return nil; UILabel *label=[UILabel new]; label.text=@"当前分类暂无可用功能"; label.textAlignment=NSTextAlignmentCenter; label.textColor=UIColor.secondaryLabelColor; label.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]; return label; }
- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section { return [self.settingsDataSource sectionAtIndex:section].items.count?UITableViewAutomaticDimension:52.0; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section{return [self.settingsDataSource sectionAtIndex:section].title;}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section{return [self.settingsDataSource sectionAtIndex:section].footer;}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NMSettingsItem *item=[self.settingsDataSource itemAtIndexPath:indexPath];
    NSString *reuseID=item.kind==NMSettingsItemKindFeature?@"NMFeatureCell":@"NMActionCell";
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:reuseID];
    if(!cell) cell=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuseID];
    cell.accessoryType=UITableViewCellAccessoryNone;
    cell.selectionStyle=UITableViewCellSelectionStyleDefault;
    cell.textLabel.text=item.title; cell.detailTextLabel.text=item.detail; cell.detailTextLabel.numberOfLines=0;
    cell.textLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
    if(self.adaptiveAppearance){cell.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];cell.detailTextLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;}else{cell.backgroundColor=UIColor.systemBackgroundColor;cell.textLabel.font=[UIFont systemFontOfSize:17.0];cell.detailTextLabel.font=[UIFont systemFontOfSize:12.0];cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;}
    if(item.kind==NMSettingsItemKindFeature){
        UISwitch *toggle=[cell.accessoryView isKindOfClass:UISwitch.class]?(UISwitch *)cell.accessoryView:[UISwitch new];
        [toggle removeTarget:self action:@selector(featureSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        toggle.on=NMFeatureIsEnabled(item.feature);
        toggle.enabled=item.feature.availability!=NMFeatureAvailabilityUnavailable;
        toggle.accessibilityIdentifier=item.feature.identifier;
        [toggle addTarget:self action:@selector(featureSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=toggle; cell.selectionStyle=UITableViewCellSelectionStyleNone;
    }else {cell.accessoryView=nil;cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;}
    return cell;
}
- (void)featureSwitchChanged:(UISwitch *)sender {
    NMFeatureDescriptor *feature=NMFeatureWithIdentifier(sender.accessibilityIdentifier); if(!feature)return;
    NMSetFeatureEnabled(feature,sender.on);
    if([feature.identifier isEqualToString:@"interface.adaptive_settings"]){[self applyAdaptiveAppearance];[self.tableView reloadData];}
    NMEventRecord(NMEventLevelInfo,@"feature",@"preference changed",@{@"identifier":feature.identifier,@"enabled":@(sender.on)});
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NMSettingsItem *item=[self.settingsDataSource itemAtIndexPath:indexPath];
    UIViewController *controller=nil;
    switch(item.kind){
        case NMSettingsItemKindFeature:return;
        case NMSettingsItemKindExperienceStatistics:controller=[[NMExperienceStatisticsViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindDiagnostics:controller=[[NMDiagnosticsViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindRuntimeInspector:controller=[[NMRuntimeInspectorViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindSelfCheck:controller=[[NMSelfCheckViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindSettingsProbe:{
            UIViewController *host=self.navigationController.viewControllers.firstObject ?: self;
            NMNativeSettingsProbeResult *probe=NMProbeNativeSettingsHost(host);
            controller=[[NMSettingsProbeViewController alloc]initWithProbeResult:probe]; break;
        }
        case NMSettingsItemKindLifecycle:controller=[[NMHostLifecycleViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindBridgeEvidence:controller=[[NMBridgeEvidenceViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindContractVerification:controller=[[NMContractVerificationViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindInterfaceVerification:controller=[[NMInterfaceVerificationViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindExportNativeVerification:{
            if (self.presentedViewController || self.navigationController.transitionCoordinator) return;
            NSError *error=nil;
            NSString *path=NMWriteNativeSettingsMinimalVerificationReport(&error);
            if (!path.length) {
                UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"导出失败"
                    message:error.localizedDescription?:@"无法生成验证报告"
                    preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
                [self presentViewController:alert animated:YES completion:nil];
                return;
            }
            UIActivityViewController *a=[[UIActivityViewController alloc]
                initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
            if(a.popoverPresentationController){
                a.popoverPresentationController.sourceView=self.view;
                a.popoverPresentationController.sourceRect=self.view.bounds;
            }
            [self presentViewController:a animated:YES completion:nil];
            return;
        }
        case NMSettingsItemKindEventLog:controller=[[NMEventLogViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindExportJSON:[self exportDiagnostic:NO];return;
        case NMSettingsItemKindExportReport:[self exportDiagnostic:YES];return;
        case NMSettingsItemKindAbout:controller=[[NMProjectStatusViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
    }
    if (controller) {
        // Ignore repeated taps while the navigation stack is transitioning.
        UINavigationController *navigation = self.navigationController;
        if (!navigation || navigation.topViewController != self ||
            navigation.transitionCoordinator != nil) return;
        controller.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
        [navigation pushViewController:controller animated:YES];
    }
}
- (void)exportDiagnostic:(BOOL)combined {
    if (self.presentedViewController || self.navigationController.transitionCoordinator) return;
    NSError *error=nil; NMDiagnosticSnapshot *snapshot=[NMDiagnosticSnapshot capture];
    NSString *path=combined?NMDiagnosticWriteCombinedReport(snapshot,&error):NMDiagnosticWriteSnapshot(snapshot,&error);
    if(!path.length){
        UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"导出失败" message:error.localizedDescription?:@"无法生成诊断文件" preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil]; return;
    }
    UIActivityViewController *activity=[[UIActivityViewController alloc]initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
    if(activity.popoverPresentationController){activity.popoverPresentationController.sourceView=self.view;activity.popoverPresentationController.sourceRect=self.view.bounds;}
    [self presentViewController:activity animated:YES completion:nil];
}
- (void)showAbout {
    NSString *version=[NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] description]?:@"unknown";
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"NCMEnhance" message:[NSString stringWithFormat:@"网易云音乐 %@\n\n模块化 Runtime 适配与体验增强。",version] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
