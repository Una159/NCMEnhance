#import "NMSlimController.h"
#import "../Core/NMNativeDock.h"
#import "../Core/NMOptionalUpdate.h"
#import "../Core/NMExperienceSuppressionStats.h"
#import "../Features/NMInternalAdFilter.h"
#import "NMEnhanceSettingsController.h"
#import "NMExperienceStatisticsViewController.h"
#import "NMHomeBarStyleViewController.h"
#import "../Core/NMFeatureRegistry.h"

// The main panel and the diagnostic report use the same allowlist.
static NSArray<NMFeatureDescriptor *> *NMAdPanelFeatures(void) {
    NSMutableArray *items=[NSMutableArray array];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        NSString *key=feature.identifier;
        if ([key isEqualToString:@"experience.launch_ad"] ||
            [key isEqualToString:@"experience.internal_ads"] ||
            [key isEqualToString:@"experience.popup_suppression"] ||
            [key hasPrefix:@"experience.ad_surface."]) [items addObject:feature];
    }
    return items;
}

static NSString *NMAdOutcomeText(NMFeatureDescriptor *item, NSDictionary *snapshot) {
    NSString *key=item.identifier;
    if ([key isEqual:@"experience.ad_surface.master"]) return @"控制分项，单独统计各场景";
    BOOL launch=[key isEqual:@"experience.launch_ad"];
    BOOL surface=[key hasPrefix:@"experience.ad_surface."];
    NSDictionary *classes=snapshot[launch ? @"launch_ad" :
        [key isEqual:@"experience.popup_suppression"] ? @"popup_suppression" : @"internal_ads"];
    NSUInteger hidden=0, failed=0, already=0, skip=0;
    for (NSString *name in classes) {
        if (surface && ![NMAdSurfacePreferenceForClass(name) isEqual:item.preferenceKey]) continue;
        NSDictionary *row=classes[name];
        hidden+=[row[@"hidden"] unsignedIntegerValue];
        failed+=[row[@"failed"] unsignedIntegerValue];
        already+=[row[@"already"] unsignedIntegerValue];
        skip+=[row[@"skip"] unsignedIntegerValue];
    }
    if (!(hidden+failed+already+skip)) return @"暂无处理记录";
    if (launch) return [NSString stringWithFormat:@"隐藏回读 %@ · 回读异常 %@ · 调用跳过 %@",@(hidden),@(failed),@(skip)];
    return [NSString stringWithFormat:@"%@处理 %@ · 隐藏 %@ · 原已隐藏 %@ · 回读异常 %@",
        surface ? @"" : [key isEqual:@"experience.internal_ads"] ? @"含分项共" : @"",
        @(hidden+already+failed),@(hidden),@(already),@(failed)];
}

// Session-only measurements for the plugin's own settings UI. Main thread only.
static NSMutableArray<NSString *> *NMPanelDebugEvents;
static NSUInteger NMPanelDebugCount, NMPanelSlowCount;
static double NMPanelPeakMS;
static void NMPanelAppendEvent(NSString *event) {
    if (!NMPanelDebugEvents) return;
    if (NMPanelDebugEvents.count >= 150) [NMPanelDebugEvents removeObjectAtIndex:0];
    [NMPanelDebugEvents addObject:event];
}
static void NMPanelTrackSwitch(NMFeatureDescriptor *feature, BOOL requested) {
    if (!NMPanelDebugEvents || !feature) return;
    BOOL saved=NMFeatureIsEnabled(feature);
    NMPanelAppendEvent([NSString stringWithFormat:@"%@ · 请求%@ · %@",
        feature.title, requested ? @"开启" : @"关闭",
        saved==requested ? @"回读一致" : @"回读不一致"]);
}
static void NMPanelClearSession(void) {
    [NMPanelDebugEvents removeAllObjects];
    NMPanelDebugCount=NMPanelSlowCount=0;
    NMPanelPeakMS=0;
}

// Keep simulator-only UI tests independent of the device archive.
@protocol NMFlexExplorer <NSObject>
+ (instancetype)sharedManager;
- (BOOL)isHidden;
- (void)showExplorerFromScene:(UIWindowScene *)scene;
- (void)hideExplorer;
@end
#if NM_LINK_FLEX
// A missing FLEX class must fail the device link instead of shipping a dead switch.
@interface FLEXManager : NSObject <NMFlexExplorer>
@end
#endif
static __weak id<NMFlexExplorer> NMActiveExplorer;

