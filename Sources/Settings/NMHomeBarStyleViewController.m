#import "NMHomeBarStyleViewController.h"
#import "../Core/NMVisualPolicy.h"
#import "../Features/NMInterfaceVisualAdapter.h"
#import "../Features/NMInterfaceHierarchyObserver.h"
#import <QuartzCore/QuartzCore.h>

// A self-contained sample. Never attach a real music-app view, enumerate
// the window, or count the editor as a live instance of the approved bar.
@interface NMHomeBarSample : UIView
@property(nonatomic) NMHomeBarStyle style;
@property(nonatomic,strong) UIVisualEffectView *material;
@property(nonatomic,strong) UIVisualEffectView *playbar;
@property(nonatomic,strong) UIStackView *playback;
@property(nonatomic,strong) UIStackView *icons;
@property(nonatomic,strong) CAGradientLayer *gradient;
@property(nonatomic,strong) CAShapeLayer *wave;
- (void)updateAppearance;
@end

@implementation NMHomeBarSample
- (instancetype)initWithFrame:(CGRect)frame {
    self=[super initWithFrame:frame];
    if (!self) return nil;
    self.isAccessibilityElement=YES;
    self.accessibilityLabel=@"首页底栏和迷你播放条示例";
    self.accessibilityIdentifier=@"NCMEnhance.style.sample";
    self.userInteractionEnabled=NO;
    self.clipsToBounds=YES;
    self.layer.cornerCurve=kCACornerCurveContinuous;
    self.layer.cornerRadius=18;
    _gradient=[CAGradientLayer layer];
    _gradient.startPoint=CGPointMake(0,0.22);
    _gradient.endPoint=CGPointMake(1,0.8);
    [self.layer addSublayer:_gradient];
    _wave=[CAShapeLayer layer];
    _wave.strokeColor=[UIColor.whiteColor colorWithAlphaComponent:0.48].CGColor;
    _wave.lineCap=kCALineCapRound;
    _wave.lineWidth=3;
    [self.layer addSublayer:_wave];
    _material=[[UIVisualEffectView alloc] initWithEffect:nil];
    _material.accessibilityIdentifier=@"NCMEnhance.style.material";
    _material.userInteractionEnabled=NO;
    _material.clipsToBounds=YES;
    _material.layer.cornerCurve=kCACornerCurveContinuous;
    [self addSubview:_material];
    _playbar=[[UIVisualEffectView alloc] initWithEffect:nil];
    _playbar.accessibilityIdentifier=@"NCMEnhance.style.playbar";
    _playbar.userInteractionEnabled=NO;
    _playbar.clipsToBounds=YES;
    _playbar.layer.cornerCurve=kCACornerCurveContinuous;
    _playbar.layer.cornerRadius=24;
    [self addSubview:_playbar];
    UIImageSymbolConfiguration *small=[UIImageSymbolConfiguration configurationWithPointSize:15
                                                                                     weight:UIImageSymbolWeightSemibold];
    UIImageView *art=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"waveform" withConfiguration:small]];
    art.tintColor=UIColor.systemRedColor;
    UILabel *track=[UILabel new];
    track.text=@"迷你播放条";
    track.font=[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    track.adjustsFontSizeToFitWidth=YES;
    track.minimumScaleFactor=0.8;
    [track setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [track setContentHuggingPriority:UILayoutPriorityDefaultLow-1 forAxis:UILayoutConstraintAxisHorizontal];
    UIImageView *play=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.fill" withConfiguration:small]];
    UIImageView *skip=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"forward.end.fill" withConfiguration:small]];
    play.tintColor=skip.tintColor=UIColor.labelColor;
    _playback=[[UIStackView alloc] initWithArrangedSubviews:@[art,track,play,skip]];
    _playback.alignment=UIStackViewAlignmentCenter;
    _playback.spacing=12;
    [self addSubview:_playback];
    _icons=[UIStackView new];
    _icons.distribution=UIStackViewDistributionFillEqually;
    _icons.alignment=UIStackViewAlignmentCenter;
    for (NSString *name in @[@"house.fill",@"safari",@"music.note.list",@"person.crop.circle"]) {
        UIImageSymbolConfiguration *symbol=[UIImageSymbolConfiguration configurationWithPointSize:20
                                                                                          weight:UIImageSymbolWeightMedium];
        UIImageView *icon=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:name withConfiguration:symbol]];
        icon.contentMode=UIViewContentModeCenter;
        icon.tintColor=_icons.arrangedSubviews.count ? UIColor.labelColor : UIColor.systemRedColor;
        [_icons addArrangedSubview:icon];
    }
    [self addSubview:_icons];
    [self updateAppearance];
    return self;
}
- (void)updateAppearance {
    BOOL dark=self.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark;
    NSArray *colors=dark ? @[(id)[UIColor colorWithRed:0.46 green:0.13 blue:0.22 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:0.23 green:0.15 blue:0.46 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:0.05 green:0.34 blue:0.39 alpha:1].CGColor] :
                           @[(id)[UIColor colorWithRed:1 green:0.57 blue:0.45 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:0.65 green:0.56 blue:0.98 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:0.27 green:0.78 blue:0.9 alpha:1].CGColor];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.gradient.colors=colors;
    [CATransaction commit];
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous])
        [self updateAppearance];
}
- (void)setStyle:(NMHomeBarStyle)style {
    if (!self.material.effect || _style.mode!=style.mode || _style.renderer!=style.renderer)
        self.material.effect=NMCreateBarMaterial(style.mode,style.renderer,NULL);
    if (!self.playbar.effect || _style.playbarMode!=style.playbarMode || _style.playbarRenderer!=style.playbarRenderer)
        self.playbar.effect=NMCreateBarMaterial(style.playbarMode,style.playbarRenderer,NULL);
    _style=style;
    self.accessibilityValue=[NSString stringWithFormat:@"左右 %ld 点，上下 %ld 点，弧度 %ld%%",
        (long)style.sideInset,(long)style.verticalInset,(long)style.roundness];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width=CGRectGetWidth(self.bounds), height=CGRectGetHeight(self.bounds);
    if (width<=0 || height<58) return;
    if (!CGRectEqualToRect(self.gradient.frame,self.bounds)) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        self.gradient.frame=self.bounds;
        self.wave.frame=self.bounds;
        UIBezierPath *path=[UIBezierPath bezierPath];
        for (CGFloat x=4;x<width;x+=7) {
            CGFloat extent=3+fabs(sin(x*0.13)*cos(x*0.028))*30;
            [path moveToPoint:CGPointMake(x,height*0.36-extent)];
            [path addLineToPoint:CGPointMake(x,height*0.36+extent)];
        }
        self.wave.path=path.CGPath;
        [CATransaction commit];
    }
    CGRect bar=CGRectMake(0,height-76,width,58);
    NMHomeBarLayout layout=NMHomeBarLayoutForBounds(bar,0,self.style);
    self.material.frame=layout.frame;
    self.material.layer.cornerRadius=layout.radius;
    self.icons.frame=bar;
    self.playbar.frame=CGRectMake(16,height-138,MAX(0,width-32),48);
    self.playback.frame=CGRectInset(self.playbar.frame,16,0);
    self.playback.hidden=width<160;
}
@end

