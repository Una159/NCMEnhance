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
@property(nonatomic,assign) BOOL engineeringMode;
- (void)checkForRelease:(BOOL)force;
- (void)refreshReleaseRow;
@end

static NSString *NMReleaseResult;
static NSDate *NMReleaseCheckedAt;
static BOOL NMReleaseChecking;
static NSString *const NMReleaseCurrentVersion=@"0.1.2";
static NSString *const NMReleasePage=@"https://github.com/Una159/NCMEnhance/releases/latest";

@implementation NMProjectStatusViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=self.engineeringMode ? @"工程状态" : @"关于";
    self.tableView.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorStyle=UITableViewCellSeparatorStyleSingleLine;
    self.tableView.separatorColor=UIColor.separatorColor;
    self.tableView.separatorInset=UIEdgeInsetsMake(0,16,0,16);
    self.tableView.sectionHeaderTopPadding=8;
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=54;
    if (self.engineeringMode) { [self loadEngineeringStatus]; return; }
    self.titles=@[@"插件信息",@"开源项目"];
    self.rows=@[
        @[@{@"t":@"插件版本",@"d":[NSString stringWithFormat:@"%@ · 构建 %@",NMReleaseCurrentVersion,NM_BUILD_NUMBER]},
          @{@"t":@"宿主版本",@"d":[NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] description]?:@"未知"},
          @{@"t":@"项目维护",@"d":@"Una159"},
          @{@"t":@"工程状态",@"engineering":@YES}],
        @[@{@"t":@"源码",@"d":@"Una159/NCMEnhance",@"url":@"https://github.com/Una159/NCMEnhance"},
          @{@"t":@"检查更新",@"d":@"点击检查发行版",@"update":@YES},
          @{@"t":@"发行版",@"url":NMReleasePage},
          @{@"t":@"许可证",@"d":@"MIT",@"url":@"https://github.com/Una159/NCMEnhance/blob/main/LICENSE"},
          @{@"t":@"工程架构",@"url":@"https://github.com/Una159/NCMEnhance/blob/main/ARCHITECTURE.md"},
          @{@"t":@"贡献者",@"url":@"https://github.com/Una159/NCMEnhance/graphs/contributors"}]
    ];
    [self checkForRelease:NO];
}
- (void)refreshReleaseRow {
    NSMutableArray *sections=[NSMutableArray array];
    for (NSArray *section in self.rows) {
        NSMutableArray *rows=[NSMutableArray array];
        for (NSDictionary *row in section) {
            if ([row[@"update"] boolValue]) {
                NSMutableDictionary *next=[row mutableCopy];
                next[@"d"]=NMReleaseChecking?@"正在检查…":(NMReleaseResult?:@"点击检查发行版");
                [rows addObject:next];
            } else [rows addObject:row];
        }
        [sections addObject:rows];
    }
    self.rows=sections;
    [self.tableView reloadData];
}
- (void)checkForRelease:(BOOL)force {
    if (NMReleaseChecking || (!force && NMReleaseCheckedAt && -NMReleaseCheckedAt.timeIntervalSinceNow<900)) {
        [self refreshReleaseRow];
        return;
    }
    NMReleaseChecking=YES;
    [self refreshReleaseRow];
    NSURLSessionConfiguration *config=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForRequest=12;
    config.timeoutIntervalForResource=15;
    NSURLSession *session=[NSURLSession sessionWithConfiguration:config];
    NSURL *url=[NSURL URLWithString:@"https://api.github.com/repos/Una159/NCMEnhance/releases/latest"];
    NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:url];
    [request setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    __weak typeof(self) weakSelf=self;
    [[session dataTaskWithRequest:request completionHandler:^(NSData *data,NSURLResponse *response,NSError *error) {
        NSInteger status=[response isKindOfClass:NSHTTPURLResponse.class]?((NSHTTPURLResponse *)response).statusCode:0;
        NSString *result=@"检查未完成，可点击重试";
        if (!error && status==404) result=@"暂无公开正式发行版";
        else if (!error && status==200 && data.length && data.length<1024*1024) {
            id json=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            id tag=[json isKindOfClass:NSDictionary.class]?json[@"tag_name"]:nil;
            if ([tag isKindOfClass:NSString.class] && [tag length]<=80) {
                NSString *version=[tag hasPrefix:@"v"]?[tag substringFromIndex:1]:tag;
                NSRegularExpression *pattern=[NSRegularExpression regularExpressionWithPattern:@"^[0-9]+([.][0-9]+){1,3}$" options:0 error:nil];
                if ([pattern numberOfMatchesInString:version options:0 range:NSMakeRange(0,version.length)]==1) {
                    NSComparisonResult comparison=[version compare:NMReleaseCurrentVersion options:NSNumericSearch];
                    result=comparison==NSOrderedDescending?[NSString stringWithFormat:@"发现新版本 %@",tag]:
                        [NSString stringWithFormat:@"当前 %@ · 最新 %@",NMReleaseCurrentVersion,tag];
                } else result=[NSString stringWithFormat:@"最新发行：%@",tag];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            NMReleaseResult=result;
            NMReleaseCheckedAt=NSDate.date;
            NMReleaseChecking=NO;
            [weakSelf refreshReleaseRow];
        });
        [session finishTasksAndInvalidate];
    }] resume];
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
    cell.backgroundColor=UIColor.clearColor;
    cell.preservesSuperviewLayoutMargins=NO;
    cell.directionalLayoutMargins=NSDirectionalEdgeInsetsMake(0,17,0,17);
    cell.contentView.directionalLayoutMargins=cell.directionalLayoutMargins;
    cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.detailTextLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    cell.textLabel.adjustsFontForContentSizeCategory=YES;
    cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
    cell.textLabel.numberOfLines=0;
    cell.accessoryType=UITableViewCellAccessoryNone;
    cell.selectionStyle=UITableViewCellSelectionStyleDefault;
    cell.textLabel.text=row[@"t"]; cell.detailTextLabel.text=row[@"d"]; cell.detailTextLabel.numberOfLines=0;
    cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
    if(row[@"url"] || [row[@"update"] boolValue] || [row[@"engineering"] boolValue])cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator; else cell.selectionStyle=UITableViewCellSelectionStyleNone;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *row=self.rows[(NSUInteger)indexPath.section][(NSUInteger)indexPath.row];
    if ([row[@"engineering"] boolValue]) {
        if (self.navigationController.topViewController!=self || self.navigationController.transitionCoordinator) return;
        NMProjectStatusViewController *page=[[NMProjectStatusViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        page.engineeringMode=YES;
        [self.navigationController pushViewController:page animated:YES];
        return;
    }
    if ([row[@"update"] boolValue]) { [self checkForRelease:YES]; return; }
    NSString *raw=row[@"url"]; if(!raw.length)return;
    NSURL *url=[NSURL URLWithString:raw]; if(url && [UIApplication.sharedApplication canOpenURL:url])[UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}
@end
