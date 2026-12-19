#import "NMEnhanceSettingsController.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "../Core/NMConfigurationCodec.h"
#import "../Core/NMConfigurationPlan.h"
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
#import "NMVisualPreviewViewController.h"
#import "NMProjectStatusViewController.h"
#import "../Core/NMNativeSettingsVerificationReport.h"
#import "../Core/NMFeatureRegistry.h"
#import "../Core/NMFeatureStatus.h"
#import "../Core/NMSettingsHome.h"
#import "../Core/NMDiagnosticSnapshot.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMEventStore.h"
#import "../Core/NMPreferences.h"
#import "../Features/NMNativeSettingsProbe.h"
#import "../Features/NMInterfaceVisualAdapter.h"

@interface NMEnhanceSettingsController () <UISearchResultsUpdating, UISearchControllerDelegate, UIDocumentPickerDelegate>
@property(nonatomic,strong) NMSettingsDataSource *settingsDataSource;
@property(nonatomic,copy) NSDictionary *visualSnapshot;
@property(nonatomic,strong) UISearchController *settingsSearchController;
@property(nonatomic,assign) BOOL categoryPage;
@property(nonatomic,assign) NMFeatureCategory initialCategory;
@property(nonatomic,copy) NSString *lastSearchQuery;
@property(nonatomic,assign) NSUInteger searchGeneration;
@property(nonatomic,assign) BOOL adaptiveAppearance;
@property(nonatomic,strong) UILabel *emptyStateLabel;
@property(nonatomic,assign) NSTimeInterval appearanceStart;
@property(nonatomic,assign) BOOL hasAppeared;
@property(nonatomic,strong) UIView *categoryHeader;
@property(nonatomic,strong) NSNumber *pendingSearchAction;
@property(nonatomic,assign) BOOL showingGlobalSearch;
@property(nonatomic,copy) NSString *appliedSearchQuery;
@property(nonatomic,assign) NSUInteger configurationImportGeneration;
@property(nonatomic,assign) NSUInteger configurationStatusGeneration;
@property(nonatomic,assign) BOOL configurationImportInProgress;
@property(nonatomic,assign) NSUInteger exportGeneration;
@property(nonatomic,assign) BOOL exportInProgress;
@property(nonatomic,weak) UIDocumentPickerViewController *activeConfigurationPicker;
- (BOOL)applySettingsQuery:(NSString *)query filter:(NMSettingsFeatureFilter)filter;
- (NSString *)committedQuery;
- (BOOL)canPresentExport;
- (void)requestSettingsAction:(NMSettingsItemKind)kind;
- (void)refreshVisibleSettingsForIdentifier:(NSString *)identifier;
@end

// This undo record lives only for the current app process and is accessed on the main thread.
static NMConfigurationPlan *NMRecentConfigurationUndo;

// Only remove the unique temporary URL returned for this request. An activity
// may legitimately keep reading the file after the settings page disappears.
static void NMRemoveSharedFile(NSURL *url) {
    if (!url) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    });
}

@implementation NMEnhanceSettingsController
- (NMSettingsPage)metricsPage {
    if (!self.categoryPage) return NMSettingsPageHome;
    switch (self.initialCategory) {
        case NMFeatureCategoryExperience: return NMSettingsPageExperience;
        case NMFeatureCategoryInterface: return NMSettingsPageInterface;
        case NMFeatureCategoryDiagnostics: return NMSettingsPageDiagnostics;
    }
    return NMSettingsPageCount;
}

- (void)recordMeasurement:(NMSettingsMeasurement)kind since:(NSTimeInterval)start {
    [[NMSettingsPageMetrics shared] record:kind page:[self metricsPage]
        seconds:NSProcessInfo.processInfo.systemUptime-start];
}

- (void)reloadSettingsTable {
    NSTimeInterval start=NSProcessInfo.processInfo.systemUptime;
    [self.tableView reloadData];
    [self recordMeasurement:NMSettingsMeasurementReload since:start];
}

- (void)viewDidLoad {
    NSTimeInterval start=NSProcessInfo.processInfo.systemUptime;
    [super viewDidLoad];
    self.title=@"NCMEnhance";
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(visualPreviewChanged:)
        name:NMVisualPreviewDidChangeNotification object:nil];
    self.navigationItem.largeTitleDisplayMode=UINavigationItemLargeTitleDisplayModeNever;
    self.lastSearchQuery=@"";
    self.appliedSearchQuery=@"";
    self.showingGlobalSearch=NO;
    if (!self.categoryPage) [self setupCategoryHome];
    else {
        self.settingsDataSource=[[NMSettingsDataSource alloc] initWithFeatureCategory:self.initialCategory];
        self.title=NMFeatureCategoryTitle(self.initialCategory);
        if (self.initialCategory!=NMFeatureCategoryDiagnostics) {
            [self updateFeatureFilterMenu];
        }
    }
    UILabel *emptyState=[UILabel new];
    emptyState.text=@"没有找到匹配的功能\n试试其他关键词";
    emptyState.numberOfLines=0;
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
    search.delegate=self;
    search.searchBar.placeholder=self.categoryPage ? @"搜索当前分类" : @"搜索全部功能";
    search.searchBar.accessibilityLabel=self.categoryPage ? @"搜索当前分类" : @"搜索全部功能";
    self.settingsSearchController=search;
    self.navigationItem.searchController=search;
    self.navigationItem.hidesSearchBarWhenScrolling=NO;
    self.definesPresentationContext=YES;
    [self applyAdaptiveAppearance];
    [self updateEmptyState];
    NMEventRecord(NMEventLevelInfo,@"settings",@"settings controller opened",nil);
    [self recordMeasurement:NMSettingsMeasurementSetup since:start];
}
- (void)visualPreviewChanged:(NSNotification *)note {
    self.visualSnapshot=nil;
    if (self.viewIfLoaded.window && self.hasAppeared) [self refreshVisibleSettingsForIdentifier:nil];
}

- (void)showVisualPreview {
    UINavigationController *nav=self.navigationController;
    if (!nav || nav.topViewController!=self || nav.transitionCoordinator || self.presentedViewController) return;
    NMVisualPreviewViewController *controller=[[NMVisualPreviewViewController alloc]
        initWithStyle:UITableViewStyleInsetGrouped];
    [nav pushViewController:controller animated:YES];
}

