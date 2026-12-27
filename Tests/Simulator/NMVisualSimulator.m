#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <Metal/Metal.h>
#import "../../Sources/Core/NMFeatureRegistry.h"
#import "../../Sources/Core/NMFeatureStatus.h"
#import "../../Sources/Core/NMInterfaceVerificationStore.h"
#import "../../Sources/Core/NMInterfaceComponentContract.h"
#import "../../Sources/Features/NMSettingsEntry.h"
#import "../../Sources/Core/NMVisualPolicy.h"
#import "../../Sources/Core/NMStrongGlassPolicy.h"
#import "../../Sources/Core/NMPreferences.h"
#import "../../Sources/Features/NMStrongGlassAdapter.h"
#import "../../Sources/Core/NMVisualReview.h"
#import "../../Sources/Core/NMVisualPreview.h"
#import "../../Sources/Settings/NMVisualTargetViewController.h"
#import "../../Sources/Settings/NMVisualReviewViewController.h"
#import "../../Sources/Features/NMInterfaceVisualAdapter.h"
#import "../../Sources/Features/NMInterfaceHierarchyObserver.h"
#import "../../Sources/Settings/NMEnhanceSettingsController.h"
#import "../../Sources/Settings/NMHomeBarStyleViewController.h"
#import "../../Sources/Settings/NMVisualPreviewViewController.h"
#import "../../Sources/Settings/NMInterfaceVerificationViewController.h"
#import "../../Sources/Core/NMSettingsHome.h"

#if !TARGET_OS_SIMULATOR
#error This executable is exclusively for a disposable iOS Simulator.
#endif

static NSUInteger checks;

static void Check(BOOL ok, NSString *message) {
    checks++;
    if (!ok) [NSException raise:@"NMUIKitAssertion" format:@"%@",message];
}

static NSURL *Document(NSString *name) {
    NSURL *base=[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory
                                                    inDomains:NSUserDomainMask].firstObject;
    return [base URLByAppendingPathComponent:name];
}

static void Emit(NSString *file, NSDictionary *values) {
    NSError *error=nil;
    NSData *json=[NSJSONSerialization dataWithJSONObject:values options:0 error:&error];
    if (!json || ![json writeToURL:Document(file) options:NSDataWritingAtomic error:&error])
        NSLog(@"Report write failed: %@",error);
}

static void Set(NSString *identifier, BOOL enabled) {
    NMFeatureDescriptor *feature=NMFeatureWithIdentifier(identifier);
    Check(feature!=nil,[NSString stringWithFormat:@"Unregistered feature %@",identifier]);
    NMSetFeatureEnabled(feature,enabled);
    Check(NMFeatureIsEnabled(feature)==enabled,@"Saving a switch must read back correctly");
}

static NSDictionary *Saved(void) {
    NSMutableDictionary *result=[NSMutableDictionary dictionary];
    for (NMFeatureDescriptor *feature in NMAllFeatures())
        result[feature.identifier]=@(NMFeatureIsEnabled(feature));
    return [result copy];
}

static NSDictionary *Live(NSString *identifier) {
    return NMInterfaceVisualAdapterSnapshot()[@"liveByFeature"][identifier];
}

static NSUInteger Generation(void) {
    return [NMInterfaceVisualReviewSnapshot()[@"generation"] unsignedIntegerValue];
}

// Only these synthetic surfaces call the adapter. Nothing intercepts UIView,
// and no test method is installed on a third-party class.
@interface NMFixtureSurface : UIView
@property(nonatomic) NSUInteger materialInsertions;
@property(nonatomic) BOOL rejectMaterial;
@end

@implementation NMFixtureSurface
- (void)didMoveToWindow {
    [super didMoveToWindow];
    NMInterfaceHierarchyObserveView(self);
    NMStrongGlassViewMoved(self);
    NMInterfaceVisualAdapterApply(self);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    NMInterfaceVisualAdapterRefresh(self);
}
- (void)insertSubview:(UIView *)view atIndex:(NSInteger)index {
    if ([view isKindOfClass:UIVisualEffectView.class]) {
        self.materialInsertions++;
        if (self.rejectMaterial) return;
    }
    [super insertSubview:view atIndex:index];
}
@end

@interface NMFixtureTabBar : NMFixtureSurface @end
@implementation NMFixtureTabBar @end
@interface NMFixturePlayBar : NMFixtureSurface @end
@implementation NMFixturePlayBar @end
@interface NMFixturePlayer : NMFixtureSurface @end
@implementation NMFixturePlayer @end
@interface NMTestCommentInputView : UIView @end
@implementation NMTestCommentInputView @end
@interface NMTestCardView : UIView @end
@implementation NMTestCardView @end
@interface NMTestSemanticButton : UIView @end
@implementation NMTestSemanticButton @end
@interface NMLoadingCell : UITableViewCell @end
@implementation NMLoadingCell @end
@interface NMOtherTabBar : NMFixtureSurface @end
@implementation NMOtherTabBar @end
@interface NMReviewTabBar : NMFixtureSurface @end
@implementation NMReviewTabBar @end
@interface NMReviewPlayBar : NMFixtureSurface @end
@implementation NMReviewPlayBar @end
@interface NMReviewPlayback : NMFixtureSurface @end
@implementation NMReviewPlayback @end
// Exact host names, defined only in this standalone simulator executable.
@interface NMHomeTabbarView : NMFixtureSurface @end
@implementation NMHomeTabbarView @end
// No adapter callback on this fixture: the user can turn the switch on
// after the regular media bar has finished attaching.
@interface NMTabBarPlayingMediaView : UIView @end
@implementation NMTabBarPlayingMediaView @end
@interface NMTabBarPlayingMediaFloatingView : NMFixtureSurface @end
@implementation NMTabBarPlayingMediaFloatingView @end
@interface NMTabBarMediaSongView : NMFixtureSurface @end
@implementation NMTabBarMediaSongView @end
@interface NMPlayView : NMFixtureSurface @end
@implementation NMPlayView @end
@interface NMPlayViewController : UIViewController @end
@implementation NMPlayViewController @end
@interface NMSettingTabViewController : UIViewController <UITableViewDataSource> @end
@implementation NMSettingTabViewController
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return 4; }
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.textLabel.text=(@[@"播放设置",@"音乐音质",@"下载管理",@"关于"])[path.row];
    cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
@end
@interface NMLookalikeSettings : NMSettingTabViewController @end
@implementation NMLookalikeSettings @end
@interface NMRCTPageViewController : UIViewController
@property(nonatomic,copy) NSString *moduleName;
@end
@implementation NMRCTPageViewController @end
@interface RCTScrollView : UIView @end
@implementation RCTScrollView @end


@interface NMEnhanceSettingsController (NMFixtureActions)
- (void)confirmConfigurationForSingleFeature:(NMFeatureDescriptor *)target;
@end

static UIVisualEffectView *Material(UIView *view) {
    UIVisualEffectView *found=nil;
    for (UIView *child in view.subviews) {
        if (![child isKindOfClass:UIVisualEffectView.class]) continue;
        Check(!found,@"Duplicate material on the same component");
        found=(UIVisualEffectView *)child;
    }
    return found;
}

static void Relayout(UIView *view, NSUInteger count) {
    for (NSUInteger i=0;i<count;i++) {
        [view setNeedsLayout];
        [view layoutIfNeeded];
    }
}

static void VerifyRows(UITableViewController *controller, NSUInteger minRows) {
    UITableView *table=controller.tableView;
    [table layoutIfNeeded];
    Check(table.window && table.visibleCells.count>=minRows,@"Missing or blank plugin table");
    if ([controller isKindOfClass:NMPanelTableController.class]) {
        Check(table.style==UITableViewStylePlain &&
              table.separatorStyle==UITableViewCellSeparatorStyleSingleLine,
              @"Plugin pages must stay plain with native separators");
    }
    for (UITableViewCell *cell in table.visibleCells) {
        [cell layoutIfNeeded];
        Check(cell.textLabel.text.length>0 && cell.bounds.size.height>0,@"Empty setting row");
        CGRect title=[cell.textLabel convertRect:cell.textLabel.bounds toView:cell];
        Check(title.size.width>0 && CGRectGetMaxY(title)<=cell.bounds.size.height+1,@"Title outside cell");
        if (!cell.detailTextLabel.text.length) continue;
        CGRect detail=[cell.detailTextLabel convertRect:cell.detailTextLabel.bounds toView:cell];
        Check(detail.size.width>0 && CGRectGetMaxY(detail)<=cell.bounds.size.height+1,@"Detail outside cell");
        CGRect overlap=CGRectIntersection(title,detail);
        Check(CGRectIsNull(overlap) || overlap.size.height<=1,@"Title and detail overlap");
        if ([cell.accessoryView isKindOfClass:UISwitch.class]) {
            UISwitch *toggle=(UISwitch *)cell.accessoryView;
            CGRect control=[toggle convertRect:toggle.bounds toView:cell];
            Check(!CGRectIntersectsRect(title,control) && !CGRectIntersectsRect(detail,control),
                  @"Text overlaps a switch");
            Check(toggle.accessibilityIdentifier.length && toggle.accessibilityLabel.length,
                  @"Unlabeled or unidentified switch");
        }
    }
}

static UITableViewCell *VisibleSwitch(UITableViewController *page, NSString *key) {
    for (UITableViewCell *cell in page.tableView.visibleCells) {
        if ([cell.accessoryView isKindOfClass:UISwitch.class] &&
            [cell.accessoryView.accessibilityIdentifier isEqual:key]) return cell;
    }
    return nil;
}

static void VerifyDetailFits(UITableViewCell *cell) {
    Check(cell!=nil,@"Expected a visible feature row");
    [cell layoutIfNeeded];
    UILabel *label=cell.detailTextLabel;
    CGFloat width=CGRectGetWidth(label.bounds);
    CGSize required=[label sizeThatFits:CGSizeMake(width,CGFLOAT_MAX)];
    Check(width>0 && required.height>0 && CGRectGetHeight(label.bounds)+1>=required.height,
          [NSString stringWithFormat:@"Truncated detail for %@: %.1f / %.1f",
                    cell.textLabel.text,CGRectGetHeight(label.bounds),required.height]);
}

static NSUInteger InterfaceReloadCount(void) {
    for (NSDictionary *page in [NMSettingsPageMetrics.shared snapshot]) {
        if ([page[@"page"] isEqual:@"interface"]) return [page[@"reload"][@"count"] unsignedIntegerValue];
    }
    return 0;
}

static NSInteger ReviewSection(UITableViewController *page, NSString *title) {
    for (NSInteger section=0;section<page.tableView.numberOfSections;section++)
        if ([[page tableView:page.tableView titleForHeaderInSection:section] isEqual:title]) return section;
    Check(NO,[NSString stringWithFormat:@"Missing review section %@",title]);
    return NSNotFound;
}

static void Select(UITableViewController *page, NSInteger section, NSInteger row) {
    NSIndexPath *path=[NSIndexPath indexPathForRow:row inSection:section];
    [page.tableView.delegate tableView:page.tableView didSelectRowAtIndexPath:path];
}

static UITableViewCell *ReviewCell(UITableViewController *controller, NSInteger row) {
    UITableView *table=controller.tableView;
    NSIndexPath *path=[NSIndexPath indexPathForRow:row inSection:0];
    [table layoutIfNeeded];
    if (![table cellForRowAtIndexPath:path]) {
        [table scrollToRowAtIndexPath:path atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
        [table layoutIfNeeded];
    }
    UITableViewCell *cell=[table cellForRowAtIndexPath:path];
    Check(cell!=nil,@"Expected a visible review or target row");
    return cell;
}

static void FilterResults(NMVisualReviewViewController *controller, NMVisualReviewFilter filter) {
    UISegmentedControl *selector=nil;
    for (UIView *view in controller.tableView.tableHeaderView.subviews) {
        if ([view isKindOfClass:UISegmentedControl.class] && [view.accessibilityIdentifier isEqual:@"review.filter"])
            selector=(UISegmentedControl *)view;
    }
    Check(selector && selector.numberOfSegments==3,@"Missing native outcome filter");
    selector.selectedSegmentIndex=filter;
    [selector sendActionsForControlEvents:UIControlEventValueChanged];
    [controller.tableView layoutIfNeeded];
}

static BOOL MarkTab(NSDictionary *entry, NSString *finding) {
    NSUInteger revision=[NMInterfaceVisualReviewSnapshot()[@"revision"] unsignedIntegerValue];
    return NMInterfaceVisualRecordFinding(finding,NMTabGlassID,[entry[@"generation"] unsignedIntegerValue],revision);
}

static void PressItem(UIBarButtonItem *item) {
    Check(item && item.target && item.action && item.enabled,@"Missing or disabled component action");
    Check([UIApplication.sharedApplication sendAction:item.action to:item.target from:item forEvent:nil],
          @"Component action could not be delivered");
}

static void ChangeObservation(UITableViewController *page, BOOL on) {
    [page.tableView layoutIfNeeded];
    UISwitch *toggle=(UISwitch *)VisibleSwitch(page,@"interface.runtime_observer").accessoryView;
    Check(toggle && toggle.on!=on,@"Observation switch not available or unexpected value");
    toggle.on=on;
    [toggle sendActionsForControlEvents:UIControlEventValueChanged];
    Check(NMFeatureIsEnabled(NMFeatureWithIdentifier(@"interface.runtime_observer"))==on,
          @"Inline switch did not use the registered preference");
}

static void Query(UITableViewController *page, NSString *term) {
    UISearchController *search=page.navigationItem.searchController;
    Check(search && search.active && search.searchResultsUpdater,@"Search not active");
    search.searchBar.text=term;
    [search.searchResultsUpdater updateSearchResultsForSearchController:search];
}

static void CheckSurfaceGroups(UITableViewController *page) {
    UITableView *table=page.tableView;
    Check(table.numberOfSections==3,@"Expected only bottom-bar workflow sections");
    NSArray *headers=@[@"预览与验证",@"底栏",@"底栏参数"];
    NSArray *counts=@[@2,@2,@1];
    for (NSUInteger i=0;i<headers.count;i++) {
        Check([[table.dataSource tableView:table titleForHeaderInSection:i] isEqual:headers[i]],
              @"Focused interface section order changed");
        Check([table numberOfRowsInSection:i]==[counts[i] integerValue],@"Experimental settings leaked into main glass panel");
    }
    NSIndexPath *path=[NSIndexPath indexPathForRow:0 inSection:1];
    UITableViewCell *cell=[table cellForRowAtIndexPath:path];
    Check([cell.accessoryView.accessibilityIdentifier isEqual:NMTabGlassID],@"Missing native bottom-bar switch");
    Check(![cell.detailTextLabel.text containsString:@"已关闭"],@"Simple off status should not duplicate the switch");
    VerifyDetailFits(cell);
}

static void Capture(UIWindow *window, NSString *name) {
    [window layoutIfNeeded];
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithBounds:window.bounds];
    NSData *png=[renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *context) {
        if (![window drawViewHierarchyInRect:window.bounds afterScreenUpdates:YES])
            [window.layer renderInContext:context.CGContext];
    }];
    Check(png.length>1024 && [png writeToURL:Document(name) atomically:YES],@"Cannot save settings capture");
}

static UIView *NamedChild(UIView *view, NSString *key) {
    if ([view.accessibilityIdentifier isEqual:key]) return view;
    for (UIView *child in view.subviews) {
        UIView *found=NamedChild(child,key);
        if (found) return found;
    }
    return nil;
}

static void SelectBarSurface(NMHomeBarStyleViewController *page, BOOL mini) {
    UISegmentedControl *surface=(id)NamedChild(page.view,@"NCMEnhance.style.surface");
    Check([surface isKindOfClass:UISegmentedControl.class] && surface.numberOfSegments==2 &&
          surface.accessibilityLabel.length,@"Missing surface selector");
    surface.selectedSegmentIndex=mini ? 1 : 0;
    [surface sendActionsForControlEvents:UIControlEventValueChanged];
    [page.tableView layoutIfNeeded];
    Check([page.tableView numberOfRowsInSection:1]==(mini ? 0 : 3) &&
          [[page tableView:page.tableView titleForHeaderInSection:0] containsString:mini ? @"播放条" : @"底栏"] &&
          [NamedChild(page.view,@"NCMEnhance.style.mode").accessibilityLabel containsString:mini ? @"播放条" : @"底栏"],
          @"Target switch did not scope the layout and accessibility labels");
}

static void ChangeStyle(NMHomeBarStyleViewController *page, NMHomeBarStyle style) {
    UISegmentedControl *renderers=(id)NamedChild(page.view,@"NCMEnhance.style.renderer");
    Check([renderers isKindOfClass:UISegmentedControl.class] && renderers.numberOfSegments==3 &&
          renderers.accessibilityLabel.length && renderers.selectedSegmentIndex==NMBarRendererAutomatic,
          @"Renderer controls missing, unlabeled or not reset");
    renderers.selectedSegmentIndex=style.renderer;
    [renderers sendActionsForControlEvents:UIControlEventValueChanged];
    SelectBarSurface(page,YES);
    Check(renderers.selectedSegmentIndex==NMBarRendererAutomatic,@"Tab renderer leaked into the mini player");
    renderers.selectedSegmentIndex=style.playbarRenderer;
    [renderers sendActionsForControlEvents:UIControlEventValueChanged];
    SelectBarSurface(page,NO);
    Check(renderers.selectedSegmentIndex==style.renderer,@"Player renderer displaced the tab draft");
    NSArray *keys=@[@"NCMEnhance.style.side",@"NCMEnhance.style.vertical",@"NCMEnhance.style.roundness"];
    NSInteger values[]={style.sideInset,style.verticalInset,style.roundness};
    for (NSUInteger i=0;i<keys.count;i++) {
        NSIndexPath *path=[NSIndexPath indexPathForRow:i inSection:1];
        UITableViewCell *cell=[page tableView:page.tableView cellForRowAtIndexPath:path];
        UISlider *slider=(id)NamedChild(cell,keys[i]);
        Check([slider isKindOfClass:UISlider.class] && slider.accessibilityLabel.length,
              @"Bar appearance control missing or unlabeled");
        slider.value=values[i];
        [slider sendActionsForControlEvents:UIControlEventValueChanged];
        Check(slider.accessibilityValue.length>0 && lroundf(slider.value)==values[i],
              @"Wrong adjustment or missing accessibility value");
    }
    [page.view layoutIfNeeded];
}

// Keep a forced-native control in the same process as the automatic
// and compatibility cases. A fallback cannot satisfy the glass checks.
static NMHomeBarStyle FixtureStyle(void) {
    return (NMHomeBarStyle){19,7,65,NMBarMaterialStandard,NMBarRendererNative,
                                    NMBarMaterialStandard,NMBarRendererNative};
}

static NMHomeBarStyle RenderStyle(NMBarRenderer renderer, NMBarMaterialMode mode) {
    NMHomeBarStyle style=FixtureStyle();
    style.renderer=renderer;
    style.playbarRenderer=renderer;
    style.mode=mode;
    return style;
}

static NMHomeBarStyle PlaybarStyle(NMBarMaterialMode mode, NMBarRenderer renderer) {
    NMHomeBarStyle style=RenderStyle(NMBarRendererCompatible,NMBarMaterialClear);
    style.playbarMode=mode;
    style.playbarRenderer=renderer;
    return style;
}

static BOOL ExpectAutomaticGlass(void) {
    if (@available(iOS 26.0, *)) {
        return __IPHONE_OS_VERSION_MAX_ALLOWED>=260000 && NSClassFromString(@"UIGlassEffect") &&
            !UIAccessibilityIsReduceTransparencyEnabled() &&
            ![[NSBundle.mainBundle objectForInfoDictionaryKey:@"UIDesignRequiresCompatibility"] boolValue] &&
            MTLCreateSystemDefaultDevice()!=nil;
    }
    return NO;
}

static void CheckStyleLayout(UIVisualEffectView *material, CGRect bounds, CGFloat safe, NMHomeBarStyle style) {
    NMHomeBarLayout expected=NMHomeBarLayoutForBounds(bounds,safe,style);
    CGRect frame=material.frame;
    Check(material.effect && !material.userInteractionEnabled && !material.hidden &&
          fabs(CGRectGetMinX(frame)-CGRectGetMinX(expected.frame))<0.51 &&
          fabs(CGRectGetMinY(frame)-CGRectGetMinY(expected.frame))<0.51 &&
          fabs(CGRectGetWidth(frame)-CGRectGetWidth(expected.frame))<0.51 &&
          fabs(CGRectGetHeight(frame)-CGRectGetHeight(expected.frame))<0.51 &&
          fabs(material.layer.cornerRadius-expected.radius)<0.1,@"Saved and displayed material geometry disagree");
}

// A compositor screenshot of this disposable test app is returned by
// simctl. Crop in top-left image coordinates before drawing into an sRGB
// bitmap so the average is independent of the drawing context's Y axis.
static NSArray<NSNumber *> *AverageRGB(CGImageRef image, CGRect rect) {
    CGImageRef patch=CGImageCreateWithImageInRect(image,CGRectIntegral(rect));
    Check(patch!=NULL,@"Invalid screenshot region");
    size_t width=CGImageGetWidth(patch), height=CGImageGetHeight(patch);
    CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef buffer=CGBitmapContextCreate(NULL,width,height,8,4*width,space,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (!buffer) {
        CGImageRelease(patch);
        Check(NO,@"Cannot sample screenshot");
        return nil;
    }
    CGContextDrawImage(buffer,CGRectMake(0,0,width,height),patch);
    CGImageRelease(patch);
    const unsigned char *pixels=CGBitmapContextGetData(buffer);
    NSUInteger sum[3]={0};
    for (size_t i=0;i<width*height;i++)
        for (NSUInteger c=0;c<3;c++) sum[c]+=pixels[i*4+c];
    CGContextRelease(buffer);
    NSUInteger n=width*height;
    return @[@((sum[0]+n/2)/n),@((sum[1]+n/2)/n),@((sum[2]+n/2)/n)];
}

static NSArray *SampleStrip(CGImageRef image, UIWindow *window, UIVisualEffectView *surface, BOOL mini) {
    Check(surface.window==window && surface.effect!=nil,@"Cannot sample a detached material");
    CGFloat width=CGRectGetWidth(window.bounds);
    CGFloat scale=CGImageGetWidth(image)/width;
    Check(scale>=1 && scale<=5 && fabs(CGImageGetHeight(image)-scale*CGRectGetHeight(window.bounds))<1,
          @"Screenshot and fixture window sizes disagree");
    CGRect visible=[surface convertRect:surface.bounds toView:window];
    NSMutableArray *samples=[NSMutableArray array];
    // Between tab buttons, or between the track label and play button.
    for (NSInteger i=0;i<3;i++) {
        CGFloat x=width*(mini ? 0.42+0.15*i : 0.25+0.25*i);
        CGRect rect=CGRectMake(x-6,CGRectGetMidY(visible)-4,12,8);
        Check(CGRectContainsRect(visible,rect),@"Sample extends past the material");
        [samples addObject:AverageRGB(image,CGRectApplyAffineTransform(rect,CGAffineTransformMakeScale(scale,scale)))];
    }
    return samples;
}

@class NMVisualTestApp;
// The stage array is owned by the delegate. Pass the delegate only while
// executing a stage rather than capturing it in every stored block.
typedef void (^NMStage)(NMVisualTestApp *app);

@interface NMVisualTestApp : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) NMFixtureTabBar *tab;
@property(nonatomic,strong) NMHomeTabbarView *homeBar;
@property(nonatomic,strong) NMTabBarPlayingMediaView *hostMini;
@property(nonatomic,strong) NMTabBarPlayingMediaFloatingView *floatingMini;
@property(nonatomic,strong) NMPlayView *hostPlayer;
@property(nonatomic,strong) NMTabBarMediaSongView *songContent;
@property(nonatomic,strong) UITableView *settingsList;
@property(nonatomic,strong) UICollectionView *settingsCollection;
@property(nonatomic,strong) NMFixturePlayBar *bar;
@property(nonatomic,strong) NMFixturePlayer *player;
@property(nonatomic,copy) NSDictionary *beforeReview;
@property(nonatomic,copy) NSDictionary *layoutBurst;
@property(nonatomic,strong) NMOtherTabBar *unapproved;
@property(nonatomic,strong) UIButton *button;
@property(nonatomic,strong) UINavigationController *navigation;
@property(nonatomic,strong) NSMutableArray<NSDictionary *> *stages;
@property(nonatomic,strong) NSMutableArray<NSString *> *passed;
@property(nonatomic,copy) NSDictionary *beforePreview;
@property(nonatomic,strong) NMVisualPreviewSelection *choice;
@property(nonatomic,copy) NSDictionary *trialSettings;
@property(nonatomic) NSUInteger stoppedGeneration;
@property(nonatomic) NSUInteger taps;
@property(nonatomic) NSUInteger reloadBaseline;
@property(nonatomic) CGFloat normalFontSize;
@property(nonatomic) BOOL started;
@property(nonatomic) NSTimeInterval previewStarted;
@property(nonatomic) NSTimeInterval deadlineObserved;
@property(nonatomic) BOOL glassOnly;
@property(nonatomic,copy) NSDictionary *barEvidence;
@property(nonatomic,copy) NSDictionary *automaticEvidence;
@property(nonatomic,strong) NSMutableDictionary *displaySamples;
@property(nonatomic,strong) UIVisualEffectView *originalMaterial;
@property(nonatomic,strong) UIVisualEffectView *originalPlaybar;
@property(nonatomic,strong) UIView *playbarBacking;
@property(nonatomic,copy) NSString *waitingForDisplay;
@property(nonatomic) NSTimeInterval displayDeadline;
@property(nonatomic,assign) Class expectedController;
@property(nonatomic) NSUInteger expectedDepth;
@property(nonatomic) BOOL expectedSearch;
@property(nonatomic) NSTimeInterval transitionStart;
@property(nonatomic,strong) NSMutableDictionary *navigationChecks;
@end

@implementation NMVisualTestApp
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController=[UIViewController new];
    self.window.rootViewController.view.backgroundColor=UIColor.systemBackgroundColor;
    [self.window makeKeyAndVisible];
    app.idleTimerDisabled=YES;
    return YES;
}