@interface NMHomeBarAdjustmentCell : UITableViewCell
@property(nonatomic,strong) UISlider *slider;
@property(nonatomic,strong) UILabel *valueLabel;
- (instancetype)initWithTitle:(NSString *)title key:(NSString *)key low:(NSInteger)low high:(NSInteger)high;
- (void)showNumber:(NSInteger)value percent:(BOOL)percent;
@end

@implementation NMHomeBarAdjustmentCell
- (instancetype)initWithTitle:(NSString *)title key:(NSString *)key low:(NSInteger)low high:(NSInteger)high {
    self=[super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    if (!self) return nil;
    self.selectionStyle=UITableViewCellSelectionStyleNone;
    self.isAccessibilityElement=NO;
    self.backgroundColor=UIColor.clearColor;
    UILabel *label=[UILabel new];
    label.text=title;
    label.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    label.numberOfLines=0;
    label.adjustsFontForContentSizeCategory=YES;
    label.isAccessibilityElement=NO;
    _valueLabel=[UILabel new];
    _valueLabel.textColor=UIColor.secondaryLabelColor;
    _valueLabel.textAlignment=NSTextAlignmentRight;
    _valueLabel.font=[[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
        scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightMedium]];
    _valueLabel.adjustsFontForContentSizeCategory=YES;
    _valueLabel.isAccessibilityElement=NO;
    [_valueLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *heading=[[UIStackView alloc] initWithArrangedSubviews:@[label,_valueLabel]];
    heading.spacing=8;
    heading.alignment=UIStackViewAlignmentCenter;
    _slider=[UISlider new];
    _slider.accessibilityIdentifier=key;
    _slider.accessibilityLabel=title;
    _slider.minimumValue=low;
    _slider.maximumValue=high;
    _slider.continuous=YES;
    UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[heading,_slider]];
    stack.axis=UILayoutConstraintAxisVertical;
    stack.spacing=4;
    stack.translatesAutoresizingMaskIntoConstraints=NO;
    [self.contentView addSubview:stack];
    UILayoutGuide *guide=self.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:12],
        [stack.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-8],
        [_slider.heightAnchor constraintGreaterThanOrEqualToConstant:36]
    ]];
    return self;
}
- (void)showNumber:(NSInteger)value percent:(BOOL)percent {
    if (!self.slider.tracking) self.slider.value=value;
    self.valueLabel.text=[NSString stringWithFormat:(percent ? @"%ld%%" : @"%ld pt"),(long)value];
    self.slider.accessibilityValue=[NSString stringWithFormat:(percent ? @"%ld%%" : @"%ld 点"),(long)value];
}
@end

