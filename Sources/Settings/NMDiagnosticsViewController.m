#import "NMDiagnosticsViewController.h"
#import "../Core/NMDiagnosticSnapshot.h"
#import "../Core/NMFeatureRegistry.h"
#import "../Core/NMFeatureStatus.h"
#import "../Core/NMBuildIdentity.h"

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
}

- (void)refreshSnapshot {
    self.snapshot = [NMDiagnosticSnapshot capture];
    self.classNames = [[self.snapshot.classStates allKeys] sortedArrayUsingSelector:@selector(compare:)];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return self.snapshot ? 7 : 0;
    if (section == 1) return self.classNames.count;
    return self.features.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) {
        if (!self.snapshot) return @"点击右上角刷新采集运行状态";
        NSString *time=[NSDateFormatter localizedStringFromDate:self.snapshot.capturedAt
            dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterMediumStyle];
        return [NSString stringWithFormat:@"环境 · %@",time ?: @"未知"];
    }
    if (section == 1) return @"运行时组件";
    return @"功能开关（开启不代表已生效）";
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
    if (indexPath.section == 0) {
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
        NSString *name = self.classNames[indexPath.row];
        cell.textLabel.text = name;
        cell.detailTextLabel.text = self.snapshot.classStates[name];
        return cell;
    }

    NMFeatureDescriptor *feature = self.features[indexPath.row];
    cell.textLabel.text = feature.title;
    BOOL enabled=self.snapshot ? [self.snapshot.featureStates[feature.identifier] boolValue] : NMFeatureIsEnabled(feature);
    cell.detailTextLabel.text=NMFeatureStatusText(feature.identifier,enabled,feature.availability);
    return cell;
}
@end
