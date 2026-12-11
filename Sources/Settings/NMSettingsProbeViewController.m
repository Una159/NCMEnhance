#import "NMSettingsProbeViewController.h"
#import "../Features/NMNativeSettingsProbe.h"

@interface NMSettingsProbeViewController ()
@property(nonatomic,strong) NMNativeSettingsProbeResult *probeResult;
@property(nonatomic,copy) NSArray<NSString *> *summaryTitles;
@property(nonatomic,copy) NSArray<NSString *> *summaryValues;
@end

@implementation NMSettingsProbeViewController
- (instancetype)initWithProbeResult:(NMNativeSettingsProbeResult *)result {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (!self) return nil;
    _probeResult = result;
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"设置宿主探测";
    self.summaryTitles = @[@"Host", @"Container", @"Views", @"TableView", @"CollectionView"];
    self.summaryValues = @[
        self.probeResult.hostClass ?: @"",
        self.probeResult.containerClass ?: @"",
        [NSString stringWithFormat:@"%lu", (unsigned long)self.probeResult.viewCount],
        self.probeResult.hasTableView ? @"Yes" : @"No",
        self.probeResult.hasCollectionView ? @"Yes" : @"No"
    ];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return self.summaryTitles.count;
    if (section == 1) return MAX((NSInteger)self.probeResult.visibleCellClasses.count, 1);
    return MAX((NSInteger)self.probeResult.candidateViews.count, 1);
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"宿主";
    if (section == 1) return @"可见 Cell";
    return @"候选设置组件";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"NMSettingsProbeCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:identifier];
    cell.textLabel.numberOfLines = 2;
    cell.detailTextLabel.numberOfLines = 2;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (indexPath.section == 0) {
        cell.textLabel.text = self.summaryTitles[indexPath.row];
        cell.detailTextLabel.text = self.summaryValues[indexPath.row];
    } else if (indexPath.section == 1) {
        cell.textLabel.text = self.probeResult.visibleCellClasses.count
            ? self.probeResult.visibleCellClasses[indexPath.row] : @"未发现可见 Cell";
        cell.detailTextLabel.text = nil;
    } else {
        cell.textLabel.text = self.probeResult.candidateViews.count
            ? self.probeResult.candidateViews[indexPath.row] : @"未发现候选组件";
        cell.detailTextLabel.text = nil;
    }
    return cell;
}
@end
