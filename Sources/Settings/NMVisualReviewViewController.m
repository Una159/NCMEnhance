#import "NMVisualReviewViewController.h"
#import "../Core/NMBuildIdentity.h"
#import "../Core/NMFeatureRegistry.h"
#import "../Core/NMVisualPreview.h"
#import "../Core/NMVisualReview.h"
#import "../Features/NMInterfaceVisualAdapter.h"
#import <TargetConditionals.h>

@interface NMVisualReviewViewController ()
@property(nonatomic,copy) NSDictionary *review;
@property(nonatomic,copy) NSDictionary<NSString *,NSString *> *titles;
@property(nonatomic,strong) UIBarButtonItem *shareButton;
@property(nonatomic,strong) UIBarButtonItem *clearButton;
@end

@implementation NMVisualReviewViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"验收记录";
    self.navigationItem.largeTitleDisplayMode=UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=78;
    NSMutableDictionary *titles=[NSMutableDictionary dictionary];
    for (NSString *identifier in NMVisualReviewIdentifiers())
        titles[identifier]=NMFeatureWithIdentifier(identifier).title ?: identifier;
    self.titles=titles;
    self.shareButton=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction
        target:self action:@selector(shareResults)];
    self.shareButton.accessibilityLabel=@"分享验收摘要";
    self.clearButton=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemTrash
        target:self action:@selector(confirmClear)];
    self.clearButton.accessibilityLabel=@"清空本次验收记录";
    self.navigationItem.rightBarButtonItems=@[self.shareButton,self.clearButton];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(previewChanged:)
        name:NMVisualPreviewDidChangeNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshReview];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)previewChanged:(NSNotification *)note {
    if (self.viewIfLoaded.window) [self refreshReview];
}

- (void)refreshReview {
    NSDictionary *latest=NMInterfaceVisualReviewSnapshot();
    if ([self.review[@"revision"] isEqual:latest[@"revision"]]) return;
    self.review=latest;
    BOOL available=![latest[@"running"] boolValue] && [latest[@"records"] count]>0;
    self.shareButton.enabled=available;
    self.clearButton.enabled=available;
    self.navigationItem.prompt=nil;
    [self.tableView reloadData];
}

- (void)stateChanged {
    [self refreshReview];
    NSString *message=@"记录有变，请重新选择";
    self.navigationItem.prompt=message;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,message);
}

- (BOOL)canPresent {
    if (!self.viewIfLoaded.window || self.presentedViewController ||
        self.navigationController.topViewController!=self || self.navigationController.transitionCoordinator)
        return NO;
    if (![self.review[@"revision"] isEqual:NMInterfaceVisualReviewSnapshot()[@"revision"]]) {
        [self stateChanged];
        return NO;
    }
    self.navigationItem.prompt=nil;
    return ![self.review[@"running"] boolValue];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return NMVisualReviewIdentifiers().count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return NMVisualReviewSummary(self.review);
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if ([self.review[@"running"] boolValue]) return @"另一个页面正在预览。结束后可以核对和分享。";
    if (![self.review[@"records"] count]) return @"返回「视觉预览」选择一项效果。预览结束后，在这里记录实际看到的效果和操作情况。";
    return @"轻点已预览的项目核对结果。重测只替换对应项目，退出应用进程后清空。分享仅含版本、预览摘要和手动标记。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    static NSString *reuse=@"NMVisualReviewRow";
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    NSString *identifier=NMVisualReviewIdentifiers()[path.row];
    NSDictionary *record=self.review[@"records"][identifier];
    BOOL actionable=record && ![self.review[@"running"] boolValue];
    cell.textLabel.numberOfLines=0;
    cell.detailTextLabel.numberOfLines=0;
    cell.detailTextLabel.lineBreakMode=NSLineBreakByCharWrapping;
    cell.textLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
    cell.textLabel.textColor=record ? UIColor.labelColor : UIColor.secondaryLabelColor;
    cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
    cell.textLabel.text=self.titles[identifier];
    cell.detailTextLabel.text=@"尚未预览";
    if (record) {
        NSString *finding=record[@"finding"];
        cell.textLabel.text=[NSString stringWithFormat:@"%@ · %@",self.titles[identifier],NMVisualFindingTitle(finding)];
        cell.detailTextLabel.text=[NSString stringWithFormat:@"%@ · %@ · %@",
            NMVisualElapsedText(record),NMVisualPreviewEndText(record),NMVisualEvidenceSummary(record)];
        NSString *scope=record[@"targetClass"] ?: @"整组预览";
        cell.detailTextLabel.text=[NSString stringWithFormat:@"%@\n%@",scope,cell.detailTextLabel.text];
        if (![finding isEqual:NMVisualFindingPending] && ![finding isEqual:NMVisualFindingNormal])
            cell.textLabel.textColor=UIColor.systemRedColor;
    }
    cell.accessibilityIdentifier=[@"review." stringByAppendingString:identifier];
    cell.accessibilityHint=actionable ? @"核对或修改此项结果" : nil;
    cell.accessibilityTraits=actionable ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText;
    cell.accessoryType=actionable ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    cell.selectionStyle=actionable ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    return cell;
}