@interface NMHomeBarStyleViewController ()
@property(nonatomic) NMHomeBarStyle original;
@property(nonatomic) NMHomeBarStyle draft;
@property(nonatomic,strong) NMHomeBarSample *sample;
@property(nonatomic,strong) UITableViewCell *previewCell;
@property(nonatomic,strong) UISegmentedControl *surface;
@property(nonatomic,strong) UISegmentedControl *materials;
@property(nonatomic,strong) UISegmentedControl *presets;
@property(nonatomic,strong) UISegmentedControl *renderers;
@property(nonatomic,copy) NSArray<NMHomeBarAdjustmentCell *> *sliders;
@end

@implementation NMHomeBarStyleViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"底栏与播放条";
    NMInterfaceHierarchyMarkSettingsRoot(self.view);
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"保存"
        style:UIBarButtonItemStyleDone target:self action:@selector(saveStyle)];
    self.tableView.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorStyle=UITableViewCellSeparatorStyleSingleLine;
    self.tableView.separatorColor=UIColor.separatorColor;
    self.tableView.separatorInset=UIEdgeInsetsMake(0,16,0,16);
    self.tableView.estimatedRowHeight=84;
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.original=NMHomeBarSavedStyle();
    self.draft=self.original;
    self.sample=[[NMHomeBarSample alloc] initWithFrame:CGRectMake(0,0,320,158)];
    self.previewCell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    self.previewCell.selectionStyle=UITableViewCellSelectionStyleNone;
    self.previewCell.isAccessibilityElement=NO;
    self.previewCell.backgroundColor=UIColor.clearColor;
    UIView *content=self.previewCell.contentView;
    self.surface=[[UISegmentedControl alloc] initWithItems:@[@"首页底栏",@"迷你播放条"]];
    self.surface.selectedSegmentIndex=0;
    self.surface.accessibilityIdentifier=@"NCMEnhance.style.surface";
    self.surface.accessibilityLabel=@"调整对象";
    [self.surface addTarget:self action:@selector(surfaceChanged:) forControlEvents:UIControlEventValueChanged];
    self.presets=[[UISegmentedControl alloc] initWithItems:@[@"默认",@"轻透",@"通透",@"悬浮"]];
    self.presets.accessibilityIdentifier=@"NCMEnhance.style.preset";
    self.presets.accessibilityLabel=@"材质与布局预设（保存前仅预览）";
    [self.presets addTarget:self action:@selector(presetChanged:) forControlEvents:UIControlEventValueChanged];
    self.materials=[[UISegmentedControl alloc] initWithItems:@[@"标准",@"通透",@"模糊"]];
    self.materials.accessibilityIdentifier=@"NCMEnhance.style.mode";
    self.materials.accessibilityLabel=@"底栏材质";
    [self.materials addTarget:self action:@selector(modeChanged:) forControlEvents:UIControlEventValueChanged];
    UILabel *rendererTitle=[UILabel new];
    rendererTitle.text=@"渲染方式";
    rendererTitle.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    rendererTitle.adjustsFontForContentSizeCategory=YES;
    rendererTitle.numberOfLines=0;
    self.renderers=[[UISegmentedControl alloc] initWithItems:@[@"自动",@"原生优先",@"兼容"]];
    self.renderers.accessibilityIdentifier=@"NCMEnhance.style.renderer";
    self.renderers.accessibilityLabel=rendererTitle.text;
    [self.renderers addTarget:self action:@selector(rendererChanged:) forControlEvents:UIControlEventValueChanged];
    UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[self.sample,self.surface,self.presets,self.materials,
                                                                       rendererTitle,self.renderers]];
    stack.axis=UILayoutConstraintAxisVertical;
    stack.spacing=10;
    [stack setCustomSpacing:16 afterView:self.sample];
    stack.translatesAutoresizingMaskIntoConstraints=NO;
    [content addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:content.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor],
        [self.sample.heightAnchor constraintEqualToConstant:158]
    ]];
    self.sliders=@[
        [[NMHomeBarAdjustmentCell alloc] initWithTitle:@"左右边距" key:@"NCMEnhance.style.side" low:0 high:24],
        [[NMHomeBarAdjustmentCell alloc] initWithTitle:@"上下留白" key:@"NCMEnhance.style.vertical" low:0 high:10],
        [[NMHomeBarAdjustmentCell alloc] initWithTitle:@"弧度" key:@"NCMEnhance.style.roundness" low:25 high:100]
    ];
    for (NMHomeBarAdjustmentCell *cell in self.sliders) {
        [cell.slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    }
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(transparencyChanged:)
        name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    [self displayDraft];
}
- (void)transparencyChanged:(NSNotification *)note {
    self.sample.material.effect=NMCreateBarMaterial(self.draft.mode,self.draft.renderer,NULL);
    self.sample.playbar.effect=NMCreateBarMaterial(self.draft.playbarMode,self.draft.playbarRenderer,NULL);
    [self updateMaterialTitle];
}
- (BOOL)editingPlaybar {
    return self.surface.selectedSegmentIndex==1;
}
- (void)surfaceChanged:(UISegmentedControl *)sender {
    if (sender!=self.surface || (sender.selectedSegmentIndex!=0 && sender.selectedSegmentIndex!=1)) return;
    [self displayDraft];
    [self updateMaterialTitle];
    // Keep both live samples and the focused segmented control in place.
    [UIView performWithoutAnimation:^{
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(1,2)]
                     withRowAnimation:UITableViewRowAnimationNone];
    }];
}
- (void)updateMaterialTitle {
    UITableViewHeaderFooterView *header=[self.tableView headerViewForSection:0];
    if (header) header.textLabel.text=[self tableView:self.tableView titleForHeaderInSection:0];
}
- (void)modeChanged:(UISegmentedControl *)sender {
    NSInteger mode=sender.selectedSegmentIndex;
    if (sender!=self.materials || mode<NMBarMaterialStandard || mode>NMBarMaterialBlur) return;
    NMHomeBarStyle style=self.draft;
    if (self.editingPlaybar) style.playbarMode=(NMBarMaterialMode)mode;
    else style.mode=(NMBarMaterialMode)mode;
    self.draft=style;
    [self displayDraft];
}
- (void)rendererChanged:(UISegmentedControl *)sender {
    NSInteger renderer=sender.selectedSegmentIndex;
    if (sender!=self.renderers || renderer<NMBarRendererAutomatic || renderer>NMBarRendererCompatible) return;
    NMHomeBarStyle style=self.draft;
    if (self.editingPlaybar) style.playbarRenderer=(NMBarRenderer)renderer;
    else style.renderer=(NMBarRenderer)renderer;
    self.draft=style;
    [self displayDraft];
}
- (NMHomeBarStyle)styleForPreset:(NSInteger)preset from:(NMHomeBarStyle)draft playbar:(BOOL)mini {
    NMHomeBarStyle style=NMResetBarSurfaceStyle(draft,mini);
    if (preset==0) return style;
    NMBarMaterialMode mode=preset==1 || preset==2 ? NMBarMaterialClear : NMBarMaterialStandard;
    NMBarRenderer renderer=preset==1 ? NMBarRendererCompatible : preset==2 ? NMBarRendererNative : NMBarRendererAutomatic;
    if (mini) {
        style.playbarMode=mode; style.playbarRenderer=renderer;
    } else {
        style.mode=mode; style.renderer=renderer;
        if (preset==3) { style.sideInset=16; style.verticalInset=6; style.roundness=100; }
    }
    return style;
}
- (void)presetChanged:(UISegmentedControl *)sender {
    NSInteger preset=sender.selectedSegmentIndex;
    if (sender!=self.presets || preset<0 || preset>3 || (self.editingPlaybar && preset==3)) return;
    self.draft=[self styleForPreset:preset from:self.draft playbar:self.editingPlaybar];
    [self displayDraft];
}
- (void)displayDraft {
    NMHomeBarStyle style=self.draft;
    BOOL mini=self.editingPlaybar;
    [self.presets setEnabled:!mini forSegmentAtIndex:3];
    NSInteger selected=UISegmentedControlNoSegment;
    for (NSInteger i=0;i<(mini?3:4);i++) {
        if (NMBarSurfaceStyleEqual(style,[self styleForPreset:i from:style playbar:mini],mini)) {
            selected=i; break;
        }
    }
    self.presets.selectedSegmentIndex=selected;
    self.materials.selectedSegmentIndex=mini ? style.playbarMode : style.mode;
    self.renderers.selectedSegmentIndex=mini ? style.playbarRenderer : style.renderer;
    self.materials.accessibilityLabel=mini ? @"播放条材质" : @"底栏材质";
    self.renderers.accessibilityLabel=mini ? @"播放条渲染方式" : @"底栏渲染方式";
    BOOL modeChanged=mini ? !NMBarSurfaceStyleEqual(self.sample.style,style,YES) :
        self.sample.style.mode!=style.mode || self.sample.style.renderer!=style.renderer;
    self.sample.style=style;
    if (modeChanged && self.tableView.window) [self updateMaterialTitle];
    [self.sliders[0] showNumber:style.sideInset percent:NO];
    [self.sliders[1] showNumber:style.verticalInset percent:NO];
    [self.sliders[2] showNumber:style.roundness percent:YES];
    self.navigationItem.rightBarButtonItem.enabled=!NMHomeBarStyleEqual(self.original,style);
}
- (void)sliderChanged:(UISlider *)sender {
    if (self.editingPlaybar) return;
    NMHomeBarStyle style=self.draft;
    NSInteger value=lroundf(sender.value);
    if (sender==self.sliders[0].slider) style.sideInset=value;
    else if (sender==self.sliders[1].slider) style.verticalInset=value;
    else if (sender==self.sliders[2].slider) style.roundness=value;
    else return;
    if (NMHomeBarStyleEqual(style,self.draft)) return;
    self.draft=style;
    [self displayDraft];
}
- (void)saveStyle {
    if (!self.viewIfLoaded.window || self.navigationController.topViewController!=self ||
        self.navigationController.transitionCoordinator || self.presentedViewController ||
        NMHomeBarStyleEqual(self.draft,self.original)) return;
    NSDictionary *preview=NMInterfaceVisualPreviewSnapshot();
    BOOL tabConflict=[preview[@"identifier"] isEqual:NMTabGlassID] &&
        !NMBarSurfaceStyleEqual(self.original,self.draft,NO);
    BOOL miniConflict=[preview[@"identifier"] isEqual:NMPlaybarGlassID] &&
        !NMBarSurfaceStyleEqual(self.original,self.draft,YES);
    if ([preview[@"active"] boolValue] && (tabConflict || miniConflict)) {
        self.navigationItem.prompt=@"请先结束正在进行的玻璃预览";
        return;
    }
    if (!NMHomeBarSaveStyle(self.draft,self.original)) {
        self.navigationItem.prompt=@"外观已变化，请返回后重新调整";
        return;
    }
    self.original=self.draft;
    NMInterfaceHomeBarStyleChanged();
    [self.navigationController popViewControllerAnimated:YES];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section==1) return self.editingPlaybar ? 0 : self.sliders.count;
    return 1;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section!=0) return nil;
    BOOL mini=self.editingPlaybar;
    UIVisualEffect *effect=mini ? self.sample.playbar.effect : self.sample.material.effect;
    NMBarMaterialMode mode=mini ? self.draft.playbarMode : self.draft.mode;
    NSString *name;
    if (NMIsLiquidGlass(effect)) name=mode==NMBarMaterialClear ? @"通透玻璃" : @"标准玻璃";
    else if (UIAccessibilityIsReduceTransparencyEnabled()) name=@"降低透明度";
    else if (mode==NMBarMaterialBlur) name=@"系统模糊";
    else name=mode==NMBarMaterialClear ? @"超薄模糊" : @"轻薄模糊";
    return [NSString stringWithFormat:@"%@示例 · %@",mini ? @"播放条" : @"底栏",name];
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section==0) return @"先选调整对象，再选材质。哪一处变成纯色，就为它选「兼容」。";
    if (section==1 && !self.editingPlaybar) return @"边距和弧度只调整首页底栏。播放条沿用原有尺寸。";
    if (section==2) return @"保存会同时保留两处修改，不会打开功能。直接返回会放弃草稿。";
    return nil;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section==0) return self.previewCell;
    if (path.section==1) return self.sliders[path.row];
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor=UIColor.clearColor;
    cell.textLabel.text=self.editingPlaybar ? @"还原播放条默认外观" : @"还原底栏默认外观";
    cell.textLabel.textColor=self.view.tintColor;
    cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.adjustsFontForContentSizeCategory=YES;
    cell.textLabel.numberOfLines=0;
    cell.accessibilityTraits=UIAccessibilityTraitButton;
    cell.accessibilityHint=@"仅还原示例，点保存后生效";
    return cell;
}
- (NSIndexPath *)tableView:(UITableView *)tableView willSelectRowAtIndexPath:(NSIndexPath *)path {
    return path.section==2 ? path : nil;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (path.section!=2) return;
    self.draft=NMResetBarSurfaceStyle(self.draft,self.editingPlaybar);
    [self displayDraft];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,@"示例已还原，点保存后生效");
}
@end
