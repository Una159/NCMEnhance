#import "NMProjectStatusViewController.h"
#import "../Core/NMSelfCheck.h"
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
    self.title=@"项目状态";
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
    NSArray *requiredCapabilityIDs=@[@"launch.skip",@"settings.host",@"settings.arrowCell",@"settings.frame",@"diagnostics.runtime"];
    NSUInteger availableCount=0,verifiedCount=0;
    for(NSString *identifier in requiredCapabilityIDs){
        NMCapability *cap=NMCompatibilityCapability(identifier);
        if(cap.state!=NMCapabilityStateUnavailable)availableCount++;
        if(cap.state==NMCapabilityStateVerified)verifiedCount++;
    }
    BOOL compatibilityDetected=(availableCount==requiredCapabilityIDs.count);
    BOOL compatibilityVerified=(verifiedCount==requiredCapabilityIDs.count);
    NSString *compatibilityState=compatibilityVerified?@"Runtime Verified":(compatibilityDetected?@"Detected · Device Verification Pending":@"Blocked · Missing Runtime Capability");
    self.rows=@[
      @[@{@"t":@"NCMEnhance",@"d":@"0.1.2 Development"},@{@"t":@"当前阶段",@"d":@"Integration / Hardening"},@{@"t":@"验证模型",@"d":@"Implemented → Compiled → Runtime Detected → Device Verified → Stable"}],
      @[@{@"t":@"目标应用",@"d":@"网易云音乐 9.6.43 (7886)"},@{@"t":@"当前真机基线",@"d":@"iOS 27.3 · iPhone17,2 · Tested"},@{@"t":@"兼容策略",@"d":@"宿主升级后重新进入 Compatibility Cycle"}],
      @[@{@"t":@"Build",@"d":@"External · GitHub Actions"},@{@"t":@"Runtime Contract",@"d":runtimeOK?@"Pass":@"Blocked"},@{@"t":@"Injection / Launch",@"d":launchOK?@"Runtime Ready":@"Unavailable"},@{@"t":@"Performance Hardening",@"d":[NSString stringWithFormat:@"%@ · scans=%@",hardening,discovery[@"hierarchyScans"]?:@0]},@{@"t":@"Compatibility",@"d":compatibilityState},@{@"t":@"Device Verification / Release",@"d":@"Manual Gate"}],
      @[@{@"t":@"Source Code",@"d":@"github.com/Una159/NCMEnhance",@"url":@"https://github.com/Una159/NCMEnhance"},@{@"t":@"License",@"d":@"MIT License",@"url":@"https://github.com/Una159/NCMEnhance/blob/main/LICENSE"},@{@"t":@"Compatibility Matrix",@"d":@"Docs/COMPATIBILITY.md",@"url":@"https://github.com/Una159/NCMEnhance/blob/main/Docs/COMPATIBILITY.md"},@{@"t":@"Release Engineering",@"d":@"Docs/RELEASE.md",@"url":@"https://github.com/Una159/NCMEnhance/blob/main/Docs/RELEASE.md"}]
    ];
    self.tableView.backgroundColor=UIColor.systemGroupedBackgroundColor;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView{return self.rows.count;}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section{return self.rows[(NSUInteger)section].count;}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section{return self.titles[(NSUInteger)section];}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row=self.rows[(NSUInteger)indexPath.section][(NSUInteger)indexPath.row];
    UITableViewCell *cell=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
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
