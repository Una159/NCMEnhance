#import "NMInterfaceVerificationViewController.h"
#import "../Core/NMFeatureRegistry.h"
#import "../Core/NMFeatureStatus.h"
#import "../Core/NMInterfaceComponentContract.h"
#import "../Core/NMVisualSession.h"
#import "../Features/NMInterfaceHierarchyObserver.h"

static NSString *const NMObservationID=@"interface.runtime_observer";

@interface NMInterfaceVerificationViewController ()
@property(nonatomic,copy) NSString *effectIdentifier;
@property(nonatomic,copy) NSDictionary *review;
@property(nonatomic,copy) NSArray<NSString *> *sections;
@property(nonatomic,assign) BOOL observerEnabled;
@property(nonatomic,strong) UIBarButtonItem *clearButton;
@end

@implementation NMInterfaceVerificationViewController

- (instancetype)initForEffectIdentifier:(NSString *)identifier {
    self=[super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) _effectIdentifier=[identifier copy] ?: @"";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=self.effectIdentifier ? @"组件验证" : @"主界面组件验证";
    self.navigationItem.largeTitleDisplayMode=UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=76;
    UIBarButtonItem *refresh=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
        target:self action:@selector(refreshComponents)];
    refresh.accessibilityLabel=@"刷新组件";
    if (self.effectIdentifier) {
        // There is no such thing as a per-effect reset of shared evidence.
        self.navigationItem.rightBarButtonItem=refresh;
    } else {
        self.clearButton=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemTrash
            target:self action:@selector(confirmClear)];
        self.clearButton.accessibilityLabel=@"清空本次观察";
        self.navigationItem.rightBarButtonItems=@[refresh,self.clearButton];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshComponents];
}

- (void)refreshComponents {
    self.navigationItem.prompt=nil;
    self.observerEnabled=NMFeatureIsEnabled(NMFeatureWithIdentifier(NMObservationID));
    self.review=NMInterfaceComponentReviewSnapshot(self.effectIdentifier);
    self.clearButton.enabled=[self.review[@"count"] unsignedIntegerValue]>0;
    NSMutableArray *sections=[NSMutableArray arrayWithObject:@"observer"];
    for (NSString *key in @[@"rejected",@"approved",@"pending",@"collecting"]) {
        if ([self.review[@"groups"][key] count]) [sections addObject:key];
    }
    self.sections=sections;
    [self.tableView reloadData];
}

- (void)observerChanged:(UISwitch *)sender {
    NMFeatureDescriptor *feature=NMFeatureWithIdentifier(NMObservationID);
    if (self.viewIfLoaded.window && self.navigationController.topViewController==self &&
        self.observerEnabled==NMFeatureIsEnabled(feature)) {
        NMSetFeatureEnabled(feature,sender.isOn);
    }
    [self refreshComponents];
}