- (void)tapped {
    self.taps++;
}

- (void)add:(NSString *)name delay:(NSTimeInterval)delay check:(NMStage)block {
    [self.stages addObject:@{@"name":name,@"delay":@(delay),@"block":[block copy]}];
}

- (void)complete:(NSString *)stage error:(NSString *)failure {
    Emit(@"result.json",@{@"status":failure ? @"failed" : @"passed",
        @"checks":@(checks),@"passed":[self.passed copy],@"stage":stage,@"error":failure ?: @"",
        @"systemVersion":UIDevice.currentDevice.systemVersion,
        @"timeoutCheckedAfterSeconds":@(self.deadlineObserved),
        @"layoutBurst":self.layoutBurst ?: @{},
        @"navigationChecks":self.navigationChecks ?: @{},
        @"glassOnly":@(self.glassOnly), @"barEvidence":self.barEvidence ?: @{},
        @"automaticEvidence":self.automaticEvidence ?: @{},@"displaySamples":self.displaySamples ?: @{},
        @"scope":@"standalone UIKit fixtures, not the music app"});
    [self.stages removeAllObjects];
}

// Only the signed, disposable test fixture participates in this handshake.
// UIKit's offscreen drawing can flatten a compositor effect into a solid
// fill. Keep the live window still while simctl reads the actual display.
- (void)requestDisplay:(NSString *)name {
    if (![NSProcessInfo.processInfo.arguments containsObject:@"--nm-display"]) return;
    self.waitingForDisplay=name;
    self.displayDeadline=NSProcessInfo.processInfo.systemUptime+30;
    Emit(@"display.json",@{@"name":name});
}

// Hosted simulators can still be in a push or search dismissal when a
// fixed delay expires. Wait on the actual destination, without retrying
// any tap, replaying a stage or forcing the navigation stack into place.
- (void)expectController:(Class)controller depth:(NSUInteger)depth search:(BOOL)search {
    Check(!self.expectedController && controller && depth,@"Overlapping navigation expectations");
    self.expectedController=controller;
    self.expectedDepth=depth;
    self.expectedSearch=search;
    self.transitionStart=NSProcessInfo.processInfo.systemUptime;
}

- (BOOL)navigationSettled {
    if (!self.expectedController) return YES;
    UINavigationController *nav=self.navigation;
    UIViewController *home=nav.viewControllers.firstObject, *top=nav.topViewController;
    UISearchController *search=home.navigationItem.searchController;
    NSTimeInterval elapsed=NSProcessInfo.processInfo.systemUptime-self.transitionStart;
    NSString *stage=self.passed.lastObject ?: @"navigation";
    BOOL searchReady=self.expectedSearch
        ? search.active && !search.isBeingPresented && !search.isBeingDismissed && !search.transitionCoordinator
        : !search.active && !home.presentedViewController && !top.presentedViewController;
    BOOL ready=elapsed>=0.05 && nav.viewControllers.count==self.expectedDepth && [top isKindOfClass:self.expectedController] &&
        top.viewIfLoaded.window==self.window && !nav.transitionCoordinator && !top.transitionCoordinator &&
        !top.isMovingToParentViewController && !top.isMovingFromParentViewController && searchReady;
    if (elapsed>=8.0) {
        NSString *message=[NSString stringWithFormat:
            @"Transition timed out after %@. Expected %@ (%lu), saw %@ (%lu), search=%d, presented=%@",
            stage,NSStringFromClass(self.expectedController),(unsigned long)self.expectedDepth,
            NSStringFromClass(top.class),(unsigned long)nav.viewControllers.count,search.active,
            NSStringFromClass(home.presentedViewController.class)];
        @try { Capture(self.window,@"failed-stage.png"); }
        @catch (NSException *error) { NSLog(@"Capture failed: %@",error.name); }
        [self complete:stage error:message];
        return NO;
    }
    if (!ready) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,50*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            [self next];
        });
        return NO;
    }
    if (!self.navigationChecks) self.navigationChecks=[NSMutableDictionary dictionary];
    self.navigationChecks[stage]=@{@"controller":NSStringFromClass(top.class),
        @"depth":@(nav.viewControllers.count),@"search":@(search.active),@"seconds":@(elapsed)};
    self.expectedController=Nil;
    return YES;
}

- (void)next {
    if (![self navigationSettled]) return;
    if (self.waitingForDisplay) {
        NSString *ack=[self.waitingForDisplay stringByAppendingString:@".captured"];
        if (![NSFileManager.defaultManager fileExistsAtPath:Document(ack).path]) {
            if (NSProcessInfo.processInfo.systemUptime>=self.displayDeadline) {
                [self complete:self.waitingForDisplay error:@"Simulator display capture timed out"];
                return;
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                [self next];
            });
            return;
        }
        @try {
            @autoreleasepool {
                UIImage *screen=[UIImage imageWithData:[NSData dataWithContentsOfURL:Document(ack)]];
                Check(screen.CGImage!=NULL && screen.imageOrientation==UIImageOrientationUp,@"Invalid simulator PNG");
                if (!self.displaySamples) self.displaySamples=[NSMutableDictionary dictionary];
                self.displaySamples[self.waitingForDisplay]=@{
                    @"tab":SampleStrip(screen.CGImage,self.window,Material(self.homeBar),NO),
                    @"playbar":SampleStrip(screen.CGImage,self.window,Material(self.bar),YES)};
            }
        } @catch (NSException *exception) {
            [self complete:self.waitingForDisplay error:exception.reason ?: exception.name];
            return;
        }
        self.waitingForDisplay=nil;
    }
    if (!self.stages.count) {
        [self complete:@"finished" error:nil];
        return;
    }
    NSDictionary *stage=self.stages.firstObject;
    [self.stages removeObjectAtIndex:0];
    NSString *name=stage[@"name"];
    Emit(@"progress.json",@{@"stage":name});
    int64_t delay=(int64_t)([stage[@"delay"] doubleValue]*NSEC_PER_SEC);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,delay),dispatch_get_main_queue(),^{
        @try {
            NMStage block=stage[@"block"];
            block(self);
            [self.passed addObject:name];
            [self next];
        } @catch (NSException *exception) {
            // This is a disposable test app containing only synthetic UI.
            // Preserve the original assertion even if screenshotting fails.
            @try { Capture(self.window,@"failed-stage.png"); }
            @catch (NSException *captureError) { NSLog(@"Capture failed: %@",captureError.name); }
            [self complete:name error:exception.reason ?: exception.name];
        }
    });
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    if (self.started) return;
    self.started=YES;
    self.stages=[NSMutableArray array];
    self.passed=[NSMutableArray array];
    self.glassOnly=[NSProcessInfo.processInfo.arguments containsObject:@"--nm-native-glass"];
    if (self.glassOnly) {
        [self planBarAppearance];
        [self next];
        return;
    }
    [self planSurfaces];
    [self planPreviews];
    [self planReviewFixtures];
    [self planSettings];
    [self planReviewUI];
    [self planPluginNavigation];
    [self planComponentVerification];
    [self planTargetedPreviews];
    [self planScopedReviews];
    [self planNativeSurfaces];
    [self planStrongGlass];
    [self planBarAppearance];
    [self next];
}

- (void)planSurfaces {
    [self add:@"default-off and explicit approval" delay:0.3 check:^(NMVisualTestApp *app) {
        Check(UIApplication.sharedApplication.applicationState==UIApplicationStateActive,@"Simulator not foregrounded");
        for (NMFeatureDescriptor *feature in NMAllFeatures())
            Check(!NMFeatureIsEnabled(feature),@"Fresh install should have no enabled switches");
        Check(!NMInterfaceVerificationSnapshot().count,@"Test container not clean");
        Check(!NMInterfaceVisualPreviewStart(NMTabGlassID,0),@"Unapproved preview started");
        Set(@"interface.runtime_observer",YES);
        app.tab=[[NMFixtureTabBar alloc] initWithFrame:CGRectMake(16,110,320,80)];
        app.tab.clipsToBounds=YES;
        app.tab.layer.cornerRadius=7;
        app.tab.layer.cornerCurve=kCACornerCurveCircular;
        app.tab.layer.shadowColor=UIColor.redColor.CGColor;
        app.tab.layer.shadowOpacity=0.33f;
        app.tab.layer.shadowRadius=4;
        app.tab.layer.shadowOffset=CGSizeMake(2,3);
        app.button=[UIButton buttonWithType:UIButtonTypeSystem];
        app.button.frame=CGRectMake(8,8,110,44);
        [app.button setTitle:@"Test control" forState:UIControlStateNormal];
        [app.button addTarget:app action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        [app.tab addSubview:app.button];
        app.bar=[[NMFixturePlayBar alloc] initWithFrame:CGRectMake(16,240,320,60)];
        app.unapproved=[[NMOtherTabBar alloc] initWithFrame:CGRectMake(16,330,320,60)];
        UIView *root=app.window.rootViewController.view;
        [root addSubview:app.tab];
        [root addSubview:app.bar];
        [root addSubview:app.unapproved];
        Set(NMTabGlassID,YES);
        NMInterfaceVisualAdapterApply(app.tab);
        Check(!Material(app.tab),@"A switch must not substitute for approval");
        Set(NMTabGlassID,NO);
        NMInterfaceVerificationRecord(NSStringFromClass(app.tab.class),@"tab",YES,@"simulator fixture");
        NMInterfaceVerificationRecord(NSStringFromClass(app.bar.class),@"playbar",YES,@"simulator fixture");
        Set(@"interface.runtime_observer",NO);
    }];

    [self add:@"approved standby and coalesced edits" delay:0.05 check:^(NMVisualTestApp *app) {
        Check([Live(NMTabGlassID)[@"attached"] isEqual:@1] && [Live(NMPlaybarGlassID)[@"attached"] isEqual:@1],
              @"Previously observed fixtures should be in standby");
        Set(NMTabGlassID,YES);
        Set(NMTabGlassID,NO);
        Set(NMTabGlassID,YES);
        Set(NMTabShadowID,YES);
        Set(@"interface.verified_visual_adapter",YES);
    }];

    [self add:@"touch delivery, clipping and 256 stable layouts" delay:0.05 check:^(NMVisualTestApp *app) {
        UIVisualEffectView *material=Material(app.tab);
        Check(material && material.effect && !material.userInteractionEnabled,@"No noninteractive tab material");
        Check(material.accessibilityElementsHidden,@"Material should not appear in the accessibility tree");
        Check(app.tab.materialInsertions==1,@"Multiple insertions from a single batch");
        Check(!Material(app.bar) && !Material(app.unapproved),@"Effect escaped its authorized role");
        Check(app.tab.clipsToBounds && app.tab.layer.cornerRadius>7,@"Lost native clipping or missing radius");
        Check(app.tab.layer.shadowOpacity==0.12f,@"Tab shadow not applied");
        UIView *hit=[app.tab hitTest:app.button.center withEvent:nil];
        Check(hit==app.button,@"Material intercepts the original tap target");
        [app.button sendActionsForControlEvents:UIControlEventTouchUpInside];
        Check(app.taps==1,@"Control handler not called exactly once");
        NSDictionary *initial=NMInterfaceVisualAdapterSnapshot();
        NSUInteger before=[initial[@"stablePasses"] unsignedIntegerValue];
        Relayout(app.tab,256);
        Check(Material(app.tab)==material && app.tab.materialInsertions==1,@"Stable layout churned material");
        NSDictionary *finalState=NMInterfaceVisualAdapterSnapshot();
        NSUInteger after=[finalState[@"stablePasses"] unsignedIntegerValue];
        NSUInteger reused=[finalState[@"reusedLayouts"] unsignedIntegerValue]-
            [initial[@"reusedLayouts"] unsignedIntegerValue];
        NSUInteger full=[finalState[@"policyChecks"] unsignedIntegerValue]-
            [initial[@"policyChecks"] unsignedIntegerValue];
        app.layoutBurst=@{@"requested":@256,@"stable":@(after-before),@"reused":@(reused),
                          @"policyChecks":@(full)};
        Check(after>=before+256,@"Unchanged layouts missed the stable path");
        Check(reused>=255 && full<=1,@"Repeated layouts re-read policy within one main-queue turn");
        app.tab.frame=CGRectMake(16,110,119,80);
        Relayout(app.tab,1);
        Check(!Material(app.tab) && [Live(NMTabGlassID)[@"sizeBlocked"] isEqual:@1],@"Narrow tab must defer material");
        app.tab.frame=CGRectMake(16,110,315,77);
        Relayout(app.tab,1);
        Check(Material(app.tab) && CGRectEqualToRect(Material(app.tab).frame,app.tab.bounds),@"Resize did not recover");
        Check([Live(NMTabGlassID)[@"paused"] isEqual:@0],@"Geometry change is not a conflict");
    }];

    [self add:@"external material removal and independent shadows" delay:0.05 check:^(NMVisualTestApp *app) {
        NMInterfaceVisualAdapterApply(app.tab);
        NMInterfaceVisualAdapterRefresh(app.tab);
        NSUInteger inserted=app.tab.materialInsertions;
        [Material(app.tab) removeFromSuperview];
        Relayout(app.tab,256);
        Check(!Material(app.tab) && app.tab.materialInsertions==inserted,@"Adapter fought a removed material");
        Check([Live(NMTabGlassID)[@"paused"] isEqual:@1],@"Missing glass conflict");
        Check([Live(NMTabShadowID)[@"mounted"] isEqual:@1],@"Glass conflict removed an independent shadow");
        Set(NMPlaybarGlassID,YES);
    }];

    [self add:@"native layer edits survive restoration" delay:0.05 check:^(NMVisualTestApp *app) {
        Check(Material(app.bar) && !Material(app.tab),@"An unrelated edit rearmed a paused tab");
        app.tab.layer.cornerRadius=9;
        app.tab.layer.shadowOpacity=0.42f;
        Relayout(app.tab,64);
        Check(app.tab.layer.cornerRadius==9 && app.tab.layer.shadowOpacity==0.42f,@"Page values overwritten");
        Check([Live(NMTabShadowID)[@"paused"] isEqual:@1],@"Missing shadow conflict");
        Check([Live(@"interface.verified_visual_adapter")[@"paused"] isEqual:@1],@"Missing corner conflict");
        Check(app.tab.layer.shadowRadius==4 && CGSizeEqualToSize(app.tab.layer.shadowOffset,CGSizeMake(2,3)) &&
              CGColorEqualToColor(app.tab.layer.shadowColor,UIColor.redColor.CGColor),@"Untouched shadow fields not restored");
        Set(NMTabGlassID,NO);
        Set(NMTabShadowID,NO);
        Set(NMPlaybarGlassID,NO);
        Set(@"interface.verified_visual_adapter",NO);
    }];

    [self add:@"explicit rearm and synchronous insertion veto" delay:0.05 check:^(NMVisualTestApp *app) {
        Check(app.tab.layer.cornerRadius==9 && app.tab.layer.shadowOpacity==0.42f &&
              app.tab.clipsToBounds,@"Disable undid a native edit");
        Check(!Material(app.tab) && !Material(app.bar),@"Material remained after disable");
        Set(NMTabGlassID,YES);
        Set(NMPlaybarShadowID,YES);
    }];

    [self add:@"veto is scoped to one instance" delay:0.05 check:^(NMVisualTestApp *app) {
        Check(Material(app.tab)!=nil,@"Off and on failed to rearm");
        NMFixtureTabBar *reject=[[NMFixtureTabBar alloc] initWithFrame:CGRectMake(10,440,300,60)];
        reject.rejectMaterial=YES;
        [app.window.rootViewController.view addSubview:reject];
        Relayout(reject,128);
        Check(reject.materialInsertions==1 && !Material(reject),@"Synchronous rejection retried");
        Check([Live(NMTabGlassID)[@"mounted"] isEqual:@1] && [Live(NMTabGlassID)[@"paused"] isEqual:@1],
              @"Siblings should have independent state");
        [reject removeFromSuperview];
        Check([Live(NMTabGlassID)[@"paused"] isEqual:@0],@"Detached view still reported paused");
    }];
}

- (void)planPreviews {
    [self add:@"in-turn switch edits and verification revocation" delay:0.05 check:^(NMVisualTestApp *app) {
        NMOtherTabBar *other=app.unapproved;
        NMInterfaceVerificationRecord(NSStringFromClass(other.class),@"tab",YES,@"temporary test target");
        NMInterfaceVisualAdapterApply(other);
        UIVisualEffectView *material=Material(other);
        Check(material && other.layer.shadowOpacity==0,@"Bad baseline for policy invalidation");
        NMInterfaceVisualAdapterRefresh(other);
        Set(NMTabShadowID,YES);
        NMInterfaceVisualAdapterRefresh(other);
        Check(other.layer.shadowOpacity==0.12f && Material(other)==material,@"Cached off ignored synchronous enable");
        Set(NMTabShadowID,NO);
        NMInterfaceVisualAdapterRefresh(other);
        Check(other.layer.shadowOpacity==0 && Material(other)==material,@"Coalesced edit ignored synchronous disable");
        NMInterfaceVerificationRecord(NSStringFromClass(other.class),@"tab",NO,@"synchronous revoke");
        NMInterfaceVisualAdapterRefresh(other);
        Check(!Material(other) && other.layer.shadowOpacity==0,@"Revoked view reused its previous authorization");
        Check(Material(app.tab)!=nil,@"Revocation affected an unrelated class");
    }];

    [self add:@"layout reuse expires on the next main-queue turn" delay:0.08 check:^(NMVisualTestApp *app) {
        // Force a known baseline, then do not issue a layout in between the
        // refresh and the queued assertion in the next stage.
        NMInterfaceVisualAdapterApply(app.tab);
        NSUInteger before=[NMInterfaceVisualAdapterSnapshot()[@"reusedLayouts"] unsignedIntegerValue];
        NMInterfaceVisualAdapterRefresh(app.tab);
        Check([NMInterfaceVisualAdapterSnapshot()[@"reusedLayouts"] unsignedIntegerValue]==before+1,
              @"A stable in-turn refresh should reuse the validation");
    }];

    [self add:@"preview starts without writing saved switches" delay:0.05 check:^(NMVisualTestApp *app) {
        app.beforePreview=Saved();
        NSUInteger before=[NMInterfaceVisualAdapterSnapshot()[@"policyChecks"] unsignedIntegerValue];
        NMInterfaceVisualAdapterRefresh(app.tab);
        Check([NMInterfaceVisualAdapterSnapshot()[@"policyChecks"] unsignedIntegerValue]==before+1,
              @"Validation persisted across main-queue turns");
        Check(NMInterfaceVisualPreviewStart(NMPlaybarGlassID,Generation()),@"Cannot start approved preview");
        app.stoppedGeneration=Generation();
        NMInterfaceVisualAdapterRefresh(app.tab);
        Check(!Material(app.tab),@"Prior layout suppressed preview isolation at start");
        Check(!NMInterfaceVisualPreviewStart(NMTabGlassID,Generation()),@"Overlapping previews accepted");
    }];

    [self add:@"preview isolation and manual stop" delay:0.05 check:^(NMVisualTestApp *app) {
        Check(Material(app.bar) && !Material(app.tab),@"Expected only the playbar material");
        Check([Live(NMPlaybarShadowID)[@"mounted"] isEqual:@0],@"Saved shadow should be masked");
        Check([app.beforePreview isEqual:Saved()],@"Preview changed saved preferences");
        Check([NMInterfaceVisualPreviewSnapshot()[@"evidence"] isEqual:@"mounted"],@"Missing live preview evidence");
        NMInterfaceVisualAdapterRefresh(app.bar);
        Check(NMInterfaceVisualPreviewStop(app.stoppedGeneration),@"Manual stop failed");
        NMInterfaceVisualAdapterRefresh(app.bar);
        Check(!Material(app.bar) && app.bar.layer.shadowOpacity==0.12f,@"Stale layout after preview stop");
    }];

    [self add:@"restored state and stale stop token" delay:0.05 check:^(NMVisualTestApp *app) {
        Check(Material(app.tab) && !Material(app.bar) && [Live(NMPlaybarShadowID)[@"mounted"] isEqual:@1],
              @"Saved effects not restored after manual stop");
        Check(NMInterfaceVisualPreviewStart(NMPlaybarGlassID,Generation()),@"Cannot restart preview");
        Check(!NMInterfaceVisualPreviewStop(app.stoppedGeneration),@"Old menu stopped a new preview");
    }];

    [self add:@"lost preview material and background notification" delay:0.05 check:^(NMVisualTestApp *app) {
        [Material(app.bar) removeFromSuperview];
        Relayout(app.bar,16);
        Check([NMInterfaceVisualPreviewSnapshot()[@"interrupted"] boolValue],@"Preview missed material loss");
        Check(!Material(app.bar),@"Preview must not reinstall a removed material");
        // This is a synthetic notification inside the fixture app, not an
        // assertion about process suspension on an actual user's device.
        [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification
                                                          object:UIApplication.sharedApplication];
    }];

    [self add:@"background cleanup and verification change" delay:0.1 check:^(NMVisualTestApp *app) {
        Check([NMInterfaceVisualPreviewSnapshot()[@"endReason"] isEqual:@"background"],@"Background did not end the preview");
        Check(Material(app.tab) && !Material(app.bar),@"Background path did not restore saved visuals");
        Check([app.beforePreview isEqual:Saved()],@"Restoration mutated saved choices");
        Check(NMInterfaceVisualPreviewStart(NMTabGlassID,Generation()),@"Cannot start revocation fixture");
        NMInterfaceVerificationRecord(NSStringFromClass(app.tab.class),@"tab",NO,@"simulated revocation");
    }];

    [self add:@"revocation and detach" delay:0.05 check:^(NMVisualTestApp *app) {
        Check([NMInterfaceVisualPreviewSnapshot()[@"endReason"] isEqual:@"verification"],@"Revocation left preview running");
        Check(!Material(app.tab),@"Revoked material still present");
        Check(!NMInterfaceVisualPreviewStart(NMTabGlassID,Generation()),@"Revoked target preview accepted");
        [app.bar removeFromSuperview];
        Check(app.bar.layer.shadowOpacity==0 && ![Live(NMPlaybarShadowID)[@"attached"] unsignedIntegerValue],
              @"Detach retained a style or stale membership");
        [app.window.rootViewController.view addSubview:app.bar];
        Check(app.bar.layer.shadowOpacity==0.12f,@"Reattach did not reapply an approved saved shadow");
        Check(NMInterfaceVisualPreviewStart(NMPlaybarGlassID,Generation()),@"Cannot start settings-change fixture");
        Set(NMPlaybarShadowID,NO);
        Set(NMTabGlassID,NO);
    }];

    [self add:@"visual edit cancels preview" delay:0.05 check:^(NMVisualTestApp *app) {
        Check([NMInterfaceVisualPreviewSnapshot()[@"endReason"] isEqual:@"settings"],@"Saved edit failed to end preview");
        Check(!Material(app.bar) && app.bar.layer.shadowOpacity==0,@"Old preview overwrote a new edit");
        app.beforePreview=Saved();
        Check(NMInterfaceVisualPreviewStart(NMPlaybarGlassID,Generation()),@"Start end-of-test conflict check");
    }];

    [self add:@"material removed immediately before stop without layout" delay:0.1 check:^(NMVisualTestApp *app) {
        UIVisualEffectView *material=Material(app.bar);
        Check(material!=nil,@"Expected test material before removal");
        [material removeFromSuperview];
        Check(NMInterfaceVisualPreviewStop(Generation()),@"Stop after external removal");
        NSDictionary *review=NMInterfaceVisualReviewSnapshot();
        NSDictionary *entry=review[@"records"][NMPlaybarGlassID];
        Check([entry[@"evidence"] isEqual:@"mounted"] && [entry[@"interrupted"] boolValue],
              @"Missed last-moment material loss");
        NSUInteger revision=[review[@"revision"] unsignedIntegerValue];
        Check(!NMInterfaceVisualRecordFinding(NMVisualFindingNormal,NMPlaybarGlassID,Generation(),revision),
              @"Interrupted result accepted a positive finding");
        Check(NMInterfaceVisualRecordFinding(@"invisible",NMPlaybarGlassID,Generation(),revision),
              @"Manual problem missing");
        Check(!NMInterfaceVisualClearReviews(revision),@"Stale delete erased the new finding");
    }];

    [self add:@"fresh retest begins real deadline" delay:0.05 check:^(NMVisualTestApp *app) {
        app.previewStarted=NSProcessInfo.processInfo.systemUptime;
        Check(NMInterfaceVisualPreviewStart(NMPlaybarGlassID,Generation()),@"Deadline fixture not started");
    }];

    [self add:@"timed material present" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(Material(app.bar)!=nil,@"Timed material never appeared");
        NSDictionary *review=NMInterfaceVisualReviewSnapshot();
        Check(!review[@"records"][NMPlaybarGlassID] && review[@"records"][NMTabGlassID],
              @"Retest should replace only the selected item");
    }];

    [self add:@"real 60-second timer, without a preview controller" delay:61.5 check:^(NMVisualTestApp *app) {
        app.deadlineObserved=NSProcessInfo.processInfo.systemUptime-app.previewStarted;
        // Inspect UIKit before asking for a snapshot, which itself can expire
        // an overdue session. No accelerated clock or timer substitution.
        Check(!Material(app.bar),@"Real timer did not remove the material");
        NSDictionary *state=NMInterfaceVisualPreviewSnapshot();
        Check(app.deadlineObserved>=60 && [state[@"endReason"] isEqual:@"timeout"] &&
              ![state[@"active"] boolValue],@"Incorrect deadline result");
        Check([app.beforePreview isEqual:Saved()],@"Timeout changed saved switches");
        [app.tab removeFromSuperview];
        [app.bar removeFromSuperview];
        [app.unapproved removeFromSuperview];
    }];
}

