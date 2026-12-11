#import "NMSettingsEntry.h"
#import "../Core/NMDiagnostics.h"
#import <objc/runtime.h>

static char kNMSettingsEntryButtonKey;

@interface NMEnhanceSettingsController : UITableViewController
@end
@implementation NMEnhanceSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"NCMEnhance";
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? 2 : 1; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return section == 0 ? @"体验优化" : @"诊断"; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"NCMEnhanceCell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"NCMEnhanceCell"];
    if (indexPath.section == 0 && indexPath.row == 0) { cell.textLabel.text = @"开屏体验优化"; cell.detailTextLabel.text = @"使用网易云原生跳过逻辑"; }
    else if (indexPath.section == 0) { cell.textLabel.text = @"广告与推广清理"; cell.detailTextLabel.text = @"过滤已确认的广告组件"; }
    else { cell.textLabel.text = @"运行诊断"; cell.detailTextLabel.text = @"查看 NCMEnhance 运行状态"; }
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
@end

static void NMOpenSettings(UIViewController *host) {
    NMEnhanceSettingsController *controller = [[NMEnhanceSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    [host.navigationController pushViewController:controller animated:YES];
}

void NMSettingsEntryAttach(UIViewController *host) {
    if (!host.view.window || objc_getAssociatedObject(host, &kNMSettingsEntryButtonKey)) return;
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"NCMEnhance" forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [button sizeToFit];
    __weak UIViewController *weakHost = host;
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) { if (weakHost) NMOpenSettings(weakHost); }] forControlEvents:UIControlEventTouchUpInside];
    UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithCustomView:button];
    NSMutableArray *items = [host.navigationItem.rightBarButtonItems mutableCopy] ?: [NSMutableArray array];
    [items addObject:item];
    host.navigationItem.rightBarButtonItems = items;
    objc_setAssociatedObject(host, &kNMSettingsEntryButtonKey, item, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NMDiagnosticLog(@"native settings entry attached host=%@", NSStringFromClass(host.class));
}