@interface NMPluginSessionController : UITableViewController
@property(nonatomic,copy) NSArray<NSString *> *states;
@property(nonatomic,copy) NSArray<NSString *> *events;
@end
@implementation NMPluginSessionController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"插件调试";
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=52;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refreshSession)];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshSession];
}
- (void)refreshSession {
    NSMutableArray *rows=[NSMutableArray array];
    if (NMPanelDebugEvents) {
        NSDictionary *snapshot=NMAdOutcomeSnapshot();
        for (NMFeatureDescriptor *item in NMAdPanelFeatures()) {
            [rows addObject:[NSString stringWithFormat:@"%@ · %@ · %@",item.title,
                NMFeatureIsEnabled(item) ? @"开" : @"关",NMAdOutcomeText(item,snapshot)]];
        }
    }
    self.states=rows;
    self.events=NMPanelDebugEvents.copy;
    [self.tableView reloadData];
}
- (void)toggleExplorer:(UISwitch *)sender {
    if (!sender.on) {
        [NMActiveExplorer hideExplorer];
        NMActiveExplorer=nil;
        return;
    }
#if NM_LINK_FLEX
    Class<NMFlexExplorer> cls=[FLEXManager class];
#else
    Class<NMFlexExplorer> cls=(Class<NMFlexExplorer>)NSClassFromString(@"FLEXManager");
#endif
    UIWindowScene *scene=self.view.window.windowScene;
    id<NMFlexExplorer> manager=[(id)cls respondsToSelector:@selector(sharedManager)] ? [cls sharedManager] : nil;
    if (scene && [manager respondsToSelector:@selector(showExplorerFromScene:)] &&
        [manager respondsToSelector:@selector(hideExplorer)] && [manager respondsToSelector:@selector(isHidden)]) {
        [manager showExplorerFromScene:scene];
        if (![manager isHidden]) {
            NMActiveExplorer=manager;
            return;
        }
    }
    sender.on=NO;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"无法打开 FLEX"
        message:@"请确认安装了包含 FLEX-CN 的版本，并在当前窗口重试。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)toggleSession:(UISwitch *)sender {
    NMPanelClearSession();
    NMPanelDebugEvents=sender.on ? [NSMutableArray array] : nil;
    [self refreshSession];
}
- (NSString *)summary {
    NSString *dock=@"关闭";
    if (NMNativeDockEnabled()) {
        Class cls=NSClassFromString(@"NMSystemDock");
        SEL status=NSSelectorFromString(@"dockStatus");
        dock=[cls respondsToSelector:status] ? ((NSString *(*)(id,SEL))objc_msgSend)((id)cls,status) : @"模块未加载";
    }
    return [NSString stringWithFormat:@"设置模块已加载 · %lu 项已注册（处理按本次运行累计，内部广告含分项）\n采样 %lu 次 · 超过 16 ms 共 %lu 次 · 最长 %.2f ms\n首页底栏 · %@",
        (unsigned long)self.states.count,(unsigned long)NMPanelDebugCount,
        (unsigned long)NMPanelSlowCount,NMPanelPeakMS,dock];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return NMPanelDebugEvents ? 5 : 1;
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return NMPanelDebugEvents ? 3 : 2;
        case 1: return 2;
        case 2: return 3;
        case 3: return self.states.count;
        default: return self.events.count;
    }
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"本次运行",@"界面测试",@"会话操作",@"功能配置",@"最近记录（最多 150 条）"][section];
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section==0) return @"打开 FLEX 后返回目标页面，使用浮动工具栏点选控件。关闭会话记录只清空设置操作。处理计数仅在内存中累计，重启应用后归零。";
    if (section==3) return @"按控件首次处理计数，重复布局不累加。内部广告包含分项，按类别归属，不代表由该开关触发。";
    return nil;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"session"];
    if (!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"session"];
    cell.accessoryView=nil;
    cell.accessoryType=UITableViewCellAccessoryNone;
    cell.textLabel.numberOfLines=0;
    cell.textLabel.textColor=UIColor.labelColor;
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    if (path.section==0 && path.row==0) {
        cell.textLabel.text=@"记录调试会话";
        UISwitch *control=[UISwitch new];
        control.on=NMPanelDebugEvents!=nil;
        [control addTarget:self action:@selector(toggleSession:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=control;
    } else if (path.section==0 && path.row==1) {
        cell.textLabel.text=@"FLEX 调试器";
        UISwitch *toggle=[UISwitch new];
        id<NMFlexExplorer> manager=NMActiveExplorer;
        toggle.on=manager && ![manager isHidden];
        [toggle addTarget:self action:@selector(toggleExplorer:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=toggle;
    } else if (path.section==0) cell.textLabel.text=[self summary];
    else if (path.section==1) {
        cell.textLabel.text=@[@"底栏样式与预览",@"清理统计"][path.row];
        cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle=UITableViewCellSelectionStyleDefault;
    } else if (path.section==2) {
        cell.textLabel.text=@[@"复制报告",@"分享报告",@"清空记录"][path.row];
        cell.textLabel.textColor=path.row==2 ? UIColor.systemRedColor : self.view.tintColor;
        cell.selectionStyle=UITableViewCellSelectionStyleDefault;
    } else if (path.section==3) cell.textLabel.text=self.states[path.row];
    else if ((NSUInteger)path.row<self.events.count)
        cell.textLabel.text=self.events[self.events.count-1-path.row];
    else cell.textLabel.text=@"";
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (!NMPanelDebugEvents) return;
    if (path.section==1) {
        Class target=path.row==0 ? NMHomeBarStyleViewController.class : NMExperienceStatisticsViewController.class;
        UITableViewController *page=[(UITableViewController *)[target alloc] initWithStyle:UITableViewStyleInsetGrouped];
        [self.navigationController pushViewController:page animated:YES];
        return;
    }
    if (path.section!=2) return;
    if (path.row==2) { NMPanelClearSession(); [self refreshSession]; return; }
    [self refreshSession];
    NSString *report=[NSString stringWithFormat:@"%@\n%@\n%@",[self summary],
        [self.states componentsJoinedByString:@"\n"],[self.events componentsJoinedByString:@"\n"]];
    if (path.row==0) {
        [UIPasteboard.generalPasteboard setItems:@[@{@"public.utf8-plain-text":report}]
            options:@{UIPasteboardOptionLocalOnly:@YES,UIPasteboardOptionExpirationDate:[NSDate dateWithTimeIntervalSinceNow:120]}];
        [tableView cellForRowAtIndexPath:path].textLabel.text=@"已复制（2 分钟后过期）";
        return;
    }
    UIActivityViewController *sheet=[[UIActivityViewController alloc] initWithActivityItems:@[report] applicationActivities:nil];
    sheet.popoverPresentationController.sourceView=tableView;
    sheet.popoverPresentationController.sourceRect=[tableView rectForRowAtIndexPath:path];
    [self presentViewController:sheet animated:YES completion:nil];
}
@end


static void NMAdPanelMeasure(NSString *operation, NSTimeInterval start) {
    if (!NMPanelDebugEvents) return;
    double ms=(NSProcessInfo.processInfo.systemUptime-start)*1000.0;
    NMPanelDebugCount++;
    if (ms>16.0) NMPanelSlowCount++;
    NMPanelPeakMS=MAX(NMPanelPeakMS,ms);
    NMPanelAppendEvent([NSString stringWithFormat:@"%@ · %.2f ms",operation,ms]);
}

@interface NMEnhanceSettingsController ()
@property(nonatomic,copy) NSArray<NSArray<NMFeatureDescriptor *> *> *adGroups;
@end

@implementation NMEnhanceSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    NSTimeInterval start=NSProcessInfo.processInfo.systemUptime;
    self.title=@"简易云";
    NSMutableArray *main=[NSMutableArray array], *details=[NSMutableArray array];
    for (NMFeatureDescriptor *item in NMAdPanelFeatures()) {
        if ([item.identifier hasPrefix:@"experience.ad_surface."]) [details addObject:item];
        else [main addObject:item];
    }
    self.adGroups=@[main,details];
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=52;
    NMAdPanelMeasure(@"设置初始化",start);
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSTimeInterval start=NSProcessInfo.processInfo.systemUptime;
    [self.tableView reloadData];
    NMAdPanelMeasure(@"设置刷新",start);
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 5; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section>=2 ? 1 : self.adGroups[section].count + (section==1 ? 1 : 0);
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"去广告",@"分场景清理",@"首页",@"界面精简",@"调试"][section];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section==1 && (NSUInteger)path.row==self.adGroups[1].count) {
        UITableViewCell *row=[tableView dequeueReusableCellWithIdentifier:@"optional-update"];
        if (!row) {
            row=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"optional-update"];
            row.selectionStyle=UITableViewCellSelectionStyleNone;
            row.textLabel.text=@"屏蔽更新提示";
            UISwitch *control=[UISwitch new];
            control.accessibilityLabel=row.textLabel.text;
            [control addTarget:self action:@selector(optionalUpdateChanged:) forControlEvents:UIControlEventValueChanged];
            row.accessoryView=control;
        }
        [(UISwitch *)row.accessoryView setOn:NMOptionalUpdateEnabled()];
        return row;
    }
    if (path.section==2) {
        UITableViewCell *row=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        row.textLabel.text=@"悬浮液态玻璃底栏";
        row.selectionStyle=UITableViewCellSelectionStyleNone;
        UISwitch *toggle=[UISwitch new];
        toggle.enabled=NMNativeDockAvailable();
        toggle.on=toggle.enabled && NMNativeDockEnabled();
        toggle.accessibilityLabel=row.textLabel.text;
        [toggle addTarget:self action:@selector(nativeDockChanged:) forControlEvents:UIControlEventValueChanged];
        row.accessoryView=toggle;
        return row;
    }
    if (path.section==3) {
        UITableViewCell *row=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        row.textLabel.text=@"功能键隐藏与液态玻璃";
        row.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
        return row;
    }
    BOOL debug=path.section==4;
    NSString *reuse=debug ? @"debug" : @"ad";
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) {
        cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse];
        cell.textLabel.numberOfLines=0;
        cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        cell.textLabel.adjustsFontForContentSizeCategory=YES;
        if (!debug) {
            UISwitch *toggle=[UISwitch new];
            [toggle addTarget:self action:@selector(adChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView=toggle;
            cell.selectionStyle=UITableViewCellSelectionStyleNone;
        }
    }
    if (debug) {
        cell.textLabel.text=@"插件调试";
        cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    } else {
        NMFeatureDescriptor *item=self.adGroups[path.section][path.row];
        cell.textLabel.text=item.title;
        UISwitch *toggle=(UISwitch *)cell.accessoryView;
        toggle.accessibilityLabel=item.title;
        toggle.accessibilityIdentifier=item.identifier;
        toggle.on=NMFeatureIsEnabled(item);
        toggle.enabled=toggle.on || item.availability!=NMFeatureAvailabilityUnavailable;
    }
    return cell;
}
- (void)nativeDockChanged:(UISwitch *)sender {
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:NMNativeDockKey];
    NMRefreshNativeDock();
}
- (void)optionalUpdateChanged:(UISwitch *)sender {
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:NMOptionalUpdateKey];
    sender.on=NMOptionalUpdateEnabled();
}
- (void)adChanged:(UISwitch *)sender {
    NSTimeInterval start=NSProcessInfo.processInfo.systemUptime;
    for (NSArray<NMFeatureDescriptor *> *group in self.adGroups) {
        for (NMFeatureDescriptor *item in group) {
            if (![item.identifier isEqualToString:sender.accessibilityIdentifier]) continue;
            BOOL requested=sender.on;
            NMSetFeatureEnabled(item,requested);
            NMPanelTrackSwitch(item,requested);
            sender.on=NMFeatureIsEnabled(item);
            sender.enabled=sender.on || item.availability!=NMFeatureAvailabilityUnavailable;
            NMAdPanelMeasure(item.title,start);
            return;
        }
    }
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (self.navigationController.topViewController!=self) return;
    if (path.section==3) {
        NMSlimController *page=[[NMSlimController alloc] initWithStyle:UITableViewStyleGrouped];
        [self.navigationController pushViewController:page animated:YES];
        return;
    }
    if (path.section!=4) return;
    NMPluginSessionController *page=[[NMPluginSessionController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [self.navigationController pushViewController:page animated:YES];
}
@end
