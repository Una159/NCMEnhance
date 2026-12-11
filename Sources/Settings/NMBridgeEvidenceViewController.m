#import "NMBridgeEvidenceViewController.h"
#import "../Features/NMNativeSettingsBridgeEvidence.h"
#import "../Features/NMNativeSettingsBridge.h"

@interface NMBridgeEvidenceViewController ()
@property(nonatomic,copy) NSArray<NMNativeSettingsBridgeEvidence *> *items;
@property(nonatomic,copy) NSDictionary *summary;
@end

@implementation NMBridgeEvidenceViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"Bridge Evidence";
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(reloadEvidence)];
    [self reloadEvidence];
}
- (void)reloadEvidence {
    self.items=NMSettingsBridgeEvidenceRecent(200);
    self.summary=NMSettingsBridgeEvidenceSummary();
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section==0 ? 5 : self.items.count;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section==0 ? @"Summary" : @"Recent Evidence";
}
- (UITableViewCell *)summaryCell:(NSInteger)row {
    UITableViewCell *cell=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    NSDictionary *bridge=[[NMNativeSettingsBridge sharedBridge] diagnosticSnapshot];
    if(row==0){cell.textLabel.text=@"Total";cell.detailTextLabel.text=[self.summary[@"total"] description];}
    else if(row==1){cell.textLabel.text=@"Runtime Classes";cell.detailTextLabel.text=[self.summary[@"runtimeClasses"] componentsJoinedByString:@", "];}
    else if(row==2){cell.textLabel.text=@"Selectors";cell.detailTextLabel.text=[self.summary[@"selectors"] componentsJoinedByString:@", "];}
    else if(row==3){cell.textLabel.text=@"Categories";cell.detailTextLabel.text=[self.summary[@"categories"] description];}
    else {cell.textLabel.text=@"Bridge Gate";cell.detailTextLabel.text=[bridge description];}
    cell.detailTextLabel.numberOfLines=0;
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    return cell;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if(indexPath.section==0)return [self summaryCell:indexPath.row];
    NMNativeSettingsBridgeEvidence *item=self.items[indexPath.row];
    UITableViewCell *cell=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text=[NSString stringWithFormat:@"%@ · %@",item.category,item.runtimeClass.length?item.runtimeClass:@"unknown"];
    NSMutableArray *details=[NSMutableArray array];
    if(item.selector.length)[details addObject:[NSString stringWithFormat:@"selector=%@",item.selector]];
    if(item.typeEncoding.length)[details addObject:[NSString stringWithFormat:@"types=%@",item.typeEncoding]];
    if(item.metadata.count)[details addObject:[NSString stringWithFormat:@"metadata=%@",item.metadata]];
    cell.detailTextLabel.text=[details componentsJoinedByString:@"\n"];
    cell.detailTextLabel.numberOfLines=0;
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    return cell;
}
@end
