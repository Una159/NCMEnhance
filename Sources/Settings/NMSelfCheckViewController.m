#import "NMSelfCheckViewController.h"
#import "../Core/NMSelfCheck.h"
#import "../Core/NMEventStore.h"

@interface NMSelfCheckViewController ()
@property(nonatomic,copy) NSArray<NMSelfCheckResult *> *results;
@end

@implementation NMSelfCheckViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"工程自检";
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                     target:self
                                                     action:@selector(runChecks)];
    self.results = @[];
}
- (void)runChecks {
    self.results = NMRunSelfChecks();
    NSDictionary *summary = NMSelfCheckSummary(self.results);
    NMEventRecord(NMEventLevelInfo, @"selfcheck", @"self check completed", summary);
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.results.count;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (!self.results.count) return @"点击右上角刷新，手动执行工程自检";
    NSDictionary *summary = NMSelfCheckSummary(self.results);
    return [NSString stringWithFormat:@"通过 %@ · 未通过 %@ · 警告 %@",
            summary[@"passed"], summary[@"failed"], summary[@"warnings"]];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"NMSelfCheckCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
    NMSelfCheckResult *result = self.results[indexPath.row];
    cell.textLabel.text = result.title;
    cell.detailTextLabel.text = result.detail;
    cell.detailTextLabel.numberOfLines = 2;
    cell.accessoryType = result.metadata.count ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    cell.imageView.image = [UIImage systemImageNamed:result.passed ? @"checkmark.circle" : @"exclamationmark.triangle"];
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NMSelfCheckResult *result = self.results[indexPath.row];
    if (!result.metadata.count) return;
    NSData *data = [NSJSONSerialization dataWithJSONObject:result.metadata options:NSJSONWritingPrettyPrinted error:nil];
    NSString *detail = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : result.metadata.description;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:result.title
                                                                   message:detail
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
