#import "NMEnhanceSettingsController.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMPreferences.h"
typedef NS_ENUM(NSInteger,NMSettingsRow){NMSettingsRowLaunch=0,NMSettingsRowAds,NMSettingsRowPopups};
@implementation NMEnhanceSettingsController
- (void)viewDidLoad{[super viewDidLoad];self.title=@"NCMEnhance";self.tableView.backgroundColor=UIColor.systemGroupedBackgroundColor;}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView{return 2;}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section{return section==0?3:1;}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section{return section==0?@"体验优化":@"工程诊断";}
- (NSString *)keyForRow:(NSInteger)row{if(row==NMSettingsRowLaunch)return NMPreferenceAutoSkipLaunchAd;if(row==NMSettingsRowAds)return NMPreferenceInternalAdFilter;return NMPreferencePopupSuppression;}
- (NSString *)titleForRow:(NSInteger)row{if(row==NMSettingsRowLaunch)return @"自动跳过开屏广告";if(row==NMSettingsRowAds)return @"内部广告组件清理";return @"干扰弹窗清理";}
- (NSString *)detailForRow:(NSInteger)row{if(row==NMSettingsRowLaunch)return @"调用已验证的网易云原生跳过逻辑";if(row==NMSettingsRowAds)return @"仅过滤已确认的广告视图类";return @"仅抑制已确认的营销与功能引导弹窗";}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath{UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"NCMEnhanceCell"];if(!cell)cell=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"NCMEnhanceCell"];cell.accessoryView=nil;cell.accessoryType=UITableViewCellAccessoryNone;if(indexPath.section==0){cell.textLabel.text=[self titleForRow:indexPath.row];cell.detailTextLabel.text=[self detailForRow:indexPath.row];UISwitch *toggle=[UISwitch new];toggle.tag=indexPath.row;toggle.on=NMPreferenceBool([self keyForRow:indexPath.row],YES);[toggle addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];cell.accessoryView=toggle;}else{cell.textLabel.text=@"运行诊断";cell.detailTextLabel.text=@"记录宿主版本、兼容性与已命中的组件";cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;}return cell;}
- (void)toggleChanged:(UISwitch *)sender{NSString *key=[self keyForRow:sender.tag];NMSetPreferenceBool(key,sender.on);NMDiagnosticLog(@"preference changed key=%@ enabled=%d",key,sender.on);}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath{[tableView deselectRowAtIndexPath:indexPath animated:YES];if(indexPath.section==1){UIAlertController *a=[UIAlertController alertControllerWithTitle:@"NCMEnhance" message:@"诊断日志已启用。运行信息会记录到 NCMEnhance-diagnostic.log。" preferredStyle:UIAlertControllerStyleAlert];[a addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];[self presentViewController:a animated:YES completion:nil];}}
@end