- (void)confirmClear {
    if (self.effectIdentifier || !self.clearButton.enabled || self.presentedViewController) return;
    NSUInteger revision=[self.review[@"revision"] unsignedIntegerValue];
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"清空本次观察？"
        message:@"只清除本次收集的组件和实例计数，保留已确认或拒绝的记录、功能开关和验收结果。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf=self;
    [alert addAction:[UIAlertAction actionWithTitle:@"清空观察" style:UIAlertActionStyleDestructive
        handler:^(__unused UIAlertAction *action) {
            typeof(self) page=weakSelf;
            if (!page.viewIfLoaded.window || page.navigationController.topViewController!=page) return;
            BOOL cleared=NMInterfaceHierarchyClearObservations(revision);
            [page refreshComponents];
            if (!cleared) page.navigationItem.prompt=@"观察已更新，请核对后再清空";
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSString *)keyForSection:(NSInteger)section {
    return (NSUInteger)section<self.sections.count ? self.sections[section] : nil;
}

- (NSDictionary *)rowAtPath:(NSIndexPath *)path {
    if (!path) return nil;
    NSString *key=[self keyForSection:path.section];
    NSArray *rows=key ? self.review[@"groups"][key] : nil;
    return (NSUInteger)path.row<rows.count ? rows[path.row] : nil;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSString *key=[self keyForSection:section];
    if (!key) return 0;
    return section==0 ? 1 : [self.review[@"groups"][key] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    NSString *key=[self keyForSection:section];
    if (!key) return nil;
    if (section==0) return self.effectIdentifier ? NMFeatureWithIdentifier(self.effectIdentifier).title : nil;
    return @{@"rejected":@"已拒绝",@"approved":@"已确认",@"pending":@"可核对",@"collecting":@"样本不足"}[key];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    NSString *key=[self keyForSection:section];
    if ([key isEqual:@"rejected"]) return @"误拒绝的组件可点按「恢复待核对」。恢复不启用样式；重新确认前仍保持阻止状态。";
    if ([key isEqual:@"approved"]) return @"点按可撤销确认并还原对应样式，观察关闭时也可撤销。";
    if ([key isEqual:@"pending"]) return [self.review[@"homeCandidate"] count]
        ? @"首页底栏可能只创建一次。请核对当前底栏后确认，其他组件仍需两个实例。"
        : @"仅确认已在真机核对过的组件。确认不会打开效果开关。";
    if ([key isEqual:@"collecting"]) return @"需要两个不同实例。反复显示同一个组件只计一次。";
    if (section!=0) return nil;

    NSMutableArray *lines=[NSMutableArray array];
    if (self.effectIdentifier) [lines addObject:@"只列出该效果适用的组件，观察开关对所有组件生效。"];
    if (self.sections.count==1) [lines addObject:@"暂未找到匹配的组件。"];
    if ([self.review[@"homeCandidate"] count]) {
        [lines addObject:@"下方可直接核对首页底栏，无需开启观察。"];
    } else if (self.sections.count==1 && [self.effectIdentifier isEqual:NMTabGlassID]) {
        [lines addObject:@"返回网易云首页观察底栏，再从设置页打开「简易云」，核对底栏玻璃状态。"];
    }
    [lines addObject:self.observerEnabled
        ? @"返回目标页面，待组件出现后回到这里刷新。"
        : @"开启后访问目标页面，即可收集新样本。"];
    if ([self.review[@"limitReached"] boolValue]) {
        NSString *action=self.effectIdentifier ? @"可到「主界面组件验证」清空观察。" : @"可清空后重新观察。";
        [lines addObject:[NSString stringWithFormat:@"已记录 %@ 个类，暂不收录新类。%@",
                          self.review[@"classLimit"],action]];
    }
    return [lines componentsJoinedByString:@"\n"];
}

- (UITableViewCell *)observerCell:(UITableView *)tableView {
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"NMComponentSwitch"];
    if (!cell) {
        cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"NMComponentSwitch"];
        cell.selectionStyle=UITableViewCellSelectionStyleNone;
        cell.textLabel.numberOfLines=0;
        cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        cell.textLabel.adjustsFontForContentSizeCategory=YES;
        UISwitch *toggle=[UISwitch new];
        toggle.accessibilityIdentifier=NMObservationID;
        [toggle addTarget:self action:@selector(observerChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=toggle;
    }
    NMFeatureDescriptor *feature=NMFeatureWithIdentifier(NMObservationID);
    cell.textLabel.text=feature.title;
    UISwitch *toggle=(UISwitch *)cell.accessoryView;
    toggle.accessibilityLabel=feature.title;
    toggle.on=self.observerEnabled;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section==0) return [self observerCell:tableView];
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"NMComponentRow"];
    if (!cell) {
        cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"NMComponentRow"];
        cell.textLabel.numberOfLines=0;
        cell.detailTextLabel.numberOfLines=0;
        cell.detailTextLabel.lineBreakMode=NSLineBreakByCharWrapping;
        cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        cell.detailTextLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        cell.textLabel.adjustsFontForContentSizeCategory=YES;
        cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
        cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
    }
    NSDictionary *row=[self rowAtPath:path];
    BOOL approved=[row[@"approved"] boolValue];
    BOOL collecting=[[self keyForSection:path.section] isEqual:@"collecting"];
    NSString *state=approved ? @"已确认" : ([row[@"rejected"] boolValue] ? @"已拒绝" :
        (collecting ? [NSString stringWithFormat:@"%@%@/2",[row[@"reviewPending"] boolValue] ? @"待核对 · " : @"",row[@"observations"] ?: @0] : @"待确认"));
    cell.textLabel.text=[NSString stringWithFormat:@"%@ · %@",NMVisualRoleTitle(row[@"role"]),state];
    NSNumber *count=row[@"observations"];
    NSString *observations=count.unsignedIntegerValue
        ? [NSString stringWithFormat:@"本次观察 %@ 个实例",count] : @"本次未观察到此组件";
    if (row[@"homeTicket"]) observations=@"首页底栏已连接，可直接确认";
    cell.detailTextLabel.text=collecting ? row[@"class"] :
        [NSString stringWithFormat:@"%@\n%@",row[@"class"],observations];
    cell.selectionStyle=collecting ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleDefault;
    cell.accessoryType=collecting ? UITableViewCellAccessoryNone :
        (approved ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryDisclosureIndicator);
    cell.accessibilityTraits=collecting ? UIAccessibilityTraitStaticText : UIAccessibilityTraitButton;
    cell.accessibilityHint=collecting ? @"仍需收集不同实例" : (approved ? @"轻点可撤销确认" :
        ([row[@"rejected"] boolValue] ? @"轻点可恢复待核对" : @"轻点核对组件"));
    return cell;
}

- (NSIndexPath *)tableView:(UITableView *)tableView willSelectRowAtIndexPath:(NSIndexPath *)path {
    NSString *key=[self keyForSection:path.section];
    if (![key isEqual:@"approved"] && ![key isEqual:@"pending"] && ![key isEqual:@"rejected"]) return nil;
    return [self rowAtPath:path] ? path : nil;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (![self tableView:tableView willSelectRowAtIndexPath:path] || self.presentedViewController ||
        self.navigationController.transitionCoordinator) return;
    NSDictionary *row=[self rowAtPath:path];
    BOOL approved=[row[@"approved"] boolValue];
    BOOL rejected=[row[@"rejected"] boolValue];
    NSString *message=rejected ? @"恢复后回到待核对状态，不会自动确认、开启开关或应用样式。"
        : (approved ? @"撤销后将还原这个组件的样式，不改变功能开关。"
        : @"仅在真机核对组件身份后确认。如果对应开关已开启，样式可能立即应用。");
    UIAlertController *sheet=[UIAlertController alertControllerWithTitle:row[@"class"]
        message:[NSString stringWithFormat:@"%@\n\n%@",NMVisualRoleTitle(row[@"role"]),message]
        preferredStyle:UIAlertControllerStyleActionSheet];
    NSDictionary *expected=self.review[@"records"][NMVisualRecordKey(row[@"class"],row[@"role"])];
    NSUInteger generation=[self.review[@"generation"] unsignedIntegerValue];
    __weak typeof(self) weakSelf=self;
    void (^decide)(BOOL)=^(BOOL approve) {
        typeof(self) page=weakSelf;
        if (!page.viewIfLoaded.window || page.navigationController.topViewController!=page) return;
        BOOL saved=NMInterfaceCommitReviewDecision(row,expected,generation,approve);
        [page refreshComponents];
        if (!saved) page.navigationItem.prompt=@"组件记录已更新，请重新核对";
    };
    if (rejected) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"恢复待核对" style:UIAlertActionStyleDefault
            handler:^(__unused UIAlertAction *action) {
                typeof(self) page=weakSelf;
                if (!page.viewIfLoaded.window || page.navigationController.topViewController!=page) return;
                BOOL restored=NMInterfaceRestoreRejectedReview(row,expected);
                [page refreshComponents];
                page.navigationItem.prompt=restored ? @"已恢复待核对，确认前不会应用样式" : @"组件记录已更新，请重新核对";
            }]];
    } else if (!approved) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"确认此组件" style:UIAlertActionStyleDefault
            handler:^(__unused UIAlertAction *action){ decide(YES); }]];
    }
    if (!rejected) {
        [sheet addAction:[UIAlertAction actionWithTitle:(approved ? @"撤销确认" : @"拒绝此组件")
            style:UIAlertActionStyleDestructive
            handler:^(__unused UIAlertAction *action){ decide(NO); }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController) {
        UIView *anchor=[tableView cellForRowAtIndexPath:path] ?: self.view;
        sheet.popoverPresentationController.sourceView=anchor;
        sheet.popoverPresentationController.sourceRect=anchor.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}
@end