- (void)planReviewFixtures {
    [self add:@"complete the other four independent effects" delay:0.1 check:^(NMVisualTestApp *app) {
        NMInterfaceVerificationRecord(NSStringFromClass(app.tab.class),@"tab",YES,@"simulator fixture");
        NMInterfaceVerificationRecord(NSStringFromClass(NMFixturePlayer.class),@"player",YES,@"simulator fixture");
        app.player=[[NMFixturePlayer alloc] initWithFrame:CGRectMake(16,400,320,280)];
        UIView *root=app.window.rootViewController.view;
        [root addSubview:app.tab];
        [root addSubview:app.bar];
        [root addSubview:app.player];
        Check([NMInterfaceVisualReviewSnapshot()[@"records"] count]==2,@"Missing separate tab and playbar tests");
    }];

    for (NSString *key in @[@"interface.verified_visual_adapter",NMTabShadowID,
                             NMPlaybarShadowID,@"interface.player_softening"]) {
        [self add:[@"start " stringByAppendingString:key] delay:0.06 check:^(NMVisualTestApp *app) {
            Check(NMInterfaceVisualPreviewStart(key,Generation()),@"Additional fixture did not start");
        }];
        [self add:[@"verify isolated mount " stringByAppendingString:key] delay:0.06 check:^(NMVisualTestApp *app) {
            NSDictionary *live=NMInterfaceVisualAdapterSnapshot()[@"liveByFeature"];
            for (NSString *other in NMVisualReviewIdentifiers()) {
                BOOL mounted=[live[other][@"mounted"] unsignedIntegerValue]>0;
                Check(mounted==[key isEqual:other],@"Unexpected sibling effect during isolated test");
            }
            Check(NMInterfaceVisualPreviewStop(Generation()),@"Could not finish additional trial");
            NSDictionary *entry=NMInterfaceVisualReviewSnapshot()[@"records"][key];
            Check([entry[@"finding"] isEqual:NMVisualFindingPending] && [entry[@"evidence"] isEqual:@"mounted"],
                  @"Mount must not silently pass visual acceptance");
        }];
    }
    [self add:@"bounded review book and independent restoration" delay:0.08 check:^(NMVisualTestApp *app) {
        NSDictionary *review=NMInterfaceVisualReviewSnapshot();
        Check([review[@"records"] count]==6,@"Expected a separate record per effect");
        Check([app.beforePreview isEqual:Saved()],@"Preview series changed saved values");
        Check(!Material(app.tab) && !Material(app.bar) && !Material(app.player),@"Residual glass after tests");
        Check(app.tab.layer.shadowOpacity==0.42f && app.tab.layer.cornerRadius==9 &&
              app.bar.layer.shadowOpacity==0 && app.player.layer.cornerRadius==0,@"Native layer values changed");
        [app.tab removeFromSuperview];
        [app.bar removeFromSuperview];
        [app.player removeFromSuperview];
        app.beforeReview=NMInterfaceVerificationSnapshot();
    }];
}

- (void)planSettings {
    [self add:@"plugin home navigation" delay:0.05 check:^(NMVisualTestApp *app) {
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleLight;
        NMEnhanceSettingsController *home=[[NMEnhanceSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        app.navigation=[[UINavigationController alloc] initWithRootViewController:home];
        app.window.rootViewController=app.navigation;
        [app.window makeKeyAndVisible];
    }];
    [self add:@"open interface from the real table delegate" delay:0.4 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *home=(id)app.navigation.topViewController;
        VerifyRows(home,3);
        Check(!home.tableView.tableHeaderView && !home.title.length,@"Duplicate plugin title header");
        Check(home.tableView.style==UITableViewStylePlain,@"Plugin must use an unrounded native list");
        NMPanelTableController *legacy=[[NMPanelTableController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        legacy.nm_themeDraft=@{@"enabled":@YES,@"radius":@28,@"material":@0.4};
        [legacy loadViewIfNeeded];
        [legacy nm_refreshPanelTheme];
        Check(legacy.tableView.style==UITableViewStylePlain && !legacy.tableView.backgroundView &&
              legacy.tableView.separatorStyle==UITableViewCellSeparatorStyleSingleLine,
              @"Legacy theme preferences must not change native list appearance");
        Check(home.tableView.numberOfSections==4 &&
              [home.tableView numberOfRowsInSection:0]==1 && [home.tableView numberOfRowsInSection:1]==2 &&
              [home.tableView numberOfRowsInSection:2]==1 && [home.tableView numberOfRowsInSection:3]==1,
              @"Primary home must have five concise destinations");
        if (@available(iOS 16.0,*))
            Check(home.navigationItem.preferredSearchBarPlacement==UINavigationItemSearchBarPlacementStacked,
                  @"Home search should prefer the top navigation stack");
        Check(home.tableView.separatorStyle==UITableViewCellSeparatorStyleSingleLine,@"Flat list needs native separators");
        UITableViewCell *first=[home.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        Check(!first.backgroundColor || [first.backgroundColor isEqual:UIColor.clearColor],
              @"Home row should not recreate a white card");
        Capture(app.window,@"home-light.png");
        NSIndexPath *path=[NSIndexPath indexPathForRow:0 inSection:1];
        Check([[home.tableView cellForRowAtIndexPath:path].textLabel.text isEqual:NMSettingsPanelTitle(NMSettingsHomeActionInterface)],@"Missing interface category");
        Check(!home.navigationItem.rightBarButtonItem,@"Debug tools must stay off the main settings page");
        [home.tableView.delegate tableView:home.tableView didSelectRowAtIndexPath:path];
    }];
    [self add:@"light layout, real switch and saved state" delay:0.65 check:^(NMVisualTestApp *app) {
        Check(app.navigation.viewControllers.count==2,@"Interface navigation failed");
        NMEnhanceSettingsController *panel=(id)app.navigation.topViewController;
        VerifyRows(panel,4);
        NSIndexPath *path=[NSIndexPath indexPathForRow:0 inSection:0];
        Check([[panel.tableView cellForRowAtIndexPath:path].textLabel.text containsString:@"视觉预览"],@"Missing preview entry");
        CheckSurfaceGroups(panel);
        Capture(app.window,@"interface-light.png");
        UITableViewCell *cell=VisibleSwitch(panel,NMTabGlassID);
        UISwitch *toggle=(UISwitch *)cell.accessoryView;
        app.reloadBaseline=InterfaceReloadCount();
        app.normalFontSize=cell.textLabel.font.pointSize;
        Check(toggle && !toggle.on,@"Expected an initially disabled tab switch");
        toggle.on=YES;
        [toggle sendActionsForControlEvents:UIControlEventValueChanged];
        Check(NMFeatureIsEnabled(NMFeatureWithIdentifier(NMTabGlassID)),@"UI event did not save the correct switch");
    }];
    [self add:@"multiline status fits without a full reload" delay:0.25 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *panel=(id)app.navigation.topViewController;
        VerifyRows(panel,4);
        UITableViewCell *cell=VisibleSwitch(panel,NMTabGlassID);
        VerifyDetailFits(cell);
        UISwitch *toggle=(UISwitch *)cell.accessoryView;
        NSString *detail=cell.detailTextLabel.text;
        NSString *trace=[NSString stringWithFormat:
            @"switch=%d, saved=%d, detail=%@, switchHint=%@, cellHint=%@, transition=%d",
            toggle.isOn,NMFeatureIsEnabled(NMFeatureWithIdentifier(NMTabGlassID)),detail,
            toggle.accessibilityHint,cell.accessibilityHint,panel.navigationController.transitionCoordinator!=nil];
        Check(toggle.on,[@"Switch reverted: " stringByAppendingString:trace]);
        Check([detail containsString:@"已开启"],[@"Stale visible row: " stringByAppendingString:trace]);
        Check([detail isEqual:toggle.accessibilityHint], [@"Stale switch hint: " stringByAppendingString:trace]);
        Check([detail isEqual:cell.accessibilityHint], [@"Stale row hint: " stringByAppendingString:trace]);
        Check(InterfaceReloadCount()==app.reloadBaseline,@"A single status update reloaded the table");
        Check(!NMFeatureIsEnabled(NMFeatureWithIdentifier(NMPlaybarGlassID)) && !VisibleSwitch(panel,NMPlaybarGlassID),
              @"Other surface toggled or leaked out of Advanced");
        Capture(app.window,@"interface-status.png");
        toggle.on=NO;
        [toggle sendActionsForControlEvents:UIControlEventValueChanged];
        Check([app.beforePreview isEqual:Saved()],@"UI switch round trip changed another feature");
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    }];
    [self add:@"dark layout and preview navigation" delay:0.3 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *panel=(id)app.navigation.topViewController;
        Check(panel.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark,@"Dark appearance did not propagate");
        VerifyRows(panel,4);
        CheckSurfaceGroups(panel);
        Check(InterfaceReloadCount()==app.reloadBaseline,@"Color-only update rebuilt the settings table");
        Capture(app.window,@"interface-dark.png");
        NSIndexPath *path=[NSIndexPath indexPathForRow:0 inSection:0];
        [panel.tableView.delegate tableView:panel.tableView didSelectRowAtIndexPath:path];
    }];
    [self add:@"six preview rows and retained result" delay:0.65 check:^(NMVisualTestApp *app) {
        NMVisualPreviewViewController *controller=(id)app.navigation.topViewController;
        Check([controller isKindOfClass:NMVisualPreviewViewController.class],@"Preview action opened the wrong controller");
        VerifyRows(controller,3);
        Check(controller.tableView.numberOfSections==2 && [controller.tableView numberOfRowsInSection:1]==2,
              @"Expected the latest result and two focused bottom-bar choices");
        Capture(app.window,@"preview-options.png");
        NSIndexPath *latest=[NSIndexPath indexPathForRow:0 inSection:0];
        [controller.tableView.delegate tableView:controller.tableView didSelectRowAtIndexPath:latest];
    }];
}

- (void)planReviewUI {
    [self add:@"open review list, verify six rows and pending state" delay:0.7 check:^(NMVisualTestApp *app) {
        NMVisualReviewViewController *controller=(id)app.navigation.topViewController;
        Check([controller isKindOfClass:NMVisualReviewViewController.class],@"Review action opened wrong controller");
        VerifyRows(controller,5);
        Check([controller.tableView numberOfRowsInSection:0]==6,@"Missing visual review rows");
        Check(controller.navigationItem.rightBarButtonItems.count==2 &&
              controller.navigationItem.rightBarButtonItems.firstObject.enabled,@"Missing share controls");
        Capture(app.window,@"review-results.png");
        NSUInteger index=[NMVisualReviewIdentifiers() indexOfObject:NMPlaybarGlassID];
        NSIndexPath *path=[NSIndexPath indexPathForRow:index inSection:0];
        UITableViewCell *cell=[controller.tableView cellForRowAtIndexPath:path];
        Check([cell.textLabel.text containsString:@"待核对"] &&
              [cell.detailTextLabel.text containsString:@"60 秒"],@"Expected timed playbar fixture");
        [controller.tableView.delegate tableView:controller.tableView didSelectRowAtIndexPath:path];
    }];
    [self add:@"review actions offered for completed timed preview" delay:0.65 check:^(NMVisualTestApp *app) {
        UIAlertController *sheet=(id)app.navigation.topViewController.presentedViewController;
        Check([sheet isKindOfClass:UIAlertController.class],@"No symptom picker");
        NSMutableSet *titles=[NSMutableSet set];
        for (UIAlertAction *action in sheet.actions) [titles addObject:action.title];
        Check([titles containsObject:@"显示与操作正常"] && [titles containsObject:@"白屏"] &&
              [titles containsObject:@"点击失效"] && [titles containsObject:@"取消"],@"Incomplete symptom choices");
        [sheet dismissViewControllerAnimated:NO completion:nil];
    }];
    [self add:@"change one review without touching switches or approvals" delay:0.3 check:^(NMVisualTestApp *app) {
        NSDictionary *snapshot=NMInterfaceVisualReviewSnapshot();
        NSDictionary *entry=snapshot[@"records"][NMPlaybarGlassID];
        NSUInteger token=[entry[@"generation"] unsignedIntegerValue];
        NSUInteger revision=[snapshot[@"revision"] unsignedIntegerValue];
        Check(NMInterfaceVisualRecordFinding(@"touch",NMPlaybarGlassID,token,revision),@"Finding write rejected");
        Check(!NMInterfaceVisualRecordFinding(@"lag",NMPlaybarGlassID,token,revision),@"Stale second editor won");
    }];
    [self add:@"marked review refresh and explicit clear" delay:0.25 check:^(NMVisualTestApp *app) {
        NMVisualReviewViewController *controller=(id)app.navigation.topViewController;
        VerifyRows(controller,5);
        NSUInteger index=[NMVisualReviewIdentifiers() indexOfObject:NMPlaybarGlassID];
        UITableViewCell *cell=[controller.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:index inSection:0]];
        Check([cell.textLabel.text containsString:@"点击失效"],@"Finding not visible after notification");
        NSDictionary *snapshot=NMInterfaceVisualReviewSnapshot();
        Check([NMVisualReviewSummary(snapshot) isEqual:@"已预览 6/6 · 已核对 1 · 异常 1"],@"Review count mismatch");
        Check([app.beforePreview isEqual:Saved()] && [app.beforeReview isEqual:NMInterfaceVerificationSnapshot()],
              @"Review modified a preference or an approval");
        Check(NMInterfaceVisualClearReviews([snapshot[@"revision"] unsignedIntegerValue]),@"Clear reviews failed");
    }];
    [self add:@"cleared list and disabled share controls" delay:0.25 check:^(NMVisualTestApp *app) {
        NMVisualReviewViewController *controller=(id)app.navigation.topViewController;
        VerifyRows(controller,5);
        for (UIBarButtonItem *button in controller.navigationItem.rightBarButtonItems)
            Check(!button.enabled,@"Clear and share must be disabled when empty");
        Check(!NMInterfaceVisualPreviewSnapshot().count,@"Clearing did not clear last preview");
        [app.navigation popViewControllerAnimated:NO];
    }];
    [self add:@"return to six choices and restart after clear" delay:0.25 check:^(NMVisualTestApp *app) {
        NMVisualPreviewViewController *controller=(id)app.navigation.topViewController;
        Check(controller.tableView.numberOfSections==1 && [controller.tableView numberOfRowsInSection:0]==2,
              @"Stale last result remained on preview page");
        Check([app.beforeReview isEqual:NMInterfaceVerificationSnapshot()],@"Clear lost approvals");
        Check(NMInterfaceVisualPreviewStart(NMPlaybarGlassID,Generation()),@"Restart after clearing results failed");
        Check(NMInterfaceVisualPreviewStop(Generation()),@"Cannot stop restarted trial");
        [app.navigation popToRootViewControllerAnimated:NO];
    }];
    [self add:@"return without stale navigation or preference writes" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(app.navigation.viewControllers.count==1 && [app.beforePreview isEqual:Saved()],
              @"Leaving settings leaked a controller or changed switches");
        VerifyRows((UITableViewController *)app.navigation.topViewController,3);
    }];
}

- (void)planPluginNavigation {
    [self add:@"open grouped diagnostics and its original verification route" delay:0.3 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *home=(id)app.navigation.topViewController;
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleLight;
        Select(home,2,0);
    }];
    [self add:@"diagnostic actions remain reachable" delay:0.85 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *panel=(id)app.navigation.topViewController;
        VerifyRows(panel,4);
        Check(app.navigation.viewControllers.count==2 && panel.tableView.numberOfSections>=5,
              @"Advanced must contain grouped diagnostics and configuration");
        UIBarButtonItem *debug=panel.navigationItem.rightBarButtonItem;
        Check(!panel.navigationItem.searchController &&
              [debug.accessibilityIdentifier isEqual:@"NCMEnhance.diagnostics.menu"] &&
              debug.menu.children.count==2,@"Advanced must expose one native debug menu");
        NSUInteger rows=0, reports=0, verification=0;
        NSIndexPath *verificationPath=nil;
        for (NSInteger i=0;i<panel.tableView.numberOfSections;i++) {
            rows+=[panel.tableView numberOfRowsInSection:i];
            for (NSInteger row=0;row<[panel.tableView numberOfRowsInSection:i];row++) {
                NSIndexPath *path=[NSIndexPath indexPathForRow:row inSection:i];
                UITableViewCell *cell=[panel tableView:panel.tableView cellForRowAtIndexPath:path];
                if ([cell.textLabel.text isEqual:@"导出完整诊断"]) reports++;
                if ([cell.textLabel.text isEqual:@"主界面组件验证"]) {
                    verification++;
                    verificationPath=path;
                }
                Check(![cell.accessoryView.accessibilityIdentifier isEqual:NMTabGlassID],@"Focus switch duplicated in Advanced");
            }
        }
        Check(rows>=12 && reports==1 && verification==1,@"Advanced lost essential tools or duplicated routes");
        Capture(app.window,@"diagnostics-light.png");
        Select(panel,verificationPath.section,verificationPath.row);
    }];
    [self add:@"confirmation view from diagnostics" delay:0.75 check:^(NMVisualTestApp *app) {
        Check(app.navigation.viewControllers.count==3 &&
              [app.navigation.topViewController isKindOfClass:NMInterfaceVerificationViewController.class],
              @"Diagnostics no longer opens verification");
        [app.navigation popToRootViewControllerAnimated:NO];
    }];
    [self add:@"open interface again for large text" delay:0.25 check:^(NMVisualTestApp *app) {
        Select((id)app.navigation.topViewController,1,0);
    }];
    [self add:@"increase text size for plugin page only" delay:0.75 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *panel=(id)app.navigation.topViewController;
        CheckSurfaceGroups(panel);
        if (@available(iOS 17.0,*)) {
            panel.traitOverrides.preferredContentSizeCategory=UIContentSizeCategoryAccessibilityMedium;
        } else {
            [app.navigation setOverrideTraitCollection:
                [UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryAccessibilityMedium]
                forChildViewController:panel];
        }
    }];
    [self add:@"accessibility size preserves switch layout and scrolling" delay:0.45 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *panel=(id)app.navigation.topViewController;
        UITableView *table=panel.tableView;
        Check([panel.traitCollection.preferredContentSizeCategory isEqual:UIContentSizeCategoryAccessibilityMedium],
              @"Large text override not delivered");
        [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]
                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
        VerifyRows(panel,2);
        UITableViewCell *tab=VisibleSwitch(panel,NMTabGlassID);
        Check(tab.textLabel.font.pointSize>app.normalFontSize,@"Content size did not affect the title");
        VerifyDetailFits(tab);
        Capture(app.window,@"interface-large.png");
        [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:2]
                      atScrollPosition:UITableViewScrollPositionBottom animated:NO];
        VerifyRows(panel,1);
        [table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]
                      atScrollPosition:UITableViewScrollPositionTop animated:NO];
        [table layoutIfNeeded];
        Select(panel,0,1);
    }];
    [self add:@"shortcut uses same verification controller" delay:0.85 check:^(NMVisualTestApp *app) {
        Check(app.navigation.viewControllers.count==3 &&
              [app.navigation.topViewController isKindOfClass:NMInterfaceVerificationViewController.class],
              @"Interface shortcut created a different route");
        [app.navigation popToRootViewControllerAnimated:NO];
    }];
    [self add:@"start real home search" delay:0.3 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *home=(id)app.navigation.topViewController;
        Check(app.navigation.viewControllers.count==1,@"Leaked stack after repeated entries");
        home.navigationItem.searchController.active=YES;
        [app expectController:NMEnhanceSettingsController.class depth:1 search:YES];
    }];
    [self add:@"query one specific effect" delay:0.15 check:^(NMVisualTestApp *app) {
        Query((id)app.navigation.topViewController,@"底栏 玻璃");
    }];
    [self add:@"surface-specific search does not match unrelated switches" delay:0.4 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *home=(id)app.navigation.topViewController;
        VerifyRows(home,1);
        Check(home.tableView.numberOfSections==1 && [home.tableView numberOfRowsInSection:0]==1 &&
              VisibleSwitch(home,NMTabGlassID),@"Tab glass search included playback or shadow effects");
        Query(home,@"播放条 玻璃");
        Query(home,@"unmatched_test_term");
        Query(home,@"主界面组件验证");
    }];
    [self add:@"select a search result twice with a different pending query" delay:0.4 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *home=(id)app.navigation.topViewController;
        VerifyRows(home,1);
        NSIndexPath *path=[NSIndexPath indexPathForRow:0 inSection:0];
        Check(home.tableView.numberOfSections==1 && [home.tableView numberOfRowsInSection:0]==1 &&
              [[home.tableView cellForRowAtIndexPath:path].textLabel.text isEqual:@"主界面组件验证"],
              @"Duplicate verification result or stale search rows");
        Query(home,@"视觉预览"); // still debouncing; the visible row is verification
        Select(home,0,0);
        Select(home,0,0);
        [app expectController:NMInterfaceVerificationViewController.class depth:2 search:NO];
    }];
    [self add:@"search dismissed before one matching navigation" delay:0.1 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *home=(id)app.navigation.viewControllers.firstObject;
        Check(!home.navigationItem.searchController.active && !home.presentedViewController,@"Search still presented");
        Check(app.navigation.viewControllers.count==2 &&
              [app.navigation.topViewController isKindOfClass:NMInterfaceVerificationViewController.class],
              @"Double push, missing action or pending query opened a different controller");
        [app.navigation popToRootViewControllerAnimated:NO];
    }];
    [self add:@"plugin navigation preserves all switches and approvals" delay:0.4 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *home=(id)app.navigation.topViewController;
        UISearchController *search=home.navigationItem.searchController;
        search.searchBar.text=@"";
        [search.searchResultsUpdater updateSearchResultsForSearchController:search];
        VerifyRows(home,3);
        Check(app.navigation.viewControllers.count==1 && home.tableView.numberOfSections==4 &&
              [app.beforePreview isEqual:Saved()] && [app.beforeReview isEqual:NMInterfaceVerificationSnapshot()],
              @"Stale results or mutation after returning home");
    }];
}

