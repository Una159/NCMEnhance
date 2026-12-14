#import "NMProjectStatusViewController.h"
#import "../Core/NMSelfCheck.h"
#import "../Core/NMBuildIdentity.h"
#import <sys/utsname.h>
#import "../Core/NMCompatibilityMatrix.h"
#import "../Features/NMLaunchAd.h"
#import "../Features/NMExperienceFastPath.h"
#import "../Features/NMSettingsHostAdapter.h"

@interface NMProjectStatusViewController ()
@property(nonatomic,copy) NSArray<NSArray<NSDictionary *> *> *rows;
@property(nonatomic,copy) NSArray<NSString *> *titles;
@end

@implementation NMProjectStatusViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"关于 NCMEnhance";
    self.titles=@[@"插件信息",@"开源项目"];
    self.rows=@[
        @[@{@"t":@"NCMEnhance",@"d":@"网易云音乐体验增强"},
          @{@"t":@"宿主版本",@"d":[NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] description]?:@"未知"},
          @{@"t":@"项目维护",@"d":@"Una159"}],
        @[@{@"t":@"源码",@"d":@"Una159/NCMEnhance",@"url":@"https://github.com/Una159/NCMEnhance"},
          @{@"t":@"许可证",@"d":@"MIT",@"url":@"https://github.com/Una159/NCMEnhance/blob/main/LICENSE"},
          @{@"t":@"工程架构",@"d":@"Architecture",@"url":@"https://github.com/Una159/NCMEnhance/blob/main/ARCHITECTURE.md"},
          @{@"t":@"贡献者",@"d":@"GitHub Contributors",@"url":@"https://github.com/Una159/NCMEnhance/graphs/contributors"}]
    ];
    self.tableView.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=64;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithTitle:@"工程状态" style:UIBarButtonItemStylePlain target:self action:@selector(loadEngineeringStatus)];
}
- (void)loadEngineeringStatus {
    self.titles=@[@"工程状态",@"兼容性",@"Release Gate",@"开源项目"];
    NSDictionary *selfCheck=NMSelfCheckSummary(NMRunSelfChecks());
    BOOL runtimeOK=[selfCheck[@"failed"] unsignedIntegerValue]==0;
    NMCapability *launch=NMCompatibilityCapability(@"launch.skip");
    BOOL launchOK=NMLaunchAdCanInstall() || launch.state==NMCapabilityStateVerified;
    NSDictionary *fast=NMExperienceFastPathSnapshot();
    NSUInteger classified=[fast[@"classified"] unsignedIntegerValue],cached=[fast[@"cached"] unsignedIntegerValue],bypass=[fast[@"bypass"] unsignedIntegerValue];
    double cacheRatio=(classified+cached)?((double)cached/(double)(classified+cached)):0.0;
    double bypassRatio=classified?((double)bypass/(double)classified):0.0;
    NSString *hardening=classified<50?@"Sampling":((cacheRatio>=0.30&&bypassRatio>=0.80)?@"Pass":@"Observe");
    NSDictionary *discovery=NMSettingsHostDiscoverySnapshot();
    NSDictionary *compatibilityGate=NMCompatibilityGateSnapshot();
    NSString *gateState=compatibilityGate[@"state"];
    NSString *compatibilityState=[gateState isEqualToString:@"verified"]?@"Runtime Verified":([gateState isEqualToString:@"detected"]?@"Detected · Device Verification Pending":@"Blocked · Missing Runtime Capability");
    NSDictionary *trend=NMCompatibilityGateTrendSnapshot();
    NSString *trendState=trend[@"state"]?:@"baseline-missing";
    BOOL hardeningReady=classified>=50 && cacheRatio>=0.30 && bypassRatio>=0.80;
    BOOL compatibilityReady=![gateState isEqualToString:@"blocked"];
    BOOL trendReady=![trendState isEqualToString:@"regressed"];
    BOOL deviceReady=runtimeOK && launchOK && hardeningReady && compatibilityReady && trendReady;
    NSMutableArray<NSString *> *deviceBlockers=[NSMutableArray array];
    if(!runtimeOK)[deviceBlockers addObject:@"Runtime Contract"];
    if(!launchOK)[deviceBlockers addObject:@"Injection / Launch"];
    if(!hardeningReady)[deviceBlockers addObject:classified<50?@"Hardening Sampling":@"Hardening Threshold"];
    if(!compatibilityReady)[deviceBlockers addObject:@"Compatibility"];
    if(!trendReady)[deviceBlockers addObject:@"Compatibility Regression"];
    NSString *deviceGate=deviceReady?@"Ready · Start Device Verification":[NSString stringWithFormat:@"Pending · %@",[deviceBlockers componentsJoinedByString:@" / "]];
    NSDictionary *hostInfo=NSBundle.mainBundle.infoDictionary ?: @{};
    NSString *hostVersion=[hostInfo[@"CFBundleShortVersionString"] description] ?: @"未知";
    NSString *hostBuild=[hostInfo[@"CFBundleVersion"] description] ?: @"未知";
    struct utsname systemInfo;
    NSString *machine=uname(&systemInfo)==0 ? [NSString stringWithUTF8String:systemInfo.machine] : nil;
    NSString *system=[NSString stringWithFormat:@"iOS %@ · %@",UIDevice.currentDevice.systemVersion ?: @"未知",machine ?: @"未知设备"];
    self.rows=@[
      @[@{@"t":@"NCMEnhance",@"d":@"0.1.2 Development"},@{@"t":@"构建标识",@"d":[NSString stringWithFormat:@"%@ · %@",NM_BUILD_NUMBER,NM_BUILD_COMMIT]},@{@"t":@"当前阶段",@"d":@"Integration / Hardening"},@{@"t":@"验证模型",@"d":@"Implemented → Compiled → Runtime Detected → Device Verified → Stable"}],
      @[@{@"t":@"当前宿主",@"d":[NSString stringWithFormat:@"网易云音乐 %@ (%@)",hostVersion,hostBuild]},@{@"t":@"当前设备",@"d":system},@{@"t":@"真机验证",@"d":@"需在当前设备逐项验证"},@{@"t":@"兼容策略",@"d":@"宿主升级后重新检查"}],
      @[@{@"t":@"Build",@"d":@"External · GitHub Actions"},@{@"t":@"Runtime Contract",@"d":runtimeOK?@"Pass":@"Blocked"},@{@"t":@"Injection / Launch",@"d":launchOK?@"Runtime Ready":@"Unavailable"},@{@"t":@"Performance Hardening",@"d":[NSString stringWithFormat:@"%@ · scans=%@",hardening,discovery[@"hierarchyScans"]?:@0]},@{@"t":@"Compatibility",@"d":compatibilityState},@{@"t":@"Compatibility Trend",@"d":trendState},@{@"t":@"Device Verification",@"d":deviceGate},@{@"t":@"Release",@"d":@"Manual Gate · Requires Device Verification"}],
      @[@{@"t":@"Source Code",@"d":@"github.com/Una159/NCMEnhance",@"url":@"https://github.com/Una159/NCMEnhance"},@{@"t":@"License",@"d":@"MIT License",@"url":@"https://github.com/Una159/NCMEnhance/blob/main/LICENSE"},@{@"t":@"Compatibility Matrix",@"d":@"Docs/COMPATIBILITY.md",@"url":@"https://github.com/Una159/NCMEnhance/blob/main/Docs/COMPATIBILITY.md"},@{@"t":@"Release Engineering",@"d":@"Docs/RELEASE.md",@"url":@"https://github.com/Una159/NCMEnhance/blob/main/Docs/RELEASE.md"}]
    ];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView{return self.rows.count;}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section{return self.rows[(NSUInteger)section].count;}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section{return self.titles[(NSUInteger)section];}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row=self.rows[(NSUInteger)indexPath.section][(NSUInteger)indexPath.row];
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"NMAboutCell"];
    if(!cell)cell=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"NMAboutCell"];
    cell.accessoryType=UITableViewCellAccessoryNone;
    cell.selectionStyle=UITableViewCellSelectionStyleDefault;
    cell.textLabel.text=row[@"t"]; cell.detailTextLabel.text=row[@"d"]; cell.detailTextLabel.numberOfLines=0;
    cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
    if(row[@"url"])cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator; else cell.selectionStyle=UITableViewCellSelectionStyleNone;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *raw=self.rows[(NSUInteger)indexPath.section][(NSUInteger)indexPath.row][@"url"]; if(!raw.length)return;
    NSURL *url=[NSURL URLWithString:raw]; if(url && [UIApplication.sharedApplication canOpenURL:url])[UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}
@end
