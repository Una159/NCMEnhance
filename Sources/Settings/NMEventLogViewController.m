#import "NMEventLogViewController.h"
#import "../Core/NMEventStore.h"
#import "../Core/NMEventFilter.h"

@interface NMEventLogViewController () <UISearchResultsUpdating>
@property(nonatomic,copy) NSArray<NMEvent *> *events;
@property(nonatomic,copy) NSArray<NMEvent *> *allEvents;
@property(nonatomic,strong) UISearchController *eventSearch;
@property(nonatomic,strong) UISegmentedControl *levelFilter;
@property(nonatomic,strong) NSDateFormatter *timeFormatter;
@property(nonatomic,copy) NSString *statisticsTitle;
@property(nonatomic,strong) UILabel *emptyStateLabel;
@property(nonatomic,strong) UIBarButtonItem *exportButton;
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
    self.exportButton=share;
    UIBarButtonItem *clear=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemTrash
        target:self action:@selector(confirmClearEvents)];
    clear.accessibilityLabel=@"清空事件记录";
    self.navigationItem.rightBarButtonItems=@[refresh,share,clear];
    self.timeFormatter = [NSDateFormatter new];
    self.timeFormatter.dateFormat = @"HH:mm:ss";
    UISearchController *search=[[UISearchController alloc] initWithSearchResultsController:nil];
    search.obscuresBackgroundDuringPresentation=NO;
    search.searchResultsUpdater=self;
    search.searchBar.placeholder=@"搜索事件或分类";
    search.searchBar.accessibilityLabel=@"搜索事件或分类";
    self.eventSearch=search;
    self.navigationItem.searchController=search;
    self.navigationItem.hidesSearchBarWhenScrolling=NO;
    self.definesPresentationContext=YES;
    UISegmentedControl *filter=[[UISegmentedControl alloc] initWithItems:@[@"全部",@"警告",@"错误",@"信息",@"调试"]];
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
    filter.accessibilityLabel=@"事件级别";
    self.tableView.tableHeaderView=header;
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=64.0;
    self.tableView.keyboardDismissMode=UIScrollViewKeyboardDismissModeOnDrag;
    UILabel *empty=[UILabel new];
    empty.textAlignment=NSTextAlignmentCenter;
    empty.textColor=UIColor.secondaryLabelColor;
    empty.numberOfLines=0;
    empty.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    empty.adjustsFontForContentSizeCategory=YES;
    self.emptyStateLabel=empty;
    [self reloadEvents];
}
- (void)reloadEvents {
    // Use the store's retention limit rather than hiding the oldest retained events.
    self.allEvents = NMEventRecent(0);
    [self applyEventFilter];
}
- (void)confirmClearEvents {
    if (self.presentedViewController || self.navigationController.transitionCoordinator) return;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"清空事件记录？"
        message:@"只清空本次进程中的事件记录，不会删除诊断日志文件。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf=self;
    [alert addAction:[UIAlertAction actionWithTitle:@"清空" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        NMEventClear();
        [weakSelf reloadEvents];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self applyEventFilter];
}
- (void)applyEventFilter {
    NSArray<NMEvent *> *matches=NMFilterEvents(self.allEvents,self.eventSearch.searchBar.text,(NMEventFilterLevel)self.levelFilter.selectedSegmentIndex);
    NSUInteger warnings=0, errors=0;
    for (NMEvent *event in self.allEvents) {
        if (event.level==NMEventLevelWarning) warnings++;
        if (event.level==NMEventLevelError) errors++;
    }
    self.events=matches;
    self.statisticsTitle=[NSString stringWithFormat:@"显示 %lu / %lu 条 · 警告 %lu · 错误 %lu",
                          (unsigned long)matches.count,(unsigned long)self.allEvents.count,
                          (unsigned long)warnings,(unsigned long)errors];
    self.exportButton.enabled=matches.count>0;
    self.emptyStateLabel.text=self.allEvents.count ? @"没有符合当前筛选的事件\n试试其他关键词或级别" : @"本次运行暂无事件记录";
    self.tableView.backgroundView=matches.count ? nil : self.emptyStateLabel;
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
    NSError *error=nil;
    NSData *data=NMExportEvents(self.events,&error);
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
    cell.textLabel.numberOfLines = 0;
    cell.textLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
    NSString *level = @"INFO";
    if (event.level == NMEventLevelDebug) level = @"DEBUG";
    else if (event.level == NMEventLevelWarning) level = @"WARN";
    else if (event.level == NMEventLevelError) level = @"ERROR";
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", [self.timeFormatter stringFromDate:event.date], level];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row<0 || (NSUInteger)indexPath.row>=self.events.count ||
        self.presentedViewController || self.navigationController.transitionCoordinator) return;
    NMEvent *event=self.events[(NSUInteger)indexPath.row];
    NSString *level=@"INFO";
    if (event.level==NMEventLevelDebug) level=@"DEBUG";
    else if (event.level==NMEventLevelWarning) level=@"WARN";
    else if (event.level==NMEventLevelError) level=@"ERROR";
    NSString *time=[NSDateFormatter localizedStringFromDate:event.date
        dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterMediumStyle];
    NSMutableString *details=[NSMutableString stringWithFormat:@"%@ · %@\n[%@] %@",
                              time,level,event.category,event.message];
    if (event.metadata.count) {
        NSData *data=nil;
        if ([NSJSONSerialization isValidJSONObject:event.metadata]) {
            data=[NSJSONSerialization dataWithJSONObject:event.metadata options:NSJSONWritingPrettyPrinted error:nil];
        }
        NSString *metadata=data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : event.metadata.description;
        [details appendFormat:@"\n\n%@",metadata ?: @""];
    }
    NSString *copyText=[details copy];
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"事件详情"
        message:copyText preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"复制" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIPasteboard.generalPasteboard.string=copyText;
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