- (void)planComponentVerification {
    [self add:@"prepare a fresh component observation round" delay:0.15 check:^(NMVisualTestApp *app) {
        NSDictionary *evidence=NMInterfaceHierarchySnapshot();
        Check([evidence[@"counts"] count]>0,@"Earlier opt-in observations disappeared");
        Check(NMInterfaceHierarchyClearObservations([evidence[@"revision"] unsignedIntegerValue]),
              @"Could not start a fresh round");
        Check(![NMInterfaceHierarchySnapshot()[@"samples"] count] && [evidence[@"samples"] count]>0,
              @"Snapshot mutated during reset");
        Check([app.beforeReview isEqual:NMInterfaceVerificationSnapshot()] && [app.beforePreview isEqual:Saved()],
              @"Reset touched saved approvals or preferences");
        // Make the tab effect unapproved in the disposable app only.
        NMInterfaceVerificationRecord(NSStringFromClass(NMFixtureTabBar.class),@"tab",NO,@"scope fixture");
        app.beforeReview=NMInterfaceVerificationSnapshot();
        app.navigation=nil;
        UIViewController *host=[UIViewController new];
        host.view.backgroundColor=UIColor.systemBackgroundColor;
        app.window.rootViewController=host;
        [app.window makeKeyAndVisible];
    }];
    [self add:@"present plugin via the normal settings entry" delay:0.35 check:^(NMVisualTestApp *app) {
        UIViewController *host=app.window.rootViewController;
        NMSettingsEntryOpen(host);
        NMSettingsEntryOpen(host);
        Check([host.presentedViewController isKindOfClass:UINavigationController.class],
              @"Expected one plugin navigation sheet");
        app.navigation=(id)host.presentedViewController;
    }];
    [self add:@"open preview in isolated settings sheet" delay:0.95 check:^(NMVisualTestApp *app) {
        Check(app.navigation.viewControllers.count==1 && !app.navigation.presentedViewController &&
              NMInterfaceHierarchyIsSettingsView(app.navigation.view) &&
              NMInterfaceHierarchyIsSettingsView(app.navigation.navigationBar) &&
              !NMInterfaceHierarchyIsSettingsView(app.window.rootViewController.view),
              @"Settings boundary missing or included the host");
        Check(app.navigation.modalPresentationStyle==UIModalPresentationFullScreen &&
              !app.navigation.navigationBar.translucent &&
              app.navigation.topViewController.navigationItem.leftBarButtonItem!=nil,
              @"Plugin needs opaque full-screen navigation and a close control");
        VerifyRows((UITableViewController *)app.navigation.topViewController,3);
        BOOL previousStrategy=NMFeatureIsEnabled(NMFeatureWithIdentifier(NMStrongGlassID(@"strategy")));
        BOOL previousTab=NMFeatureIsEnabled(NMFeatureWithIdentifier(NMTabGlassID));
        NSString *legacyKey=NMStrongGlassPreferenceKey(@"settings");
        id previousSettings=[NSUserDefaults.standardUserDefaults objectForKey:legacyKey];
        Set(NMStrongGlassID(@"strategy"),YES);
        Set(NMTabGlassID,YES);
        // This development profile pauses the legacy setting effect even if
        // older stored values request it. Verify isolation with the active strategy.
        NMSetPreferenceBool(NMStrongGlassPreferenceKey(@"settings"),YES);
        NMStrongGlassReconcileWindow(app.window);
        NSDictionary *isolation=NMStrongGlassSnapshot();
        Check([isolation[@"lastPass"][@"scene"] isEqual:@"plugin-settings"] &&
              [isolation[@"active"] count]==0,
              @"Legacy host settings glass must never style the plugin");
        if (previousSettings) [NSUserDefaults.standardUserDefaults setObject:previousSettings forKey:legacyKey];
        else [NSUserDefaults.standardUserDefaults removeObjectForKey:legacyKey];
        Set(NMTabGlassID,previousTab);
        Set(NMStrongGlassID(@"strategy"),previousStrategy);
        NMVisualPreviewViewController *preview=[[NMVisualPreviewViewController alloc]
            initWithStyle:UITableViewStyleInsetGrouped];
        [app.navigation pushViewController:preview animated:NO];
    }];
    [self add:@"select tab glass with no saved approval" delay:0.35 check:^(NMVisualTestApp *app) {
        NMVisualPreviewViewController *preview=(id)app.navigation.topViewController;
        NSInteger effects=preview.tableView.numberOfSections-1;
        Check([preview.tableView numberOfRowsInSection:effects]==2,@"Expected two focused preview choices");
        Select(preview,effects,0);
    }];
    [self add:@"scoped verification opens with observation still off" delay:0.85 check:^(NMVisualTestApp *app) {
        NMInterfaceVerificationViewController *page=(id)app.navigation.topViewController;
        Check([page isKindOfClass:NMInterfaceVerificationViewController.class] &&
              app.navigation.viewControllers.count==3 && !page.presentedViewController,
              @"Unapproved preview must open exactly one scoped verification page");
        VerifyRows(page,2);
        NSInteger denied=ReviewSection(page,@"已拒绝");
        Check(page.tableView.numberOfSections==2 && [page.tableView numberOfRowsInSection:denied]==2 && page.navigationItem.rightBarButtonItems.count==1 &&
              [[page tableView:page.tableView titleForHeaderInSection:0] isEqual:NMFeatureWithIdentifier(NMTabGlassID).title],
              @"Other approvals or global reset leaked into the filtered view");
        Check([Saved() isEqual:app.beforePreview] && [NMInterfaceVerificationSnapshot() isEqual:app.beforeReview] &&
              ![NMInterfaceVisualPreviewSnapshot()[@"active"] boolValue],@"Navigation implicitly granted access");
        NMReviewTabBar *off=[NMReviewTabBar new];
        [app.window addSubview:off];
        [off removeFromSuperview];
        Check(![NMInterfaceHierarchySnapshot()[@"samples"] count],@"Observation started without opt-in");
        ChangeObservation(page,YES);
    }];
    [self add:@"settings subtree excluded from sampling and material placement" delay:0.25 check:^(NMVisualTestApp *app) {
        Set(NMPlaybarGlassID,YES);
        UIView *root=app.navigation.topViewController.view;
        NMInterfaceHierarchyObserveView(app.navigation.navigationBar);
        [root addSubview:app.bar];
        Relayout(app.bar,4);
        Check(app.bar.window && !Material(app.bar) && ![Live(NMPlaybarGlassID)[@"attached"] unsignedIntegerValue],
              @"Approved view in plugin settings was styled or tracked");
        Check(![NMInterfaceHierarchySnapshot()[@"samples"] count] && !NMInterfaceHierarchyLiveSamples().count,
              @"Plugin controls must never supply observations");
        [app.bar removeFromSuperview];
        [app.window addSubview:app.bar];
        Check(Material(app.bar)!=nil && [NMInterfaceHierarchySnapshot()[@"counts"][@"NMFixturePlayBar"] isEqual:@1],
              @"The same approved view was incorrectly blocked outside the sheet");
        NSDictionary *active=NMInterfaceHierarchySnapshot();
        Check(NMInterfaceHierarchyClearObservations([active[@"revision"] unsignedIntegerValue]) &&
              !NMInterfaceHierarchyLiveSamples().count && Material(app.bar),
              @"Clearing evidence disturbed an active style or left a live observation");
        [app.bar removeFromSuperview];
        Check(!Material(app.bar),@"Reset lost ownership needed for restoration");
        Set(NMPlaybarGlassID,NO);
    }];
    [self add:@"collect distinct instances without table false positives" delay:0.15 check:^(NMVisualTestApp *app) {
        UITableView *table=[[UITableView alloc] initWithFrame:CGRectMake(0,0,320,200) style:UITableViewStylePlain];
        [app.window addSubview:table];
        NMInterfaceHierarchyObserveView(table);
        [table removeFromSuperview];
        Check(![NMInterfaceHierarchySnapshot()[@"samples"] count],@"UITableView collected as a tab bar");
        NMReviewTabBar *one=[NMReviewTabBar new];
        for (NSUInteger i=0;i<4;i++) {
            [app.window addSubview:one];
            NMInterfaceHierarchyObserveView(one);
            Relayout(one,3);
            [one removeFromSuperview];
        }
        NSDictionary *first=NMInterfaceHierarchySnapshot();
        Check([first[@"counts"][@"NMReviewTabBar"] isEqual:@1] && !NMInterfaceStableCandidates().count &&
              !NMInterfaceHierarchyLiveSamples().count,@"Reattachment counted as another instance");
        [app.window addSubview:[NMReviewPlayback new]];
        [app.window addSubview:[NMReviewPlayback new]];
        [app.window addSubview:[NMReviewPlayBar new]];
        NSDictionary *contract=NMInterfaceComponentContractSnapshot();
        Check([contract[@"candidates"] count]==3 && [contract[@"stableCandidates"] count]==1 &&
              [contract[@"roles"][@"playback"] isEqual:@[@"NMReviewPlayback"]] &&
              [contract[@"roles"][@"playbar"] isEqual:@[@"NMReviewPlayBar"]] &&
              ![[contract[@"stableCandidates"] firstObject][@"safeToModify"] boolValue] &&
              [NSJSONSerialization isValidJSONObject:contract],@"Inconsistent playback, playbar or readiness contract");
        Check(!NMInterfaceHierarchyClearObservations([first[@"revision"] unsignedIntegerValue]),
              @"Stale destructive action discarded newer observations");
        PressItem(app.navigation.topViewController.navigationItem.rightBarButtonItem);
    }];
    [self add:@"single tab sample stays read only in filtered view" delay:0.3 check:^(NMVisualTestApp *app) {
        NMInterfaceVerificationViewController *page=(id)app.navigation.topViewController;
        VerifyRows(page,2);
        NSInteger collecting=ReviewSection(page,@"样本不足");
        NSIndexPath *path=[NSIndexPath indexPathForRow:0 inSection:collecting];
        UITableViewCell *cell=[page tableView:page.tableView cellForRowAtIndexPath:path];
        Check(page.tableView.numberOfSections==3 && [page.tableView numberOfRowsInSection:collecting]==1 &&
              [cell.detailTextLabel.text isEqual:@"NMReviewTabBar"] && [cell.textLabel.text containsString:@"1/2"] &&
              ![page tableView:page.tableView willSelectRowAtIndexPath:path],@"One instance became actionable or scope leaked");
        Capture(app.window,@"components-scoped.png");
        Select(page,collecting,0);
        NSDictionary *one=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *incomplete=[one[@"groups"][@"collecting"] firstObject];
        [app.window addSubview:[NMReviewTabBar new]];
        Check(!page.presentedViewController && incomplete &&
              !NMInterfaceCommitReviewDecision(incomplete,nil,[one[@"generation"] unsignedIntegerValue],YES),
              @"An old 1/2 row was allowed to authorize a component");
        PressItem(page.navigationItem.rightBarButtonItem);
    }];
    [self add:@"stable component requires explicit confirmation sheet" delay:0.25 check:^(NMVisualTestApp *app) {
        NMInterfaceVerificationViewController *page=(id)app.navigation.topViewController;
        VerifyRows(page,2);
        NSInteger pending=ReviewSection(page,@"可核对");
        UITableViewCell *row=[page tableView:page.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:pending]];
        Check([row.textLabel.text containsString:@"待确认"] && [row.detailTextLabel.text containsString:@"2 个实例"],
              @"Second independent instance did not unlock manual review");
        Select(page,pending,0);
    }];
    [self add:@"review sheet cannot silently approve or start preview" delay:0.8 check:^(NMVisualTestApp *app) {
        UIAlertController *sheet=(id)app.navigation.topViewController.presentedViewController;
        Check([sheet isKindOfClass:UIAlertController.class] && [sheet.title isEqual:@"NMReviewTabBar"] &&
              sheet.actions.count==3 && [app.beforeReview isEqual:NMInterfaceVerificationSnapshot()] &&
              ![NMInterfaceVisualPreviewSnapshot()[@"active"] boolValue],@"Bad approval sheet or mutation");
        [sheet dismissViewControllerAnimated:NO completion:nil];
    }];
    [self add:@"open full component list including unrelated roles" delay:0.35 check:^(NMVisualTestApp *app) {
        [app.navigation popToRootViewControllerAnimated:NO];
        NMInterfaceVerificationViewController *page=[[NMInterfaceVerificationViewController alloc]
            initWithStyle:UITableViewStyleInsetGrouped];
        [app.navigation pushViewController:page animated:NO];
    }];
    [self add:@"full review groups and explicit observation reset" delay:0.45 check:^(NMVisualTestApp *app) {
        NMInterfaceVerificationViewController *page=(id)app.navigation.topViewController;
        VerifyRows(page,4);
        Check(page.tableView.numberOfSections==5 &&
              [page.tableView numberOfRowsInSection:ReviewSection(page,@"已拒绝")]==2 &&
              [page.tableView numberOfRowsInSection:ReviewSection(page,@"已确认")]==2 &&
              [page.tableView numberOfRowsInSection:ReviewSection(page,@"可核对")]==2 &&
              [page.tableView numberOfRowsInSection:ReviewSection(page,@"样本不足")]==1 &&
              page.navigationItem.rightBarButtonItems.count==2,
              @"Expected two rejections, two approvals, two stable candidates and one incomplete class");
        Capture(app.window,@"components.png");
        PressItem(page.navigationItem.rightBarButtonItems.lastObject);
    }];
    [self add:@"reset prompt is non-destructive until confirmed" delay:0.7 check:^(NMVisualTestApp *app) {
        UIAlertController *alert=(id)app.navigation.topViewController.presentedViewController;
        Check([alert isKindOfClass:UIAlertController.class] && alert.actions.count==2 &&
              [NMInterfaceStableCandidates() count]==2,@"Reset triggered before explicit confirmation");
        [alert dismissViewControllerAnimated:NO completion:nil];
    }];
    [self add:@"stale observation generation and stale saved decisions rejected" delay:0.35 check:^(NMVisualTestApp *app) {
        NSDictionary *previous=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *oldRow=[previous[@"groups"][@"pending"] firstObject];
        NSDictionary *review=NMInterfaceVisualReviewSnapshot();
        Check(oldRow && NMInterfaceHierarchyClearObservations([previous[@"revision"] unsignedIntegerValue]),
              @"Failed to reset pending observations");
        Check([review isEqual:NMInterfaceVisualReviewSnapshot()] && [app.beforeReview isEqual:NMInterfaceVerificationSnapshot()],
              @"Observation reset changed review history or saved decisions");
        NMReviewTabBar *first=[NMReviewTabBar new];
        [app.window addSubview:first];
        [first removeFromSuperview];
        [app.window addSubview:first];
        [app.window addSubview:[NMReviewTabBar new]];
        NSDictionary *fresh=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *row=[fresh[@"groups"][@"pending"] firstObject];
        NSUInteger generation=[fresh[@"generation"] unsignedIntegerValue];
        Check([row[@"observations"] isEqual:@2] && !NMInterfaceCommitReviewDecision(oldRow,nil,
              [previous[@"generation"] unsignedIntegerValue],YES),@"Previous round unexpectedly granted approval");
        Check(NMInterfaceCommitReviewDecision(row,nil,generation,NO),@"Fresh rejection failed");
        Check(!NMInterfaceCommitReviewDecision(row,nil,generation,YES),@"Stale unreviewed state overrode a rejection");
        NSDictionary *rejected=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *retry=nil;
        for (NSDictionary *entry in rejected[@"groups"][@"rejected"])
            if ([entry[@"class"] isEqual:@"NMReviewTabBar"]) retry=entry;
        NSDictionary *record=rejected[@"records"][@"tab|NMReviewTabBar"];
        Check([retry[@"rejected"] boolValue] && !NMInterfaceCommitReviewDecision(retry,record,generation,YES),
              @"Rejected row cannot skip restoration");
        Check(NMInterfaceRestoreRejectedReview(retry,record) &&
              !NMInterfaceRestoreRejectedReview(retry,record) &&
              !NMInterfaceVerificationIsApproved(@"NMReviewTabBar",@"tab") && !Material(first),
              @"Reconsideration failed, enabled a style, or accepted stale state");
        NSDictionary *pendingReview=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *pendingRecord=pendingReview[@"records"][@"tab|NMReviewTabBar"];
        Check([pendingRecord[@"reviewPending"] boolValue] &&
              NMInterfaceCommitReviewDecision([pendingReview[@"groups"][@"pending"] firstObject],pendingRecord,generation,YES),
              @"Explicit fresh confirmation after restoration did not work");
        Check([[[NMInterfaceStableCandidates() firstObject] objectForKey:@"safeToModify"] boolValue] &&
              !Material(first) && ![Saved()[NMTabGlassID] boolValue],@"Approval changed a switch or failed to update contract");
        NMInterfaceVerificationRecord(@"NMReviewTabBar",@"tab",NO,@"different editor rejected again");
        Check(!NMInterfaceCommitReviewDecision(retry,record,generation,YES),@"Same boolean, different decision was accepted");
        NSDictionary *current=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *freshRejected=nil;
        for (NSDictionary *entry in current[@"groups"][@"rejected"])
            if ([entry[@"class"] isEqual:@"NMReviewTabBar"]) freshRejected=entry;
        Check(!NMInterfaceRestoreRejectedReview(retry,record) &&
              NMInterfaceRestoreRejectedReview(freshRejected,current[@"records"][@"tab|NMReviewTabBar"]),
              @"Stale denial can overwrite a newer decision, or current denial was not restorable");
        current=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        Check(NMInterfaceCommitReviewDecision([current[@"groups"][@"pending"] firstObject],
              current[@"records"][@"tab|NMReviewTabBar"],generation,YES),@"Cannot approve after explicit restore and refresh");
        PressItem(app.navigation.topViewController.navigationItem.rightBarButtonItems.firstObject);
    }];
    [self add:@"saved component remains revocable after reset and opt out" delay:0.3 check:^(NMVisualTestApp *app) {
        NMInterfaceVerificationViewController *page=(id)app.navigation.topViewController;
        ChangeObservation(page,NO);
        NSDictionary *prior=NMInterfaceHierarchySnapshot();
        Check(NMInterfaceHierarchyClearObservations([prior[@"revision"] unsignedIntegerValue]),@"Final reset failed");
        NSDictionary *current=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *row=[current[@"groups"][@"approved"] firstObject];
        Check([row[@"observations"] isEqual:@0] && NMInterfaceCommitReviewDecision(row,
              current[@"records"][@"tab|NMReviewTabBar"],[current[@"generation"] unsignedIntegerValue],NO),
              @"An old approval cannot be revoked with the observer off");
        Check([Saved() isEqual:app.beforePreview] && !NMInterfaceVerificationIsApproved(@"NMReviewTabBar",@"tab") &&
              !NMInterfaceStableCandidates().count && !NMInterfaceHierarchyLiveSamples().count,
              @"A pending trial, preference write or observation survived cleanup");
        PressItem(page.navigationItem.rightBarButtonItems.firstObject);
        Check(!page.navigationItem.rightBarButtonItems.lastObject.enabled,@"Clear must be disabled on an empty round");
        NSDictionary *denied=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *deniedRow=nil;
        for (NSDictionary *entry in denied[@"groups"][@"rejected"])
            if ([entry[@"class"] isEqual:@"NMReviewTabBar"]) deniedRow=entry;
        Check([deniedRow[@"observations"] isEqual:@0],@"Saved refusal disappeared after observations cleared");
        NSInteger deniedSection=ReviewSection(page,@"已拒绝");
        NSInteger rowIndex=[denied[@"groups"][@"rejected"] indexOfObject:deniedRow];
        Check(deniedSection>=0 && rowIndex!=NSNotFound,@"Saved refusal row is missing");
        Select(page,deniedSection,rowIndex);
    }];
    [self add:@"rejected restoration sheet offers no direct approval" delay:0.7 check:^(NMVisualTestApp *app) {
        NMInterfaceVerificationViewController *page=(id)app.navigation.topViewController;
        UIAlertController *sheet=(id)page.presentedViewController;
        Check([sheet isKindOfClass:UIAlertController.class] && !sheet.isBeingPresented &&
              [sheet.actions.firstObject.title isEqual:@"恢复待核对"] &&
              sheet.actions.count==2 && !NMInterfaceVerificationIsApproved(@"NMReviewTabBar",@"tab"),
              @"Rejected component must offer only restoration and cancel");
        [sheet dismissViewControllerAnimated:NO completion:nil];
    }];
    [self add:@"unobserved rejected component restores without enabling effects" delay:0.35 check:^(NMVisualTestApp *app) {
        NMInterfaceVerificationViewController *page=(id)app.navigation.topViewController;
        Check(!page.presentedViewController && !app.navigation.presentedViewController,
              @"Restoration sheet did not finish dismissing");
        NSDictionary *denied=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *deniedRow=nil;
        for (NSDictionary *entry in denied[@"groups"][@"rejected"])
            if ([entry[@"class"] isEqual:@"NMReviewTabBar"]) deniedRow=entry;
        Check(deniedRow && NMInterfaceRestoreRejectedReview(deniedRow,denied[@"records"][@"tab|NMReviewTabBar"]),
              @"Refusal cannot be restored without observations");
        NSDictionary *restored=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *collecting=[restored[@"groups"][@"collecting"] firstObject];
        Check([collecting[@"class"] isEqual:@"NMReviewTabBar"] && [collecting[@"observations"] isEqual:@0] &&
              !NMInterfaceCommitReviewDecision(collecting,restored[@"records"][@"tab|NMReviewTabBar"],
                [restored[@"generation"] unsignedIntegerValue],YES) &&
              !NMInterfaceVerificationIsApproved(@"NMReviewTabBar",@"tab") && [Saved() isEqual:app.beforePreview],
              @"Unobserved reconsideration cannot grant approval or change switches");
    }];
}

- (void)planTargetedPreviews {
    [self add:@"prepare two independently approved tab classes" delay:0.2 check:^(NMVisualTestApp *app) {
        Check(!app.navigation.presentedViewController && !app.navigation.topViewController.presentedViewController,
              @"Cannot prepare targeted previews while a modal is visible");
        Check([Saved() isEqual:app.beforePreview],@"Incorrect baseline before isolated tests");
        NMInterfaceVerificationRecord(@"NMFixtureTabBar",@"tab",YES,@"first confirmed tab");
        NMVisualPreviewSelection *single=NMInterfaceVisualPreviewChoices(NMTabGlassID);
        Check(single.targets.count==1 && [single offersClass:@"NMFixtureTabBar"] && ![single offersClass:nil],
              @"One eligible target must never silently widen");
        NMInterfaceVerificationRecord(@"NMOtherTabBar",@"tab",YES,@"second confirmed tab");
        Check(!NMInterfaceVisualPreviewChoicesCurrent(single) &&
              !NMInterfaceVisualPreviewStartChoice(single,@"NMFixtureTabBar"),
              @"Stale one-choice confirmation started after a second approval");
        app.choice=NMInterfaceVisualPreviewChoices(NMTabGlassID);
        Check(app.choice.targets.count==2 && [app.choice offersClass:nil] &&
              !NMInterfaceVisualPreviewStartChoice(app.choice,@"NMReviewTabBar") &&
              !NMInterfaceVisualPreviewStartChoice(app.choice,@"NMFixturePlayBar"),
              @"Target picker offered a rejected or wrong-role class");
        [app.navigation popToRootViewControllerAnimated:NO];
        [app.window insertSubview:app.tab atIndex:0];
        [app.window insertSubview:app.unapproved atIndex:0];
        [app.window insertSubview:app.bar atIndex:0];
        Check(NMInterfaceVisualPreviewChoicesCurrent(app.choice),@"Normal attachment invalidated the choice");
        app.beforeReview=NMInterfaceVerificationSnapshot();
        NMVisualPreviewViewController *preview=[[NMVisualPreviewViewController alloc]
            initWithStyle:UITableViewStyleInsetGrouped];
        [app.navigation pushViewController:preview animated:NO];
    }];
    [self add:@"offer a component picker for multiple confirmed classes" delay:0.35 check:^(NMVisualTestApp *app) {
        NMVisualPreviewViewController *page=(id)app.navigation.topViewController;
        Check([page isKindOfClass:NMVisualPreviewViewController.class] && !page.presentedViewController,
              @"Targeted preview page did not open after restoration");
        VerifyRows(page,3);
        NSInteger section=page.tableView.numberOfSections-1;
        UITableViewCell *cell=[page.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:section]];
        Check([cell.detailTextLabel.text containsString:@"可选 2 类组件"],
              [NSString stringWithFormat:@"Missing class count on the preview list: %@ / %@",cell.textLabel.text,cell.detailTextLabel.text]);
        Select(page,section,1);
    }];
    [self add:@"picker lists only eligible classes plus an explicit group" delay:0.8 check:^(NMVisualTestApp *app) {
        NMVisualTargetViewController *picker=(id)app.navigation.topViewController;
        Check([picker isKindOfClass:NMVisualTargetViewController.class] && app.navigation.viewControllers.count==3,
              @"Multi-target selection skipped the class picker");
        VerifyRows(picker,3);
        Check(picker.tableView.numberOfSections==2 && [picker.tableView numberOfRowsInSection:0]==2 &&
              [picker.tableView numberOfRowsInSection:1]==1,@"Expected two separate classes and a group choice");
        UITableViewCell *one=[picker.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        UITableViewCell *two=[picker.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
        Check([one.detailTextLabel.text isEqual:@"NMFixtureTabBar"] &&
              [two.detailTextLabel.text isEqual:@"NMOtherTabBar"] &&
              [one.textLabel.text containsString:@"已连接 1 个"] && [two.textLabel.text containsString:@"已连接 1 个"],
              @"Class ordering, labels or live metrics incorrect");
        Capture(app.window,@"targets-light.png");
        Select(picker,0,0);
    }];
    [self add:@"single target confirmation names only the chosen class" delay:0.65 check:^(NMVisualTestApp *app) {
        UIAlertController *sheet=(id)app.navigation.topViewController.presentedViewController;
        Check([sheet isKindOfClass:UIAlertController.class] && sheet.actions.count==2 &&
              [sheet.message containsString:@"NMFixtureTabBar"] && ![sheet.message containsString:@"NMOtherTabBar"] &&
              ![NMInterfaceVisualReviewSnapshot()[@"running"] boolValue],@"Selection started early or named the wrong class");
        [sheet dismissViewControllerAnimated:NO completion:nil];
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    }];
    [self add:@"dark target picker and explicit group selection" delay:0.3 check:^(NMVisualTestApp *app) {
        NMVisualTargetViewController *picker=(id)app.navigation.topViewController;
        PressItem(picker.navigationItem.rightBarButtonItem);
        VerifyRows(picker,3);
        Check(picker.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark,@"Target picker did not follow dark mode");
        Capture(app.window,@"targets-dark.png");
        Select(picker,1,0);
    }];
    [self add:@"group preview requires its own confirmation" delay:0.65 check:^(NMVisualTestApp *app) {
        UIAlertController *sheet=(id)app.navigation.topViewController.presentedViewController;
        Check([sheet isKindOfClass:UIAlertController.class] && [sheet.message containsString:@"全部 2 类"] &&
              [Saved() isEqual:app.beforePreview] && [NMInterfaceVerificationSnapshot() isEqual:app.beforeReview] &&
              ![NMInterfaceVisualReviewSnapshot()[@"running"] boolValue],
              @"Group selection mutated the configuration before confirmation");
        [sheet dismissViewControllerAnimated:NO completion:nil];
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleLight;
    }];
    [self add:@"stale picker after reapproval cannot act on the same row" delay:0.35 check:^(NMVisualTestApp *app) {
        NMVisualTargetViewController *picker=(id)app.navigation.topViewController;
        NMInterfaceVerificationRecord(@"NMOtherTabBar",@"tab",NO,@"other editor revoked");
        NMInterfaceVerificationRecord(@"NMOtherTabBar",@"tab",YES,@"another verified decision");
        Select(picker,0,0);
        Check(picker.navigationItem.prompt.length && !picker.presentedViewController &&
              !NMInterfaceVisualPreviewStartChoice(app.choice,nil) &&
              !NMInterfaceVisualPreviewStartChoice(app.choice,@"NMOtherTabBar"),
              @"Old targets allowed a preview after revoke and reapprove");
        app.beforeReview=NMInterfaceVerificationSnapshot();
        Set(NMTabGlassID,YES);
        Set(NMPlaybarGlassID,YES);
        app.trialSettings=Saved();
    }];
    [self add:@"start one class over a saved multi-effect baseline" delay:0.2 check:^(NMVisualTestApp *app) {
        Check(Material(app.tab) && Material(app.unapproved) && Material(app.bar),
              @"Expected all saved materials before isolation");
        app.choice=NMInterfaceVisualPreviewChoices(NMTabGlassID);
        Check(NMInterfaceVisualPreviewStartChoice(app.choice,@"NMFixtureTabBar"),@"Valid scoped preview rejected");
        Check(!NMInterfaceVisualPreviewChoices(NMTabGlassID) && !NMInterfaceVisualPreviewStartChoice(app.choice,nil),
              @"A second chooser could replace a running trial");
        [app.navigation popViewControllerAnimated:NO];
    }];
    [self add:@"same role siblings masked and same class instances included" delay:0.4 check:^(NMVisualTestApp *app) {
        Check(Material(app.tab) && !Material(app.unapproved) && !Material(app.bar),
              @"Saved sibling leaked through the per-class preview");
        Check([Live(NMTabGlassID)[@"mounted"] isEqual:@1] && [Live(NMTabGlassID)[@"attached"] isEqual:@1] &&
              [Live(NMTabShadowID)[@"approvedClasses"] isEqual:@2],@"Wrong preview metric scope");
        NMFixtureTabBar *second=[[NMFixtureTabBar alloc] initWithFrame:CGRectMake(0,0,320,70)];
        [app.window insertSubview:second atIndex:0];
        Relayout(app.unapproved,12);
        Check(Material(second) && !Material(app.unapproved) && [Live(NMTabGlassID)[@"mounted"] isEqual:@2] &&
              [Live(NMTabGlassID)[@"attached"] isEqual:@2],@"Exact class filter is not an instance or role filter");
        [second removeFromSuperview];
        Check(!Material(second) && [Saved() isEqual:app.trialSettings] &&
              [app.beforeReview isEqual:NMInterfaceVerificationSnapshot()],@"Detach or preview changed saved state");
        NSDictionary *projected=NMInterfaceVisualAdapterSnapshot();
        Check([projected[@"preview"][@"singleClass"] boolValue] &&
              ![projected.description containsString:@"NMFixtureTabBar"] &&
              [NMInterfaceVisualReviewSnapshot()[@"targetClass"] isEqual:@"NMFixtureTabBar"],
              @"Target name leaked into aggregate metrics or disappeared from local status");
        NMVisualPreviewViewController *preview=(id)app.navigation.topViewController;
        VerifyRows(preview,3);
        UITableViewCell *result=[preview.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        Check([result.detailTextLabel.text containsString:@"NMFixtureTabBar"] &&
              [result.detailTextLabel.text containsString:@"曾挂载"],@"In-progress preview does not identify the target");
        Capture(app.window,@"target-preview.png");
        PressItem(preview.navigationItem.rightBarButtonItem);
    }];
    [self add:@"scoped stop restores all saved classes and redacts share text" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(Material(app.tab) && Material(app.unapproved) && Material(app.bar) &&
              [Live(NMTabGlassID)[@"mounted"] isEqual:@2] && [Saved() isEqual:app.trialSettings],
              @"Manual stop lost saved sibling or playback material");
        NSDictionary *review=NMInterfaceVisualReviewSnapshot();
        NSDictionary *record=review[@"records"][NMTabGlassID];
        NSString *share=NMVisualReviewReport(review,@{},@{});
        Check([record[@"targetClass"] isEqual:@"NMFixtureTabBar"] && [record[@"evidence"] isEqual:@"mounted"] &&
              ![record[@"interrupted"] boolValue] && [share containsString:@"单类预览"] &&
              ![share containsString:@"NMFixture"] && ![share containsString:@"NMOther"],
              @"Local review or share scope inconsistent");
        Check(!NMInterfaceVisualPreviewStartChoice(app.choice,@"NMFixtureTabBar"),@"Old picker started a retest");
        Set(NMTabGlassID,NO);
        Set(NMPlaybarGlassID,NO);
        [app.tab removeFromSuperview];
        NMVisualPreviewViewController *page=(id)app.navigation.topViewController;
        Select(page,0,0);
    }];
    [self add:@"local review identifies the specific class that was exercised" delay:0.75 check:^(NMVisualTestApp *app) {
        NMVisualReviewViewController *review=(id)app.navigation.topViewController;
        Check([review isKindOfClass:NMVisualReviewViewController.class],@"Cannot open scoped review");
        VerifyRows(review,3);
        NSUInteger row=[NMVisualReviewIdentifiers() indexOfObject:NMTabGlassID];
        UITableViewCell *cell=[review.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:row inSection:0]];
        Check([cell.detailTextLabel.text containsString:@"NMFixtureTabBar"],@"Local review lost its target identity");
        [app.navigation popViewControllerAnimated:NO];
        app.choice=NMInterfaceVisualPreviewChoices(NMTabGlassID);
        Check([app.choice previousRecordForClass:@"NMFixtureTabBar"] &&
              ![app.choice previousRecordForClass:@"NMOtherTabBar"] && ![app.choice previousRecordForClass:nil] &&
              NMInterfaceVisualPreviewStartChoice(app.choice,@"NMFixtureTabBar"),
              @"A detached but approved target cannot wait for its page");
    }];
    [self add:@"detached target cannot borrow an attached sibling as evidence" delay:0.2 check:^(NMVisualTestApp *app) {
        Check(!Material(app.unapproved) && [Live(NMTabGlassID)[@"attached"] isEqual:@0] &&
              [NMInterfaceVisualPreviewSnapshot()[@"evidence"] isEqual:@"waiting"],
              @"Wrong class counted as mounted while waiting");
        app.tab.frame=CGRectMake(16,110,90,50);
        [app.window insertSubview:app.tab atIndex:0];
        Check(!Material(app.tab) && [NMInterfaceVisualPreviewSnapshot()[@"evidence"] isEqual:@"sizeBlocked"],
              @"Class choice bypassed size requirements");
        app.tab.frame=CGRectMake(16,110,315,77);
        NMInterfaceVisualAdapterRefresh(app.tab);
        Check(Material(app.tab) && !Material(app.unapproved) &&
              [NMInterfaceVisualPreviewSnapshot()[@"evidence"] isEqual:@"mounted"],@"Chosen class could not resume");
        [Material(app.tab) removeFromSuperview];
        Check(NMInterfaceVisualPreviewStop(Generation()),@"Selected trial could not stop");
        NSDictionary *record=NMInterfaceVisualReviewSnapshot()[@"records"][NMTabGlassID];
        Check([record[@"interrupted"] boolValue] && ![NMVisualFindingChoices(record) containsObject:NMVisualFindingNormal],
              @"Target material loss just before stop must block a normal verdict");
    }];
    [self add:@"group action intentionally reopens both eligible classes" delay:0.18 check:^(NMVisualTestApp *app) {
        Check(!Material(app.tab) && !Material(app.bar) && !Material(app.unapproved),@"Residual effect between trials");
        app.choice=NMInterfaceVisualPreviewChoices(NMTabGlassID);
        Check([app.choice offersClass:nil] && NMInterfaceVisualPreviewStartChoice(app.choice,nil),
              @"Cannot explicitly request the original group preview");
    }];
    [self add:@"approval withdrawal ends a group without reactivating siblings" delay:0.2 check:^(NMVisualTestApp *app) {
        Check(Material(app.tab) && Material(app.unapproved) && !Material(app.bar) &&
              [Live(NMTabGlassID)[@"mounted"] isEqual:@2] && !NMInterfaceVisualReviewSnapshot()[@"targetClass"],
              @"Group kept a stale target filter or included an unrelated effect");
        NMInterfaceVerificationRecord(@"NMOtherTabBar",@"tab",NO,@"revoke during grouped preview");
        NSDictionary *result=NMInterfaceVisualPreviewSnapshot();
        Check([result[@"endReason"] isEqual:@"verification"] && ![result[@"singleClass"] boolValue],
              @"Approval withdrawal did not stop group preview");
    }];
    [self add:@"one remaining class takes direct confirmation route" delay:0.3 check:^(NMVisualTestApp *app) {
        Check(!Material(app.tab) && !Material(app.unapproved) && !Material(app.bar),@"Leak after revocation");
        NMVisualPreviewViewController *page=(id)app.navigation.topViewController;
        Select(page,page.tableView.numberOfSections-1,0);
    }];
    [self add:@"single approval alert and stale target handling" delay:0.7 check:^(NMVisualTestApp *app) {
        NMVisualPreviewViewController *page=(id)app.navigation.topViewController;
        UIAlertController *alert=(id)page.presentedViewController;
        Check([page isKindOfClass:NMVisualPreviewViewController.class] && [alert isKindOfClass:UIAlertController.class] &&
              [alert.message containsString:@"NMFixtureTabBar"] && [alert.message containsString:@"替换"],
              @"Direct confirmation skipped the target or retest warning");
        [alert dismissViewControllerAnimated:NO completion:nil];
        app.choice=NMInterfaceVisualPreviewChoices(NMTabGlassID);
        Check(NMInterfaceVisualPreviewStartChoice(app.choice,@"NMFixtureTabBar"),@"Cannot run final scoped trial");
    }];
    [self add:@"background restores an exact-class trial" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(Material(app.tab) && !Material(app.unapproved),@"Unexpected exact-class baseline");
        [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification
                                                          object:UIApplication.sharedApplication];
    }];
    [self add:@"finish target isolation without preference or ownership residue" delay:0.2 check:^(NMVisualTestApp *app) {
        Check([NMInterfaceVisualPreviewSnapshot()[@"endReason"] isEqual:@"background"] &&
              !Material(app.tab) && !Material(app.bar) && !Material(app.unapproved) &&
              [app.beforePreview isEqual:Saved()] && !NMInterfaceVisualPreviewChoicesCurrent(app.choice),
              @"Targeted preview survived the background notification or wrote settings");
        NMInterfaceVerificationRecord(@"NMFixtureTabBar",@"tab",NO,@"end target fixture");
        [app.tab removeFromSuperview];
        [app.unapproved removeFromSuperview];
        [app.bar removeFromSuperview];
        [app.navigation popToRootViewControllerAnimated:NO];
        app.choice=nil;
        app.trialSettings=nil;
    }];
}

