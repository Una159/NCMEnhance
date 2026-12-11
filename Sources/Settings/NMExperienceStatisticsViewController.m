#import "NMExperienceStatisticsViewController.h"
#import "../Core/NMExperienceSuppressionStats.h"
#import "../Core/NMExperienceSurfacePolicy.h"
@interface NMExperienceStatisticsViewController ()
@property(nonatomic,copy) NSArray<NSDictionary *> *rows;
@end
@implementation NMExperienceStatisticsViewController
- (void)viewDidLoad{[super viewDidLoad];self.title=@"清理统计";[self reloadStatistics];self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(reloadStatistics)];}
- (void)reloadStatistics{
 NSDictionary *stats=NMExperienceSuppressionStatistics();NSMutableArray *rows=[NSMutableArray array];
 NSArray *modules=[[stats allKeys] sortedArrayUsingSelector:@selector(compare:)];
 for(NSString *module in modules){NSDictionary *bucket=stats[module];NSUInteger total=0;for(NSNumber *n in bucket.allValues)total+=n.unsignedIntegerValue;[rows addObject:@{@"title":[module isEqualToString:@"internal_ads"]?@"广告组件":@"干扰弹窗",@"detail":[NSString stringWithFormat:@"本次进程已处理 %lu 次",(unsigned long)total],@"header":@YES}];for(NSString *name in [[bucket allKeys] sortedArrayUsingSelector:@selector(compare:)]){[rows addObject:@{@"title":name,@"detail":[NSString stringWithFormat:@"%@ 次",bucket[name]],@"header":@NO}];}}
 if(!rows.count)[rows addObject:@{@"title":@"暂无命中",@"detail":@"运行网易云后返回此页刷新即可查看实际清理统计",@"header":@YES}];
 self.rows=rows;[self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section{return self.rows.count;}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath{NSDictionary *row=self.rows[indexPath.row];UITableViewCell *cell=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];cell.textLabel.text=row[@"title"];cell.detailTextLabel.text=row[@"detail"];cell.detailTextLabel.numberOfLines=2;cell.selectionStyle=UITableViewCellSelectionStyleNone;if([row[@"header"] boolValue])cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];return cell;}
@end
