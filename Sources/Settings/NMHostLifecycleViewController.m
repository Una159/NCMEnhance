#import "NMHostLifecycleViewController.h"
#import "../Core/NMHostLifecycleMonitor.h"

@interface NMHostLifecycleViewController ()
@property(nonatomic,copy) NSArray<NMHostLifecycleSnapshot *> *snapshots;
@property(nonatomic,copy) NSString *summaryTitle;
@end

@implementation NMHostLifecycleViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"宿主生命周期";
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                     target:self
                                                     action:@selector(reloadSnapshots)];
    [self reloadSnapshots];
}
- (void)reloadSnapshots {
    self.snapshots = NMHostLifecycleRecent(100);
    NSDictionary *summary = NMHostLifecycleSummary();
    self.summaryTitle = [NSString stringWithFormat:@"记录 %@", summary[@"total"] ?: @(self.snapshots.count)];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX((NSInteger)self.snapshots.count, 1);
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.summaryTitle;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"NMLifecycleCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
    if (!self.snapshots.count) {
        cell.textLabel.text = @"暂无生命周期记录";
        cell.detailTextLabel.text = @"进入网易云设置页后刷新";
        cell.accessoryType = UITableViewCellAccessoryNone;
        return cell;
    }
    NMHostLifecycleSnapshot *snapshot = self.snapshots[indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"%@ · %@", snapshot.controllerClass, snapshot.event];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"visible=%@ · children=%lu · views=%lu",
                                 snapshot.visible ? @"YES" : @"NO",
                                 (unsigned long)snapshot.childControllerCount,
                                 (unsigned long)snapshot.descendantViewCount];
    cell.detailTextLabel.numberOfLines = 2;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!self.snapshots.count) return;
    NMHostLifecycleSnapshot *snapshot = self.snapshots[indexPath.row];
    NSData *data = [NSJSONSerialization dataWithJSONObject:[snapshot dictionaryRepresentation]
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:nil];
    NSString *message = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Lifecycle"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