- (void)planScopedReviews {
    [self add:@"reset local review with both tab targets available" delay:0.15 check:^(NMVisualTestApp *app) {
        NSDictionary *last=NMInterfaceVisualReviewSnapshot();
        Check(NMVisualReviewEntries(last,NMTabGlassID).count==2,@"Background result erased the interrupted group");
        Check(NMInterfaceVisualClearReviews([last[@"revision"] unsignedIntegerValue]),@"Cannot reset review fixture");
        NMInterfaceVerificationRecord(@"NMFixtureTabBar",@"tab",YES,@"PRIVATE A");
        NMInterfaceVerificationRecord(@"NMOtherTabBar",@"tab",YES,@"PRIVATE B");
        app.beforeReview=NMInterfaceVerificationSnapshot();
        app.beforePreview=Saved();
        [app.window insertSubview:app.tab atIndex:0];
        [app.window insertSubview:app.unapproved atIndex:0];
        NMVisualPreviewViewController *page=[[NMVisualPreviewViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        [app.navigation pushViewController:page animated:NO];
        app.choice=NMInterfaceVisualPreviewChoices(NMTabGlassID);
        Check(app.choice.targets.count==2 && NMInterfaceVisualPreviewStartChoice(app.choice,@"NMFixtureTabBar"),
              @"Cannot start first comparison");
    }];
    [self add:@"record first class issue without granting a pass" delay:0.3 check:^(NMVisualTestApp *app) {
        Check(Material(app.tab) && !Material(app.unapproved) && NMInterfaceVisualPreviewStop(Generation()),
              @"Incorrect first comparison mount");
        NSDictionary *first=NMInterfaceVisualReviewSnapshot()[@"records"][NMTabGlassID];
        Check([first[@"targetClass"] isEqual:@"NMFixtureTabBar"] && [first[@"classNumber"] isEqual:@1] &&
              MarkTab(first,@"blank"),@"First class issue missing");
    }];
    [self add:@"reopen picker with a prior verdict for only one target" delay:0.25 check:^(NMVisualTestApp *app) {
        NMVisualPreviewViewController *page=(id)app.navigation.topViewController;
        Check([ReviewCell(page,0).detailTextLabel.text containsString:@"白屏"],@"Last result failed to refresh");
        Select(page,1,0);
    }];
    [self add:@"picker annotates only the tested class" delay:0.8 check:^(NMVisualTestApp *app) {
        NMVisualTargetViewController *picker=(id)app.navigation.topViewController;
        Check([picker isKindOfClass:NMVisualTargetViewController.class],@"Class picker missing after the first result");
        VerifyRows(picker,3);
        UITableViewCell *one=ReviewCell(picker,0), *two=ReviewCell(picker,1);
        Check([one.detailTextLabel.text containsString:@"白屏"] && [one.detailTextLabel.text containsString:@"#1"] &&
              [two.detailTextLabel.text isEqual:@"NMOtherTabBar"],@"A finding leaked onto B");
        VerifyDetailFits(one);
        Select(picker,0,1);
    }];
    [self add:@"new class confirmation does not warn about another record" delay:0.7 check:^(NMVisualTestApp *app) {
        UIAlertController *alert=(id)app.navigation.topViewController.presentedViewController;
        Check([alert isKindOfClass:UIAlertController.class] && [alert.message containsString:@"NMOtherTabBar"] &&
              ![alert.message containsString:@"替换"] && ![alert.message containsString:@"白屏"],
              @"First preview of B would replace A");
        [alert dismissViewControllerAnimated:NO completion:nil];
        app.choice=NMInterfaceVisualPreviewChoices(NMTabGlassID);
        Check(NMInterfaceVisualPreviewStartChoice(app.choice,@"NMOtherTabBar"),@"Start second comparison");
        [app.navigation popViewControllerAnimated:NO];
    }];
    [self add:@"active second target cannot inherit a white screen finding" delay:0.35 check:^(NMVisualTestApp *app) {
        NMVisualPreviewViewController *page=(id)app.navigation.topViewController;
        NSString *detail=ReviewCell(page,0).detailTextLabel.text;
        Check([detail containsString:@"NMOtherTabBar"] && ![detail containsString:@"白屏"] &&
              ![detail containsString:@"NMFixtureTabBar"] && !Material(app.tab) && Material(app.unapproved),
              @"Earlier target contaminated the running card");
        Check(NMInterfaceVisualPreviewStop(Generation()),@"Second comparison failed to end");
        NSDictionary *second=NMInterfaceVisualReviewSnapshot()[@"records"][NMTabGlassID];
        Check([second[@"classNumber"] isEqual:@2] && MarkTab(second,NMVisualFindingNormal),
              @"Second class cannot be marked independently");
        [app.unapproved removeFromSuperview];
    }];
    [self add:@"start group with only the first class attached" delay:0.2 check:^(NMVisualTestApp *app) {
        app.choice=NMInterfaceVisualPreviewChoices(NMTabGlassID);
        Check([app.choice previousRecordForClass:@"NMFixtureTabBar"] &&
              [app.choice previousRecordForClass:@"NMOtherTabBar"] && ![app.choice replacementForClass:nil] &&
              NMInterfaceVisualPreviewStartChoice(app.choice,nil),@"Group incorrectly inherited a class result");
    }];
    [self add:@"partially mounted group cannot be marked normal" delay:0.25 check:^(NMVisualTestApp *app) {
        NMFixtureTabBar *duplicate=[[NMFixtureTabBar alloc] initWithFrame:CGRectMake(0,0,290,60)];
        [app.window insertSubview:duplicate atIndex:0];
        Relayout(duplicate,12);
        NSDictionary *live=NMInterfaceVisualPreviewSnapshot();
        Check(Material(duplicate) && Material(app.tab) && [Live(NMTabGlassID)[@"mounted"] isEqual:@2] &&
              [live[@"targetCount"] isEqual:@2] && [live[@"mountedCount"] isEqual:@1],
              @"Instance count mistaken for class coverage");
        [duplicate removeFromSuperview];
        Check(NMInterfaceVisualPreviewStop(Generation()),@"Cannot stop partial group");
        NSDictionary *review=NMInterfaceVisualReviewSnapshot();
        NSArray *entries=NMVisualReviewEntries(review,NMTabGlassID);
        Check(entries.count==3 && [entries[0][@"missingClasses"] isEqual:@[@"NMOtherTabBar"]] &&
              !MarkTab(entries[0],NMVisualFindingNormal) && [entries[1][@"finding"] isEqual:NMVisualFindingNormal] &&
              [entries[2][@"finding"] isEqual:@"blank"],@"Partial result erased or borrowed a class verdict");
        NSString *report=NMVisualReviewReport(review,@{},@{});
        Check([report containsString:@"1/2 类曾挂载"] && [report containsString:@"#1"] && [report containsString:@"#2"] &&
              ![report containsString:@"NMOther"] && ![report containsString:@"NMFixture"] &&
              ![report containsString:@"PRIVATE"] && ![NMInterfaceVisualAdapterSnapshot().description containsString:@"TabBar"],
              @"Local hints leaked or useful anonymous data missing");
    }];
    [self add:@"open scoped comparison after partial group" delay:0.25 check:^(NMVisualTestApp *app) {
        NMVisualPreviewViewController *page=(id)app.navigation.topViewController;
        Check([ReviewCell(page,0).detailTextLabel.text containsString:@"1/2"],@"Group coverage missing from last result");
        Select(page,0,0);
    }];
    [self add:@"three adjoining records with independent scope and status" delay:0.8 check:^(NMVisualTestApp *app) {
        NMVisualReviewViewController *page=(id)app.navigation.topViewController;
        Check([page isKindOfClass:NMVisualReviewViewController.class] && [page.tableView numberOfRowsInSection:0]==8,
              @"A, B and group must coexist alongside the five untested effects");
        VerifyRows(page,3);
        UITableViewCell *group=ReviewCell(page,1), *second=ReviewCell(page,2), *first=ReviewCell(page,3);
        Check([group.detailTextLabel.text containsString:@"未挂载"] && [group.detailTextLabel.text containsString:@"NMOtherTabBar"] &&
              [group.detailTextLabel.text containsString:@"1/2"] && [second.textLabel.text containsString:@"显示与操作正常"] &&
              [second.detailTextLabel.text containsString:@"#2"] && [first.textLabel.text containsString:@"白屏"] &&
              [first.detailTextLabel.text containsString:@"#1"] &&
              ![first.accessibilityIdentifier isEqual:second.accessibilityIdentifier],@"Wrong outcome, order or row identity");
        VerifyDetailFits(group);
        Capture(app.window,@"review-scopes.png");
        FilterResults(page,NMVisualReviewFilterPending);
        Check([page.tableView numberOfRowsInSection:0]==1 && page.navigationItem.rightBarButtonItems.firstObject.enabled &&
              !page.navigationItem.rightBarButtonItems.lastObject.enabled,@"Pending filter or clear scope incorrect");
        Select(page,0,0);
    }];
    [self add:@"pending action sheet explains missing class and blocks pass" delay:0.7 check:^(NMVisualTestApp *app) {
        UIAlertController *alert=(id)app.navigation.topViewController.presentedViewController;
        Check([alert isKindOfClass:UIAlertController.class] && [alert.message containsString:@"NMOtherTabBar"] &&
              [alert.message containsString:@"1/2"],@"Wrong pending action identity");
        for (UIAlertAction *action in alert.actions)
            Check(![action.title isEqual:@"显示与操作正常"],@"Partial group allowed to pass");
        [alert dismissViewControllerAnimated:NO completion:nil];
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    }];
    [self add:@"issue filter shows and shares only the older first result" delay:0.35 check:^(NMVisualTestApp *app) {
        NMVisualReviewViewController *page=(id)app.navigation.topViewController;
        FilterResults(page,NMVisualReviewFilterIssues);
        VerifyRows(page,1);
        UITableViewCell *cell=ReviewCell(page,0);
        Check([page.tableView numberOfRowsInSection:0]==1 && [cell.textLabel.text containsString:@"白屏"] &&
              [cell.detailTextLabel.text containsString:@"NMFixtureTabBar"] &&
              [page.navigationItem.rightBarButtonItems.firstObject.accessibilityLabel isEqual:@"仅分享筛选结果"] &&
              !page.navigationItem.rightBarButtonItems.lastObject.enabled,@"Wrong filtered target or destructive scope");
        Capture(app.window,@"review-issues-dark.png");
        Select(page,0,0);
    }];
    [self add:@"older class can be edited without replacing the latest group" delay:0.7 check:^(NMVisualTestApp *app) {
        UIAlertController *alert=(id)app.navigation.topViewController.presentedViewController;
        Check([alert isKindOfClass:UIAlertController.class] && [alert.message containsString:@"NMFixtureTabBar"] &&
              ![alert.message containsString:@"NMOtherTabBar"],@"Selected index resolved to a sibling");
        [alert dismissViewControllerAnimated:NO completion:nil];
        NSDictionary *snapshot=NMInterfaceVisualReviewSnapshot();
        NSArray *records=NMVisualReviewEntries(snapshot,NMTabGlassID);
        Check(MarkTab(records[2],NMVisualFindingPending) &&
              !NMInterfaceVisualRecordFinding(@"lag",NMTabGlassID,[records[2][@"generation"] unsignedIntegerValue],
                  [snapshot[@"revision"] unsignedIntegerValue]) &&
              [NMInterfaceVisualReviewSnapshot()[@"records"][NMTabGlassID] isEqual:records.firstObject],
              @"Update reordered history or a stale sheet changed an independent finding");
    }];
    [self add:@"empty filter disables sharing without deleting other rows" delay:0.3 check:^(NMVisualTestApp *app) {
        NMVisualReviewViewController *page=(id)app.navigation.topViewController;
        NSString *footer=[page.tableView.dataSource tableView:page.tableView titleForFooterInSection:0];
        Check([page.tableView numberOfRowsInSection:0]==0 && [footer containsString:@"尚未标记异常"] &&
              !page.navigationItem.rightBarButtonItems.firstObject.enabled &&
              !page.navigationItem.rightBarButtonItems.lastObject.enabled,@"Empty filtered view shares or clears hidden data");
        FilterResults(page,NMVisualReviewFilterPending);
        Check([page.tableView numberOfRowsInSection:0]==2,@"Edited trial did not move into pending");
        FilterResults(page,NMVisualReviewFilterAll);
        Check([page.tableView numberOfRowsInSection:0]==8 && page.navigationItem.rightBarButtonItems.lastObject.enabled,
              @"Switching back to all did not restore rows and controls");
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleLight;
        [app.navigation popViewControllerAnimated:NO];
    }];
    [self add:@"retest picker presents independent class and group histories" delay:0.3 check:^(NMVisualTestApp *app) {
        NMVisualPreviewViewController *page=(id)app.navigation.topViewController;
        Select(page,1,1);
    }];
    [self add:@"group warning preserves previous individual outcomes" delay:0.8 check:^(NMVisualTestApp *app) {
        NMVisualTargetViewController *page=(id)app.navigation.topViewController;
        Check([page isKindOfClass:NMVisualTargetViewController.class],@"Missing comparison picker");
        VerifyRows(page,3);
        UITableViewCell *group=[page.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
        Check([ReviewCell(page,0).detailTextLabel.text containsString:@"待核对"] &&
              [ReviewCell(page,1).detailTextLabel.text containsString:@"显示与操作正常"] &&
              [group.detailTextLabel.text containsString:@"1/2"],@"Picker lost prior verdicts or coverage");
        Capture(app.window,@"targets-reviewed.png");
        Select(page,1,0);
    }];
    [self add:@"admit exact group retest with the second target detached" delay:0.7 check:^(NMVisualTestApp *app) {
        UIAlertController *alert=(id)app.navigation.topViewController.presentedViewController;
        Check([alert isKindOfClass:UIAlertController.class] && [alert.message containsString:@"只替换「整组预览」"] &&
              ![alert.message containsString:@"显示与操作正常"],@"Retest warned about the wrong record");
        [alert dismissViewControllerAnimated:NO completion:nil];
        app.choice=NMInterfaceVisualPreviewChoices(NMTabGlassID);
        Check(NMInterfaceVisualPreviewStartChoice(app.choice,nil) &&
              NMVisualReviewEntries(NMInterfaceVisualReviewSnapshot(),NMTabGlassID).count==2,
              @"A group retest lost a completed single-class record");
        [app.navigation popViewControllerAnimated:NO];
    }];
    [self add:@"attach second class after the first successful group mount" delay:0.25 check:^(NMVisualTestApp *app) {
        NMVisualPreviewViewController *page=(id)app.navigation.topViewController;
        NSString *text=ReviewCell(page,0).detailTextLabel.text;
        Check([text containsString:@"1/2"] && ![text containsString:@"显示与操作正常"] &&
              ![text containsString:@"待核对"] && Material(app.tab),@"Live group borrowed a saved single-class verdict");
        [app.window insertSubview:app.unapproved atIndex:0];
        Check(Material(app.unapproved) && [NMInterfaceVisualPreviewSnapshot()[@"mountedCount"] isEqual:@2],
              @"Evidence collection stopped at the first class");
    }];
    [self add:@"coverage refreshes while evidence remains mounted" delay:1.35 check:^(NMVisualTestApp *app) {
        NMVisualPreviewViewController *page=(id)app.navigation.topViewController;
        Check([ReviewCell(page,0).detailTextLabel.text containsString:@"2/2"],@"Preview did not refresh the second mount");
        PressItem(page.navigationItem.rightBarButtonItem);
        NSArray *entries=NMVisualReviewEntries(NMInterfaceVisualReviewSnapshot(),NMTabGlassID);
        Check(entries.count==3 && !entries[0][@"missingClasses"] && MarkTab(entries[0],NMVisualFindingNormal) &&
              [entries[1][@"finding"] isEqual:NMVisualFindingNormal] &&
              [entries[2][@"finding"] isEqual:NMVisualFindingPending],@"Fully mounted group cannot be marked independently");
    }];
    [self add:@"scoped review cleanup restores controls and native surfaces" delay:0.3 check:^(NMVisualTestApp *app) {
        Check(!Material(app.tab) && !Material(app.unapproved) && [app.beforePreview isEqual:Saved()] &&
              [app.beforeReview isEqual:NMInterfaceVerificationSnapshot()],@"Review or retest changed saved state");
        Check(NMInterfaceVisualClearReviews([NMInterfaceVisualReviewSnapshot()[@"revision"] unsignedIntegerValue]) &&
              !NMInterfaceVisualPreviewSnapshot().count && !NMInterfaceVisualReviewSnapshot()[@"siblings"] &&
              !NMInterfaceVisualPreviewChoicesCurrent(app.choice),@"Cleanup left a retest action or sibling records behind");
        [app.tab removeFromSuperview];
        [app.unapproved removeFromSuperview];
        [app.navigation popToRootViewControllerAnimated:NO];
        NMInterfaceVerificationRecord(@"NMFixtureTabBar",@"tab",NO,@"end scoped review");
        NMInterfaceVerificationRecord(@"NMOtherTabBar",@"tab",NO,@"end scoped review");
        app.choice=nil;
    }];
}

- (void)planNativeSurfaces {
    [self add:@"present exact settings tab with a populated table" delay:0.3 check:^(NMVisualTestApp *app) {
        [app.window.rootViewController dismissViewControllerAnimated:NO completion:nil];
        Check(!NMSettingsIsTabHost([NMLookalikeSettings new]),@"Settings subclass passed the exact-host check");
        NMSettingTabViewController *host=[NMSettingTabViewController new];
        host.title=@"设置";
        app.navigation=[[UINavigationController alloc] initWithRootViewController:host];
        app.window.rootViewController=app.navigation;
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleLight;
        [app.window makeKeyAndVisible];
        app.settingsList=[[UITableView alloc] initWithFrame:host.view.bounds style:UITableViewStyleInsetGrouped];
        app.settingsList.autoresizingMask=UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        app.settingsList.dataSource=host;
        [host.view addSubview:app.settingsList];
    }];
    [self add:@"inline header preserves rows and opens exactly one plugin" delay:0.4 check:^(NMVisualTestApp *app) {
        NMSettingTabViewController *host=(id)app.navigation.topViewController;
        UITableView *list=app.settingsList;
        NMSettingsEntryAttach(host);
        UIControl *entry=(id)list.tableHeaderView;
        NMSettingsEntryAttach(host);
        [list layoutIfNeeded];
        Check([entry isKindOfClass:UIControl.class] && [entry.accessibilityIdentifier isEqual:@"NCMEnhance.inlineEntry"] &&
              entry==list.tableHeaderView && !host.navigationItem.rightBarButtonItems.count &&
              list.dataSource==host && [list numberOfRowsInSection:0]==4 && NMInterfaceHierarchyIsSettingsView(entry),
              @"List entry replaced the host's model, duplicated itself or escaped the plugin boundary");
        Capture(app.window,@"inline-settings.png");
        [entry sendActionsForControlEvents:UIControlEventTouchUpInside];
        [entry sendActionsForControlEvents:UIControlEventTouchUpInside];
        UINavigationController *sheet=(id)host.presentedViewController;
        Check([sheet isKindOfClass:UINavigationController.class] && sheet.viewControllers.count==1 &&
              [sheet.topViewController isKindOfClass:NMEnhanceSettingsController.class],@"Inline tap failed");
    }];
    [self add:@"honor reclaimed header and schedule a replacement table" delay:0.95 check:^(NMVisualTestApp *app) {
        NMSettingTabViewController *host=(id)app.navigation.topViewController;
        [host dismissViewControllerAnimated:NO completion:nil];
        UIView *native=[[UIView alloc] initWithFrame:CGRectMake(0,0,300,58)];
        app.settingsList.tableHeaderView=native;
        NMSettingsEntryAttach(host);
        NMSettingsEntryAttach(host);
        Check(app.settingsList.tableHeaderView==native && !app.settingsList.tableFooterView,
              @"Plugin fought the host after the header was reclaimed");
        [app.settingsList removeFromSuperview];
        app.settingsList=[[UITableView alloc] initWithFrame:host.view.bounds style:UITableViewStyleGrouped];
        app.settingsList.tableHeaderView=[[UIView alloc] initWithFrame:CGRectMake(0,0,300,44)];
        app.settingsList.tableHeaderView.tag=123;
        [host.view addSubview:app.settingsList];
        NMSettingsInlineScheduleLayout(host);
        NMSettingsInlineScheduleLayout(host);
    }];
    [self add:@"preserve native header and both occupied slots" delay:0.25 check:^(NMVisualTestApp *app) {
        UIViewController *host=app.navigation.topViewController;
        UITableView *previous=app.settingsList;
        Check(previous.tableHeaderView.tag==123 &&
              [previous.tableFooterView.accessibilityIdentifier isEqual:@"NCMEnhance.inlineEntry"],
              @"Rebuilt table lost its native header or missed footer fallback");
        [previous removeFromSuperview];
        UITableView *busy=[[UITableView alloc] initWithFrame:host.view.bounds style:UITableViewStylePlain];
        UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,300,48)];
        UIView *footer=[[UIView alloc] initWithFrame:header.frame];
        busy.tableHeaderView=header;
        busy.tableFooterView=footer;
        [host.view addSubview:busy];
        NMSettingsEntryAttach(host);
        Check(!previous.tableFooterView && previous.tableHeaderView.tag==123 &&
              busy.tableHeaderView==header && busy.tableFooterView==footer && !host.navigationItem.rightBarButtonItem,
              @"Occupied host slots or old attachment were overwritten");
        [busy removeFromSuperview];
        UICollectionViewFlowLayout *flow=[UICollectionViewFlowLayout new];
        app.settingsCollection=[[UICollectionView alloc] initWithFrame:host.view.bounds collectionViewLayout:flow];
        app.settingsCollection.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
        [host.view addSubview:app.settingsCollection];
        NMSettingsEntryAttach(host);
        CGFloat top=app.settingsCollection.contentInset.top;
        NMSettingsEntryAttach(host);
        Check(top>=50 && app.settingsCollection.contentInset.top==top && !app.settingsCollection.dataSource,
              @"Collection row occupied cells or accumulated insets");
    }];
    [self add:@"collection inset survives host takeover and late list changes" delay:0.2 check:^(NMVisualTestApp *app) {
        UIViewController *host=app.navigation.topViewController;
        UICollectionView *list=app.settingsCollection;
        list.contentInset=UIEdgeInsetsMake(19,0,14,0);
        NMSettingsEntryAttach(host);
        NMSettingsEntryAttach(host);
        Check(list.contentInset.top==19 && list.contentInset.bottom==14,@"Host inset edit was lost");
        for (UIView *node in list.subviews)
            Check(![node.accessibilityIdentifier isEqual:@"NCMEnhance.inlineEntry"],@"Abandoned collection entry survived");
        app.window.rootViewController=[UIViewController new];
        app.window.rootViewController.view.backgroundColor=UIColor.systemGroupedBackgroundColor;
        app.navigation=nil;
        app.settingsList=nil;
        app.settingsCollection=nil;
        [app.window makeKeyAndVisible];
        Set(@"interface.runtime_observer",NO);
        Set(NMTabGlassID,NO);
        Set(@"experience.internal_ads",YES);
        app.trialSettings=Saved();
    }];
    [self add:@"present RN settings fixture and settle navigation" delay:0.3 check:^(NMVisualTestApp *app) {
        NMRCTPageViewController *host=[NMRCTPageViewController new];
        host.moduleName=@"rn-setting";
        app.navigation=[[UINavigationController alloc] initWithRootViewController:host];
        app.window.rootViewController=app.navigation;
        [app.window makeKeyAndVisible];
        [app expectController:NMRCTPageViewController.class depth:1 search:NO];
    }];
    [self add:@"RN settings entry preserves nonzero native insets" delay:0.3 check:^(NMVisualTestApp *app) {
        NMRCTPageViewController *host=(id)app.navigation.topViewController;
        [app.window layoutIfNeeded];
        [host.view layoutIfNeeded];
        Check(host.view.window==app.window && CGRectGetWidth(host.view.bounds)>160 &&
              CGRectGetHeight(host.view.bounds)>160,@"RN test host is not visible or laid out");
        RCTScrollView *wrapper=[[RCTScrollView alloc] initWithFrame:host.view.bounds];
        wrapper.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        UIScrollView *list=[[UIScrollView alloc] initWithFrame:wrapper.bounds];
        list.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        list.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
        list.contentSize=CGSizeMake(CGRectGetWidth(list.bounds),CGRectGetHeight(list.bounds)*2);
        list.contentInset=UIEdgeInsetsMake(18,0,12,0);
        list.contentOffset=CGPointMake(0,-18);
        [wrapper addSubview:list]; [host.view addSubview:wrapper];
        [host.view layoutIfNeeded];
        Check(list.window==app.window && CGRectGetHeight(list.bounds)>160 &&
              CGRectGetWidth(list.bounds)>160,@"RN scroll fixture is not visible or laid out");
        Check(NMSettingsIsTabHost(host),@"Known RN settings route not recognized");
        NMSettingsEntryAttach(host);
        UIView *entry=NamedChild(list,@"NCMEnhance.inlineEntry");
        CGFloat top=list.contentInset.top;
        NMSettingsEntryAttach(host);
        Check(entry && NamedChild(list,@"NCMEnhance.inlineEntry")==entry &&
              top>18 && list.contentInset.top==top && list.contentInset.bottom==12,
              [NSString stringWithFormat:@"RN row did not preserve native insets or duplicated itself: entry=%d, stable=%d, top=%.2f, current=%.2f, bottom=%.2f, bounds=%@",
                entry!=nil,NamedChild(list,@"NCMEnhance.inlineEntry")==entry,top,list.contentInset.top,list.contentInset.bottom,NSStringFromCGRect(list.bounds)]);
        host.moduleName=@"rn-account";
        Check(!NMSettingsIsTabHost(host),@"Unrelated RN module was accepted");
        NMSettingsInlineScheduleLayout(host);
        Check(!NamedChild(list,@"NCMEnhance.inlineEntry") &&
              list.contentInset.top==18 && list.contentInset.bottom==12,@"RN route change did not restore original insets");
        app.window.rootViewController=[UIViewController new];
        app.navigation=nil;
        [app.window makeKeyAndVisible];
    }];
    [self add:@"prepare live host components before opt in" delay:0.25 check:^(NMVisualTestApp *app) {
        for (NSString *identifier in NMVisualFeatureBits()) Set(identifier,NO);
        app.beforeReview=NMInterfaceVerificationSnapshot();
        app.window.rootViewController=[NMPlayViewController new];
        [app.window makeKeyAndVisible];
        UIView *root=app.window.rootViewController.view;
        CGFloat w=root.bounds.size.width, h=root.bounds.size.height;
        app.hostPlayer=[[NMPlayView alloc] initWithFrame:root.bounds];
        app.homeBar=[[NMHomeTabbarView alloc] initWithFrame:CGRectMake(0,h-82,w,82)];
        app.hostMini=[[NMTabBarPlayingMediaView alloc] initWithFrame:CGRectMake(12,h-154,w-24,60)];
        app.hostMini.backgroundColor=UIColor.systemIndigoColor;
        app.songContent=[[NMTabBarMediaSongView alloc] initWithFrame:app.hostMini.bounds];
        [app.hostMini addSubview:app.songContent];
        app.button=[UIButton buttonWithType:UIButtonTypeSystem];
        app.button.frame=CGRectMake(18,6,52,48);
        [app.hostMini addSubview:app.button];
        [root addSubview:app.hostPlayer];
        [root addSubview:app.homeBar];
        [root addSubview:app.hostMini];
        NMInterfaceVisualAdapterHostAppeared(app.window.rootViewController);
        Check(!Material(app.homeBar) && !Material(app.hostMini) && !Material(app.hostPlayer) &&
              ![NMHostAttachedContainers() containsObject:app.hostMini],@"Off state scanned or styled the page");
        Set(NMPlaybarGlassID,YES);
        Set(NMPlaybarShadowID,YES);
    }];
    [self add:@"discover already attached media without approving any class" delay:0.25 check:^(NMVisualTestApp *app) {
        NSDictionary *snapshot=NMInterfaceVisualAdapterSnapshot();
        Check(Material(app.hostMini) && !Material(app.homeBar) && !Material(app.hostPlayer) &&
              !Material(app.songContent) && app.hostMini.layer.shadowOpacity>0 &&
              [app.hostMini hitTest:app.button.center withEvent:nil]==app.button,@"Mini hit area or role isolation failed");
        Check([Live(NMPlaybarGlassID)[@"automatic"] isEqual:@1] &&
              [Live(NMPlaybarGlassID)[@"mounted"] isEqual:@1] &&
              [snapshot[@"hostNodes"] unsignedIntegerValue]<=384 &&
              [app.beforeReview isEqual:NMInterfaceVerificationSnapshot()] &&
              !NMInterfaceHierarchyLiveSamples().count,@"Auto match wrote an approval or fabricated samples");
        Set(NMTabGlassID,YES);
        Set(NMTabShadowID,YES);
        Set(@"interface.verified_visual_adapter",YES);
        Set(@"interface.player_softening",YES);
    }];
    [self add:@"all six saved effects use exact live host roles" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(Material(app.homeBar) && Material(app.hostMini) && Material(app.hostPlayer) &&
              app.homeBar.layer.shadowOpacity>0 && app.hostMini.layer.shadowOpacity>0 &&
              app.homeBar.layer.cornerRadius>0 && !Material(app.songContent),@"Host styles did not mount separately");
        for (NSString *identifier in NMVisualFeatureBits()) {
            NSDictionary *live=Live(identifier);
            Check([live[@"mounted"] unsignedIntegerValue]>0 && [live[@"automatic"] unsignedIntegerValue]>0,
                  [@"Missing host effect " stringByAppendingString:identifier]);
        }
        NSUInteger scans=[NMInterfaceVisualAdapterSnapshot()[@"hostPasses"] unsignedIntegerValue];
        Relayout(app.homeBar,256);
        Check([NMInterfaceVisualAdapterSnapshot()[@"hostPasses"] unsignedIntegerValue]==scans &&
              app.homeBar.materialInsertions==1,@"Stable layouts performed discovery or reinserted material");
        CGRect initial=app.homeBar.frame;
        app.homeBar.frame=CGRectMake(0,72,initial.size.width,initial.size.height);
        NMInterfaceVisualAdapterRefresh(app.homeBar);
        Check(!Material(app.homeBar) && Material(app.hostMini) &&
              [NMHostContainerStatus(app.homeBar) isEqual:@"position"],@"Header was treated as bottom navigation");
        app.homeBar.frame=initial;
        NMInterfaceVisualAdapterRefresh(app.homeBar);
        app.floatingMini=[[NMTabBarPlayingMediaFloatingView alloc] initWithFrame:app.hostMini.frame];
        [app.hostMini.superview addSubview:app.floatingMini];
    }];
    [self add:@"ambiguous media transition suspends both matching views" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(!Material(app.hostMini) && !Material(app.floatingMini) && Material(app.homeBar) &&
              [NMHostContainerStatus(app.hostMini) isEqual:@"ambiguous"] &&
              [app.hostMini.backgroundColor isEqual:UIColor.systemIndigoColor],@"Duplicate media was styled");
        app.hostMini.hidden=YES;
        NMInterfaceVisualAdapterHostAppeared(app.window.rootViewController);
    }];
    [self add:@"floating media resumes and respects explicit refusal" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(!Material(app.hostMini) && Material(app.floatingMini) && Material(app.homeBar) &&
              [Live(NMPlaybarGlassID)[@"mounted"] isEqual:@1] &&
              [app.beforeReview isEqual:NMInterfaceVerificationSnapshot()],@"Failed to follow a unique floating player");
        NMInterfaceVerificationRecord(@"NMTabBarPlayingMediaFloatingView",@"playbar",NO,@"simulated refusal");
    }];
    [self add:@"rejected floating media stays off with saved switches on" delay:0.25 check:^(NMVisualTestApp *app) {
        NMInterfaceVisualAdapterRefresh(app.floatingMini);
        Check(!Material(app.floatingMini) && [Saved()[NMPlaybarGlassID] boolValue] && Material(app.homeBar) &&
              [Live(NMPlaybarGlassID)[@"mounted"] isEqual:@0],@"Refusal was overwritten by host matching");
        [app.floatingMini removeFromSuperview];
        app.hostMini.hidden=NO;
        for (NSString *identifier in NMVisualFeatureBits()) Set(identifier,NO);
    }];
    [self add:@"live host cleanup keeps ads and original controls" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(!Material(app.homeBar) && !Material(app.hostMini) && !Material(app.hostPlayer) &&
              !app.homeBar.layer.shadowOpacity && !app.homeBar.layer.cornerRadius &&
              [app.hostMini.backgroundColor isEqual:UIColor.systemIndigoColor] &&
              app.button.superview==app.hostMini && [Saved()[@"experience.internal_ads"] boolValue],
              @"Releasing live styles changed host controls, fills or ad preferences");
        [app.hostMini removeFromSuperview];
        [app.homeBar removeFromSuperview];
        [app.hostPlayer removeFromSuperview];
        app.hostMini=nil;
        app.floatingMini=nil;
        app.hostPlayer=nil;
        app.songContent=nil;
        app.window.rootViewController=[UIViewController new];
        app.window.rootViewController.view.backgroundColor=UIColor.systemGroupedBackgroundColor;
        [app.window makeKeyAndVisible];
        for (NSString *identifier in NMVisualFeatureBits()) Set(identifier,[app.trialSettings[identifier] boolValue]);
    }];
    [self add:@"only one visible home bar is eligible without general sampling" delay:0.3 check:^(NMVisualTestApp *app) {
        UIView *root=app.window.rootViewController.view;
        CGSize size=root.bounds.size;
        CGFloat height=58+root.safeAreaInsets.bottom;
        CGRect frame=CGRectMake(0,size.height-height,size.width,height);
        app.homeBar=[[NMHomeTabbarView alloc] initWithFrame:frame];
        app.homeBar.backgroundColor=UIColor.systemBackgroundColor;
        [root addSubview:app.homeBar];
        NSDictionary *review=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *row=review[@"homeCandidate"];
        NSUInteger generation=[review[@"generation"] unsignedIntegerValue];
        Check([row[@"class"] isEqual:@"NMHomeTabbarView"] && [row[@"observations"] isEqual:@0] &&
              !NMInterfaceHierarchySnapshot()[@"counts"][@"NMHomeTabbarView"] && !NMInterfaceStableCandidates().count &&
              ![NMInterfaceComponentReviewSnapshot(NMPlaybarGlassID)[@"homeCandidate"] count] &&
              !NMInterfaceVerificationIsApproved(@"NMHomeTabbarView",@"tab") && !Material(app.homeBar),
              @"Direct review fabricated observations, switched roles or approved the bar");
        NMHomeTabbarView *duplicate=[[NMHomeTabbarView alloc] initWithFrame:frame];
        [root addSubview:duplicate];
        Check(!NMHomeTabBarTicket() && !NMInterfaceCommitReviewDecision(row,nil,generation,YES),
              @"Ambiguous home bar accepted");
        duplicate.hidden=YES;
        Check([NMHomeTabBarTicket() isEqual:row[@"homeTicket"]],@"Hidden sibling blocked the real tab");
        [duplicate removeFromSuperview];
        app.homeBar.frame=CGRectOffset(frame,0,-200);
        Check(!NMInterfaceCommitReviewDecision(row,nil,generation,YES),@"Bar away from the bottom was approved");
        app.homeBar.frame=frame;
        [app.homeBar removeFromSuperview];
        [root addSubview:app.homeBar];
        Check(!NMInterfaceCommitReviewDecision(row,nil,generation,YES),@"Old ticket reused after detachment");
        NMSettingsEntryOpen(app.window.rootViewController);
        app.navigation=(id)app.window.rootViewController.presentedViewController;
    }];
    [self add:@"unapproved single test leaves ad switches unchanged" delay:0.95 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *page=(id)app.navigation.topViewController;
        [page confirmConfigurationForSingleFeature:NMFeatureWithIdentifier(NMTabGlassID)];
        Check([app.navigation.topViewController isKindOfClass:NMInterfaceVerificationViewController.class] &&
              [app.trialSettings isEqual:Saved()],@"Unapproved trial attempted a destructive switch");
    }];
    [self add:@"singleton verification appears without observer opt in" delay:0.7 check:^(NMVisualTestApp *app) {
        NMInterfaceVerificationViewController *page=(id)app.navigation.topViewController;
        NSInteger pending=ReviewSection(page,@"可核对");
        Check([page.tableView numberOfRowsInSection:pending]==1,
              @"Live home bar missing from verification under the plugin sheet");
        [app.navigation popToRootViewControllerAnimated:NO];
    }];
    [self add:@"navigate to optional home glass" delay:0.3 check:^(NMVisualTestApp *app) {
        Select((id)app.navigation.topViewController,1,0);
    }];
    [self add:@"request home glass through the real switch" delay:0.7 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *panel=(id)app.navigation.topViewController;
        UISwitch *toggle=(id)VisibleSwitch(panel,NMTabGlassID).accessoryView;
        Check(toggle && !toggle.on,@"Missing default-off home toggle");
        toggle.on=YES;
        [toggle sendActionsForControlEvents:UIControlEventValueChanged];
        Check(!toggle.on && [Saved() isEqual:app.trialSettings] && !Material(app.homeBar),
              @"Toggle committed before consent");
    }];
    [self add:@"home alert dismissal saves no approval or preference" delay:0.65 check:^(NMVisualTestApp *app) {
        UIAlertController *alert=(id)app.navigation.topViewController.presentedViewController;
        Check([alert isKindOfClass:UIAlertController.class] && alert.actions.count==2 &&
              [alert.message containsString:@"NMHomeTabbarView"],@"Confirmation did not identify the exact component");
        [app.window.rootViewController dismissViewControllerAnimated:NO completion:nil];
        app.navigation=nil;
    }];
    [self add:@"confirm current home instance with observation disabled" delay:0.35 check:^(NMVisualTestApp *app) {
        Check(!NMInterfaceVerificationIsApproved(@"NMHomeTabbarView",@"tab") && [Saved() isEqual:app.trialSettings],
              @"Dismissal mutated the configuration");
        UIView *root=app.window.rootViewController.view;
        NSArray *names=@[@"house.fill",@"safari",@"music.note.list",@"person.crop.circle"];
        CGFloat width=CGRectGetWidth(app.homeBar.bounds)/names.count;
        for (NSUInteger i=0;i<names.count;i++) {
            UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
            button.frame=CGRectMake(i*width,0,width,58);
            [button setImage:[UIImage systemImageNamed:names[i]] forState:UIControlStateNormal];
            button.tintColor=i==0 ? UIColor.systemRedColor : UIColor.labelColor;
            [button addTarget:app action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
            [app.homeBar addSubview:button];
            if (i==0) app.button=button;
            UIView *swatch=[[UIView alloc] initWithFrame:CGRectMake(i*width,CGRectGetMaxY(root.bounds)-180,width,180)];
            swatch.backgroundColor=[(i%2 ? UIColor.systemBlueColor : UIColor.systemOrangeColor) colorWithAlphaComponent:0.25];
            [root insertSubview:swatch belowSubview:app.homeBar];
        }
        NSDictionary *review=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        Check(NMInterfaceCommitReviewDecision(review[@"homeCandidate"],nil,
              [review[@"generation"] unsignedIntegerValue],YES),@"A fresh home ticket could not be approved");
        Set(NMTabGlassID,YES);
    }];
    [self add:@"capsule material uses safe area and retains button hits" delay:0.4 check:^(NMVisualTestApp *app) {
        NMHomeTabbarView *bar=app.homeBar;
        UIVisualEffectView *material=Material(bar);
        CGRect f=material.frame;
        Check(material.effect && !material.userInteractionEnabled && CGRectGetMinX(f)>0 &&
              CGRectGetMaxX(f)<CGRectGetWidth(bar.bounds) && CGRectGetMinY(f)>0 &&
              CGRectGetMaxY(f)<=CGRectGetHeight(bar.bounds)-bar.safeAreaInsets.bottom+0.5 &&
              fabs(material.layer.cornerRadius-CGRectGetHeight(f)*0.5)<0.5 &&
              [bar.backgroundColor isEqual:UIColor.clearColor],@"Bad capsule geometry or host fill");
        NSDictionary *snapshot=NMInterfaceVisualAdapterSnapshot();
        BOOL glass=ExpectAutomaticGlass();
        Check([material.effect isKindOfClass:(glass ? NSClassFromString(@"UIGlassEffect") : UIBlurEffect.class)] &&
              [snapshot[@"nativeGlassMounted"] unsignedIntegerValue]==(glass ? 1u : 0u) &&
              [snapshot[@"blurMounted"] unsignedIntegerValue]==(glass ? 0u : 1u) &&
              [snapshot[@"homeBarReady"] boolValue],@"Material telemetry does not match UIKit");
        NSUInteger taps=app.taps;
        Check([bar hitTest:app.button.center withEvent:nil]==app.button,@"Capsule intercepted the tab");
        [app.button sendActionsForControlEvents:UIControlEventTouchUpInside];
        Relayout(bar,32);
        Check(app.taps==taps+1 && bar.materialInsertions==1 && Material(bar)==material,
              @"Repeated layout replaced buttons or the capsule");
        Capture(app.window,@"home-glass.png");
        CGRect original=bar.frame;
        bar.frame=CGRectOffset(original,0,-200);
        NMInterfaceVisualAdapterRefresh(bar);
        Check(!Material(bar) && [bar.backgroundColor isEqual:UIColor.systemBackgroundColor],
              @"Moved bar kept the capsule or lost its saved background");
        bar.frame=original;
        NMInterfaceVisualAdapterRefresh(bar);
        Check(Material(bar) && [Live(NMTabGlassID)[@"paused"] isEqual:@0],@"Returning bar did not recover");
        bar.backgroundColor=UIColor.systemTealColor;
        Set(NMTabGlassID,NO);
    }];
    [self add:@"release home glass without reverting a host repaint" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(!Material(app.homeBar) && [app.homeBar.backgroundColor isEqual:UIColor.systemTealColor] &&
              [Saved() isEqual:app.trialSettings],@"Restoration overwrote a host edit or a separate preference");
        Set(NMTabGlassID,YES);
    }];
    [self add:@"revoke live approval while glass remains requested" delay:0.25 check:^(NMVisualTestApp *app) {
        NSDictionary *review=NMInterfaceComponentReviewSnapshot(NMTabGlassID);
        NSDictionary *row=[review[@"groups"][@"approved"] firstObject];
        Check(Material(app.homeBar) && NMInterfaceCommitReviewDecision(row,review[@"records"][@"tab|NMHomeTabbarView"],
              [review[@"generation"] unsignedIntegerValue],NO),@"Current home bar cannot be revoked");
    }];
    [self add:@"home cleanup leaves no overlay or fabricated samples" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(!Material(app.homeBar) && [app.homeBar.backgroundColor isEqual:UIColor.systemTealColor] &&
              [Saved()[NMTabGlassID] boolValue] && [Saved()[@"experience.internal_ads"] boolValue] &&
              ![NMInterfaceComponentReviewSnapshot(NMTabGlassID)[@"homeCandidate"] count] &&
              NMVisualDenialMatches(NMInterfaceVerificationSnapshot()[@"tab|NMHomeTabbarView"],@"NMHomeTabbarView",@"tab"),
              @"Revocation mutated saved feature switches, exposed a direct approval or lost the rejection");
        [app.homeBar removeFromSuperview];
        Check(!NMHomeTabBarTicket() && !NMHomeTabBarAttachments().count && !NMInterfaceHierarchyLiveSamples().count,
              @"Detached bar left evidence");
        Set(NMTabGlassID,NO);
        Set(@"experience.internal_ads",NO);
    }];
}