- (NSArray<UIMenuElement *> *)singleFeatureActions {
    __weak typeof(self) weakSelf=self;
    NSMutableArray<UIMenuElement *> *choices=[NSMutableArray array];
    NSDictionary *preview=NMInterfaceVisualPreviewSnapshot();
    BOOL running=[preview[@"active"] boolValue];
    UIAction *openPreview=[UIAction actionWithTitle:(running ? @"查看当前预览" : @"60 秒视觉预览")
        image:[UIImage systemImageNamed:@"timer"] identifier:nil handler:^(__unused UIAction *action) {
            [weakSelf requestSettingsAction:NMSettingsItemKindVisualPreview];
        }];
    if (running) {
        NSUInteger token=[preview[@"generation"] unsignedIntegerValue];
        UIAction *stop=[UIAction actionWithTitle:@"结束预览" image:[UIImage systemImageNamed:@"stop.circle"]
            identifier:nil handler:^(__unused UIAction *action) {
                if (!NMInterfaceVisualPreviewStop(token)) [weakSelf showConfigurationStatus:@"这次预览已结束"];
            }];
        return @[openPreview,stop];
    }
    [choices addObject:openPreview];
    NMTestConfigurationBackup *backup=[[NMTestConfigurationBackup alloc]
                                       initWithDefaults:NSUserDefaults.standardUserDefaults];
    if (backup.exists) {
        UIAction *restore=[UIAction actionWithTitle:@"恢复测试前开关"
            image:[UIImage systemImageNamed:@"arrow.uturn.backward"] identifier:nil
            handler:^(__kindof UIAction *action) {
                [weakSelf confirmTestBackup:backup discard:NO];
            }];
        UIAction *discard=[UIAction actionWithTitle:@"保留当前开关并删除备份"
            image:[UIImage systemImageNamed:@"trash"] identifier:nil
            handler:^(__kindof UIAction *action) {
                [weakSelf confirmTestBackup:backup discard:YES];
            }];
        discard.attributes=UIMenuElementAttributesDestructive;
        [choices addObject:[UIMenu menuWithTitle:@"首次测试前的备份" image:nil identifier:nil
                                          options:UIMenuOptionsDisplayInline children:@[restore,discard]]];
    }
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        UIAction *choice=[UIAction actionWithTitle:feature.title image:nil identifier:nil
            handler:^(__kindof UIAction *action) {
                [weakSelf confirmConfigurationForSingleFeature:feature];
            }];
        if (feature.availability==NMFeatureAvailabilityUnavailable)
            choice.attributes=UIMenuElementAttributesDisabled;
        [choices addObject:choice];
    }
    return [choices copy];
}
- (void)setupCategoryHome {
    // Rebuild on demand, including after a relaunch or another settings window.
    __weak typeof(self) weakSelf=self;
    UIDeferredMenuElement *actions=[UIDeferredMenuElement elementWithUncachedProvider:
        ^(void (^completion)(NSArray<UIMenuElement *> *)) {
            completion([weakSelf singleFeatureActions] ?: @[]);
        }];
    UIBarButtonItem *testButton=[[UIBarButtonItem alloc] initWithTitle:@"单项测试"
        style:UIBarButtonItemStylePlain target:nil action:nil];
    testButton.menu=[UIMenu menuWithTitle:@"单项测试" children:@[actions]];
    self.navigationItem.rightBarButtonItem=testButton;
    UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,self.tableView.bounds.size.width,76)];
    UILabel *label=[UILabel new];
    label.text=@"NCMEnhance";
    label.font=[UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
    label.adjustsFontForContentSizeCategory=YES;
    label.translatesAutoresizingMaskIntoConstraints=NO;
    [header addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:24],
        [label.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-24],
        [label.centerYAnchor constraintEqualToAnchor:header.centerYAnchor]
    ]];
    self.categoryHeader=header;
    self.tableView.tableHeaderView=header;
}
- (void)viewWillAppear:(BOOL)animated {
    self.appearanceStart=NSProcessInfo.processInfo.systemUptime;
    [super viewWillAppear:animated];
    BOOL appearanceChanged=NMPreferenceBool(NMPreferenceAdaptiveSettingsAppearance,YES)!=self.adaptiveAppearance;
    if (appearanceChanged) [self applyAdaptiveAppearance];
    [self refreshSettingsAfterChange:nil forceReload:appearanceChanged];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    self.hasAppeared=YES;
    if (self.appearanceStart>0) {
        [self recordMeasurement:NMSettingsMeasurementAppearance since:self.appearanceStart];
        self.appearanceStart=0;
    }
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    self.appearanceStart=0;
    self.searchGeneration++;
    self.lastSearchQuery=self.appliedSearchQuery;
    self.pendingSearchAction=nil;
    if (self.exportInProgress) {
        self.exportGeneration++;
        self.exportInProgress=NO;
        self.configurationStatusGeneration++;
        self.navigationItem.prompt=nil;
    }
    if (self.isMovingFromParentViewController || self.isBeingDismissed || self.navigationController.isBeingDismissed) {
        self.configurationImportGeneration++;
        self.configurationStatusGeneration++;
        self.configurationImportInProgress=NO;
        self.activeConfigurationPicker=nil;
        self.navigationItem.prompt=nil;
    }
}
- (NSString *)titleForFeatureFilter:(NMSettingsFeatureFilter)filter {
    switch (filter) {
        case NMSettingsFeatureFilterAll: return @"全部";
        case NMSettingsFeatureFilterEnabled: return @"已开启";
        case NMSettingsFeatureFilterDisabled: return @"已关闭";
        case NMSettingsFeatureFilterUnavailable: return @"当前不可用";
        case NMSettingsFeatureFilterObserved: return @"待验证";
        case NMSettingsFeatureFilterReady: return @"标记可用";
    }
    return @"全部";
}
- (void)updateFeatureFilterMenu {
    NSMutableArray<UIAction *> *actions=[NSMutableArray array];
    __weak typeof(self) weakSelf=self;
    for (NSUInteger value=NMSettingsFeatureFilterAll;value<=NMSettingsFeatureFilterReady;value++) {
        NMSettingsFeatureFilter filter=(NMSettingsFeatureFilter)value;
        UIAction *action=[UIAction actionWithTitle:[self titleForFeatureFilter:filter]
            image:nil identifier:nil handler:^(__kindof UIAction *selected) {
                [weakSelf selectFeatureFilter:filter];
            }];
        action.state=filter==self.settingsDataSource.featureFilter ? UIMenuElementStateOn : UIMenuElementStateOff;
        [actions addObject:action];
    }
    UIBarButtonItem *button=[[UIBarButtonItem alloc] initWithTitle:@"筛选"
        style:UIBarButtonItemStylePlain target:nil action:nil];
    button.menu=[UIMenu menuWithTitle:@"功能状态" children:actions];
    NMSettingsFeatureFilter filter=self.settingsDataSource.featureFilter;
    button.title=filter==NMSettingsFeatureFilterAll ? @"筛选" : [self titleForFeatureFilter:filter];
    button.accessibilityLabel=[NSString stringWithFormat:@"功能筛选，当前%@",[self titleForFeatureFilter:filter]];
    self.navigationItem.rightBarButtonItem=button;
}
- (void)selectFeatureFilter:(NMSettingsFeatureFilter)filter {
    if (!self.categoryPage) return;
    NSString *query=[self committedQuery];
    BOOL changed=[self applySettingsQuery:query filter:filter];
    [self updateFeatureFilterMenu];
    [self updateEmptyState];
    if (changed) [self reloadSettingsTable];
    else [self refreshVisibleSettingsForIdentifier:nil];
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
    if (!self.isViewLoaded || !self.settingsSearchController || !previousTraitCollection) return;
    if (previousTraitCollection.userInterfaceStyle!=self.traitCollection.userInterfaceStyle) {
        [self applyAdaptiveAppearance];
        [self reloadSettingsTable];
    }
}
- (void)updateEmptyState {
    if (!self.categoryPage) {
        UIView *header=self.showingGlobalSearch ? nil : self.categoryHeader;
        if (self.tableView.tableHeaderView!=header) self.tableView.tableHeaderView=header;
    }
    BOOL hasItems=NO;
    if (!self.categoryPage && !self.showingGlobalSearch) { self.tableView.backgroundView=nil; return; }
    for (NMSettingsSection *section in [self visibleSections]) {
        if (section.items.count) { hasItems=YES; break; }
    }
    NMSettingsFeatureFilter filter=self.settingsDataSource.featureFilter;
    self.emptyStateLabel.text=self.categoryPage && filter!=NMSettingsFeatureFilterAll
        ? [NSString stringWithFormat:@"没有符合「%@」的功能\n可切换筛选或更换关键词",[self titleForFeatureFilter:filter]]
        : @"没有找到匹配的功能\n试试其他关键词";
    self.tableView.backgroundView=hasItems ? nil : self.emptyStateLabel;
}
- (NSArray<NMSettingsSection *> *)visibleSections {
    return self.settingsDataSource.sections ?: @[];
}

