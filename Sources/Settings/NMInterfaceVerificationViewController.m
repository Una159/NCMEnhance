#import "NMInterfaceVerificationViewController.h"
#import "../Core/NMInterfaceComponentContract.h"
#import "../Core/NMInterfaceVerificationStore.h"
#import "../Core/NMFeatureStatus.h"
#import "../Core/NMPreferences.h"

@interface NMInterfaceVerificationViewController ()
@property(nonatomic,copy) NSArray<NSDictionary *> *approved;
@property(nonatomic,copy) NSArray<NSDictionary *> *pending;
@property(nonatomic,assign) BOOL observerEnabled;
@end

@implementation NMInterfaceVerificationViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"主界面组件验证";
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=72;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refreshComponents)];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshComponents];
}

- (void)refreshComponents {
    self.observerEnabled=NMPreferenceBool(NMPreferenceInterfaceHierarchyObserver,NO);
    NSDictionary *groups=NMVisualReviewGroups(NMInterfaceStableCandidates(),NMInterfaceVerificationSnapshot());
    self.approved=groups[@"approved"];
    self.pending=groups[@"pending"];
    [self.tableView reloadData];
}

- (NSArray<NSDictionary *> *)rowsForSection:(NSInteger)section {
    return self.approved.count && section==0 ? self.approved : self.pending;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.approved.count ? 2 : 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self rowsForSection:section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.approved.count && section==0 ? @"已确认" : @"本次观察";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (self.approved.count && section==0)
        return @"点按可撤销确认并还原对应样式。关闭组件观察后也能撤销。";
    if (self.pending.count) return @"只确认你已在真机核对过的组件。确认不会自动开启任何功能开关。";
    if (!self.observerEnabled)
        return @"如需验证新组件，请在「界面功能」开启「主界面组件观察」，再访问目标页面。";
    return @"暂无新的稳定候选。需观察到至少两个同类组件实例，重复进入同一页面不一定增加计数。";
}

- (NSString *)roleTitle:(NSString *)role {
    NSDictionary *titles=@{@"tab":@"底栏",@"playbar":@"迷你播放条",@"search":@"搜索",
                           @"navigation":@"导航",@"player":@"播放页",@"playback":@"播放组件"};
    return titles[role] ?: role;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    static NSString *reuse=@"NMComponentRow";
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    NSDictionary *row=[self rowsForSection:path.section][path.row];
    BOOL approved=[row[@"approved"] boolValue];
    NSString *state=approved ? @"已确认" : ([row[@"rejected"] boolValue] ? @"已拒绝" : @"待确认");
    cell.textLabel.text=[NSString stringWithFormat:@"%@ · %@",[self roleTitle:row[@"role"]],state];
    NSNumber *count=row[@"observations"];
    NSString *observations=count.unsignedIntegerValue
        ? [NSString stringWithFormat:@"本次观察 %@ 个实例",count] : @"本次未记录为稳定候选";
    cell.detailTextLabel.text=[NSString stringWithFormat:@"%@\n%@",row[@"class"],observations];
    cell.textLabel.numberOfLines=0;
    cell.detailTextLabel.numberOfLines=0;
    cell.detailTextLabel.lineBreakMode=NSLineBreakByCharWrapping;
    cell.textLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
    cell.accessoryType=approved ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryDisclosureIndicator;
    cell.accessibilityHint=approved ? @"轻点可撤销确认" : @"轻点核对组件";
    return cell;
}

- (void)recordDecision:(BOOL)approved forRow:(NSDictionary *)row {
    NSString *name=row[@"class"], *role=row[@"role"];
    // An action sheet can outlive another settings window's change.
    if (NMInterfaceVerificationIsApproved(name,role)!=[row[@"approved"] boolValue]) {
        [self refreshComponents];
        return;
    }
    NMInterfaceVerificationRecord(name,role,approved,
        approved ? @"approved from on-device candidate inspector" : @"rejected from on-device candidate inspector");
    [self refreshComponents];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    NSDictionary *row=[self rowsForSection:path.section][path.row];
    BOOL approved=[row[@"approved"] boolValue];
    NSString *message=approved ? @"撤销后将还原这个组件的样式，不改变功能开关。"
        : @"仅在真机确认组件身份后批准。如果对应开关已开启，样式可能立即应用。";
    UIAlertController *sheet=[UIAlertController alertControllerWithTitle:row[@"class"]
        message:[NSString stringWithFormat:@"%@\n\n%@",[self roleTitle:row[@"role"]],message]
        preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf=self;
    if (!approved) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"确认此组件" style:UIAlertActionStyleDefault
            handler:^(__unused UIAlertAction *action){ [weakSelf recordDecision:YES forRow:row]; }]];
    }
    if (approved || ![row[@"rejected"] boolValue]) {
        [sheet addAction:[UIAlertAction actionWithTitle:(approved ? @"撤销确认" : @"拒绝此组件")
            style:UIAlertActionStyleDestructive
            handler:^(__unused UIAlertAction *action){ [weakSelf recordDecision:NO forRow:row]; }]];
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
