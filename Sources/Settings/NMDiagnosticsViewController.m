#import "NMDiagnosticsViewController.h"
#import "NMVisualDebug.h"
#import "../Core/NMDiagnosticSnapshot.h"
#import "../Core/NMFeatureRegistry.h"
#import "../Core/NMFeatureStatus.h"
#import "../Core/NMVisualPreview.h"
#import "../Core/NMBuildIdentity.h"
#import "../Core/NMSettingsHome.h"

@interface NMDiagnosticsViewController ()
@property(nonatomic,strong) NMDiagnosticSnapshot *snapshot;
@property(nonatomic,copy) NSArray<NSString *> *classNames;
@property(nonatomic,copy) NSArray<NMFeatureDescriptor *> *features;
@end

@implementation NMDiagnosticsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"运行状态";
    self.classNames = @[];
    self.features = NMAllFeatures();
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 60.0;
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                     target:self
                                                     action:@selector(refreshSnapshot)];
    UIBarButtonItem *visual=[[UIBarButtonItem alloc] initWithTitle:@"可视化调试" style:UIBarButtonItemStylePlain target:self action:@selector(openVisualDebug)];
    self.navigationItem.rightBarButtonItems=@[self.navigationItem.rightBarButtonItem,visual];
}

- (void)openVisualDebug {
    NMOpenVisualDebug(self.view.window);
}

- (void)refreshSnapshot {
    self.snapshot = [NMDiagnosticSnapshot capture];
    self.classNames = [[self.snapshot.classStates allKeys] sortedArrayUsingSelector:@selector(compare:)];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.snapshot ? 4 : 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (!self.snapshot) return self.features.count;
    if (section == 0) return [self.snapshot.visualSnapshot[@"preview"] count] ? 8 : 7;
    if (section == 1) return self.snapshot.settingsPageMetrics.count;
    if (section == 2) return self.classNames.count;
    return self.features.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) {
        if (!self.snapshot) return @"已保存的开关 · 点右上角刷新采集运行状态";
        NSString *time=[NSDateFormatter localizedStringFromDate:self.snapshot.capturedAt
            dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterMediumStyle];
        return [NSString stringWithFormat:@"环境 · %@",time ?: @"未知"];
    }
    if (section == 1) return self.snapshot.settingsPageMetrics.count ? @"插件页面 · 本次运行" : nil;
    if (section == 2) return self.snapshot ? @"运行时组件" : nil;
    return @"功能开关（开启不代表已生效）";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section==3 && self.snapshot)
        return @"挂载数仅统计采集时仍在窗口中的已确认组件，不代表效果可见。切回原页面核对后，可在此重新刷新。";
    if (section!=1 || !self.snapshot.settingsPageMetrics.count) return nil;
    return @"耗时按最近一次 / 最长一次显示。显示耗时包含转场动画，搜索耗时不含输入等待。整表刷新仅统计插件主动调用。";
}

- (UITableViewCell *)cellForTableView:(UITableView *)tableView {
    static NSString *identifier = @"NMDiagnosticCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.numberOfLines = 0;
    cell.textLabel.adjustsFontForContentSizeCategory = YES;
    cell.detailTextLabel.adjustsFontForContentSizeCategory = YES;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [self cellForTableView:tableView];
    if (self.snapshot && indexPath.section == 0) {
        if (indexPath.row==7) {
            NSDictionary *state=self.snapshot.visualSnapshot[@"preview"];
            NMFeatureDescriptor *target=NMFeatureWithIdentifier(state[@"identifier"]);
            cell.textLabel.text=@"视觉预览 · 采集时";
            cell.detailTextLabel.text=[NSString stringWithFormat:@"%@ · %@\n%@",
                target.title ?: @"未知效果",NMVisualPreviewEndText(state),NMVisualPreviewResultText(state)];
            return cell;
        }
        NSArray *titles = @[@"Bundle", @"网易云版本", @"网易云构建", @"iOS", @"设备", @"插件构建", @"插件提交"];
        NSArray *values = @[
            self.snapshot.bundleIdentifier ?: @"unknown",
            self.snapshot.appVersion ?: @"unknown",
            self.snapshot.buildVersion ?: @"unknown",
            self.snapshot.systemVersion ?: @"unknown",
            self.snapshot.deviceModel ?: @"unknown",
            NM_BUILD_NUMBER,
            NM_BUILD_COMMIT
        ];
        cell.textLabel.text = titles[indexPath.row];
        cell.detailTextLabel.text = values[indexPath.row];
        return cell;
    }

    if (indexPath.section == 1) {
        NSDictionary *page=self.snapshot.settingsPageMetrics[indexPath.row];
        cell.textLabel.text=page[@"title"];
        cell.detailTextLabel.text=[NMSettingsPageMetrics detailForPage:page];
        return cell;
    }

    if (indexPath.section == 2) {
        NSString *name = self.classNames[indexPath.row];
        cell.textLabel.text = name;
        cell.detailTextLabel.text = self.snapshot.classStates[name];
        return cell;
    }

    NMFeatureDescriptor *feature = self.features[indexPath.row];
    cell.textLabel.text = feature.title;
    BOOL enabled=self.snapshot ? [self.snapshot.featureStates[feature.identifier] boolValue] : NMFeatureIsEnabled(feature);
    cell.detailTextLabel.text=NMFeatureStatusWithVisualSnapshot(feature.identifier,enabled,
                                                               feature.availability,self.snapshot.visualSnapshot);
    return cell;
}
@end
