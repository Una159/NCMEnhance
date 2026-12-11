#import "NMContractVerificationViewController.h"
#import "../Core/NMDeviceContractVerification.h"
#import "../Core/NMSettingsContractCandidate.h"
@interface NMContractVerificationViewController() @property(nonatomic,copy)NSDictionary *snapshot;@property(nonatomic,copy)NSArray<NSDictionary *> *rows;@end
@implementation NMContractVerificationViewController
- (void)viewDidLoad{[super viewDidLoad];self.title=@"原生入口验证";self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(reloadData)];[self reloadData];}
- (void)reloadData{self.snapshot=NMDeviceContractVerificationSnapshot();NSDictionary *c=self.snapshot[@"candidate"]?:@{};self.rows=@[
@{@"title":@"验证状态",@"detail":[self.snapshot[@"state"] description]?:@""},
@{@"title":@"Runtime Fingerprint",@"detail":c[@"fingerprint"]?:@""},
@{@"title":@"Model",@"detail":c[@"modelClass"]?:@""},
@{@"title":@"Cell",@"detail":c[@"cellClass"]?:@""},
@{@"title":@"Initializer",@"detail":c[@"initializerSelector"]?:@""},
@{@"title":@"Section Owner",@"detail":c[@"sectionOwnerClass"]?:@""},
@{@"title":@"Mutation Selector",@"detail":c[@"sectionMutationSelector"]?:@""},
@{@"title":@"Action Candidates",@"detail":[c[@"actionCandidates"] description]?:@""},
@{@"title":@"Evidence",@"detail":[c[@"evidence"] componentsJoinedByString:@"\n"]?:@""},
@{@"title":@"Blockers",@"detail":[c[@"blockers"] componentsJoinedByString:@"\n"]?:@""}];[self.tableView reloadData];}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s{return self.rows.count;}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p{NSDictionary *r=self.rows[p.row];UITableViewCell *c=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];c.textLabel.text=r[@"title"];c.detailTextLabel.text=r[@"detail"];c.detailTextLabel.numberOfLines=0;c.selectionStyle=UITableViewCellSelectionStyleNone;return c;}
@end
