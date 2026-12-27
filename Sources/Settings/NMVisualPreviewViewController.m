#import "NMVisualPreviewViewController.h"
#import "NMVisualReviewViewController.h"
#import "NMVisualTargetViewController.h"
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
        if (([feature.identifier isEqual:NMTabGlassID] || [feature.identifier isEqual:NMTabShadowID]) &&
            NMVisualFeatureBits()[feature.identifier]) [effects addObject:feature];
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
        ![live[@"mountedCount"] isEqual:self.preview[@"mountedCount"]] ||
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
        : @"轻点查看验收记录。每类组件和整组的结果分开保留，退出进程后清空。";
    return @"预览不修改开关或测试备份。到时、进入后台、修改视觉开关或组件确认时结束，恢复按已保存的设置显示。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    NSString *reuse=[self isResultSection:path.section] ? @"NMPreviewResult" : @"NMPreviewChoice";
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    cell.textLabel.numberOfLines=0;
    cell.detailTextLabel.numberOfLines=0;
    cell.detailTextLabel.lineBreakMode=NSLineBreakByCharWrapping;
    cell.textLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
    if ([self isResultSection:path.section]) {
        NMFeatureDescriptor *target=NMFeatureWithIdentifier(self.preview[@"identifier"]);
        cell.textLabel.text=[NSString stringWithFormat:@"%@ · %@",target.title ?: @"视觉效果",
                             NMVisualPreviewEndText(self.preview)];
        NSString *evidence=NMVisualPreviewResultText(self.preview);
        // A sibling can still have a completed result while this trial is
        // active. Never borrow its finding, label or evidence.
        NSDictionary *record=self.running ? nil : self.review[@"records"][self.preview[@"identifier"]];
        if (![record[@"generation"] isEqual:self.preview[@"generation"]]) record=nil;
        cell.detailTextLabel.text=record
            ? [NSString stringWithFormat:@"%@ · %@\n%@",NMVisualReviewScopeText(record),
               NMVisualFindingTitle(record[@"finding"]),evidence] : evidence;
        NSString *name=self.running ? self.review[@"targetClass"] : record[@"targetClass"];
        if (name.length) cell.detailTextLabel.text=[NSString stringWithFormat:@"%@\n%@",name,cell.detailTextLabel.text];
        cell.selectionStyle=self.running ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleDefault;
        cell.accessoryType=self.running ? UITableViewCellAccessoryNone : UITableViewCellAccessoryDisclosureIndicator;
        cell.accessibilityTraits=self.running ? UIAccessibilityTraitStaticText : UIAccessibilityTraitButton;
        cell.accessibilityHint=self.running ? nil : @"查看全部预览并记录实际效果";
        return cell;
    }
    NMFeatureDescriptor *feature=self.features[path.row];
    NSDictionary *metrics=self.metrics[feature.identifier];
    BOOL ready=feature.availability==NMFeatureAvailabilityReady;
    NSUInteger count=[metrics[@"approvedClasses"] unsignedIntegerValue];
    BOOL approved=count>0;
    BOOL selected=self.running && [feature.identifier isEqual:self.preview[@"identifier"]];
    cell.textLabel.text=feature.title;
    cell.textLabel.textColor=(!self.running || selected) && ready ? UIColor.labelColor : UIColor.secondaryLabelColor;
    if (!ready) cell.detailTextLabel.text=@"当前版本不可预览";
    else if (!approved) cell.detailTextLabel.text=@"需先确认组件";
    else if (selected) cell.detailTextLabel.text=self.review[@"targetClass"] ? @"正在单类预览" : @"正在整组预览";
    else {
        NSString *saved=NMFeatureIsEnabled(feature) ? @"已保存：开启" : @"已保存：关闭";
        cell.detailTextLabel.text=count>1 && !self.running
            ? [NSString stringWithFormat:@"%@ · 可选 %lu 类组件",saved,(unsigned long)count] : saved;
    }
    BOOL selectable=ready && !self.running;
    cell.selectionStyle=selectable ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    cell.accessoryType=selected ? UITableViewCellAccessoryCheckmark :
        (selectable ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone);
    cell.accessibilityTraits=selectable ? UIAccessibilityTraitButton :
        (selected ? UIAccessibilityTraitSelected : UIAccessibilityTraitNotEnabled);
    cell.accessibilityHint=selectable ? (!approved ? @"查看此效果的适用组件" :
        (count>1 ? @"选择一类组件或整组预览" : @"确认后开始预览")) : nil;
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

- (void)showVerificationForEffect:(NSString *)identifier {
    UINavigationController *nav=self.navigationController;
    if (!nav || nav.topViewController!=self || nav.transitionCoordinator || self.presentedViewController) return;
    NMInterfaceVerificationViewController *controller=[[NMInterfaceVerificationViewController alloc]
        initForEffectIdentifier:identifier];
    [nav pushViewController:controller animated:YES];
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
    NMVisualPreviewSelection *selection=NMInterfaceVisualPreviewChoices(feature.identifier);
    if (!selection) {
        [self showVerificationForEffect:feature.identifier];
        return;
    }
    if (selection.targets.count>1) {
        NMVisualTargetViewController *picker=[[NMVisualTargetViewController alloc] initWithSelection:selection];
        [self.navigationController pushViewController:picker animated:YES];
        return;
    }
    __weak typeof(self) weakSelf=self;
    [NMVisualTargetViewController confirmOnPage:self selection:selection
        targetClass:selection.targets.firstObject[@"class"] completion:^(BOOL started) {
            typeof(self) page=weakSelf;
            if (!started) {
                [page readState];
                page.navigationItem.prompt=@"组件或记录已变化，请重新选择";
            }
        }];
}
@end
