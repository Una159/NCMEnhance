#import "NMPanelThemeController.h"
#import "../Core/NMPanelThemePolicy.h"
#import "../Features/NMInterfaceVisualAdapter.h"
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <QuartzCore/QuartzCore.h>

@interface NMPanelThemeController () <PHPickerViewControllerDelegate>
@property(nonatomic,copy) NSDictionary *initial;
@property(nonatomic,strong) NSMutableDictionary *draft;
@property(nonatomic,strong) NSMutableArray<NSString *> *staged;
@property(nonatomic,copy) NSString *photoSlot;
@property(nonatomic,assign) NSUInteger generation;
@property(nonatomic,assign) BOOL importing;
@property(nonatomic,strong) UILabel *materialLabel;
@property(nonatomic,strong) UIVisualEffectView *materialSample;
@end

@implementation NMPanelThemeController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"插件面板";
    self.initial=NMPanelThemeSaved();
    self.draft=[self.initial mutableCopy];
    self.staged=[NSMutableArray array];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"应用"
        style:UIBarButtonItemStyleDone target:self action:@selector(apply)];
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"取消"
        style:UIBarButtonItemStylePlain target:self action:@selector(cancel)];
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=56;
    [self configureSample];
    [self refreshDraft];
}
- (void)configureSample {
    UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,CGRectGetWidth(self.tableView.bounds),96)];
    NSString *reason=nil;
    UIVisualEffect *effect=NMCreateBarMaterial(NMBarMaterialStandard,NMBarRendererAutomatic,&reason);
    if (!effect) effect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    self.materialSample=[[UIVisualEffectView alloc] initWithEffect:effect];
    self.materialSample.userInteractionEnabled=NO;
    self.materialSample.clipsToBounds=YES;
    self.materialSample.frame=CGRectInset(header.bounds,20,12);
    self.materialSample.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    self.materialSample.layer.cornerCurve=kCACornerCurveContinuous;
    self.materialLabel=[UILabel new];
    self.materialLabel.text=NMIsLiquidGlass(effect) ? @"原生玻璃材质 · 圆角预览" : @"兼容材质 · 圆角预览";
    self.materialLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    self.materialLabel.textAlignment=NSTextAlignmentCenter;
    self.materialLabel.textColor=UIColor.labelColor;
    self.materialLabel.frame=self.materialSample.contentView.bounds;
    self.materialLabel.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [self.materialSample.contentView addSubview:self.materialLabel];
    [header addSubview:self.materialSample];
    self.tableView.tableHeaderView=header;
}
- (void)refreshDraft {
    self.nm_themeDraft=NMPanelThemeNormalize(self.draft);
    self.materialSample.layer.cornerRadius=[self.nm_themeDraft[@"radius"] doubleValue];
    [self nm_refreshPanelTheme];
    self.navigationItem.rightBarButtonItem.enabled=!self.importing;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 4; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section==0 ? 1 : section==1 ? 3 : section==2 ? 8 : 1;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"主题",@"壁纸（可分别设置）",@"实时参数",@"管理"][section];
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section==0) return @"仅影响插件页面。开启后可立即预览，点击应用才保存。取消不会改变正式配置。";
    if (section==1) return @"浅色或深色未选择时使用通用壁纸。图片在本机降采样及保存，不读取整个相册。";
    if (section==2) return @"壁纸模糊强度为系统模糊材质的混合比例。圆角预览使用连续曲率；兼容材质不会标记为原生玻璃。";
    return nil;
}
- (NSArray<NSString *> *)parameterKeys { return @[@"blur",@"brightness",@"opacity",@"material",@"radius",@"zoom",@"offsetX",@"offsetY"]; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    if (path.section==0) {
        cell.textLabel.text=@"启用自定义外观";
        UISwitch *toggle=[UISwitch new];
        toggle.on=[self.draft[@"enabled"] boolValue];
        [toggle addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=toggle;
        cell.selectionStyle=UITableViewCellSelectionStyleNone;
    } else if (path.section==1) {
        NSString *key=@[@"shared",@"light",@"dark"][path.row];
        cell.textLabel.text=@[@"通用壁纸",@"浅色壁纸",@"深色壁纸"][path.row];
        cell.detailTextLabel.text=self.draft[key] ? @"已选择" : @"未设置";
        cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    } else if (path.section==2) {
        NSArray *titles=@[@"背景模糊",@"壁纸亮度",@"壁纸透明度",@"面板材质不透明度",@"连续圆角",@"图片缩放",@"水平位置",@"垂直位置"];
        NSString *key=[self parameterKeys][path.row];
        UILabel *label=[UILabel new]; label.text=titles[path.row];
        label.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        label.textColor=UIColor.labelColor; label.adjustsFontForContentSizeCategory=YES;
        UISlider *slider=[UISlider new]; slider.accessibilityLabel=label.text;
        slider.accessibilityIdentifier=key;
        slider.minimumValue=path.row==4 ? 12 : path.row==5 ? 1 : path.row>=6 ? -1 : path.row==2 ? .1 : path.row==3 ? .55 : 0;
        slider.maximumValue=path.row==4 ? 36 : path.row==5 ? 2 : 1;
        slider.value=[self.draft[key] floatValue];
        [slider addTarget:self action:@selector(parameter:) forControlEvents:UIControlEventValueChanged];
        UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[label,slider]];
        stack.axis=UILayoutConstraintAxisVertical; stack.spacing=4;
        stack.translatesAutoresizingMaskIntoConstraints=NO;
        [cell.contentView addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:10],
            [stack.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-10],
            [stack.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],
            [stack.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor]
        ]];
        cell.selectionStyle=UITableViewCellSelectionStyleNone;
    } else {
        cell.textLabel.text=@"恢复默认外观";
        cell.textLabel.textColor=UIColor.systemRedColor;
    }
    return cell;
}
- (void)toggle:(UISwitch *)sender {
    self.draft[@"enabled"]=@(sender.on);
    [self refreshDraft];
}
- (void)parameter:(UISlider *)sender {
    if (![[self parameterKeys] containsObject:sender.accessibilityIdentifier]) return;
    self.draft[sender.accessibilityIdentifier]=@(sender.value);
    [self refreshDraft];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (self.importing) return;
    if (path.section==3) {
        self.draft=[NMPanelThemeDefaults() mutableCopy]; [self refreshDraft]; [tableView reloadData];
    } else if (path.section==1) {
        NSString *key=@[@"shared",@"light",@"dark"][path.row];
        self.photoSlot=key;
        if (!self.draft[key]) { [self pickPhoto]; return; }
        UIAlertController *menu=[UIAlertController alertControllerWithTitle:@"壁纸" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        [menu addAction:[UIAlertAction actionWithTitle:@"更换图片" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action){ [self pickPhoto]; }]];
        [menu addAction:[UIAlertAction actionWithTitle:@"移除图片" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action){
            [self.draft removeObjectForKey:key]; [self refreshDraft]; [self.tableView reloadData];
        }]];
        [menu addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        menu.popoverPresentationController.sourceView=tableView;
        menu.popoverPresentationController.sourceRect=[tableView rectForRowAtIndexPath:path];
        [self presentViewController:menu animated:YES completion:nil];
    }
}
- (void)pickPhoto {
    PHPickerConfiguration *configuration=[[PHPickerConfiguration alloc] init];
    configuration.filter=PHPickerFilter.imagesFilter; configuration.selectionLimit=1;
    PHPickerViewController *picker=[[PHPickerViewController alloc] initWithConfiguration:configuration];
    picker.delegate=self;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    NSItemProvider *provider=results.firstObject.itemProvider;
    NSString *slot=self.photoSlot;
    if (!provider || !slot) return;
    NSString *type=nil;
    for (NSString *identifier in provider.registeredTypeIdentifiers)
        if ([[UTType typeWithIdentifier:identifier] conformsToType:UTTypeImage]) { type=identifier; break; }
    if (!type) { [self report:@"未找到可读取的图片"]; return; }
    self.importing=YES; self.navigationItem.prompt=@"正在处理图片"; [self refreshDraft];
    NSUInteger generation=++self.generation;
    __weak NMPanelThemeController *weakSelf=self;
    void (^finish)(NSString *,NSError *)=^(NSString *name,NSError *error) {
        NMPanelThemeController *current=weakSelf;
        if (!current || current.generation!=generation) {
            if (name) NMPanelThemeDiscardUnreferenced(@[name]); return;
        }
        current.importing=NO; current.navigationItem.prompt=nil;
        if (name) {
            [current.staged addObject:name]; current.draft[slot]=name; current.draft[@"enabled"]=@YES;
            [current refreshDraft]; [current.tableView reloadData];
        } else { [current refreshDraft]; [current report:error.localizedDescription ?: @"图片读取失败"]; }
    };
    [provider loadFileRepresentationForTypeIdentifier:type completionHandler:^(NSURL *url,NSError *error) {
        if (!url) { dispatch_async(dispatch_get_main_queue(), ^{ finish(nil,error); }); return; }
        NMPanelThemeImportPhoto(url,finish);
    }];
}
- (void)report:(NSString *)message {
    if (!self.viewIfLoaded.window || self.presentedViewController) { self.navigationItem.prompt=message; return; }
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"面板外观" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)apply {
    if (self.importing) return;
    if (!NMPanelThemeSave(self.draft,self.initial)) { [self report:@"配置已变化或壁纸文件缺失，请重新打开后再试"]; return; }
    NMPanelThemeDiscardUnreferenced(self.staged);
    [self.staged removeAllObjects];
    self.initial=NMPanelThemeSaved();
    [self.navigationController popViewControllerAnimated:YES];
}
- (void)cancel {
    self.generation++;
    NMPanelThemeDiscardUnreferenced(self.staged);
    [self.staged removeAllObjects];
    [self.navigationController popViewControllerAnimated:YES];
}
- (void)dealloc { NMPanelThemeDiscardUnreferenced(self.staged ?: @[]); }
@end
