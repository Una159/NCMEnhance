#import "NMEventLogViewController.h"
#import "../Core/NMEventStore.h"

@interface NMEventLogViewController () <UISearchResultsUpdating>
@property(nonatomic,copy) NSArray<NMEvent *> *events;
@property(nonatomic,copy) NSArray<NMEvent *> *allEvents;
@property(nonatomic,strong) UISearchController *eventSearch;
@property(nonatomic,strong) UISegmentedControl *levelFilter;
@property(nonatomic,strong) NSDateFormatter *timeFormatter;
@property(nonatomic,copy) NSString *statisticsTitle;
@end

@implementation NMEventLogViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"事件记录";
    UIBarButtonItem *refresh=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
        target:self action:@selector(reloadEvents)];
    UIBarButtonItem *share=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction
        target:self action:@selector(exportFilteredEvents)];
    share.accessibilityLabel=@"导出当前事件";
    self.navigationItem.rightBarButtonItems=@[refresh,share];
    self.timeFormatter = [NSDateFormatter new];
    self.timeFormatter.dateFormat = @"HH:mm:ss";
    UISearchController *search=[[UISearchController alloc] initWithSearchResultsController:nil];
    search.obscuresBackgroundDuringPresentation=NO;
    search.searchResultsUpdater=self;
    search.searchBar.placeholder=@"搜索事件或分类";
    self.eventSearch=search;
    self.navigationItem.searchController=search;
    self.navigationItem.hidesSearchBarWhenScrolling=NO;
    self.definesPresentationContext=YES;
    UISegmentedControl *filter=[[UISegmentedControl alloc] initWithItems:@[@"全部",@"警告",@"错误"]];
    filter.selectedSegmentIndex=0;
    [filter addTarget:self action:@selector(applyEventFilter) forControlEvents:UIControlEventValueChanged];
    UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,self.tableView.bounds.size.width,52)];
    filter.translatesAutoresizingMaskIntoConstraints=NO;
    [header addSubview:filter];
    [NSLayoutConstraint activateConstraints:@[
        [filter.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20],
        [filter.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-20],
        [filter.centerYAnchor constraintEqualToAnchor:header.centerYAnchor]
    ]];
    self.levelFilter=filter;
    self.tableView.tableHeaderView=header;
    [self reloadEvents];
}
- (void)reloadEvents {
    self.allEvents = NMEventRecent(200);
    [self applyEventFilter];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self applyEventFilter];
}
- (void)applyEventFilter {
    NSString *query=[self.eventSearch.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    NSInteger level=self.levelFilter.selectedSegmentIndex;
    NSMutableArray<NMEvent *> *matches=[NSMutableArray array];
    NSUInteger warnings=0, errors=0;
    for (NMEvent *event in self.allEvents) {
        if (event.level==NMEventLevelWarning) warnings++;
        if (event.level==NMEventLevelError) errors++;
        if (level==1 && event.level!=NMEventLevelWarning) continue;
        if (level==2 && event.level!=NMEventLevelError) continue;
        if (query.length && [event.category rangeOfString:query options:NSCaseInsensitiveSearch].location==NSNotFound &&
            [event.message rangeOfString:query options:NSCaseInsensitiveSearch].location==NSNotFound) continue;
        [matches addObject:event];
    }
    self.events=matches;
    self.statisticsTitle=[NSString stringWithFormat:@"显示 %lu / %lu 条 · 警告 %lu · 错误 %lu",
                          (unsigned long)matches.count,(unsigned long)self.allEvents.count,
                          (unsigned long)warnings,(unsigned long)errors];
    [self.tableView reloadData];
}
- (void)exportFilteredEvents {
    if (self.presentedViewController || self.navigationController.transitionCoordinator) return;
    if (!self.events.count) {
        UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"没有可导出的事件"
            message:@"当前筛选结果为空。" preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    NSMutableArray *items=[NSMutableArray arrayWithCapacity:self.events.count];
    for (NMEvent *event in self.events) {
        [items addObject:@{@"time":@([event.date timeIntervalSince1970]),
                           @"level":@(event.level),
                           @"category":event.category ?: @"",
                           @"message":event.message ?: @""}];
    }
    NSDictionary *report=@{@"format":@"NCMEnhance.events", @"version":@1,
                            @"exportedAt":@([[NSDate date] timeIntervalSince1970]),
                            @"events":items};
    NSError *error=nil;
    NSData *data=[NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted error:&error];
    NSString *name=[NSString stringWithFormat:@"NCMEnhance-events-%@.json",NSUUID.UUID.UUIDString];
    NSURL *url=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    if (!data || ![data writeToURL:url options:NSDataWritingAtomic error:&error]) {
        UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"导出失败"
            message:error.localizedDescription ?: @"无法生成事件文件" preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    UIActivityViewController *activity=[[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    if (activity.popoverPresentationController) {
        activity.popoverPresentationController.sourceView=self.view;
        activity.popoverPresentationController.sourceRect=self.view.bounds;
    }
    activity.completionWithItemsHandler=^(UIActivityType type,BOOL completed,NSArray *returnedItems,NSError *activityError) {
        [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    };
    [self presentViewController:activity animated:YES completion:nil];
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
