#import "NMSelfCheckViewController.h"
#import "../Core/NMSelfCheck.h"
#import "../Core/NMEventStore.h"

@interface NMSelfCheckViewController ()
@property(nonatomic,copy) NSArray<NMSelfCheckResult *> *results;
@property(nonatomic,copy) NSArray<NMSelfCheckResult *> *visibleResults;
@property(nonatomic,copy) NSDictionary *summary;
@property(nonatomic,strong) UISegmentedControl *resultFilter;
@property(nonatomic,strong) UILabel *emptyState;
@property(nonatomic,strong) UIBarButtonItem *reportCopyButton;
@property(nonatomic,strong) NSDate *checkedAt;
@end

@implementation NMSelfCheckViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"工程自检";
    self.results=@[];
    self.visibleResults=@[];
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=70;
    UIBarButtonItem *refresh=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
        target:self action:@selector(runChecks)];
    refresh.accessibilityLabel=@"执行工程自检";
    self.reportCopyButton=[[UIBarButtonItem alloc] initWithTitle:@"复制结果" style:UIBarButtonItemStylePlain
        target:self action:@selector(copyResults)];
    self.reportCopyButton.enabled=NO;
    self.navigationItem.rightBarButtonItems=@[refresh,self.reportCopyButton];

    UISegmentedControl *filter=[[UISegmentedControl alloc] initWithItems:@[@"全部",@"未通过",@"严重问题"]];
    filter.selectedSegmentIndex=0;
    filter.accessibilityLabel=@"自检结果筛选";
    [filter addTarget:self action:@selector(applyFilter) forControlEvents:UIControlEventValueChanged];
    UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,self.tableView.bounds.size.width,52)];
    filter.translatesAutoresizingMaskIntoConstraints=NO;
    [header addSubview:filter];
    [NSLayoutConstraint activateConstraints:@[
        [filter.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20],
        [filter.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-20],
        [filter.centerYAnchor constraintEqualToAnchor:header.centerYAnchor]
    ]];
    self.resultFilter=filter;
    self.tableView.tableHeaderView=header;

    UILabel *empty=[UILabel new];
    empty.numberOfLines=0;
    empty.textAlignment=NSTextAlignmentCenter;
    empty.textColor=UIColor.secondaryLabelColor;
    empty.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    empty.adjustsFontForContentSizeCategory=YES;
    self.emptyState=empty;
    [self applyFilter];
}

- (void)runChecks {
    self.results=NMRunSelfChecks() ?: @[];
    self.checkedAt=[NSDate date];
    self.summary=NMSelfCheckSummary(self.results);
    NMEventRecord(NMEventLevelInfo,@"selfcheck",@"self check completed",self.summary);
    [self applyFilter];
}

- (void)applyFilter {
    NSMutableArray *matches=[NSMutableArray array];
    NSInteger filter=self.resultFilter.selectedSegmentIndex;
    for (NMSelfCheckResult *result in self.results) {
        if (filter==1 && result.passed) continue;
        if (filter==2 && (result.passed || result.severity!=NMSelfCheckSeverityFailure)) continue;
        [matches addObject:result];
    }
    self.visibleResults=matches;
    self.reportCopyButton.enabled=matches.count>0;
    self.emptyState.text=!self.checkedAt ? @"点击右上角刷新\n手动执行工程自检" :
        (self.results.count ? @"没有符合当前筛选的自检结果" : @"本次自检未返回结果");
    self.tableView.backgroundView=matches.count ? nil : self.emptyState;
    [self.tableView reloadData];
}

- (NSString *)statusForResult:(NMSelfCheckResult *)result {
    if (result.passed) return @"通过";
    if (result.severity==NMSelfCheckSeverityFailure) return @"失败";
    if (result.severity==NMSelfCheckSeverityWarning) return @"警告";
    return @"未通过";
}

- (NSString *)textForResult:(NMSelfCheckResult *)result {
    return [NSString stringWithFormat:@"[%@] %@\n%@",
        [self statusForResult:result],result.title ?: @"",result.detail ?: @""];
}

- (void)copyResults {
    if (!self.visibleResults.count) return;
    NSString *timestamp=self.checkedAt ? [NSDateFormatter localizedStringFromDate:self.checkedAt
        dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterMediumStyle] : @"未知";
    NSMutableArray *items=[NSMutableArray arrayWithObject:
        [NSString stringWithFormat:@"NCMEnhance 工程自检 · %@\n显示 %lu / %lu 项",
            timestamp,(unsigned long)self.visibleResults.count,(unsigned long)self.results.count]];
    for (NMSelfCheckResult *result in self.visibleResults) [items addObject:[self textForResult:result]];
    UIPasteboard.generalPasteboard.string=[items componentsJoinedByString:@"\n\n"];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,@"已复制当前自检结果");
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.visibleResults.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (!self.checkedAt) return @"尚未自检";
    return [NSString stringWithFormat:@"显示 %lu / %lu · 通过 %@ · 未通过 %@ · 警告 %@",
        (unsigned long)self.visibleResults.count,(unsigned long)self.results.count,
        self.summary[@"passed"] ?: @0,self.summary[@"failed"] ?: @0,self.summary[@"warnings"] ?: @0];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier=@"NMSelfCheckCell";
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
    NMSelfCheckResult *result=self.visibleResults[indexPath.row];
    cell.textLabel.text=result.title;
    cell.textLabel.numberOfLines=0;
    cell.textLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.text=[NSString stringWithFormat:@"%@ · %@",[self statusForResult:result],result.detail ?: @""];
    cell.detailTextLabel.numberOfLines=0;
    cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
    cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    NSString *symbol=result.passed ? @"checkmark.circle" :
        (result.severity==NMSelfCheckSeverityFailure ? @"xmark.circle" : @"exclamationmark.triangle");
    cell.imageView.image=[UIImage systemImageNamed:symbol];
    cell.imageView.tintColor=result.passed ? UIColor.systemGreenColor :
        (result.severity==NMSelfCheckSeverityFailure ? UIColor.systemRedColor : UIColor.systemOrangeColor);
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row<0 || (NSUInteger)indexPath.row>=self.visibleResults.count ||
        self.presentedViewController || self.navigationController.transitionCoordinator) return;
    NMSelfCheckResult *result=self.visibleResults[(NSUInteger)indexPath.row];
    NSMutableString *detail=[[self textForResult:result] mutableCopy];
    if (result.metadata.count) {
        NSData *data=nil;
        if ([NSJSONSerialization isValidJSONObject:result.metadata])
            data=[NSJSONSerialization dataWithJSONObject:result.metadata options:NSJSONWritingPrettyPrinted error:nil];
        NSString *metadata=data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : result.metadata.description;
        [detail appendFormat:@"\n\n%@",metadata ?: @""];
    }
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"自检详情" message:detail preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
