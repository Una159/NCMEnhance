#import "NMDiagnosticsViewController.h"
#import "../Features/NMStrongGlassAdapter.h"
#import "../Core/NMBuildIdentity.h"

NSDictionary *NMLightweightBarDiagnosticSnapshot(void) {
    if (!NSThread.isMainThread) return @{};
    NSDictionary *glass=NMStrongGlassSnapshot();
    return @{@"schema":@1, @"scope":@"home-and-full-player",
        @"build":NM_BUILD_NUMBER, @"commit":NM_BUILD_COMMIT,
        @"app":NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] ?: @"unknown",
        @"system":UIDevice.currentDevice.systemVersion ?: @"unknown",
        @"capturedUptime":@(NSProcessInfo.processInfo.systemUptime),
        @"strongGlass":glass ?: @{}};
}

@interface NMDiagnosticsViewController ()
@property(nonatomic,copy) NSDictionary *report;
@end

@implementation NMDiagnosticsViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"底栏诊断";
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=88;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refreshSnapshot)];
}
- (void)refreshSnapshot {
    self.report=NMLightweightBarDiagnosticSnapshot();
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 2; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.report ? @"最近一次宿主识别" : @"点右上角刷新采集";
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"先在网易云首页和全屏播放页开启对应功能并停留，再返回这里刷新。采集已有渲染状态，不开启额外扫描。最近挂载不代表肉眼可见或点击正常。";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier=@"NMBarDiagnostic";
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    cell.textLabel.textColor=UIColor.labelColor;
    cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
    cell.detailTextLabel.numberOfLines=0;
    NSString *role=indexPath.row==0 ? @"tab" : @"player";
    cell.textLabel.text=indexPath.row==0 ? @"首页底栏" : @"全屏播放器底栏";
    NSDictionary *glass=self.report[@"strongGlass"];
    if (!self.report) { cell.detailTextLabel.text=@"尚未采集"; return cell; }
    BOOL requested=[glass[@"requested"][role] boolValue];
    NSDictionary *pass=glass[@"lastHostRolePass"][role];
    NSDictionary *evidence=glass[@"lastRoleEvidence"][role];
    NSString *state=!requested ? @"已关闭" : !pass ? @"尚无宿主记录" :
        ![pass[@"matched"] unsignedIntegerValue] ? @"未识别目标" :
        ![pass[@"mounted"] unsignedIntegerValue] ? @"已识别，未挂载" : @"最近已挂载，待真机确认";
    NSString *age=pass[@"uptime"] ?
        [NSString stringWithFormat:@"%.0f 秒前",MAX(0.0,[self.report[@"capturedUptime"] doubleValue]-[pass[@"uptime"] doubleValue])] : @"无记录";
    cell.detailTextLabel.text=[NSString stringWithFormat:@"%@ · %@\n匹配 %@｜挂载 %@｜原生材质 %@\n最近目标：%@\n候选类别：%@",
        state,age,pass[@"matched"] ?: @0,pass[@"mounted"] ?: @0,pass[@"native"] ?: @0,
        glass[@"lastTarget"][role] ?: @"无",evidence[@"classes"] ?: @"无"];
    return cell;
}
@end
