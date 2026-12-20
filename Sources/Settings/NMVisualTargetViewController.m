#import "NMVisualTargetViewController.h"
#import "../Core/NMFeatureRegistry.h"
#import "../Core/NMFeatureStatus.h"
#import "../Core/NMVisualPreview.h"
#import "../Core/NMVisualReview.h"
#import "../Features/NMInterfaceVisualAdapter.h"

@interface NMVisualTargetViewController ()
@property(nonatomic,copy) NSString *identifier;
@property(nonatomic,strong) NMVisualPreviewSelection *selection;
@end

@implementation NMVisualTargetViewController

- (instancetype)initWithSelection:(NMVisualPreviewSelection *)selection {
    self=[super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _identifier=[selection.identifier copy];
        _selection=selection;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=NMFeatureWithIdentifier(self.identifier).title;
    self.navigationItem.largeTitleDisplayMode=UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=74;
    UIBarButtonItem *refresh=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
        target:self action:@selector(refreshTargets)];
    refresh.accessibilityLabel=@"刷新组件状态";
    self.navigationItem.rightBarButtonItem=refresh;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!NMInterfaceVisualPreviewChoicesCurrent(self.selection)) [self refreshTargets];
}

- (void)refreshTargets {
    self.selection=NMInterfaceVisualPreviewChoices(self.identifier);
    self.navigationItem.prompt=nil;
    [self.tableView reloadData];
}

- (void)selectionExpired {
    [self refreshTargets];
    NSString *message=@"组件或记录已变化，请重新选择";
    self.navigationItem.prompt=message;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,message);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.selection.targets.count>1 ? 2 : 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section==0) return self.selection.targets.count;
    return section==1 && self.selection.targets.count>1 ? 1 : 0;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (!self.selection.targets.count) return nil;
    return section==0 ? @"选择一类组件" : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (!self.selection.targets.count) {
        return [NMInterfaceVisualReviewSnapshot()[@"running"] boolValue]
            ? @"已有预览正在进行，请结束后再试。" : @"暂无适用组件，请返回预览页核对组件。";
    }
    return section==0 ? @"单独预览时只对所选类的实例应用效果。未连接的组件会在进入对应页面后尝试显示。"
                      : @"整组预览会同时作用于以上组件。各类和整组分开验收，原有单类记录会保留。";
}

