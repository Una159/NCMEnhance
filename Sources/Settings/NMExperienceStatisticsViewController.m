#import "NMExperienceStatisticsViewController.h"
#import "../Core/NMExperienceSuppressionStats.h"
#import "../Core/NMExperienceSurfacePolicy.h"
#import "../Features/NMExperienceFastPath.h"
#import "../Features/NMInterfaceVisualAdapter.h"
@interface NMExperienceStatisticsViewController ()
@property(nonatomic,copy) NSArray<NSDictionary *> *rows;
@end
@implementation NMExperienceStatisticsViewController
- (void)viewDidLoad{[super viewDidLoad];self.title=@"清理统计";[self reloadStatistics];self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(reloadStatistics)];}
- (void)reloadStatistics{
 NSDictionary *stats=NMExperienceSuppressionStatistics();NSMutableArray *rows=[NSMutableArray array];
 NSArray *modules=[[stats allKeys] sortedArrayUsingSelector:@selector(compare:)];
 for(NSString *module in modules){NSDictionary *bucket=stats[module];NSUInteger total=0;for(NSNumber *n in bucket.allValues)total+=n.unsignedIntegerValue;[rows addObject:@{@"title":[module isEqualToString:@"internal_ads"]?@"广告组件":@"干扰弹窗",@"detail":[NSString stringWithFormat:@"本次进程已处理 %lu 次",(unsigned long)total],@"header":@YES}];for(NSString *name in [[bucket allKeys] sortedArrayUsingSelector:@selector(compare:)]){[rows addObject:@{@"title":name,@"detail":[NSString stringWithFormat:@"%@ 次",bucket[name]],@"header":@NO}];}}
 NSDictionary *fast=NMExperienceFastPathSnapshot();
 [rows addObject:@{@"title":@"Fast Path",@"detail":@"全局 UIView 热路径性能",@"header":@YES}];
 [rows addObject:@{@"title":@"首次分类",@"detail":[NSString stringWithFormat:@"%@ 个 UIView",fast[@"classified"]?:@0],@"header":@NO}];
 [rows addObject:@{@"title":@"缓存命中",@"detail":[NSString stringWithFormat:@"%@ 次",fast[@"cached"]?:@0],@"header":@NO}];
 [rows addObject:@{@"title":@"普通视图快速绕过",@"detail":[NSString stringWithFormat:@"%@ 个",fast[@"bypass"]?:@0],@"header":@NO}];
 [rows addObject:@{@"title":@"广告 / 弹窗命中",@"detail":[NSString stringWithFormat:@"%@ / %@",fast[@"internalAds"]?:@0,fast[@"popups"]?:@0],@"header":@NO}];
 NSUInteger classified=[fast[@"classified"] unsignedIntegerValue],cached=[fast[@"cached"] unsignedIntegerValue],bypass=[fast[@"bypass"] unsignedIntegerValue];
 double cacheRatio=(classified+cached)?((double)cached/(double)(classified+cached)):0.0;
 double bypassRatio=classified?((double)bypass/(double)classified):0.0;
 NSString *health=(classified<50)?@"采样中":((cacheRatio>=0.30&&bypassRatio>=0.80)?@"健康":@"需要观察");
 [rows addObject:@{@"title":@"Hardening Gate",@"detail":[NSString stringWithFormat:@"%@ · 缓存 %.0f%% · 快速绕过 %.0f%%",health,cacheRatio*100.0,bypassRatio*100.0],@"header":@YES}];
 [rows addObject:@{@"title":@"判定说明",@"detail":classified<50?@"样本不足，继续正常使用网易云后刷新":@"健康目标：缓存命中 ≥30%，普通视图快速绕过 ≥80%",@"header":@NO}];
 NSDictionary *visual=NMInterfaceVisualAdapterSnapshot();
 [rows addObject:@{@"title":@"Visual Adapter",@"detail":@"已验证组件视觉适配性能",@"header":@YES}];
 [rows addObject:@{@"title":@"应用 / 恢复 / 真实刷新",@"detail":[NSString stringWithFormat:@"%@ / %@ / %@",visual[@"applied"]?:@0,visual[@"restored"]?:@0,visual[@"refreshed"]?:@0],@"header":@NO}];
 self.rows=rows;[self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section{return self.rows.count;}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath{NSDictionary *row=self.rows[indexPath.row];UITableViewCell *cell=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];cell.textLabel.text=row[@"title"];cell.detailTextLabel.text=row[@"detail"];cell.detailTextLabel.numberOfLines=2;cell.selectionStyle=UITableViewCellSelectionStyleNone;if([row[@"header"] boolValue])cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];return cell;}
@end
