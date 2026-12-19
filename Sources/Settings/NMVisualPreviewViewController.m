#import "NMVisualPreviewViewController.h"
#import "NMVisualReviewViewController.h"
#import "../Core/NMVisualReview.h"
#import "NMInterfaceVerificationViewController.h"
#import "../Core/NMFeatureRegistry.h"
#import "../Core/NMFeatureStatus.h"
#import "../Core/NMVisualPreview.h"
#import "../Features/NMInterfaceVisualAdapter.h"

@interface NMVisualPreviewViewController ()
@property(nonatomic,copy) NSArray<NMFeatureDescriptor *> *features;
@property(nonatomic,copy) NSDictionary *metrics;
@property(nonatomic,copy) NSDictionary *preview;
@property(nonatomic,copy) NSDictionary *review;
@property(nonatomic,strong) NSTimer *countdown;
@property(nonatomic,assign) BOOL visible;
@end

@implementation NMVisualPreviewViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.largeTitleDisplayMode=UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=68;
    NSMutableArray *effects=[NSMutableArray array];
    for (NMFeatureDescriptor *feature in NMFeaturesInCategory(NMFeatureCategoryInterface)) {
        if (NMVisualFeatureBits()[feature.identifier]) [effects addObject:feature];
    }
    self.features=effects;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(previewChanged:)
        name:NMVisualPreviewDidChangeNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self readState];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    self.visible=YES;
    [self updateCountdown];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    self.visible=NO;
    [self.countdown invalidate];
    self.countdown=nil;
}

- (void)dealloc {
    [self.countdown invalidate];
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)previewChanged:(NSNotification *)note {
    if (self.viewIfLoaded.window) [self readState];
}

- (BOOL)running {
    return [self.preview[@"active"] boolValue];
}

- (void)readState {
    NSDictionary *snapshot=NMInterfaceVisualAdapterSnapshot();
    self.review=NMInterfaceVisualReviewSnapshot();
    self.preview=snapshot[@"preview"] ?: @{};
    self.metrics=snapshot[@"liveByFeature"] ?: @{};
    self.navigationItem.rightBarButtonItem=self.running
        ? [[UIBarButtonItem alloc] initWithTitle:@"结束" style:UIBarButtonItemStyleDone
                                          target:self action:@selector(stopPreview)]
        : [[UIBarButtonItem alloc] initWithTitle:@"验收记录" style:UIBarButtonItemStylePlain
                                          target:self action:@selector(showReview)];
    [self.tableView reloadData];
    [self updateCountdown];
}

// This timer only paints the title while the list is on screen. The adapter
// owns the independent deadline and keeps it after this controller is popped.
- (void)updateCountdown {
    if (!self.running) {
        self.title=@"视觉预览";
        [self.countdown invalidate];
        self.countdown=nil;
        return;
    }
    self.title=[NSString stringWithFormat:@"预览 · %@ 秒",self.preview[@"remainingSeconds"]];
    if (self.countdown || !self.visible) return;
    __weak typeof(self) weakSelf=self;
    self.countdown=[NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
        typeof(self) strongSelf=weakSelf;
        if (!strongSelf || !strongSelf.visible) { [timer invalidate]; return; }
        [strongSelf tick];
    }];
    [NSRunLoop.mainRunLoop addTimer:self.countdown forMode:NSRunLoopCommonModes];
}