// A filter and a pending query are one transition. Returning to the home
// rows must reload even when the previous global search produced no items.
- (BOOL)applySettingsQuery:(NSString *)query filter:(NMSettingsFeatureFilter)filter {
    NSTimeInterval start=NSProcessInfo.processInfo.systemUptime;
    self.searchGeneration++;
    self.lastSearchQuery=query ?: @"";
    self.appliedSearchQuery=self.lastSearchQuery;
    BOOL changed=NO;
    if (self.categoryPage) {
        changed=[self.settingsDataSource updateQuery:self.appliedSearchQuery featureFilter:filter];
    } else {
        BOOL active=[self.appliedSearchQuery stringByTrimmingCharactersInSet:
                     NSCharacterSet.whitespaceAndNewlineCharacterSet].length>0;
        changed=active!=self.showingGlobalSearch;
        if (changed) self.visualSnapshot=nil;
        self.showingGlobalSearch=active;
        if (active) {
            if (!self.settingsDataSource) self.settingsDataSource=[NMSettingsDataSource globalSearchDataSource];
            BOOL rowsChanged=[self.settingsDataSource updateQuery:self.appliedSearchQuery
                                                    featureFilter:NMSettingsFeatureFilterAll];
            changed=changed || rowsChanged;
        }
    }
    [self recordMeasurement:NMSettingsMeasurementFilter since:start];
    return changed;
}

- (NMSettingsSection *)visibleSectionAtIndex:(NSInteger)index {
    return [self.settingsDataSource sectionAtIndex:index];
}
- (NMSettingsItem *)visibleItemAtIndexPath:(NSIndexPath *)path {
    return [self.settingsDataSource itemAtIndexPath:path];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    if (searchController!=self.settingsSearchController) return;
    // Avoid flashing an empty result list for uncommitted Pinyin input.
    if (searchController.searchBar.searchTextField.markedTextRange) {
        self.searchGeneration++;
        self.lastSearchQuery=self.appliedSearchQuery;
        return;
    }
    NSString *query=[searchController.searchBar.text copy] ?: @"";
    if ([self.lastSearchQuery isEqualToString:query]) return;
    self.lastSearchQuery=query;
    NSUInteger generation=++self.searchGeneration;
    if ([self.appliedSearchQuery isEqualToString:query]) return;
    if (!query.length) {
        [self synchronizePendingQuery];
        return;
    }
    __weak typeof(self) weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,120*NSEC_PER_MSEC),dispatch_get_main_queue(), ^{
        typeof(self) strongSelf=weakSelf;
        if (!strongSelf.viewIfLoaded.window || strongSelf.searchGeneration!=generation ||
            ![strongSelf.lastSearchQuery isEqualToString:query]) return;
        [strongSelf synchronizePendingQuery];
    });
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView{return (self.categoryPage || self.showingGlobalSearch) ? [self visibleSections].count : NMSettingsHomeSections().count;}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section{return (self.categoryPage || self.showingGlobalSearch) ? [self visibleSectionAtIndex:section].items.count : ((section>=0 && (NSUInteger)section<NMSettingsHomeSections().count) ? NMSettingsHomeSections()[(NSUInteger)section].count : 0);}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section{return (self.categoryPage || self.showingGlobalSearch) ? [self visibleSectionAtIndex:section].title : ((section>=0 && (NSUInteger)section<NMSettingsHomeSectionTitles().count) ? NMSettingsHomeSectionTitles()[(NSUInteger)section] : nil);}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section{return (self.categoryPage || self.showingGlobalSearch) ? [self visibleSectionAtIndex:section].footer : nil;}
- (void)updateHomeCell:(UITableViewCell *)cell item:(NMSettingsHomeItem *)home {
    if (home.action==NMSettingsHomeActionExperience || home.action==NMSettingsHomeActionInterface) {
        NMFeatureCategory category=home.action==NMSettingsHomeActionExperience ? NMFeatureCategoryExperience : NMFeatureCategoryInterface;
        NSArray<NMFeatureDescriptor *> *features=NMFeaturesInCategory(category);
        NSUInteger enabled=0;
        for (NMFeatureDescriptor *feature in features) if (NMFeatureIsEnabled(feature)) enabled++;
        NSDictionary *preview=category==NMFeatureCategoryInterface ? NMInterfaceVisualPreviewSnapshot() : nil;
        if ([preview[@"active"] boolValue]) {
            NMFeatureDescriptor *target=NMFeatureWithIdentifier(preview[@"identifier"]);
            cell.detailTextLabel.text=[NSString stringWithFormat:@"临时预览：%@",target.title];
        } else {
            cell.detailTextLabel.text=[NSString stringWithFormat:@"已开启 %lu / %lu",(unsigned long)enabled,(unsigned long)features.count];
        }
    } else if (home.action==NMSettingsHomeActionUndo) {
        NMConfigurationPlan *undo=NMRecentConfigurationUndo;
        if (!undo.changedIdentifiers.count) cell.detailTextLabel.text=@"本次运行中暂无可撤销的配置更改";
        else if (NMConfigurationConflicts(undo,[self configurationValuesForIdentifiers:undo.baseline.allKeys]).count)
            cell.detailTextLabel.text=@"相关开关已变化，需要手动调整";
        else cell.detailTextLabel.text=[NSString stringWithFormat:@"可撤销 %lu 项开关更改",(unsigned long)undo.changedIdentifiers.count];
    } else cell.detailTextLabel.text=home.detail;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.categoryPage && !self.showingGlobalSearch) {
        UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"NMCategoryCell"];
        if (!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"NMCategoryCell"];
        NMSettingsHomeItem *home=NMSettingsHomeItemAt(indexPath.section,indexPath.row);
        cell.textLabel.text=home.title;
        cell.textLabel.numberOfLines=0;
        cell.textLabel.adjustsFontForContentSizeCategory=YES;
        cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
        [self updateHomeCell:cell item:home];
        cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
        cell.detailTextLabel.numberOfLines=0;
        cell.imageView.image=[UIImage systemImageNamed:home.symbol];
        cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
        cell.backgroundColor=self.adaptiveAppearance ? UIColor.secondarySystemGroupedBackgroundColor : UIColor.systemBackgroundColor;
        return cell;
    }
    NMSettingsItem *item=[self visibleItemAtIndexPath:indexPath];
    NSString *reuseID=item.kind==NMSettingsItemKindFeature?@"NMFeatureCell":@"NMActionCell";
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:reuseID];
    if(!cell) cell=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuseID];
    cell.accessoryType=UITableViewCellAccessoryNone;
    cell.selectionStyle=UITableViewCellSelectionStyleDefault;
    cell.textLabel.text=item.title;
    cell.textLabel.numberOfLines=0;
    cell.detailTextLabel.text=item.detail;
    cell.detailTextLabel.numberOfLines=0;
    cell.textLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
    cell.backgroundColor=self.adaptiveAppearance ? UIColor.secondarySystemGroupedBackgroundColor : UIColor.systemBackgroundColor;
    cell.textLabel.font=self.adaptiveAppearance ? [UIFont preferredFontForTextStyle:UIFontTextStyleBody]
        : [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[UIFont systemFontOfSize:17.0]];
    cell.detailTextLabel.font=self.adaptiveAppearance ? [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]
        : [[UIFontMetrics metricsForTextStyle:UIFontTextStyleFootnote] scaledFontForFont:[UIFont systemFontOfSize:12.0]];
    cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
    if(item.kind==NMSettingsItemKindFeature){
        cell.detailTextLabel.text=[self detailForFeature:item.feature];
        UISwitch *toggle=[cell.accessoryView isKindOfClass:UISwitch.class]?(UISwitch *)cell.accessoryView:[UISwitch new];
        [toggle removeTarget:self action:@selector(featureSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        toggle.on=NMFeatureIsEnabled(item.feature);
        toggle.enabled=item.feature.availability!=NMFeatureAvailabilityUnavailable || toggle.on;
        toggle.accessibilityIdentifier=item.feature.identifier;
        toggle.accessibilityLabel=item.feature.title;
        toggle.accessibilityHint=cell.detailTextLabel.text;
        [toggle addTarget:self action:@selector(featureSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=toggle; cell.selectionStyle=UITableViewCellSelectionStyleNone;
    }else {cell.accessoryView=nil;cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;}
    return cell;
}
// Fetch one small visual snapshot for visible effects, never a full diagnostic
// report per cell. Re-read after the coalesced preference update, not on a timer.
- (void)captureVisualStatus {
    self.visualSnapshot=NMInterfaceVisualAdapterSnapshot();
    if (![self.visualSnapshot[@"refreshPending"] boolValue]) return;
    NSDictionary *pending=self.visualSnapshot;
    __weak typeof(self) weakSelf=self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) strongSelf=weakSelf;
        if (!strongSelf || strongSelf.visualSnapshot!=pending) return;
        strongSelf.visualSnapshot=nil;
        if (strongSelf.viewIfLoaded.window) [strongSelf refreshVisibleSettingsForIdentifier:nil];
    });
}