- (void)planStrongGlass {
    [self add:@"strong glass independent compatibility and visible recovery" delay:0.4 check:^(NMVisualTestApp *app) {
        NSDictionary *saved=Saved();
        for (NSString *idn in NMVisualFeatureBits()) Set(idn,NO);
        UIViewController *previous=app.window.rootViewController;
        UIViewController *host=[UIViewController new];
        app.window.rootViewController=host;
        [app.window makeKeyAndVisible];
        [host.view layoutIfNeeded];
        UIView *root=host.view;
        CGSize size=root.bounds.size;
        NMHomeTabbarView *bottom=[[NMHomeTabbarView alloc] initWithFrame:CGRectMake(0,size.height-70,size.width,70)];
        NMHomeTabbarView *top=[[NMHomeTabbarView alloc] initWithFrame:CGRectMake(0,45,size.width,44)];
        NMTabBarPlayingMediaView *mini=[[NMTabBarPlayingMediaView alloc] initWithFrame:CGRectMake(12,size.height-124,size.width-24,48)];
        UIColor *fill=UIColor.systemIndigoColor;
        bottom.backgroundColor=fill;
        mini.backgroundColor=fill;
        [root addSubview:top]; [root addSubview:bottom]; [root addSubview:mini];
        NSArray *captions=@[@"首页",@"关注",@"我的"];
        NSMutableArray<UILabel *> *tabTitles=[NSMutableArray array];
        for (NSUInteger i=0; i<captions.count; i++) {
            UIView *wrapper=[[UIView alloc] initWithFrame:CGRectMake(i*size.width/3,0,size.width/3,42)];
            UILabel *label=[[UILabel alloc] initWithFrame:CGRectMake(6,8,wrapper.bounds.size.width-12,24)];
            label.text=captions[i]; label.textAlignment=NSTextAlignmentCenter;
            [wrapper addSubview:label]; [bottom addSubview:wrapper]; [tabTitles addObject:label];
        }
        NSUInteger captionCount=0;
        Check(NMHomeBarLiveControlCount(bottom,bottom.bounds,&captionCount)==3 && captionCount==3,
              @"Nested native tab captions must identify all three positions");
        tabTitles[1].hidden=YES;
        Check(NMHomeBarLiveControlCount(bottom,bottom.bounds,&captionCount)==2 && captionCount==2,
              @"A hidden caption cannot certify an occupied tab");
        tabTitles[1].hidden=NO;
        NMHomeTabbarView *emptyDock=[[NMHomeTabbarView alloc] initWithFrame:bottom.frame];
        [root insertSubview:emptyDock belowSubview:bottom];
        UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
        button.frame=CGRectMake(8,0,80,44); [mini addSubview:button];
        NMHomeBarStyle previousStyle=NMHomeBarSavedStyle();
        NMHomeBarStyle compatible=previousStyle;
        compatible.renderer=NMBarRendererCompatible;
        compatible.playbarRenderer=NMBarRendererCompatible;
        Check(NMHomeBarSaveStyle(compatible,previousStyle),@"Select compatible material");
        Set(NMStrongGlassID(@"strategy"),YES);
        Set(NMTabGlassID,YES); Set(NMPlaybarGlassID,YES);
        NMStrongGlassReconcileWindow(app.window);
        Check(!Material(bottom),@"Strong mode must respect prior rejection");
        NMInterfaceVerificationRecord(@"NMHomeTabbarView",@"tab",YES,@"strong compatibility fixture");
        NMStrongGlassReconcileWindow(app.window);
        Check(Material(bottom) && Material(mini) && !Material(top) && !Material(emptyDock),
              @"Strong compatibility must select the real navigation row, not an empty same-sized dock");
        Check(CGRectContainsRect(Material(bottom).frame,[tabTitles[1] convertRect:tabTitles[1].bounds toView:bottom]),
              @"The floating background must cover the nested caption");
        Check(!Material(bottom).userInteractionEnabled && tabTitles[1].superview.superview==bottom,
              @"Navigation controls must stay in their original hierarchy");
        Check([Material(bottom).effect isKindOfClass:UIBlurEffect.class] && !Material(mini).userInteractionEnabled &&
              button.superview==mini,@"Strong compatibility must preserve host controls and use blur");
        NMHomeBarStyle native=compatible;
        native.renderer=NMBarRendererNative;
        Check(NMHomeBarSaveStyle(native,compatible),@"Select explicit native renderer");
        NMStrongGlassReconcileWindow(app.window);
        UIVisualEffect *expected=NMCreateBarMaterial(native.mode,native.renderer,NULL);
        Check(Material(bottom) && NMIsLiquidGlass(Material(bottom).effect)==NMIsLiquidGlass(expected) &&
              [Material(mini).effect isKindOfClass:UIBlurEffect.class] && button.superview==mini,
              @"Strong matching ignored per-surface material selection");
        Check(NMHomeBarSaveStyle(compatible,native),@"Restore compatible renderer");
        NMStrongGlassReconcileWindow(app.window);
        mini.hidden=YES;
        NMStrongGlassReconcileWindow(app.window);
        Check(!Material(mini) && [mini.backgroundColor isEqual:fill],@"Hidden mini player must restore");
        mini.hidden=NO;
        NMStrongGlassReconcileWindow(app.window);
        Check(Material(mini)!=nil,@"Returning mini player did not remount");
        // The media fixture deliberately has no attachment hook; invoke the
        // production callback directly to isolate its synchronous behaviour.
        NSUInteger detachBefore=[NMStrongGlassSnapshot()[@"restoreReasons"][@"detached"] unsignedIntegerValue];
        [mini removeFromSuperview];
        NMStrongGlassViewMoved(mini);
        Check(!Material(mini) && [mini.backgroundColor isEqual:fill] && button.superview==mini,
              @"A detached mini player retained material or lost native controls before the next timer");
        Check([NMStrongGlassSnapshot()[@"restoreReasons"][@"detached"] unsignedIntegerValue]==detachBefore+1,
              @"Detached mount was not attributed exactly once");
        NMStrongGlassViewMoved(mini);
        Check([NMStrongGlassSnapshot()[@"restoreReasons"][@"detached"] unsignedIntegerValue]==detachBefore+1,
              @"Repeated detach callback restored the same mount twice");
        [root addSubview:mini];
        NMStrongGlassReconcileWindow(app.window);
        Check(Material(mini) && button.superview==mini,@"Reattached mini player failed to acquire a fresh material");
        NMTestCommentInputView *comment=[[NMTestCommentInputView alloc] initWithFrame:CGRectMake(10,155,size.width-20,48)];
        UITextField *input=[[UITextField alloc] initWithFrame:comment.bounds];
        [comment addSubview:input]; [root addSubview:comment];
        NMTestCardView *card=[[NMTestCardView alloc] initWithFrame:CGRectMake(10,230,size.width-20,100)];
        card.backgroundColor=fill; [root addSubview:card];
        Set(NMStrongGlassID(@"comments"),YES);
        NMStrongGlassReconcileWindow(app.window);
        Check(Material(comment) && !Material(card) && input.superview==comment,@"Comment switch must not enable cards");
        Set(NMStrongGlassID(@"cards"),YES);
        NMStrongGlassReconcileWindow(app.window);
        Check(Material(card) && Material(comment),@"Independent card switch does not mount");
        NSDictionary *observed=NMStrongGlassSnapshot()[@"lastRoleEvidence"];
        Check([observed[@"comments"][@"classes"][@"NMTestCommentInputView"][@"eligible"] unsignedIntegerValue]>0 &&
              [observed[@"cards"][@"classes"][@"NMTestCardView"][@"eligible"] unsignedIntegerValue]>0,
              @"Role discovery must distinguish eligible real surfaces and preserve per-role evidence");
        Set(NMStrongGlassID(@"comments"),NO);
        NMStrongGlassReconcileWindow(app.window);
        Check(!Material(comment) && Material(card),@"Disabling comments touched another scope");
        // Simulate a host recycling a card: it removes our material and
        // changes geometry so the instance no longer qualifies this pass.
        CGRect originalCardFrame=card.frame;
        [Material(card) removeFromSuperview];
        card.frame=CGRectMake(originalCardFrame.origin.x,originalCardFrame.origin.y,100,originalCardFrame.size.height);
        NSUInteger lostBefore=[NMStrongGlassSnapshot()[@"restoreReasons"][@"ownership-lost"] unsignedIntegerValue];
        NMStrongGlassReconcileWindow(app.window);
        Check([NMStrongGlassSnapshot()[@"restoreReasons"][@"ownership-lost"] unsignedIntegerValue]==lostBefore+1,
              @"Unselected card silently escaped the ownership check");
        card.frame=originalCardFrame;
        NMStrongGlassReconcileWindow(app.window);
        Check(!Material(card) && [card.backgroundColor isEqual:fill],
              @"Host-rejected material was reinserted after the card became eligible again");
        Set(NMStrongGlassID(@"cards"),NO); Set(NMStrongGlassID(@"strategy"),NO);
        Set(NMTabGlassID,NO); Set(NMPlaybarGlassID,NO);
        NMStrongGlassReconcileWindow(app.window);
        NSDictionary *state=NMStrongGlassSnapshot();
        Check(![state[@"active"] count] && [state[@"applied"][@"playbar"] unsignedIntegerValue]>=2 &&
              [card.backgroundColor isEqual:fill] && [bottom.backgroundColor isEqual:fill],
              @"Strong disable must restore colors and retain cumulative evidence");
        NSDictionary *lastHost=state[@"lastHostPass"];
        Check([lastHost[@"mounted"][@"tab"] unsignedIntegerValue]>0,@"Host mount evidence lost after shutdown");
        UISearchBar *searchBar=[[UISearchBar alloc] initWithFrame:CGRectMake(10,470,size.width-20,56)];
        [root addSubview:searchBar];
        [searchBar layoutIfNeeded];
        UIView *clipped=[[UIView alloc] initWithFrame:CGRectMake(0,size.height+100,200,60)];
        clipped.clipsToBounds=YES;
        [root addSubview:clipped];
        UISearchTextField *offscreen=[[UISearchTextField alloc] initWithFrame:CGRectMake(0,0,180,44)];
        [clipped addSubview:offscreen];
        Set(NMStrongGlassID(@"search"),YES);
        NMStrongGlassReconcileWindow(app.window);
        Check(Material(searchBar.searchTextField) && !Material(offscreen) &&
              searchBar.searchTextField.userInteractionEnabled,@"Visible search input must render without touching clipped subtree");
        NSDictionary *searchEvidence=NMStrongGlassSnapshot();
        Check([searchEvidence[@"clippedBranches"] unsignedIntegerValue]>0 &&
              [searchEvidence[@"lastRoleEvidence"][@"search"][@"classes"] count]>0,
              @"Search role and clipping diagnostics missing");
        Set(NMStrongGlassID(@"search"),NO);
        NMStrongGlassReconcileWindow(app.window);
        Check(!Material(searchBar.searchTextField),@"Search switch off did not restore");
        [searchBar removeFromSuperview]; [clipped removeFromSuperview];
        UIButton *action=[UIButton buttonWithType:UIButtonTypeSystem];
        action.frame=CGRectMake(20,100,84,44);
        [action setTitle:@"播放" forState:UIControlStateNormal];
        [action addTarget:app action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        UIButton *sensitive=[UIButton buttonWithType:UIButtonTypeSystem];
        sensitive.frame=CGRectMake(120,100,80,44);
        [sensitive setTitle:@"开通会员" forState:UIControlStateNormal];
        [sensitive addTarget:app action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        UIButton *passive=[UIButton buttonWithType:UIButtonTypeSystem];
        passive.frame=CGRectMake(220,100,66,44);
        [root addSubview:action]; [root addSubview:sensitive]; [root addSubview:passive];
        UISlider *slider=[[UISlider alloc] initWithFrame:CGRectMake(220,340,100,44)];
        [root addSubview:slider];
        NMTestSemanticButton *semantic=[[NMTestSemanticButton alloc] initWithFrame:CGRectMake(20,340,106,44)];
        semantic.isAccessibilityElement=YES; semantic.accessibilityTraits=UIAccessibilityTraitButton;
        UITapGestureRecognizer *tap=[[UITapGestureRecognizer alloc] initWithTarget:app action:@selector(tapped)];
        [semantic addGestureRecognizer:tap]; [root addSubview:semantic];
        NMLoadingCell *loading=[[NMLoadingCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        loading.frame=CGRectMake(10,400,200,48); [root addSubview:loading];
        Check(!NMFeatureIsEnabled(NMFeatureWithIdentifier(NMStrongGlassID(@"buttons"))),@"New control effect must default off");
        Set(NMStrongGlassID(@"buttons"),YES); Set(NMStrongGlassID(@"lists"),YES);
        NMStrongGlassReconcileWindow(app.window);
        UIVisualEffectView *glass=Material(action);
        Check(glass && Material(semantic) && !Material(sensitive) && !Material(passive) && !Material(loading) && !Material(slider),
              @"Automatic recognition styled a nonaction, protected button or loading row, or missed safe controls");
        Check(!glass.userInteractionEnabled && glass.accessibilityElementsHidden &&
              [action hitTest:CGPointMake(4,4) withEvent:nil]==action && tap.view==semantic,
              @"Automatic material swallowed a native hit target or changed RN gesture ownership");
        NSUInteger taps=app.taps;
        [action sendActionsForControlEvents:UIControlEventTouchDown];
        [action sendActionsForControlEvents:UIControlEventTouchUpInside];
        Check(app.taps==taps+1,@"Host primary action changed by press feedback");
        NMStrongGlassReconcileWindow(app.window);
        Check(Material(action)==glass,@"Repeated reconciliation replaced button material");
        NSDictionary *stable=NMStrongGlassSnapshot();
        Check([stable[@"unchangedGeometry"] unsignedIntegerValue]>0 && [stable[@"unchangedRims"] unsignedIntegerValue]>0,
              @"Stable geometry or edge color was written again instead of being reused");
        NSDictionary *buttons=NMStrongGlassSnapshot()[@"lastHostPass"][@"buttons"];
        Check([buttons[@"eligible"] unsignedIntegerValue]>=2 &&
              [buttons[@"notApplied"] unsignedIntegerValue]>=3 && [buttons[@"otherControl"] unsignedIntegerValue]>=1,@"Button evidence missing");
        Set(NMStrongGlassID(@"buttons"),NO); Set(NMStrongGlassID(@"lists"),NO);
        NMStrongGlassReconcileWindow(app.window);
        Check(!Material(action) && !Material(semantic) && tap.view==semantic &&
              action.allTargets.count==1,@"Disabling glass did not restore native targets or RN gesture");
        [action sendActionsForControlEvents:UIControlEventTouchUpInside];
        Check(app.taps==taps+2,@"Original host action lost during restoration");
        Check(NMHomeBarSaveStyle(previousStyle,compatible),@"Restore renderer settings");
        NMInterfaceVerificationRecord(@"NMHomeTabbarView",@"tab",NO,@"restore fixture refusal");
        app.window.rootViewController=previous;
        [app.window makeKeyAndVisible];
        for (NSString *idn in NMVisualFeatureBits()) Set(idn,[saved[idn] boolValue]);
    }];
}

- (void)planBarAppearance {
    [self add:@"style geometry remains bounded with extreme insets" delay:0.3 check:^(NMVisualTestApp *app) {
        Check(NMBarHostSDKMajor([NSBundle.mainBundle objectForInfoDictionaryKey:@"DTSDKName"])==
              __IPHONE_OS_VERSION_MAX_ALLOWED/10000,@"Test app SDK tag does not match the selected compiler SDK");
        if (app.glassOnly) {
            Check(NSProcessInfo.processInfo.operatingSystemVersion.majorVersion>=26,
                  @"The native test needs iOS 26 or newer");
            Check(!UIAccessibilityIsReduceTransparencyEnabled() && NSClassFromString(@"UIGlassEffect")!=nil,
                  @"Native glass is unavailable on the selected test device");
        }
        Check(NMHomeBarStyleEqual(NMHomeBarSavedStyle(),NMHomeBarDefaultStyle()),@"Dirty style baseline");
        Check(CGRectIsEmpty(NMHomeBarLayoutForBounds(CGRectZero,44,FixtureStyle()).frame),
              @"Zero-sized surfaces should not receive a capsule");
        NMHomeBarStyle extreme={24,10,100};
        for (NSInteger height=36;height<=120;height+=7) {
            for (NSInteger width=120;width<=460;width+=68) {
                CGRect bounds=CGRectMake(2,3,width,height);
                NMHomeBarLayout layout=NMHomeBarLayoutForBounds(bounds,34,extreme);
                Check(CGRectContainsRect(bounds,layout.frame) && layout.frame.size.height>=36 &&
                      layout.frame.size.width>=120 && layout.radius<=layout.frame.size.height/2,
                      @"Slider limits clipped a narrow or compact tab bar");
            }
        }
        // Fit the background around observed artwork, not around hit targets.
        CGRect barBounds=CGRectMake(0,0,390,88);
        CGRect ink=CGRectMake(6,2,378,48);
        NMHomeBarLayout requested=NMHomeBarLayoutForBounds(barBounds,30,extreme);
        NMHomeBarLayout fitted=NMHomeBarLayoutIncludingVisualBounds(barBounds,30,extreme,ink);
        Check(CGRectContainsRect(fitted.frame,ink) && fitted.frame.size.width>requested.frame.size.width &&
              CGRectGetMaxY(fitted.frame)<=58 && CGRectContainsRect(barBounds,fitted.frame),
              @"Fitted material clipped button artwork or invaded the gesture area");
        NMHomeBarLayout missing=NMHomeBarLayoutIncludingVisualBounds(barBounds,30,extreme,CGRectNull);
        Check(CGRectEqualToRect(missing.frame,requested.frame),@"Unobserved buttons modified the requested style");
        Set(@"experience.internal_ads",YES);
        app.trialSettings=Saved();
        app.beforeReview=NMInterfaceVerificationSnapshot();
        NMEnhanceSettingsController *home=[[NMEnhanceSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        app.navigation=[[UINavigationController alloc] initWithRootViewController:home];
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleLight;
        app.window.rootViewController=app.navigation;
        [app.window makeKeyAndVisible];
        [app expectController:NMEnhanceSettingsController.class depth:1 search:NO];
    }];
    [self add:@"open interface for the home bar editor" delay:0.2 check:^(NMVisualTestApp *app) {
        Select((id)app.navigation.topViewController,1,0);
        [app expectController:NMEnhanceSettingsController.class depth:2 search:NO];
    }];
    [self add:@"open bar appearance without granting a component" delay:0.1 check:^(NMVisualTestApp *app) {
        NMEnhanceSettingsController *panel=(id)app.navigation.topViewController;
        Check([panel isKindOfClass:NMEnhanceSettingsController.class],@"Missing interface category");
        Select(panel,2,0);
        [app expectController:NMHomeBarStyleViewController.class depth:3 search:NO];
    }];
    [self add:@"draft drives the real material without saving sliders" delay:0.1 check:^(NMVisualTestApp *app) {
        NMHomeBarStyleViewController *page=(id)app.navigation.topViewController;
        Check([page isKindOfClass:NMHomeBarStyleViewController.class] &&
              page.tableView.numberOfSections==3 && !page.navigationItem.rightBarButtonItem.enabled,
              @"Unexpected editor or dirty initial state");
        NMHomeBarStyle savedBeforePreset=NMHomeBarSavedStyle();
        UISegmentedControl *presets=(id)NamedChild(page.view,@"NCMEnhance.style.preset");
        Check(presets.numberOfSegments==4,@"Missing visual presets");
        presets.selectedSegmentIndex=3;
        [presets sendActionsForControlEvents:UIControlEventValueChanged];
        Check(page.navigationItem.rightBarButtonItem.enabled &&
              NMHomeBarStyleEqual(savedBeforePreset,NMHomeBarSavedStyle()),@"Preset must be a draft, not a preference write");
        ChangeStyle(page,FixtureStyle());
        UIView *sample=NamedChild(page.view,@"NCMEnhance.style.sample");
        UIVisualEffectView *material=(id)NamedChild(sample,@"NCMEnhance.style.material");
        [sample layoutIfNeeded];
        Check(sample.window && NMInterfaceHierarchyIsSettingsView(sample) &&
              page.navigationItem.rightBarButtonItem.enabled,@"Editor sample leaked into the host");
        CheckStyleLayout(material,CGRectMake(0,sample.bounds.size.height-76,sample.bounds.size.width,58),0,FixtureStyle());
        Check(!app.glassOnly || NMIsLiquidGlass(material.effect),@"Editor silently fell back to blur");
        UISegmentedControl *modes=(id)NamedChild(page.view,@"NCMEnhance.style.mode");
        Check([modes isKindOfClass:UISegmentedControl.class] && modes.numberOfSegments==3 &&
              modes.selectedSegmentIndex==NMBarMaterialStandard,@"Material controls or defaults missing");
        modes.selectedSegmentIndex=NMBarMaterialBlur;
        [modes sendActionsForControlEvents:UIControlEventValueChanged];
        Check([material.effect isKindOfClass:UIBlurEffect.class] &&
              [[page tableView:page.tableView titleForHeaderInSection:0] containsString:@"模糊"],
              @"Explicit blur did not update the sample");
        modes.selectedSegmentIndex=NMBarMaterialClear;
        [modes sendActionsForControlEvents:UIControlEventValueChanged];
        Check(!app.glassOnly || NMIsLiquidGlass(material.effect),@"Clear glass did not reach the sample");
        UISegmentedControl *renderers=(id)NamedChild(page.view,@"NCMEnhance.style.renderer");
        renderers.selectedSegmentIndex=NMBarRendererCompatible;
        [renderers sendActionsForControlEvents:UIControlEventValueChanged];
        Check([material.effect isKindOfClass:UIBlurEffect.class] && modes.selectedSegmentIndex==NMBarMaterialClear &&
              (UIAccessibilityIsReduceTransparencyEnabled() ||
              [[page tableView:page.tableView titleForHeaderInSection:0] containsString:@"超薄"]),
              @"Switching renderer changed the mode or left the wrong effect on the sample");
        UIVisualEffectView *mini=(id)NamedChild(sample,@"NCMEnhance.style.playbar");
        Check(mini.effect && (!app.glassOnly || NMIsLiquidGlass(mini.effect)) &&
              !CGRectIntersectsRect(mini.frame,material.frame) && !mini.userInteractionEnabled,
              @"Mini sample missing, overlapping the tab or inheriting the tab renderer");
        SelectBarSurface(page,YES);
        Check(modes.selectedSegmentIndex==NMBarMaterialStandard && renderers.selectedSegmentIndex==NMBarRendererNative,
              @"Mini player inherited the tab material");
        modes.selectedSegmentIndex=NMBarMaterialBlur;
        [modes sendActionsForControlEvents:UIControlEventValueChanged];
        Check([mini.effect isKindOfClass:UIBlurEffect.class] &&
              [[page tableView:page.tableView titleForHeaderInSection:0] containsString:@"模糊"],
              @"Independent mini player sample did not update");
        Select(page,2,0);
        Check(renderers.selectedSegmentIndex==NMBarRendererAutomatic && modes.selectedSegmentIndex==NMBarMaterialStandard &&
              page.navigationItem.rightBarButtonItem.enabled && NMIsLiquidGlass(mini.effect)==ExpectAutomaticGlass(),
              @"Player reset also discarded the tab draft");
        SelectBarSurface(page,NO);
        Check(modes.selectedSegmentIndex==NMBarMaterialClear && renderers.selectedSegmentIndex==NMBarRendererCompatible,
              @"Resetting the player lost the independent tab draft");
        CheckStyleLayout(material,CGRectMake(0,sample.bounds.size.height-76,sample.bounds.size.width,58),0,FixtureStyle());
        Check(NMHomeBarStyleEqual(NMHomeBarSavedStyle(),NMHomeBarDefaultStyle()) &&
              [app.trialSettings isEqual:Saved()] && [app.beforeReview isEqual:NMInterfaceVerificationSnapshot()],
              @"Moving a slider wrote a preference or approval");
        Select(page,2,0);
        Check(!page.navigationItem.rightBarButtonItem.enabled && modes.selectedSegmentIndex==NMBarMaterialStandard &&
              renderers.selectedSegmentIndex==NMBarRendererAutomatic &&
              NMIsLiquidGlass(material.effect)==ExpectAutomaticGlass(),
              @"Reset did not restore the initial draft and material");
    }];
    [self add:@"light editor renders the default style" delay:0.3 check:^(NMVisualTestApp *app) {
        Capture(app.window,@"bar-editor-light.png");
        NMHomeBarStyleViewController *page=(id)app.navigation.topViewController;
        ChangeStyle(page,FixtureStyle());
        SelectBarSurface(page,YES);
        UISegmentedControl *mode=(id)NamedChild(page.view,@"NCMEnhance.style.mode");
        mode.selectedSegmentIndex=NMBarMaterialClear;
        [mode sendActionsForControlEvents:UIControlEventValueChanged];
        UISegmentedControl *renderer=(id)NamedChild(page.view,@"NCMEnhance.style.renderer");
        renderer.selectedSegmentIndex=NMBarRendererCompatible;
        [renderer sendActionsForControlEvents:UIControlEventValueChanged];
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    }];
    [self add:@"dark editor preserves the draft until back" delay:0.5 check:^(NMVisualTestApp *app) {
        NMHomeBarStyleViewController *page=(id)app.navigation.topViewController;
        Check(page.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark &&
              page.navigationItem.rightBarButtonItem.enabled,@"Appearance change discarded the pending edit");
        UISegmentedControl *mode=(id)NamedChild(page.view,@"NCMEnhance.style.mode");
        Check(mode.selectedSegmentIndex==NMBarMaterialClear && [page.tableView numberOfRowsInSection:1]==0,
              @"Appearance change reset the mini player controls");
        Capture(app.window,@"bar-editor-dark.png");
        [app.navigation popViewControllerAnimated:NO];
        [app expectController:NMEnhanceSettingsController.class depth:2 search:NO];
    }];
    [self add:@"leaving the bar editor discards the draft" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(NMHomeBarStyleEqual(NMHomeBarSavedStyle(),NMHomeBarDefaultStyle()),@"Back saved an edit");
        Select((id)app.navigation.topViewController,2,0);
        [app expectController:NMHomeBarStyleViewController.class depth:3 search:NO];
    }];
    [self add:@"saving appearance is independent of all switches" delay:0.1 check:^(NMVisualTestApp *app) {
        NMHomeBarStyleViewController *page=(id)app.navigation.topViewController;
        Check([page isKindOfClass:NMHomeBarStyleViewController.class] &&
              !page.navigationItem.rightBarButtonItem.enabled,@"Reopened editor contains a stale draft");
        ChangeStyle(page,FixtureStyle());
        PressItem(page.navigationItem.rightBarButtonItem);
        Check(NMHomeBarStyleEqual(NMHomeBarSavedStyle(),FixtureStyle()) &&
              [app.trialSettings isEqual:Saved()] && [app.beforeReview isEqual:NMInterfaceVerificationSnapshot()],
              @"Saving the geometry also enabled an effect or changed a separate switch");
        [app expectController:NMEnhanceSettingsController.class depth:2 search:NO];
    }];
    [self add:@"prepare independent tab and playbar materials" delay:0.1 check:^(NMVisualTestApp *app) {
        Check(app.navigation.viewControllers.count==2,@"Successful save did not return to the interface");
        app.navigation=nil;
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleLight;
        app.window.rootViewController=[UIViewController new];
        [app.window makeKeyAndVisible];
        UIView *root=app.window.rootViewController.view;
        root.backgroundColor=UIColor.systemGroupedBackgroundColor;
        CAGradientLayer *gradient=[CAGradientLayer layer];
        gradient.frame=root.bounds;
        gradient.startPoint=CGPointMake(0.1,0);
        gradient.endPoint=CGPointMake(0.8,1);
        gradient.colors=@[(id)[UIColor colorWithRed:0.97 green:0.92 blue:0.91 alpha:1].CGColor,
                          (id)[UIColor colorWithRed:0.96 green:0.49 blue:0.36 alpha:1].CGColor,
                          (id)[UIColor colorWithRed:0.35 green:0.26 blue:0.73 alpha:1].CGColor];
        [root.layer addSublayer:gradient];
        UILabel *title=[[UILabel alloc] initWithFrame:CGRectMake(24,100,root.bounds.size.width-48,48)];
        title.font=[UIFont systemFontOfSize:28 weight:UIFontWeightBold];
        title.text=@"底栏与播放条";
        [root addSubview:title];
        UILabel *tag=[[UILabel alloc] initWithFrame:CGRectMake(24,149,root.bounds.size.width-48,30)];
        tag.font=[UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
        tag.text=[NSString stringWithFormat:@"UIKit 模拟页面  ·  iOS %@",UIDevice.currentDevice.systemVersion];
        [root addSubview:tag];
        CGFloat width=root.bounds.size.width, height=root.bounds.size.height;
        for (CGFloat x=4;x<width;x+=11) {
            CGFloat length=MIN(height*0.6,70+fabs(sin(x*0.037)*cos(x*0.012))*height*0.56);
            UIView *line=[[UIView alloc] initWithFrame:CGRectMake(x,height-length,6,length+10)];
            line.backgroundColor=[UIColor.whiteColor colorWithAlphaComponent:0.25];
            line.layer.cornerRadius=3;
            [root addSubview:line];
        }
        CGFloat barHeight=58+root.safeAreaInsets.bottom;
        app.homeBar=[[NMHomeTabbarView alloc] initWithFrame:CGRectMake(0,height-barHeight,width,barHeight)];
        app.homeBar.backgroundColor=UIColor.systemBackgroundColor;
        NSArray *icons=@[@"house.fill",@"safari",@"music.note.list",@"person.crop.circle"];
        for (NSUInteger i=0;i<icons.count;i++) {
            UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
            button.frame=CGRectMake(i*width/4,0,width/4,58);
            [button setImage:[UIImage systemImageNamed:icons[i]] forState:UIControlStateNormal];
            button.tintColor=i ? UIColor.labelColor : UIColor.systemRedColor;
            [app.homeBar addSubview:button];
            if (!i) app.button=button;
        }
        app.bar=[[NMFixturePlayBar alloc] initWithFrame:CGRectMake(19,height-barHeight-68,width-38,56)];
        app.bar.layer.cornerRadius=28;
        // Deliberately put two opaque fills below the controls. Both must
        // yield while the effect is on and return on cleanup.
        app.bar.backgroundColor=UIColor.systemBackgroundColor;
        app.playbarBacking=[[UIView alloc] initWithFrame:app.bar.bounds];
        app.playbarBacking.userInteractionEnabled=NO;
        app.playbarBacking.backgroundColor=UIColor.secondarySystemBackgroundColor;
        [app.bar addSubview:app.playbarBacking];
        UIButton *play=[UIButton buttonWithType:UIButtonTypeSystem];
        play.frame=CGRectMake(app.bar.bounds.size.width-60,0,52,56);
        play.tintColor=UIColor.labelColor;
        [play setImage:[UIImage systemImageNamed:@"play.fill"] forState:UIControlStateNormal];
        [app.bar addSubview:play];
        UILabel *track=[[UILabel alloc] initWithFrame:CGRectMake(22,0,width-140,56)];
        track.text=@"♫    迷你播放条";
        track.font=[UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        [app.bar addSubview:track];
        [root addSubview:app.bar];
        [root addSubview:app.homeBar];
        Check(!Material(app.bar) && !Material(app.homeBar) &&
              [app.bar.backgroundColor isEqual:UIColor.systemBackgroundColor] &&
              [app.playbarBacking.backgroundColor isEqual:UIColor.secondarySystemBackgroundColor],
              @"Appearance storage bypassed the switches");
        NMInterfaceVerificationRecord(@"NMHomeTabbarView",@"tab",YES,@"simulated home bar");
        NMInterfaceVerificationRecord(@"NMFixturePlayBar",@"playbar",YES,@"simulated playbar");
        Set(NMTabGlassID,YES);
        Set(NMPlaybarGlassID,YES);
        NMInterfaceVisualAdapterApply(app.bar);
        NMInterfaceVisualAdapterApply(app.homeBar);
    }];
    [self add:@"both mounted effects must agree with the selected runtime" delay:0.5 check:^(NMVisualTestApp *app) {
        UIVisualEffectView *tab=Material(app.homeBar), *mini=Material(app.bar);
        BOOL native=NSProcessInfo.processInfo.operatingSystemVersion.majorVersion>=26 &&
                    !UIAccessibilityIsReduceTransparencyEnabled();
        Class expected=native ? NSClassFromString(@"UIGlassEffect") : UIBlurEffect.class;
        Check(expected && [tab.effect isKindOfClass:expected] && [mini.effect isKindOfClass:expected],
              @"Actual effects differ from the required material");
        Check(!app.glassOnly || native,@"Fallback cannot satisfy the native run");
        CheckStyleLayout(tab,app.homeBar.bounds,app.homeBar.safeAreaInsets.bottom,FixtureStyle());
        Check(CGRectEqualToRect(mini.frame,app.bar.bounds) && fabs(mini.layer.cornerRadius-28)<0.1,
              @"Home geometry leaked onto the mini player");
        Check([app.bar.backgroundColor isEqual:UIColor.clearColor] &&
              [app.playbarBacking.backgroundColor isEqual:UIColor.clearColor] &&
              app.bar.subviews.firstObject==app.playbarBacking && app.bar.subviews[1]==mini,
              @"Solid backing is still covering the mini material or control order changed");
        Check([app.homeBar hitTest:app.button.center withEvent:nil]==app.button &&
              [[app.bar hitTest:CGPointMake(app.bar.bounds.size.width-34,28) withEvent:nil] isKindOfClass:UIButton.class],
              @"An overlay intercepted a native control");
        NSDictionary *snapshot=NMInterfaceVisualAdapterSnapshot();
        Check([snapshot[@"nativeGlassMounted"] integerValue]==(native ? 2 : 0) &&
              [snapshot[@"blurMounted"] integerValue]==(native ? 0 : 2),@"Counts do not match actual effects");
        app.barEvidence=@{@"native":@(native),@"tabClass":NSStringFromClass(tab.effect.class),
            @"playbarClass":NSStringFromClass(mini.effect.class),@"nativeGlassMounted":snapshot[@"nativeGlassMounted"],
            @"blurMounted":snapshot[@"blurMounted"],@"reducedTransparency":@(UIAccessibilityIsReduceTransparencyEnabled())};
        Capture(app.window,@"bar-materials.png");
        app.originalMaterial=tab;
        app.originalPlaybar=mini;
        [app requestDisplay:@"standard"];
    }];
    [self add:@"change only the home bar to clear" delay:0.2 check:^(NMVisualTestApp *app) {
        NMHomeBarStyle clear=FixtureStyle();
        clear.mode=NMBarMaterialClear;
        Check(NMHomeBarSaveStyle(clear,FixtureStyle()),@"Clear material did not save");
        NMInterfaceHomeBarStyleChanged();
    }];
    [self add:@"clear glass retains the same hit areas" delay:0.65 check:^(NMVisualTestApp *app) {
        UIVisualEffectView *tab=Material(app.homeBar);
        Check(tab==app.originalMaterial && NMIsLiquidGlass(tab.effect)==[app.barEvidence[@"native"] boolValue] &&
              [app.homeBar hitTest:app.button.center withEvent:nil]==app.button,
              @"Clear selection rebuilt the surface or changed button hit testing");
        CheckStyleLayout(tab,app.homeBar.bounds,app.homeBar.safeAreaInsets.bottom,FixtureStyle());
        [app requestDisplay:@"clear"];
    }];
    [self add:@"force home blur while preserving playbar glass" delay:0.2 check:^(NMVisualTestApp *app) {
        NMHomeBarStyle blur=FixtureStyle(), clear=FixtureStyle();
        clear.mode=NMBarMaterialClear;
        blur.mode=NMBarMaterialBlur;
        Check(NMHomeBarSaveStyle(blur,clear),@"Explicit blur did not save");
        NMInterfaceHomeBarStyleChanged();
    }];
    [self add:@"confirm home blur and playbar isolation" delay:0.65 check:^(NMVisualTestApp *app) {
        UIVisualEffectView *tab=Material(app.homeBar);
        BOOL native=[app.barEvidence[@"native"] boolValue];
        NSDictionary *snapshot=NMInterfaceVisualAdapterSnapshot();
        Check(tab==app.originalMaterial && [tab.effect isKindOfClass:UIBlurEffect.class] &&
              NMIsLiquidGlass(Material(app.bar).effect)==native &&
              [snapshot[@"nativeGlassMounted"] integerValue]==(native ? 1 : 0) &&
              [snapshot[@"blurMounted"] integerValue]==(native ? 1 : 2) &&
              [app.homeBar hitTest:app.button.center withEvent:nil]==app.button,
              @"Forced blur leaked to another surface or changed button hits");
        [app requestDisplay:@"blur"];
    }];
    [self add:@"select compatible rendering for both bars" delay:0.2 check:^(NMVisualTestApp *app) {
        Check(NMHomeBarSaveStyle(RenderStyle(NMBarRendererCompatible,NMBarMaterialStandard),
                                 RenderStyle(NMBarRendererNative,NMBarMaterialBlur)),@"Compatibility edit failed");
        NMInterfaceHomeBarStyleChanged();
    }];
    [self add:@"compatible rendering preserves both controls" delay:0.65 check:^(NMVisualTestApp *app) {
        NSDictionary *snapshot=NMInterfaceVisualAdapterSnapshot();
        NSString *reason=UIAccessibilityIsReduceTransparencyEnabled() ? @"reduced-transparency=2" : @"manual-compatibility=2";
        Check(Material(app.homeBar)==app.originalMaterial && Material(app.bar)==app.originalPlaybar &&
              [app.originalMaterial.effect isKindOfClass:UIBlurEffect.class] &&
              [app.originalPlaybar.effect isKindOfClass:UIBlurEffect.class] &&
              [snapshot[@"barMaterials"] isEqual:reason] && [snapshot[@"blurMounted"] integerValue]==2 &&
              [snapshot[@"nativeGlassMounted"] integerValue]==0,@"Compatibility renderer did not replace both effects");
        Check([app.homeBar hitTest:app.button.center withEvent:nil]==app.button &&
              [[app.bar hitTest:CGPointMake(app.bar.bounds.size.width-34,28) withEvent:nil] isKindOfClass:UIButton.class],
              @"Compatibility renderer captured a tap");
        [app requestDisplay:@"compatible"];
    }];
    [self add:@"select thinner home material only" delay:0.2 check:^(NMVisualTestApp *app) {
        Check(NMHomeBarSaveStyle(RenderStyle(NMBarRendererCompatible,NMBarMaterialClear),
                                 RenderStyle(NMBarRendererCompatible,NMBarMaterialStandard)),@"Thinner material edit failed");
        NMInterfaceHomeBarStyleChanged();
    }];
    [self add:@"compatible clear keeps the mini player unchanged" delay:0.65 check:^(NMVisualTestApp *app) {
        CheckStyleLayout(app.originalMaterial,app.homeBar.bounds,app.homeBar.safeAreaInsets.bottom,FixtureStyle());
        Check([app.originalMaterial.effect isKindOfClass:UIBlurEffect.class] &&
              [app.originalPlaybar.effect isKindOfClass:UIBlurEffect.class] &&
              Material(app.bar)==app.originalPlaybar && CGRectEqualToRect(app.originalPlaybar.frame,app.bar.bounds),
              @"Clear selection changed compatibility mode or playback geometry");
        [app requestDisplay:@"compatible-clear"];
    }];
    [self add:@"set the mini player to clear independently" delay:0.2 check:^(NMVisualTestApp *app) {
        Check(NMHomeBarSaveStyle(PlaybarStyle(NMBarMaterialClear,NMBarRendererCompatible),
                                 PlaybarStyle(NMBarMaterialStandard,NMBarRendererCompatible)),@"Cannot save mini clear");
        NMInterfaceHomeBarStyleChanged();
    }];
    [self add:@"sample clear mini and unchanged home" delay:0.65 check:^(NMVisualTestApp *app) {
        Check(Material(app.homeBar)==app.originalMaterial && Material(app.bar)==app.originalPlaybar &&
              [app.originalPlaybar.effect isKindOfClass:UIBlurEffect.class] &&
              [app.originalMaterial.effect isKindOfClass:UIBlurEffect.class] &&
              CGRectEqualToRect(app.originalPlaybar.frame,app.bar.bounds),@"Mini clear rebuilt the overlay");
        [app requestDisplay:@"player-clear"];
    }];
    [self add:@"force blur on the mini player alone" delay:0.2 check:^(NMVisualTestApp *app) {
        Check(NMHomeBarSaveStyle(PlaybarStyle(NMBarMaterialBlur,NMBarRendererNative),
                                 PlaybarStyle(NMBarMaterialClear,NMBarRendererCompatible)),@"Cannot save mini blur");
        NMInterfaceHomeBarStyleChanged();
    }];
    [self add:@"sample blurred mini and unchanged home" delay:0.65 check:^(NMVisualTestApp *app) {
        NSDictionary *snapshot=NMInterfaceVisualAdapterSnapshot();
        NSString *reasons=snapshot[@"barMaterials"];
        Check(UIAccessibilityIsReduceTransparencyEnabled() ||
              [reasons isEqual:@"manual-compatibility=1,requested-blur=1"],@"Mixed bar reasons were not preserved");
        NSArray *details=snapshot[@"barMaterialDetails"];
        Check(details.count==2 && [details[0] hasPrefix:@"playbar mode=blur renderer=native "] &&
              [details[0] hasSuffix:@"barFill=1 backingFill=1"] &&
              [details[1] hasPrefix:@"tab mode=clear renderer=compatible "],
              @"Diagnostics lost the individual renderer, mode or owned backgrounds");
        Check([app.originalPlaybar.effect isKindOfClass:UIBlurEffect.class] &&
              [[app.bar hitTest:CGPointMake(app.bar.bounds.size.width-34,28) withEvent:nil] isKindOfClass:UIButton.class] &&
              [app.homeBar hitTest:app.button.center withEvent:nil]==app.button,@"Blur obstructed playback or a tab");
        [app requestDisplay:@"player-blur"];
    }];
    [self add:@"request native glass on the mini player alone" delay:0.2 check:^(NMVisualTestApp *app) {
        Check(NMHomeBarSaveStyle(PlaybarStyle(NMBarMaterialStandard,NMBarRendererNative),
                                 PlaybarStyle(NMBarMaterialBlur,NMBarRendererNative)),@"Cannot request mini glass");
        NMInterfaceHomeBarStyleChanged();
    }];
    [self add:@"verify independent renderer and restore compatible mini" delay:0.65 check:^(NMVisualTestApp *app) {
        Check([app.originalMaterial.effect isKindOfClass:UIBlurEffect.class] &&
              NMIsLiquidGlass(app.originalPlaybar.effect)==[app.barEvidence[@"native"] boolValue] &&
              Material(app.bar)==app.originalPlaybar && app.bar.materialInsertions==1,
              @"Changing one renderer affected both overlays");
        Check(NMHomeBarSaveStyle(PlaybarStyle(NMBarMaterialStandard,NMBarRendererCompatible),
                                 PlaybarStyle(NMBarMaterialStandard,NMBarRendererNative)),@"Cannot restore mini");
        NMInterfaceHomeBarStyleChanged();
    }];
    [self add:@"switch compatible bars to dark appearance" delay:0.2 check:^(NMVisualTestApp *app) {
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    }];
    [self add:@"sample dark compatible bars" delay:0.65 check:^(NMVisualTestApp *app) {
        Check(app.originalMaterial.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark &&
              app.originalPlaybar.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark,@"Missed dark appearance");
        [app requestDisplay:@"compatible-dark"];
    }];
    [self add:@"return both bars to automatic rendering" delay:0.2 check:^(NMVisualTestApp *app) {
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleLight;
        Check(NMHomeBarSaveStyle(RenderStyle(NMBarRendererAutomatic,NMBarMaterialStandard),
                                 RenderStyle(NMBarRendererCompatible,NMBarMaterialClear)),@"Automatic edit failed");
        NMInterfaceHomeBarStyleChanged();
    }];
    [self add:@"verify automatic selection on both bars" delay:0.65 check:^(NMVisualTestApp *app) {
        BOOL native=ExpectAutomaticGlass();
        NSDictionary *snapshot=NMInterfaceVisualAdapterSnapshot();
        Check(Material(app.homeBar)==app.originalMaterial && Material(app.bar)==app.originalPlaybar &&
              NMIsLiquidGlass(app.originalMaterial.effect)==native && NMIsLiquidGlass(app.originalPlaybar.effect)==native &&
              [snapshot[@"nativeGlassMounted"] integerValue]==(native ? 2 : 0) &&
              [snapshot[@"blurMounted"] integerValue]==(native ? 0 : 2),@"Automatic material did not follow runtime capabilities");
        BOOL metal=MTLCreateSystemDefaultDevice()!=nil;
        app.automaticEvidence=@{@"native":@(native),@"metal":@(metal),
            @"hostSDK":[NSBundle.mainBundle objectForInfoDictionaryKey:@"DTSDKName"],
            @"sdk":@(__IPHONE_OS_VERSION_MAX_ALLOWED),@"materials":snapshot[@"barMaterials"],
            @"tabClass":NSStringFromClass(app.originalMaterial.effect.class),
            @"playbarClass":NSStringFromClass(app.originalPlaybar.effect.class)};
        [app requestDisplay:@"automatic"];
    }];
    [self add:@"switch automatic bars to dark appearance" delay:0.2 check:^(NMVisualTestApp *app) {
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    }];
    [self add:@"sample dark automatic bars" delay:0.65 check:^(NMVisualTestApp *app) {
        Check(app.originalMaterial.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark &&
              app.originalPlaybar.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark,@"Missed automatic appearance");
        [app requestDisplay:@"automatic-dark"];
    }];
    [self add:@"return to default material and geometry" delay:0.2 check:^(NMVisualTestApp *app) {
        Check(NMHomeBarSaveStyle(NMHomeBarDefaultStyle(),RenderStyle(NMBarRendererAutomatic,NMBarMaterialStandard)),
              @"Restoring the default style failed");
        app.window.overrideUserInterfaceStyle=UIUserInterfaceStyleLight;
        NMInterfaceHomeBarStyleChanged();
    }];
    [self add:@"in-place style update preserves overlays and playback controls" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(Material(app.homeBar)==app.originalMaterial && app.homeBar.materialInsertions==1 &&
              app.bar.materialInsertions==1,@"The style edit rebuilt a material");
        CheckStyleLayout(app.originalMaterial,app.homeBar.bounds,app.homeBar.safeAreaInsets.bottom,NMHomeBarDefaultStyle());
        [NSNotificationCenter.defaultCenter postNotificationName:UIAccessibilityReduceTransparencyStatusDidChangeNotification
                                                         object:nil];
    }];
    [self add:@"transparency refresh reuses the same two surfaces" delay:0.3 check:^(NMVisualTestApp *app) {
        Relayout(app.homeBar,32);
        Check(Material(app.homeBar)==app.originalMaterial && app.homeBar.materialInsertions==1 &&
              app.bar.materialInsertions==1 && Material(app.bar) &&
              NMIsLiquidGlass(app.originalMaterial.effect)==ExpectAutomaticGlass() &&
              Material(app.bar)==app.originalPlaybar && NMIsLiquidGlass(app.originalPlaybar.effect)==ExpectAutomaticGlass() &&
              [app.homeBar hitTest:app.button.center withEvent:nil]==app.button,@"Material refresh disrupted the host");
        Set(NMTabGlassID,NO);
        Set(NMPlaybarGlassID,NO);
    }];
    [self add:@"appearance cleanup restores the original host fill" delay:0.25 check:^(NMVisualTestApp *app) {
        Check(!Material(app.homeBar) && !Material(app.bar) && [app.trialSettings isEqual:Saved()] &&
              ![NMInterfaceVisualAdapterSnapshot()[@"barMaterialDetails"] count] &&
              [app.homeBar.backgroundColor isEqual:UIColor.systemBackgroundColor] &&
              [app.bar.backgroundColor isEqual:UIColor.systemBackgroundColor] &&
              [app.playbarBacking.backgroundColor isEqual:UIColor.secondarySystemBackgroundColor] &&
              NMHomeBarStyleEqual(NMHomeBarDefaultStyle(),NMHomeBarSavedStyle()),@"Appearance state was not restored");
        [app.homeBar removeFromSuperview];
        [app.bar removeFromSuperview];
        app.originalMaterial=nil;
        app.originalPlaybar=nil;
        app.playbarBacking=nil;
        Set(@"experience.internal_ads",NO);
    }];
    [self add:@"protect artwork and interactive playbar children" delay:0.2 check:^(NMVisualTestApp *app) {
        UIView *root=app.window.rootViewController.view;
        app.bar=[[NMFixturePlayBar alloc] initWithFrame:CGRectMake(14,220,290,56)];
        app.bar.backgroundColor=UIColor.systemGrayColor;
        UIImageView *art=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note"]];
        art.frame=app.bar.bounds;
        art.backgroundColor=UIColor.systemPinkColor;
        [app.bar addSubview:art];
        UIButton *play=[UIButton buttonWithType:UIButtonTypeSystem];
        play.frame=app.bar.bounds;
        play.backgroundColor=UIColor.systemTealColor;
        [app.bar addSubview:play];
        [root addSubview:app.bar];
        Set(NMPlaybarGlassID,YES);
        NMInterfaceVisualAdapterApply(app.bar);
        Check(Material(app.bar) && app.bar.subviews.firstObject==Material(app.bar) &&
              art.image && [art.backgroundColor isEqual:UIColor.systemPinkColor] &&
              [play.backgroundColor isEqual:UIColor.systemTealColor] && [app.bar hitTest:play.center withEvent:nil]==play,
              @"An image or interactive foreground was treated as a disposable background");
        app.bar.backgroundColor=UIColor.systemOrangeColor;
        Relayout(app.bar,32);
        Check(!Material(app.bar) && app.bar.materialInsertions==1 &&
              [app.bar.backgroundColor isEqual:UIColor.systemOrangeColor] &&
              [Live(NMPlaybarGlassID)[@"paused"] integerValue]==1,@"Plugin fought a host repaint");
        Set(NMPlaybarGlassID,NO);
        [app.bar removeFromSuperview];
    }];
    [self add:@"relinquish repainted decorative fill without reverting it" delay:0.25 check:^(NMVisualTestApp *app) {
        app.bar=[[NMFixturePlayBar alloc] initWithFrame:CGRectMake(14,220,290,56)];
        app.bar.backgroundColor=UIColor.systemGrayColor;
        UIView *backing=[[UIView alloc] initWithFrame:app.bar.bounds];
        backing.userInteractionEnabled=NO;
        backing.backgroundColor=UIColor.whiteColor;
        [app.bar addSubview:backing];
        [app.window.rootViewController.view addSubview:app.bar];
        Set(NMPlaybarGlassID,YES);
        NMInterfaceVisualAdapterApply(app.bar);
        Check(Material(app.bar) && [backing.backgroundColor isEqual:UIColor.clearColor],@"Missing playbar backing");
        backing.backgroundColor=UIColor.systemPurpleColor;
        Relayout(app.bar,32);
        Check(!Material(app.bar) && app.bar.materialInsertions==1 &&
              [app.bar.backgroundColor isEqual:UIColor.systemGrayColor] &&
              [backing.backgroundColor isEqual:UIColor.systemPurpleColor],@"Restored over the host's new color");
        Set(NMPlaybarGlassID,NO);
        [app.bar removeFromSuperview];
        Check(!Material(app.bar) && ![Saved()[NMPlaybarGlassID] boolValue],@"Left mini glass enabled");
    }];
}
@end

int main(int argc,char **argv) {
    @autoreleasepool {
        // Distinguish a stuck launcher from a fixture which reached main
        // but stalled before UIKit delivered applicationDidBecomeActive:.
        Emit(@"launch.json",@{@"enteredMain":@YES});
        return UIApplicationMain(argc,argv,nil,NSStringFromClass(NMVisualTestApp.class));
    }
}
