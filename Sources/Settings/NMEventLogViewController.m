#import "NMEventLogViewController.h"
#import "../Core/NMEventStore.h"

@interface NMEventLogViewController ()
@property(nonatomic,copy) NSArray<NMEvent *> *events;
@property(nonatomic,strong) NSDateFormatter *timeFormatter;
@property(nonatomic,copy) NSString *statisticsTitle;
@end

@implementation NMEventLogViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"事件记录";
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                     target:self
                                                     action:@selector(reloadEvents)];
    self.timeFormatter = [NSDateFormatter new];
    self.timeFormatter.dateFormat = @"HH:mm:ss";
    [self reloadEvents];
}
- (void)reloadEvents {
    self.events = NMEventRecent(200);
    NSDictionary *stats = NMEventStatistics();
    self.statisticsTitle = [NSString stringWithFormat:@"共 %@ 条 · 警告 %@ · 错误 %@",
                            stats[@"total"], stats[@"warning"], stats[@"error"]];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.events.count;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.statisticsTitle;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"NMEventCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
    NMEvent *event = self.events[indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"[%@] %@", event.category, event.message];
    cell.textLabel.numberOfLines = 2;
    NSString *level = @"INFO";
    if (event.level == NMEventLevelDebug) level = @"DEBUG";
    else if (event.level == NMEventLevelWarning) level = @"WARN";
    else if (event.level == NMEventLevelError) level = @"ERROR";
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", [self.timeFormatter stringFromDate:event.date], level];
    cell.accessoryType = event.metadata.count ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NMEvent *event = self.events[indexPath.row];
    if (!event.metadata.count) return;
    NSData *data = [NSJSONSerialization dataWithJSONObject:event.metadata options:NSJSONWritingPrettyPrinted error:nil];
    NSString *json = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : event.metadata.description;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:event.category
                                                                   message:json
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