- (NSString *)detailForFeature:(NMFeatureDescriptor *)feature {
    BOOL enabled=NMFeatureIsEnabled(feature);
    if (NMFeatureRequiresComponentApproval(feature.identifier) && !self.visualSnapshot &&
        (enabled || [NMInterfaceVisualPreviewSnapshot()[@"active"] boolValue])) [self captureVisualStatus];
    NSString *status=NMFeatureStatusWithVisualSnapshot(feature.identifier,enabled,
                                                        feature.availability,self.visualSnapshot);
    return [NSString stringWithFormat:@"%@\n%@",feature.featureDescription ?: @"",status];
}
- (NSString *)committedQuery {
    UISearchBar *bar=self.settingsSearchController.searchBar;
    return bar.searchTextField.markedTextRange ? self.appliedSearchQuery : (bar.text ?: @"");
}
- (void)synchronizePendingQuery {
    NSString *query=[self committedQuery];
    if ([self.appliedSearchQuery isEqualToString:query]) return;
    BOOL changed=[self applySettingsQuery:query filter:self.settingsDataSource.featureFilter];
    [self updateEmptyState];
    if (changed) [self reloadSettingsTable];
}
- (void)refreshSettingsAfterChange:(NSString *)identifier forceReload:(BOOL)force {
    if (!identifier || NMFeatureRequiresComponentApproval(identifier)) self.visualSnapshot=nil;
    NMSettingsFeatureFilter filter=self.settingsDataSource.featureFilter;
    BOOL dynamicFilter=filter==NMSettingsFeatureFilterEnabled || filter==NMSettingsFeatureFilterDisabled;
    NSString *query=[self committedQuery];
    if (dynamicFilter || ![self.appliedSearchQuery isEqualToString:query]) {
        BOOL rowsChanged=[self applySettingsQuery:query filter:filter];
        [self updateEmptyState];
        force=force || rowsChanged;
    }
    if (force) [self reloadSettingsTable];
    else if (self.hasAppeared) [self refreshVisibleSettingsForIdentifier:identifier];
}
- (void)featureSwitchChanged:(UISwitch *)sender {
    NMFeatureDescriptor *feature=NMFeatureWithIdentifier(sender.accessibilityIdentifier);
    if (!feature) return;
    BOOL enabled=sender.on;
    NMSetFeatureEnabled(feature,enabled);
    BOOL appearanceChanged=[feature.identifier isEqualToString:@"interface.adaptive_settings"];
    if (appearanceChanged) [self applyAdaptiveAppearance];
    [self refreshSettingsAfterChange:feature.identifier forceReload:appearanceChanged];
    NMEventRecord(NMEventLevelInfo,@"feature",@"preference changed",@{@"identifier":feature.identifier,@"enabled":@(enabled)});
}
// The search controller itself is a presented controller. Dismiss it before
// opening an alert, picker or share sheet; do not guess its animation length.
- (void)performSettingsAction:(NMSettingsItemKind)kind {
    switch (kind) {
        case NMSettingsItemKindVisualPreview: [self showVisualPreview]; break;
        case NMSettingsItemKindExportNativeVerification:
        case NMSettingsItemKindExportJSON:
        case NMSettingsItemKindExportReport:
        case NMSettingsItemKindExportConfiguration:
            [self beginSettingsExport:kind];
            break;
        case NMSettingsItemKindImportConfiguration: [self importConfiguration]; break;
        case NMSettingsItemKindResetConfiguration: [self confirmResetConfiguration]; break;
        case NMSettingsItemKindUndoConfiguration: [self confirmUndoConfiguration]; break;
        default: break;
    }
}
- (void)requestSettingsAction:(NMSettingsItemKind)kind {
    if (self.pendingSearchAction) return;
    if (self.settingsSearchController.active) {
        self.pendingSearchAction=@(kind);
        self.settingsSearchController.active=NO;
        return;
    }
    [self performSettingsAction:kind];
}
- (void)didDismissSearchController:(UISearchController *)searchController {
    if (searchController!=self.settingsSearchController || !self.pendingSearchAction) return;
    __weak typeof(self) weakSelf=self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) strongSelf=weakSelf;
        NSNumber *action=strongSelf.pendingSearchAction;
        strongSelf.pendingSearchAction=nil;
        if (!action || strongSelf.settingsSearchController.active || ![strongSelf canPresentExport]) return;
        [strongSelf performSettingsAction:(NMSettingsItemKind)action.unsignedIntegerValue];
    });
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.pendingSearchAction) return;
    // Resolve the tapped row before applying pending search text. A reload can
    // reorder or remove rows, so the old index path must not be reused.
    BOOL homeWasVisible=!self.categoryPage && !self.showingGlobalSearch;
    NMSettingsHomeItem *selectedHome=homeWasVisible ? NMSettingsHomeItemAt(indexPath.section,indexPath.row) : nil;
    NMSettingsItem *selectedItem=homeWasVisible ? nil : [self visibleItemAtIndexPath:indexPath];
    [self synchronizePendingQuery];
    if (homeWasVisible) {
        NMSettingsHomeItem *home=selectedHome;
        if (!home) return;
        if (home.action==NMSettingsHomeActionExport) { [self requestSettingsAction:NMSettingsItemKindExportConfiguration]; return; }
        if (home.action==NMSettingsHomeActionImport) { [self requestSettingsAction:NMSettingsItemKindImportConfiguration]; return; }
        if (home.action==NMSettingsHomeActionReset) { [self requestSettingsAction:NMSettingsItemKindResetConfiguration]; return; }
        if (home.action==NMSettingsHomeActionUndo) { [self requestSettingsAction:NMSettingsItemKindUndoConfiguration]; return; }
        UINavigationController *navigation=self.navigationController;
        if (!navigation || navigation.topViewController!=self || navigation.transitionCoordinator) return;
        NMEnhanceSettingsController *child=[[NMEnhanceSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        child.categoryPage=YES;
        child.settingsOriginHost=self.settingsOriginHost;
        child.initialCategory=home.action==NMSettingsHomeActionExperience ? NMFeatureCategoryExperience :
            (home.action==NMSettingsHomeActionInterface ? NMFeatureCategoryInterface : NMFeatureCategoryDiagnostics);
        [navigation pushViewController:child animated:YES];
        return;
    }
    NMSettingsItem *item=selectedItem;
    if (!item) return;
    UIViewController *controller=nil;
    switch(item.kind){
        case NMSettingsItemKindFeature:return;
        case NMSettingsItemKindVisualPreview:[self requestSettingsAction:item.kind];return;
        case NMSettingsItemKindExperienceStatistics:controller=[[NMExperienceStatisticsViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindDiagnostics:controller=[[NMDiagnosticsViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindRuntimeInspector:controller=[[NMRuntimeInspectorViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindSelfCheck:controller=[[NMSelfCheckViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindSettingsProbe:{
            UIViewController *host=self.settingsOriginHost;
            if (!host || !host.isViewLoaded) {
                UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"无法探测宿主"
                    message:@"原页面已不可用，请返回网易云设置页后重新打开插件。"
                    preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
                [self presentViewController:alert animated:YES completion:nil];
                return;
            }
            NMNativeSettingsProbeResult *probe=NMProbeNativeSettingsHost(host);
            controller=[[NMSettingsProbeViewController alloc]initWithProbeResult:probe]; break;
        }
        case NMSettingsItemKindLifecycle:controller=[[NMHostLifecycleViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindBridgeEvidence:controller=[[NMBridgeEvidenceViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindContractVerification:controller=[[NMContractVerificationViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindInterfaceVerification:controller=[[NMInterfaceVerificationViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindEventLog:controller=[[NMEventLogViewController alloc]initWithStyle:UITableViewStyleInsetGrouped];break;
        case NMSettingsItemKindExportNativeVerification:
        case NMSettingsItemKindExportJSON:
        case NMSettingsItemKindExportReport:
        case NMSettingsItemKindExportConfiguration:
        case NMSettingsItemKindImportConfiguration:
        case NMSettingsItemKindResetConfiguration:
        case NMSettingsItemKindUndoConfiguration:
            [self requestSettingsAction:item.kind];
            return;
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
- (void)refreshVisibleSettingsForIdentifier:(NSString *)identifier {
    BOOL home=!self.categoryPage && !self.showingGlobalSearch;
    for (NSIndexPath *path in self.tableView.indexPathsForVisibleRows) {
        UITableViewCell *cell=[self.tableView cellForRowAtIndexPath:path];
        if (home) {
            NMSettingsHomeItem *row=NMSettingsHomeItemAt(path.section,path.row);
            if (row && [cell.reuseIdentifier isEqualToString:@"NMCategoryCell"]) [self updateHomeCell:cell item:row];
            continue;
        }
        NMSettingsItem *item=[self visibleItemAtIndexPath:path];
        if (!item.feature || (identifier && ![identifier isEqual:item.feature.identifier]) ||
            ![cell.accessoryView isKindOfClass:UISwitch.class]) continue;
        UISwitch *toggle=(UISwitch *)cell.accessoryView;
        if (![toggle.accessibilityIdentifier isEqual:item.feature.identifier]) continue;
        toggle.on=NMFeatureIsEnabled(item.feature);
        toggle.enabled=item.feature.availability!=NMFeatureAvailabilityUnavailable || toggle.on;
        NSString *detail=[self detailForFeature:item.feature];
        toggle.accessibilityHint=detail;
        if (![cell.detailTextLabel.text isEqualToString:detail]) cell.detailTextLabel.text=detail;
    }
}
- (void)showConfigurationStatus:(NSString *)message {
    NSUInteger generation=++self.configurationStatusGeneration;
    self.navigationItem.prompt=message;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,message);
    __weak typeof(self) weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(4 * NSEC_PER_SEC)),dispatch_get_main_queue(), ^{
        typeof(self) strongSelf=weakSelf;
        if (strongSelf && strongSelf.configurationStatusGeneration==generation) strongSelf.navigationItem.prompt=nil;
    });
}
- (void)showConfigurationMessage:(NSString *)title message:(NSString *)message {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (NSDictionary<NSString *,NSNumber *> *)configurationValuesForIdentifiers:(NSArray<NSString *> *)identifiers {
    NSMutableDictionary *values=[NSMutableDictionary dictionary];
    for (NSString *identifier in identifiers) {
        NMFeatureDescriptor *feature=NMFeatureWithIdentifier(identifier);
        if (feature) values[identifier]=@(NMFeatureIsEnabled(feature));
    }
    return values;
}
- (BOOL)canStartConfigurationOperation {
    if (self.exportInProgress) {
        [self showConfigurationStatus:@"正在准备分享文件，请稍候"];
        return NO;
    }
    if (self.configurationImportInProgress) {
        [self showConfigurationStatus:@"配置正在读取，请稍候"];
        return NO;
    }
    return !self.presentedViewController && !self.navigationController.transitionCoordinator;
}

- (NSDictionary<NSString *,NSNumber *> *)allConfigurationValues {
    NSMutableDictionary *values=[NSMutableDictionary dictionary];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        if (!feature.identifier.length || !feature.preferenceKey.length || values[feature.identifier]) return nil;
        values[feature.identifier]=@(NMFeatureIsEnabled(feature));
    }
    return [values copy];
}

// All bulk changes share the same conflict check, off-before-on write order
// and preference readback. A failed change must not replace the previous undo.
- (BOOL)applyCheckedPlan:(NMConfigurationPlan *)plan rememberUndo:(BOOL)remember {
    NMConfigurationWriteResult result=NMConfigurationApplyVerified(plan,
        ^NSNumber *(NSString *key) {
            NMFeatureDescriptor *feature=NMFeatureWithIdentifier(key);
            return feature ? @(NMFeatureIsEnabled(feature)) : nil;
        }, ^(NSString *key, BOOL enabled) {
            NMSetFeatureEnabled(NMFeatureWithIdentifier(key),enabled);
        });
    if (result==NMConfigurationWriteSuccess && plan.changedIdentifiers.count) {
        NMRecentConfigurationUndo=remember ? NMConfigurationReversePlan(plan) : nil;
    }
    BOOL appearanceChanged=NMPreferenceBool(NMPreferenceAdaptiveSettingsAppearance,YES)!=self.adaptiveAppearance;
    if (appearanceChanged) [self applyAdaptiveAppearance];
    [self refreshSettingsAfterChange:nil forceReload:appearanceChanged];
    switch (result) {
        case NMConfigurationWriteSuccess: return YES;
        case NMConfigurationWriteConflict:
            [self showConfigurationStatus:@"开关已变化，请重新确认"];
            break;
        case NMConfigurationWriteRolledBack:
            [self showConfigurationStatus:@"写入未生效，已恢复原开关"];
            break;
        case NMConfigurationWriteIncomplete:
            [self showConfigurationStatus:@"未能完全恢复，请核对当前开关"];
            break;
    }
    return NO;
}

- (void)confirmTestBackup:(NMTestConfigurationBackup *)backup discard:(BOOL)discard {
    if (![self canStartConfigurationOperation]) return;
    if (!backup.exists || ![backup isCurrent]) {
        [self showConfigurationStatus:@"测试备份已变化，请重新打开菜单"];
        return;
    }
    NMConfigurationPlan *plan=nil;
    NSString *message=@"仅删除首次测试前的备份，不改变当前开关。删除后无法再用这份备份恢复。";
    if (!discard) {
        plan=[backup restorePlanForValues:[self allConfigurationValues]];
        if (!plan) {
            [self showConfigurationMessage:@"无法恢复测试前开关"
                message:@"备份不完整或对应功能已移除。未修改开关。可在单项测试菜单中选择保留当前开关并删除备份。"];
            return;
        }
        for (NSString *identifier in plan.changedIdentifiers) {
            NMFeatureDescriptor *feature=NMFeatureWithIdentifier(identifier);
            if (plan.desired[identifier].boolValue && feature.availability==NMFeatureAvailabilityUnavailable) {
                [self showConfigurationMessage:@"暂时无法恢复"
                    message:[NSString stringWithFormat:@"「%@」当前不可用，已保留备份，未修改开关。",feature.title ?: identifier]];
                return;
            }
        }
        message=plan.changedIdentifiers.count
            ? [NSString stringWithFormat:@"将恢复首次测试前的开关，覆盖以下更改（包括手动调整）。核对成功后删除测试备份。\n\n%@",
               [self configurationChangesDescription:plan]]
            : @"当前开关与备份一致。结束测试并删除这份备份？";
    }
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:
        (discard ? @"保留当前开关？" : @"恢复测试前开关？") message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf=self;
    NSString *actionTitle=discard ? @"删除备份" : (plan.changedIdentifiers.count ? @"确认恢复" : @"结束测试");
    [alert addAction:[UIAlertAction actionWithTitle:actionTitle
        style:(discard ? UIAlertActionStyleDestructive : UIAlertActionStyleDefault)
        handler:^(UIAlertAction *action) {
            typeof(self) strongSelf=weakSelf;
            if (!strongSelf) return;
            if (![backup isCurrent]) {
                [strongSelf showConfigurationStatus:@"测试备份已变化，请重新确认"];
                return;
            }
            if (!discard && ![strongSelf applyCheckedPlan:plan rememberUndo:YES]) return;
            if (![backup removeIfCurrent]) {
                [strongSelf showConfigurationStatus:@"备份未清除，请重新检查单项测试菜单"];
                return;
            }
            [strongSelf showConfigurationStatus:discard ? @"已保留当前开关并删除备份" : @"已恢复测试前开关"];
            NMEventRecord(NMEventLevelInfo,@"settings",discard ? @"test backup discarded" : @"test backup restored",
                          @{@"changed":@(plan.changedIdentifiers.count)});
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)importConfiguration {
    if (![self canStartConfigurationOperation]) return;
    self.configurationImportGeneration++;
    self.configurationStatusGeneration++;
    self.navigationItem.prompt=nil;
    UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
    picker.delegate=self;
    picker.allowsMultipleSelection=NO;
    self.activeConfigurationPicker=picker;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (controller!=self.activeConfigurationPicker || self.configurationImportInProgress) return;
    NSURL *url=urls.firstObject;
    if (!url) {
        [self documentPickerWasCancelled:controller];
        return;
    }
    self.configurationImportInProgress=YES;
    NSUInteger generation=self.configurationImportGeneration;
    self.configurationStatusGeneration++;
    self.navigationItem.prompt=@"正在读取配置…";
    BOOL scoped=[url startAccessingSecurityScopedResource];
    __weak typeof(self) weakSelf=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        NSError *error=nil;
        NSData *data=NMConfigurationReadFile(url,&error);
        if (scoped) [url stopAccessingSecurityScopedResource];
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf=weakSelf;
            if (!strongSelf || generation!=strongSelf.configurationImportGeneration) return;
            void (^finish)(void)=^{
                if (generation!=strongSelf.configurationImportGeneration) return;
                strongSelf.configurationImportInProgress=NO;
                strongSelf.activeConfigurationPicker=nil;
                strongSelf.configurationStatusGeneration++;
                strongSelf.navigationItem.prompt=nil;
                if (!strongSelf.view.window ||
                    (strongSelf.navigationController && strongSelf.navigationController.topViewController!=strongSelf) ||
                    strongSelf.presentedViewController) return;
                [strongSelf finishConfigurationImportWithData:data error:error];
            };
            id<UIViewControllerTransitionCoordinator> transition=controller.transitionCoordinator;
            if (controller.isBeingDismissed && transition) {
                BOOL registered=[transition animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
                    finish();
                }];
                if (registered) return;
            }
            if (strongSelf.presentedViewController==controller) {
                [controller dismissViewControllerAnimated:YES completion:finish];
            } else {
                finish();
            }
        });
    });
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    if (controller!=self.activeConfigurationPicker) return;
    self.activeConfigurationPicker=nil;
    self.configurationImportInProgress=NO;
    self.configurationImportGeneration++;
    self.configurationStatusGeneration++;
    self.navigationItem.prompt=nil;
}
- (NSString *)configurationChangesDescription:(NMConfigurationPlan *)plan {
    NSMutableArray<NSString *> *changes=[NSMutableArray array];
    for (NSString *key in plan.changedIdentifiers) {
        NMFeatureDescriptor *feature=NMFeatureWithIdentifier(key);
        NSString *title=feature.title ?: key;
        NSString *before=[plan.baseline[key] boolValue]?@"开启":@"关闭";
        NSString *after=[plan.desired[key] boolValue]?@"开启":@"关闭";
        [changes addObject:[NSString stringWithFormat:@"%@：%@ → %@",title,before,after]];
    }
    [changes sortUsingSelector:@selector(localizedStandardCompare:)];
    return changes.count ? [changes componentsJoinedByString:@"\n"] : @"没有开关需要更改";
}
- (void)finishConfigurationImportWithData:(NSData *)data error:(NSError *)error {
    if (!data) {
        [self showConfigurationMessage:@"导入失败" message:error.localizedDescription ?: @"无法读取配置文件。"];
        return;
    }
    NSMutableSet<NSString *> *known=[NSMutableSet set];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        if (feature.identifier.length) [known addObject:feature.identifier];
    }
    NMConfigurationImport *decoded=NMConfigurationDecode(data,known,&error);
    if (!decoded) {
        [self showConfigurationMessage:@"导入失败" message:error.localizedDescription ?: @"配置无法读取。"];
        return;
    }
    NSDictionary<NSString *,NSNumber *> *recognized=decoded.features;
    NSUInteger unknown=decoded.unknownIdentifiers.count;
    NMConfigurationPlan *plan=NMConfigurationMakePlan(recognized,[self configurationValuesForIdentifiers:recognized.allKeys]);
    if (plan.unresolvedIdentifiers.count) {
        [self showConfigurationMessage:@"无法预览配置" message:@"部分开关状态无法读取，请重新打开插件后再试。"];
        return;
    }
    NSUInteger changed=plan.changedIdentifiers.count;
    NSString *details=[self configurationChangesDescription:plan];
    NSString *message=[NSString stringWithFormat:@"识别 %lu 项，将更改 %lu 项；忽略未知项 %lu 项。未包含的开关保持原值。\n\n%@",
                       (unsigned long)recognized.count,(unsigned long)changed,(unsigned long)unknown,details];
    UIAlertController *preview=[UIAlertController alertControllerWithTitle:@"恢复插件配置" message:message preferredStyle:UIAlertControllerStyleAlert];
    [preview addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf=self;
    [preview addAction:[UIAlertAction actionWithTitle:@"恢复" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        typeof(self) strongSelf=weakSelf;
        if (!strongSelf) return;
        if (![strongSelf applyCheckedPlan:plan rememberUndo:YES]) return;
        [strongSelf showConfigurationStatus:changed ? [NSString stringWithFormat:@"已恢复 %lu 项开关",(unsigned long)changed] : @"配置相同，无需更改"];
        NMEventRecord(NMEventLevelInfo,@"settings",@"configuration imported",@{@"count":@(recognized.count),@"changed":@(changed)});
    }]];
    [self presentViewController:preview animated:YES completion:nil];
}
- (void)confirmResetConfiguration {
    [self confirmConfigurationForSingleFeature:nil];
}
- (void)confirmConfigurationForSingleFeature:(NMFeatureDescriptor *)target {
    if ([NMInterfaceVisualPreviewSnapshot()[@"active"] boolValue]) {
        [self showConfigurationStatus:@"请先在「单项测试」结束视觉预览"];
        return;
    }
    if (target && (target.availability==NMFeatureAvailabilityUnavailable ||
                   !target.identifier.length || ![NMAllFeatures() containsObject:target])) return;
    if (![self canStartConfigurationOperation]) return;
    NSDictionary *current=[self allConfigurationValues];
    NMTestConfigurationBackup *backup=nil;
    NMConfigurationPlan *plan=nil;
    if (target) {
        plan=NMConfigurationSingleFeaturePlan(target.identifier,current);
        backup=[[NMTestConfigurationBackup alloc] initWithDefaults:NSUserDefaults.standardUserDefaults];
    } else if (current.count) {
        NSMutableDictionary *defaults=[NSMutableDictionary dictionary];
        for (NMFeatureDescriptor *feature in NMAllFeatures()) {
            defaults[feature.identifier]=@(feature.defaultEnabled);
        }
        plan=NMConfigurationMakePlan(defaults,current);
    }
    if (!plan || plan.unresolvedIdentifiers.count) {
        [self showConfigurationMessage:(target ? @"无法开始测试" : @"无法恢复默认") message:@"部分开关状态无法读取，请重新打开插件后再试。"];
        return;
    }
    BOOL needsApproval=NO;
    if (target && NMFeatureRequiresComponentApproval(target.identifier)) {
        NSDictionary *metrics=NMInterfaceVisualAdapterSnapshot()[@"liveByFeature"][target.identifier];
        needsApproval=metrics && ![metrics[@"approvedClasses"] unsignedIntegerValue];
    }
    NSUInteger changes=plan.changedIdentifiers.count;
    if (!changes && needsApproval) {
        [self showConfigurationMessage:@"仅开启了开关" message:@"还没有确认对应组件。请先开启「主界面组件观察」，访问目标页面，再到「运行诊断 → 主界面组件验证」确认。"];
        return;
    }
    if (!changes) {
        [self showConfigurationStatus:(target ? @"当前仅开启所选功能" : @"开关已是默认状态")];
        return;
    }
    NSString *message=[NSString stringWithFormat:@"将 %lu 个开关恢复为默认值。\n\n%@",(unsigned long)changes,[self configurationChangesDescription:plan]];
    if (target) {
        NSString *backupNote=backup.exists ? @"沿用首次测试前的备份，不覆盖它。" : @"先备份当前开关。";
        message=[NSString stringWithFormat:@"仅开启「%@」，关闭其他功能。%@重启后仍可从「单项测试」恢复。此次切换会替换上一次撤销记录。\n\n%@",
                 target.title,backupNote,[self configurationChangesDescription:plan]];
        if (needsApproval) {
            message=[@"尚未确认对应组件，切换后不会显示样式。可先取消，开启「主界面组件观察」，访问目标页面，再到「运行诊断 → 主界面组件验证」确认。\n\n"
                stringByAppendingString:message];
        }
    }
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:(target ? @"单项测试" : @"恢复默认开关") message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf=self;
    [alert addAction:[UIAlertAction actionWithTitle:(target ? @"确认切换" : @"恢复默认") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        typeof(self) strongSelf=weakSelf;
        if (!strongSelf) return;
        if (NMConfigurationConflicts(plan,[strongSelf configurationValuesForIdentifiers:plan.baseline.allKeys]).count) {
            [strongSelf showConfigurationStatus:@"配置已变化，请重新确认"];
            return;
        }
        if ([NMInterfaceVisualPreviewSnapshot()[@"active"] boolValue]) {
            [strongSelf showConfigurationStatus:@"视觉预览已开始，未切换开关"];
            return;
        }
        if (target && ![backup preserveOriginalValues:plan.baseline]) {
            [strongSelf showConfigurationStatus:@"备份已变化或不兼容，未切换开关"];
            return;
        }
        if (![strongSelf applyCheckedPlan:plan rememberUndo:YES]) return;
        NSString *result=target ? [NSString stringWithFormat:@"仅开启：%@",target.title]
            : [NSString stringWithFormat:@"已恢复 %lu 项默认开关",(unsigned long)changes];
        [strongSelf showConfigurationStatus:result];
        NMEventRecord(NMEventLevelInfo,@"settings",(target ? @"single feature test" : @"configuration reset"),
                      @{@"changed":@(changes),@"identifier":target.identifier ?: @""});
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)confirmUndoConfiguration {
    if (![self canStartConfigurationOperation]) return;
    NMConfigurationPlan *plan=NMRecentConfigurationUndo;
    if (!plan.changedIdentifiers.count) {
        [self showConfigurationMessage:@"没有可撤销的更改" message:@"只能撤销本次运行中最近一次批量更改。测试前的备份请从「单项测试」恢复。"];
        return;
    }
    if (NMConfigurationConflicts(plan,[self configurationValuesForIdentifiers:plan.baseline.allKeys]).count) {
        [self showConfigurationMessage:@"无法撤销" message:@"相关开关在配置更改后又发生了变化，为避免覆盖新设置，请手动调整。"];
        return;
    }
    NSString *message=[NSString stringWithFormat:@"将撤销上次配置操作中更改的 %lu 个开关。其他开关保持不变。\n\n%@",
                       (unsigned long)plan.changedIdentifiers.count,[self configurationChangesDescription:plan]];
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"撤销配置更改" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf=self;
    [alert addAction:[UIAlertAction actionWithTitle:@"撤销更改" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        typeof(self) strongSelf=weakSelf;
        if (!strongSelf) return;
        if (plan!=NMRecentConfigurationUndo) {
            [strongSelf showConfigurationStatus:@"撤销记录已变化，请重新确认"];
            return;
        }
        if (![strongSelf applyCheckedPlan:plan rememberUndo:NO]) return;
        [strongSelf showConfigurationStatus:[NSString stringWithFormat:@"已撤销 %lu 项开关更改",(unsigned long)plan.changedIdentifiers.count]];
        NMEventRecord(NMEventLevelInfo,@"settings",@"configuration change undone",@{@"changed":@(plan.changedIdentifiers.count)});
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (BOOL)canPresentExport {
    if (!self.viewIfLoaded.window || self.isBeingDismissed || self.isMovingFromParentViewController ||
        self.presentedViewController || self.navigationController.transitionCoordinator ||
        self.navigationController.isBeingDismissed) return NO;
    if (self.navigationController && self.navigationController.topViewController!=self) return NO;
    UIWindowScene *scene=self.viewIfLoaded.window.windowScene;
    return !scene || scene.activationState==UISceneActivationStateForegroundActive;
}

- (void)finishSettingsExport:(NSURL *)url error:(NSError *)error generation:(NSUInteger)generation {
    if (self.exportGeneration!=generation || !self.exportInProgress) {
        NMRemoveSharedFile(url);
        return;
    }
    self.exportInProgress=NO;
    self.configurationStatusGeneration++;
    self.navigationItem.prompt=nil;
    if (![self canPresentExport]) {
        NMRemoveSharedFile(url);
        return;
    }
    if (!url) {
        [self showConfigurationMessage:@"导出失败" message:error.localizedDescription ?: @"未能生成分享文件，请重试。"];
        return;
    }
    UIActivityViewController *activity=[[UIActivityViewController alloc]
        initWithActivityItems:@[url] applicationActivities:nil];
    UIPopoverPresentationController *popover=activity.popoverPresentationController;
    if (popover) {
        popover.sourceView=self.view;
        popover.sourceRect=CGRectMake(CGRectGetMidX(self.view.bounds),CGRectGetMidY(self.view.bounds),1,1);
    }
    activity.completionWithItemsHandler=^(UIActivityType type, BOOL completed, NSArray *items, NSError *activityError) {
        NMRemoveSharedFile(url);
    };
    [self presentViewController:activity animated:YES completion:nil];
}

- (void)beginSettingsExport:(NMSettingsItemKind)kind {
    if (![self canStartConfigurationOperation] || ![self canPresentExport]) return;
    self.exportInProgress=YES;
    NSUInteger generation=++self.exportGeneration;
    __weak typeof(self) weakSelf=self;
    // Avoid resizing the navigation bar for a fast local export.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,250*NSEC_PER_MSEC),dispatch_get_main_queue(), ^{
        typeof(self) strongSelf=weakSelf;
        if (strongSelf.exportInProgress && strongSelf.exportGeneration==generation)
            [strongSelf showConfigurationStatus:@"正在准备分享文件…"];
    });

    // Only the main thread may gather live UI state. Do not let the background
    // block retain the controller, the snapshot or any mutable report objects.
    NSDictionary *values=nil;
    NSString *summary=nil;
    switch (kind) {
        case NMSettingsItemKindExportConfiguration:
            values=[self allConfigurationValues];
            break;
        case NMSettingsItemKindExportReport:
            summary=[[[NMDiagnosticSnapshot capture] textReport] copy];
            break;
        case NMSettingsItemKindExportJSON:
            values=NMDiagnosticDetachedJSON([[NMDiagnosticSnapshot capture] dictionaryRepresentation]);
            break;
        case NMSettingsItemKindExportNativeVerification:
            values=NMDiagnosticDetachedJSON(NMNativeSettingsMinimalVerificationReport());
            break;
        default:
            self.exportInProgress=NO;
            return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        @autoreleasepool {
            NSError *error=nil;
            NSURL *url=nil;
            if (kind==NMSettingsItemKindExportConfiguration) {
                NSData *encoded=values ? NMConfigurationEncode(values,&error) : nil;
                if (encoded) url=NMDiagnosticWriteConfigurationFile(encoded,&error);
            } else if (kind==NMSettingsItemKindExportReport) {
                url=NMDiagnosticWriteTextFile(summary,&error);
            } else {
                url=NMDiagnosticWriteJSONFile(values,kind==NMSettingsItemKindExportNativeVerification,&error);
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) strongSelf=weakSelf;
                if (!strongSelf) { NMRemoveSharedFile(url); return; }
                [strongSelf finishSettingsExport:url error:error generation:generation];
            });
        }
    });
}
- (void)showAbout {
    NSString *version=[NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] description]?:@"unknown";
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"NCMEnhance" message:[NSString stringWithFormat:@"网易云音乐 %@\n\n模块化 Runtime 适配与体验增强。",version] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