static NSString *NMTargetStatus(NSDictionary *metrics) {
    NSUInteger attached=[metrics[@"attached"] unsignedIntegerValue];
    NSUInteger blocked=[metrics[@"sizeBlocked"] unsignedIntegerValue];
    NSUInteger paused=[metrics[@"paused"] unsignedIntegerValue];
    if (!attached) return @"未连接";
    if (paused) return [NSString stringWithFormat:@"%lu 个样式冲突",(unsigned long)paused];
    if (blocked==attached) return @"尺寸不足";
    if (blocked) return [NSString stringWithFormat:@"%lu/%lu 个尺寸符合",
                         (unsigned long)(attached-blocked),(unsigned long)attached];
    return [NSString stringWithFormat:@"已连接 %lu 个",(unsigned long)attached];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"NMPreviewTarget"];
    if (!cell) {
        cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"NMPreviewTarget"];
        cell.textLabel.numberOfLines=0;
        cell.detailTextLabel.numberOfLines=0;
        cell.detailTextLabel.lineBreakMode=NSLineBreakByCharWrapping;
        cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        cell.detailTextLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        cell.textLabel.adjustsFontForContentSizeCategory=YES;
        cell.detailTextLabel.adjustsFontForContentSizeCategory=YES;
        cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
        cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
        cell.accessibilityTraits=UIAccessibilityTraitButton;
    }
    NSString *targetClass=nil;
    if (path.section==0) {
        NSDictionary *row=self.selection.targets[path.row];
        cell.textLabel.text=[NSString stringWithFormat:@"%@ · %@",NMVisualRoleTitle(row[@"role"]),
                             NMTargetStatus(row[@"metrics"])];
        targetClass=row[@"class"];
        cell.detailTextLabel.text=targetClass;
        cell.accessibilityHint=@"确认后只预览这一类组件";
    } else {
        cell.textLabel.text=[NSString stringWithFormat:@"整组预览（%lu 类）",
                             (unsigned long)self.selection.targets.count];
        cell.detailTextLabel.text=nil;
        cell.accessibilityHint=@"确认后一起预览全部适用组件";
    }
    NSDictionary *previous=[self.selection previousRecordForClass:targetClass];
    if (previous) {
        NSString *summary=[NSString stringWithFormat:@"上次%@ · %@ · %@",NMVisualReviewScopeText(previous),
            NMVisualFindingTitle(previous[@"finding"]),NMVisualEvidenceSummary(previous)];
        cell.detailTextLabel.text=targetClass ? [NSString stringWithFormat:@"%@\n%@",targetClass,summary] : summary;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (self.presentedViewController || self.navigationController.transitionCoordinator ||
        self.navigationController.topViewController!=self) return;
    BOOL group=path.section==1 && path.row==0 && self.selection.targets.count>1;
    if (!group && (path.section!=0 || (NSUInteger)path.row>=self.selection.targets.count)) return;
    NSString *name=group ? nil : self.selection.targets[path.row][@"class"];
    if (!group && !name.length) return;
    __weak typeof(self) weakSelf=self;
    [NMVisualTargetViewController confirmOnPage:self selection:self.selection targetClass:name
        completion:^(BOOL started) {
            typeof(self) page=weakSelf;
            if (!started) [page selectionExpired];
            else if (page.navigationController.topViewController==page)
                [page.navigationController popViewControllerAnimated:YES];
        }];
}

+ (void)confirmOnPage:(UIViewController *)page
            selection:(NMVisualPreviewSelection *)selection
          targetClass:(NSString *)targetClass
           completion:(void (^)(BOOL))completion {
    if (!page.viewIfLoaded.window || page.presentedViewController ||
        page.navigationController.topViewController!=page || page.navigationController.transitionCoordinator) return;
    if (![selection offersClass:targetClass] || !NMInterfaceVisualPreviewChoicesCurrent(selection)) {
        completion(NO);
        return;
    }
    NSString *title=[NSString stringWithFormat:@"预览「%@」60 秒？",NMFeatureWithIdentifier(selection.identifier).title];
    NSString *scope=targetClass ? [NSString stringWithFormat:@"仅预览这一类组件：\n%@",targetClass]
        : [NSString stringWithFormat:@"同时预览全部 %lu 类已确认组件。",(unsigned long)selection.targets.count];
    NSString *message=[scope stringByAppendingString:
        @"\n\n其他视觉效果会暂停，不改动开关。请返回原页面核对显示和点击。到时或进入后台后恢复。"];
    NSDictionary *prior=[selection previousRecordForClass:targetClass];
    NSDictionary *replaced=[selection replacementForClass:targetClass];
    if (prior) {
        message=[message stringByAppendingFormat:@"\n\n本次只替换「%@」的记录（%@）。",
            NMVisualReviewScopeText(prior),NMVisualFindingTitle(prior[@"finding"])];
    } else if (replaced) {
        message=[message stringByAppendingFormat:@"\n\n此效果已有 %lu 条单类记录。开始后将替换最早的「%@」（%@）。",
            (unsigned long)NMVisualReviewClassLimit,NMVisualReviewScopeText(replaced),
            NMVisualFindingTitle(replaced[@"finding"])];
    }
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:title
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak UIViewController *weakPage=page;
    [alert addAction:[UIAlertAction actionWithTitle:@"开始预览" style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *action) {
            UIViewController *owner=weakPage;
            if (!owner.viewIfLoaded.window || owner.navigationController.topViewController!=owner) return;
            completion(NMInterfaceVisualPreviewStartChoice(selection,targetClass));
        }]];
    [page presentViewController:alert animated:YES completion:nil];
}
@end