- (void)applyFinding:(NSString *)finding record:(NSDictionary *)record revision:(NSUInteger)revision {
    if (!self.viewIfLoaded.window || self.navigationController.topViewController!=self) return;
    if (!NMInterfaceVisualRecordFinding(finding,record[@"identifier"],
                                       [record[@"generation"] unsignedIntegerValue],revision)) {
        [self stateChanged];
        return;
    }
    [self refreshReview];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,NMVisualFindingTitle(finding));
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (path.section!=0 || (NSUInteger)path.row>=NMVisualReviewIdentifiers().count || ![self canPresent]) return;
    NSString *identifier=NMVisualReviewIdentifiers()[path.row];
    NSDictionary *record=self.review[@"records"][identifier];
    NSArray *choices=NMVisualFindingChoices(record);
    if (!choices.count) return;
    NSUInteger revision=[self.review[@"revision"] unsignedIntegerValue];
    NSString *guidance=[choices containsObject:NMVisualFindingNormal]
        ? @"请核对效果是否可见、原有按钮是否正常。只记录现象，不更改开关。"
        : @"本次未挂载、遇到冲突或被中断。可以记录异常；请重新预览后再确认正常。";
    NSString *message=[NSString stringWithFormat:@"%@\n%@ · %@\n%@",record[@"targetClass"] ?: @"整组预览",
        NMVisualPreviewEndText(record),NMVisualEvidenceSummary(record),guidance];
    UIAlertController *sheet=[UIAlertController alertControllerWithTitle:self.titles[identifier]
        message:message preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf=self;
    for (NSString *finding in choices) {
        if ([finding isEqual:record[@"finding"]]) continue;
        NSString *title=[finding isEqual:NMVisualFindingPending] ? @"撤销手动标记" : NMVisualFindingTitle(finding);
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault
            handler:^(__unused UIAlertAction *action) {
                [weakSelf applyFinding:finding record:record revision:revision];
            }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *popover=sheet.popoverPresentationController;
    if (popover) {
        UIView *anchor=[tableView cellForRowAtIndexPath:path] ?: self.view;
        popover.sourceView=anchor;
        popover.sourceRect=anchor.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)confirmClear {
    if (![self canPresent] || !self.clearButton.enabled) return;
    NSUInteger revision=[self.review[@"revision"] unsignedIntegerValue];
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"清空验收记录？"
        message:@"删除本次运行的预览结果和手动标记。不改变开关、组件确认或测试备份。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf=self;
    [alert addAction:[UIAlertAction actionWithTitle:@"清空" style:UIAlertActionStyleDestructive
        handler:^(__unused UIAlertAction *action) {
            typeof(self) strongSelf=weakSelf;
            if (!strongSelf.viewIfLoaded.window || strongSelf.navigationController.topViewController!=strongSelf) return;
            if (NMInterfaceVisualClearReviews(revision)) [strongSelf refreshReview];
            else [strongSelf stateChanged];
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)shareResults {
    if (![self canPresent] || !self.shareButton.enabled) return;
    NSDictionary *info=NSBundle.mainBundle.infoDictionary;
    NSDictionary *environment=@{@"pluginBuild":NM_BUILD_NUMBER,@"commit":NM_BUILD_COMMIT,
        @"appVersion":info[@"CFBundleShortVersionString"] ?: @"",
        @"appBuild":info[@"CFBundleVersion"] ?: @"",
        @"systemVersion":UIDevice.currentDevice.systemVersion ?: @"",
        @"simulator":@(TARGET_OS_SIMULATOR)};
    NSString *report=NMVisualReviewReport(self.review,self.titles,environment);
    if (!report.length) { [self stateChanged]; return; }
    UIActivityViewController *share=[[UIActivityViewController alloc] initWithActivityItems:@[report]
                                                                    applicationActivities:nil];
    share.popoverPresentationController.barButtonItem=self.shareButton;
    [self presentViewController:share animated:YES completion:nil];
}
@end
