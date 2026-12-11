#import "NMDiagnosticsViewController.h"
#import "../Core/NMDiagnosticSnapshot.h"
#import "../Core/NMFeatureRegistry.h"

@interface NMDiagnosticsViewController ()
@property(nonatomic,strong) NMDiagnosticSnapshot *snapshot;
@property(nonatomic,copy) NSArray<NSString *> *classNames;
@property(nonatomic,copy) NSArray<NMFeatureDescriptor *> *features;
@end

@implementation NMDiagnosticsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"运行状态";
    self.snapshot = [NMDiagnosticSnapshot capture];
    self.classNames = [[self.snapshot.classStates allKeys] sortedArrayUsingSelector:@selector(compare:)];
    self.features = NMAllFeatures();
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
    if (section == 0) return 5;
    if (section == 1) return self.classNames.count;
    return self.features.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"环境";
    if (section == 1) return @"运行时组件";
    return @"功能";
}

- (UITableViewCell *)cellForTableView:(UITableView *)tableView {
    static NSString *identifier = @"NMDiagnosticCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:identifier];
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.numberOfLines = 1;
    cell.detailTextLabel.numberOfLines = 2;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [self cellForTableView:tableView];
    if (indexPath.section == 0) {
        NSArray *titles = @[@"Bundle", @"App", @"Build", @"iOS", @"Device"];
        NSArray *values = @[
            self.snapshot.bundleIdentifier ?: @"unknown",
            self.snapshot.appVersion ?: @"unknown",
            self.snapshot.buildVersion ?: @"unknown",
            self.snapshot.systemVersion ?: @"unknown",
            self.snapshot.deviceModel ?: @"unknown"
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
    NSString *enabled = NMFeatureIsEnabled(feature) ? @"开启" : @"关闭";
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@",
                                 enabled,
                                 NMFeatureAvailabilityTitle(feature.availability)];
    return cell;
}
@end