- (void)tick {
    NSDictionary *live=NMInterfaceVisualPreviewSnapshot();
    if (![live[@"active"] boolValue] || ![live[@"generation"] isEqual:self.preview[@"generation"]]) {
        [self readState];
        return;
    }
    BOOL evidenceChanged=![live[@"evidence"] isEqual:self.preview[@"evidence"]] ||
        ![live[@"interrupted"] isEqual:self.preview[@"interrupted"]];
    self.preview=live;
    [self updateCountdown];
    if (evidenceChanged) {
        NSIndexPath *path=[NSIndexPath indexPathForRow:0 inSection:0];
        [self.tableView reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.preview.count ? 2 : 1;
}

- (BOOL)isResultSection:(NSInteger)section {
    return self.preview.count && section==0;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self isResultSection:section] ? 1 : self.features.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if ([self isResultSection:section]) return self.running ? @"正在预览" : @"上次预览";
    return self.running ? @"结束后可换另一项" : @"选择一项预览 60 秒";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if ([self isResultSection:section]) return self.running
        ? @"返回原页面查看效果，离开插件设置不会停止预览。"
        : @"轻点查看验收记录。每项只保留本次运行的最近一次结果。";
    return @"预览不修改开关或测试备份。到时、进入后台、修改视觉开关或组件确认时结束，恢复按已保存的设置显示。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    NSString *reuse=[self isResultSection:path.section] ? @"NMPreviewResult" : @"NMPreviewChoice";
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    cell.textLabel.numberOfLines=0;
    cell.detailTextLabel.numberOfLines=0;
    cell.textLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
    if ([self isResultSection:path.section]) {
        NMFeatureDescriptor *target=NMFeatureWithIdentifier(self.preview[@"identifier"]);
        cell.textLabel.text=[NSString stringWithFormat:@"%@ · %@",target.title ?: @"视觉效果",
                             NMVisualPreviewEndText(self.preview)];
        NSString *evidence=NMVisualPreviewResultText(self.preview);
        NSDictionary *record=self.review[@"records"][self.preview[@"identifier"]];
        cell.detailTextLabel.text=record
            ? [NSString stringWithFormat:@"%@\n%@",NMVisualFindingTitle(record[@"finding"]),evidence] : evidence;
        cell.selectionStyle=self.running ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleDefault;
        cell.accessoryType=self.running ? UITableViewCellAccessoryNone : UITableViewCellAccessoryDisclosureIndicator;
        cell.accessibilityTraits=self.running ? UIAccessibilityTraitStaticText : UIAccessibilityTraitButton;
        cell.accessibilityHint=self.running ? nil : @"查看全部预览并记录实际效果";
        return cell;
    }
    NMFeatureDescriptor *feature=self.features[path.row];
    NSDictionary *metrics=self.metrics[feature.identifier];
    BOOL ready=feature.availability==NMFeatureAvailabilityReady;
    BOOL approved=[metrics[@"approvedClasses"] unsignedIntegerValue]>0;
    BOOL selected=self.running && [feature.identifier isEqual:self.preview[@"identifier"]];
    cell.textLabel.text=feature.title;
    cell.textLabel.textColor=(!self.running || selected) && ready ? UIColor.labelColor : UIColor.secondaryLabelColor;
    if (!ready) cell.detailTextLabel.text=@"当前版本不可预览";
    else if (!approved) cell.detailTextLabel.text=@"需先确认组件";
    else if (selected) cell.detailTextLabel.text=@"正在单独预览";
    else cell.detailTextLabel.text=NMFeatureIsEnabled(feature) ? @"已保存：开启" : @"已保存：关闭";
    BOOL selectable=ready && !self.running;
    cell.selectionStyle=selectable ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    cell.accessoryType=selected ? UITableViewCellAccessoryCheckmark :
        (selectable ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone);
    cell.accessibilityTraits=selectable ? UIAccessibilityTraitButton :
        (selected ? UIAccessibilityTraitSelected : UIAccessibilityTraitNotEnabled);
    cell.accessibilityHint=selectable ? (approved ? @"确认后开始预览" : @"查看组件验证步骤") : nil;
    return cell;
}

- (void)showReview {
    UINavigationController *nav=self.navigationController;
    if (!nav || nav.topViewController!=self || nav.transitionCoordinator || self.presentedViewController) return;
    if ([NMInterfaceVisualReviewSnapshot()[@"running"] boolValue]) {
        [self readState];
        return;
    }
    NMVisualReviewViewController *controller=[[NMVisualReviewViewController alloc]
        initWithStyle:UITableViewStyleInsetGrouped];
    [nav pushViewController:controller animated:YES];
}

- (void)stopPreview {
    self.navigationItem.prompt=nil;
    if (!NMInterfaceVisualPreviewStop([self.preview[@"generation"] unsignedIntegerValue])) [self readState];
}

- (void)showVerificationInstructions {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"需先确认组件"
        message:@"在「界面功能」开启「主界面组件观察」，访问目标页面，再到「主界面组件验证」核对稳定候选。预览不会替你确认。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf=self;
    [alert addAction:[UIAlertAction actionWithTitle:@"查看组件验证" style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *action) {
            typeof(self) strongSelf=weakSelf;
            UINavigationController *nav=strongSelf.navigationController;
            if (!nav || nav.topViewController!=strongSelf || nav.transitionCoordinator) return;
            NMInterfaceVerificationViewController *controller=[[NMInterfaceVerificationViewController alloc]
                initWithStyle:UITableViewStyleInsetGrouped];
            [nav pushViewController:controller animated:YES];
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (self.running || self.presentedViewController || self.navigationController.transitionCoordinator) return;
    self.navigationItem.prompt=nil;
    if (![self.review[@"revision"] isEqual:NMInterfaceVisualReviewSnapshot()[@"revision"]]) {
        [self readState];
        return;
    }
    if ([self isResultSection:path.section]) { [self showReview]; return; }
    if (path.section!=(self.preview.count ? 1 : 0) || (NSUInteger)path.row>=self.features.count) return;
    NMFeatureDescriptor *feature=self.features[path.row];
    if (feature.availability!=NMFeatureAvailabilityReady) return;
    if (![self.metrics[feature.identifier][@"approvedClasses"] unsignedIntegerValue]) {
        [self showVerificationInstructions];
        return;
    }
    NSUInteger generation=[self.review[@"generation"] unsignedIntegerValue];
    NSUInteger revision=[self.review[@"revision"] unsignedIntegerValue];
    BOOL retest=self.review[@"records"][feature.identifier]!=nil;
    NSString *title=[NSString stringWithFormat:@"预览「%@」60 秒？",feature.title];
    NSString *message=@"只显示这一项视觉效果，不改动开关。请返回原页面查看效果并测试原有按钮。到时或进入后台后恢复原设置。";
    if (retest) message=[message stringByAppendingString:@"\n\n重新预览将替换此项上次的验收记录。"];
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:title
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf=self;
    [alert addAction:[UIAlertAction actionWithTitle:@"开始预览" style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *action) {
            typeof(self) strongSelf=weakSelf;
            if (!strongSelf.viewIfLoaded.window || strongSelf.navigationController.topViewController!=strongSelf) return;
            if ([NMInterfaceVisualReviewSnapshot()[@"revision"] unsignedIntegerValue]!=revision ||
                !NMInterfaceVisualPreviewStart(feature.identifier,generation)) {
                [strongSelf readState];
                strongSelf.navigationItem.prompt=@"状态已变化，请重新选择";
            }
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
