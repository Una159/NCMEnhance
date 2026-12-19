#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "../../Sources/Core/NMFeatureRegistry.h"
#import "../../Sources/Core/NMInterfaceVerificationStore.h"
#import "../../Sources/Core/NMVisualPolicy.h"
#import "../../Sources/Features/NMInterfaceVisualAdapter.h"
#import "../../Sources/Features/NMInterfaceHierarchyObserver.h"
#import "../../Sources/Settings/NMEnhanceSettingsController.h"
#import "../../Sources/Settings/NMVisualPreviewViewController.h"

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
    return [NMInterfaceVisualPreviewSnapshot()[@"generation"] unsignedIntegerValue];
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
@interface NMOtherTabBar : NMFixtureSurface @end
@implementation NMOtherTabBar @end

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

static void Capture(UIWindow *window, NSString *name) {
    [window layoutIfNeeded];
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithBounds:window.bounds];
    NSData *png=[renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *context) {
        if (![window drawViewHierarchyInRect:window.bounds afterScreenUpdates:YES])
            [window.layer renderInContext:context.CGContext];
    }];
    Check(png.length>1024 && [png writeToURL:Document(name) atomically:YES],@"Cannot save settings capture");
}

@interface NMVisualTestApp : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) NMFixtureTabBar *tab;
@property(nonatomic,strong) NMFixturePlayBar *bar;
@property(nonatomic,strong) NMOtherTabBar *unapproved;
@property(nonatomic,strong) UIButton *button;
@property(nonatomic,strong) UINavigationController *navigation;
@property(nonatomic,strong) NSMutableArray<NSDictionary *> *stages;
@property(nonatomic,strong) NSMutableArray<NSString *> *passed;
@property(nonatomic,copy) NSDictionary *beforePreview;
@property(nonatomic) NSUInteger stoppedGeneration;
@property(nonatomic) NSUInteger taps;
@property(nonatomic) BOOL started;
@property(nonatomic) NSTimeInterval previewStarted;
@property(nonatomic) NSTimeInterval deadlineObserved;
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

- (void)add:(NSString *)name delay:(NSTimeInterval)delay check:(dispatch_block_t)block {
    [self.stages addObject:@{@"name":name,@"delay":@(delay),@"block":[block copy]}];
}

- (void)complete:(NSString *)stage error:(NSString *)failure {
    Emit(@"result.json",@{@"status":failure ? @"failed" : @"passed",
        @"checks":@(checks),@"passed":[self.passed copy],@"stage":stage,@"error":failure ?: @"",
        @"systemVersion":UIDevice.currentDevice.systemVersion,
        @"timeoutCheckedAfterSeconds":@(self.deadlineObserved),
        @"scope":@"standalone UIKit fixtures, not the music app"});
    [self.stages removeAllObjects];
}

- (void)next {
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
            dispatch_block_t block=stage[@"block"];
            block();
            [self.passed addObject:name];
            [self next];
        } @catch (NSException *exception) {
            [self complete:name error:exception.reason ?: exception.name];
        }
    });
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    if (self.started) return;
    self.started=YES;
    self.stages=[NSMutableArray array];
    self.passed=[NSMutableArray array];
    [self planSurfaces];
    [self planPreviews];
    [self planSettings];
    [self next];
}

- (void)planSurfaces {
    [self add:@"default-off and explicit approval" delay:0.3 check:^{
        Check(UIApplication.sharedApplication.applicationState==UIApplicationStateActive,@"Simulator not foregrounded");
        for (NMFeatureDescriptor *feature in NMAllFeatures())
            Check(!NMFeatureIsEnabled(feature),@"Fresh install should have no enabled switches");
        Check(!NMInterfaceVerificationSnapshot().count,@"Test container not clean");
        Check(!NMInterfaceVisualPreviewStart(NMTabGlassID,0),@"Unapproved preview started");
        Set(@"interface.runtime_observer",YES);
        self.tab=[[NMFixtureTabBar alloc] initWithFrame:CGRectMake(16,110,320,80)];
        self.tab.clipsToBounds=YES;
        self.tab.layer.cornerRadius=7;
        self.tab.layer.cornerCurve=kCACornerCurveCircular;
        self.tab.layer.shadowColor=UIColor.redColor.CGColor;
        self.tab.layer.shadowOpacity=0.33f;
        self.tab.layer.shadowRadius=4;
        self.tab.layer.shadowOffset=CGSizeMake(2,3);
        self.button=[UIButton buttonWithType:UIButtonTypeSystem];
        self.button.frame=CGRectMake(8,8,110,44);
        [self.button setTitle:@"Test control" forState:UIControlStateNormal];
        [self.button addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        [self.tab addSubview:self.button];
        self.bar=[[NMFixturePlayBar alloc] initWithFrame:CGRectMake(16,240,320,60)];
        self.unapproved=[[NMOtherTabBar alloc] initWithFrame:CGRectMake(16,330,320,60)];
        UIView *root=self.window.rootViewController.view;
        [root addSubview:self.tab];
        [root addSubview:self.bar];
        [root addSubview:self.unapproved];
        Set(NMTabGlassID,YES);
        NMInterfaceVisualAdapterApply(self.tab);
        Check(!Material(self.tab),@"A switch must not substitute for approval");
        Set(NMTabGlassID,NO);
        NMInterfaceVerificationRecord(NSStringFromClass(self.tab.class),@"tab",YES,@"simulator fixture");
        NMInterfaceVerificationRecord(NSStringFromClass(self.bar.class),@"playbar",YES,@"simulator fixture");
        Set(@"interface.runtime_observer",NO);
    }];

    [self add:@"approved standby and coalesced edits" delay:0.05 check:^{
        Check([Live(NMTabGlassID)[@"attached"] isEqual:@1] && [Live(NMPlaybarGlassID)[@"attached"] isEqual:@1],
              @"Previously observed fixtures should be in standby");
        Set(NMTabGlassID,YES);
        Set(NMTabGlassID,NO);
        Set(NMTabGlassID,YES);
        Set(NMTabShadowID,YES);
        Set(@"interface.verified_visual_adapter",YES);
    }];

    [self add:@"touch delivery, clipping and 256 stable layouts" delay:0.05 check:^{
        UIVisualEffectView *material=Material(self.tab);
        Check(material && material.effect && !material.userInteractionEnabled,@"No noninteractive tab material");
        Check(material.accessibilityElementsHidden,@"Material should not appear in the accessibility tree");
        Check(self.tab.materialInsertions==1,@"Multiple insertions from a single batch");
        Check(!Material(self.bar) && !Material(self.unapproved),@"Effect escaped its authorized role");
        Check(self.tab.clipsToBounds && self.tab.layer.cornerRadius>7,@"Lost native clipping or missing radius");
        Check(self.tab.layer.shadowOpacity==0.12f,@"Tab shadow not applied");
        UIView *hit=[self.tab hitTest:self.button.center withEvent:nil];
        Check(hit==self.button,@"Material intercepts the original tap target");
        [self.button sendActionsForControlEvents:UIControlEventTouchUpInside];
        Check(self.taps==1,@"Control handler not called exactly once");
        NSUInteger before=[NMInterfaceVisualAdapterSnapshot()[@"stablePasses"] unsignedIntegerValue];
        Relayout(self.tab,256);
        Check(Material(self.tab)==material && self.tab.materialInsertions==1,@"Stable layout churned material");
        NSUInteger after=[NMInterfaceVisualAdapterSnapshot()[@"stablePasses"] unsignedIntegerValue];
        Check(after>=before+256,@"Unchanged layouts missed the stable path");
        self.tab.frame=CGRectMake(16,110,119,80);
        Relayout(self.tab,1);
        Check(!Material(self.tab) && [Live(NMTabGlassID)[@"sizeBlocked"] isEqual:@1],@"Narrow tab must defer material");
        self.tab.frame=CGRectMake(16,110,315,77);
        Relayout(self.tab,1);
        Check(Material(self.tab) && CGRectEqualToRect(Material(self.tab).frame,self.tab.bounds),@"Resize did not recover");
        Check([Live(NMTabGlassID)[@"paused"] isEqual:@0],@"Geometry change is not a conflict");
    }];

    [self add:@"external material removal and independent shadows" delay:0.05 check:^{
        NSUInteger inserted=self.tab.materialInsertions;
        [Material(self.tab) removeFromSuperview];
        Relayout(self.tab,256);
        Check(!Material(self.tab) && self.tab.materialInsertions==inserted,@"Adapter fought a removed material");
        Check([Live(NMTabGlassID)[@"paused"] isEqual:@1],@"Missing glass conflict");
        Check([Live(NMTabShadowID)[@"mounted"] isEqual:@1],@"Glass conflict removed an independent shadow");
        Set(NMPlaybarGlassID,YES);
    }];

    [self add:@"native layer edits survive restoration" delay:0.05 check:^{
        Check(Material(self.bar) && !Material(self.tab),@"An unrelated edit rearmed a paused tab");
        self.tab.layer.cornerRadius=9;
        self.tab.layer.shadowOpacity=0.42f;
        Relayout(self.tab,64);
        Check(self.tab.layer.cornerRadius==9 && self.tab.layer.shadowOpacity==0.42f,@"Page values overwritten");
        Check([Live(NMTabShadowID)[@"paused"] isEqual:@1],@"Missing shadow conflict");
        Check([Live(@"interface.verified_visual_adapter")[@"paused"] isEqual:@1],@"Missing corner conflict");
        Check(self.tab.layer.shadowRadius==4 && CGSizeEqualToSize(self.tab.layer.shadowOffset,CGSizeMake(2,3)) &&
              CGColorEqualToColor(self.tab.layer.shadowColor,UIColor.redColor.CGColor),@"Untouched shadow fields not restored");
        Set(NMTabGlassID,NO);
        Set(NMTabShadowID,NO);
        Set(NMPlaybarGlassID,NO);
        Set(@"interface.verified_visual_adapter",NO);
    }];

    [self add:@"explicit rearm and synchronous insertion veto" delay:0.05 check:^{
        Check(self.tab.layer.cornerRadius==9 && self.tab.layer.shadowOpacity==0.42f &&
              self.tab.clipsToBounds,@"Disable undid a native edit");
        Check(!Material(self.tab) && !Material(self.bar),@"Material remained after disable");
        Set(NMTabGlassID,YES);
        Set(NMPlaybarShadowID,YES);
    }];

    [self add:@"veto is scoped to one instance" delay:0.05 check:^{
        Check(Material(self.tab)!=nil,@"Off and on failed to rearm");
        NMFixtureTabBar *reject=[[NMFixtureTabBar alloc] initWithFrame:CGRectMake(10,440,300,60)];
        reject.rejectMaterial=YES;
        [self.window.rootViewController.view addSubview:reject];
        Relayout(reject,128);
        Check(reject.materialInsertions==1 && !Material(reject),@"Synchronous rejection retried");
        Check([Live(NMTabGlassID)[@"mounted"] isEqual:@1] && [Live(NMTabGlassID)[@"paused"] isEqual:@1],
              @"Siblings should have independent state");
        [reject removeFromSuperview];
        Check([Live(NMTabGlassID)[@"paused"] isEqual:@0],@"Detached view still reported paused");
    }];
}

- (void)planPreviews {
    [self add:@"preview starts without writing saved switches" delay:0.05 check:^{
        self.beforePreview=Saved();
        Check(NMInterfaceVisualPreviewStart(NMPlaybarGlassID,Generation()),@"Cannot start approved preview");
        self.stoppedGeneration=Generation();
        Check(!NMInterfaceVisualPreviewStart(NMTabGlassID,Generation()),@"Overlapping previews accepted");
    }];

    [self add:@"preview isolation and manual stop" delay:0.05 check:^{
        Check(Material(self.bar) && !Material(self.tab),@"Expected only the playbar material");
        Check([Live(NMPlaybarShadowID)[@"mounted"] isEqual:@0],@"Saved shadow should be masked");
        Check([self.beforePreview isEqual:Saved()],@"Preview changed saved preferences");
        Check([NMInterfaceVisualPreviewSnapshot()[@"evidence"] isEqual:@"mounted"],@"Missing live preview evidence");
        Check(NMInterfaceVisualPreviewStop(self.stoppedGeneration),@"Manual stop failed");
    }];

    [self add:@"restored state and stale stop token" delay:0.05 check:^{
        Check(Material(self.tab) && !Material(self.bar) && [Live(NMPlaybarShadowID)[@"mounted"] isEqual:@1],
              @"Saved effects not restored after manual stop");
        Check(NMInterfaceVisualPreviewStart(NMPlaybarGlassID,Generation()),@"Cannot restart preview");
        Check(!NMInterfaceVisualPreviewStop(self.stoppedGeneration),@"Old menu stopped a new preview");
    }];

    [self add:@"lost preview material and background notification" delay:0.05 check:^{
        [Material(self.bar) removeFromSuperview];
        Relayout(self.bar,16);
        Check([NMInterfaceVisualPreviewSnapshot()[@"interrupted"] boolValue],@"Preview missed material loss");
        Check(!Material(self.bar),@"Preview must not reinstall a removed material");
        // This is a synthetic notification inside the fixture app, not an
        // assertion about process suspension on an actual user's device.
        [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification
                                                          object:UIApplication.sharedApplication];
    }];

    [self add:@"background cleanup and verification change" delay:0.1 check:^{
        Check([NMInterfaceVisualPreviewSnapshot()[@"endReason"] isEqual:@"background"],@"Background did not end the preview");
        Check(Material(self.tab) && !Material(self.bar),@"Background path did not restore saved visuals");
        Check([self.beforePreview isEqual:Saved()],@"Restoration mutated saved choices");
        Check(NMInterfaceVisualPreviewStart(NMTabGlassID,Generation()),@"Cannot start revocation fixture");
        NMInterfaceVerificationRecord(NSStringFromClass(self.tab.class),@"tab",NO,@"simulated revocation");
    }];

    [self add:@"revocation and detach" delay:0.05 check:^{
        Check([NMInterfaceVisualPreviewSnapshot()[@"endReason"] isEqual:@"verification"],@"Revocation left preview running");
        Check(!Material(self.tab),@"Revoked material still present");
        Check(!NMInterfaceVisualPreviewStart(NMTabGlassID,Generation()),@"Revoked target preview accepted");
        [self.bar removeFromSuperview];
        Check(self.bar.layer.shadowOpacity==0 && ![Live(NMPlaybarShadowID)[@"attached"] unsignedIntegerValue],
              @"Detach retained a style or stale membership");
        [self.window.rootViewController.view addSubview:self.bar];
        Check(self.bar.layer.shadowOpacity==0.12f,@"Reattach did not reapply an approved saved shadow");
        Check(NMInterfaceVisualPreviewStart(NMPlaybarGlassID,Generation()),@"Cannot start settings-change fixture");
        Set(NMPlaybarShadowID,NO);
        Set(NMTabGlassID,NO);
    }];

    [self add:@"visual edit cancels preview, begin real deadline" delay:0.05 check:^{
        Check([NMInterfaceVisualPreviewSnapshot()[@"endReason"] isEqual:@"settings"],@"Saved edit failed to end preview");
        Check(!Material(self.bar) && self.bar.layer.shadowOpacity==0,@"Old preview overwrote a new edit");
        self.beforePreview=Saved();
        self.previewStarted=NSProcessInfo.processInfo.systemUptime;
        Check(NMInterfaceVisualPreviewStart(NMPlaybarGlassID,Generation()),@"Deadline fixture not started");
    }];

    [self add:@"timed material present" delay:0.25 check:^{
        Check(Material(self.bar)!=nil,@"Timed material never appeared");
    }];

    [self add:@"real 60-second timer, without a preview controller" delay:61.5 check:^{
        self.deadlineObserved=NSProcessInfo.processInfo.systemUptime-self.previewStarted;
        // Inspect UIKit before asking for a snapshot, which itself can expire
        // an overdue session. No accelerated clock or timer substitution.
        Check(!Material(self.bar),@"Real timer did not remove the material");
        NSDictionary *state=NMInterfaceVisualPreviewSnapshot();
        Check(self.deadlineObserved>=60 && [state[@"endReason"] isEqual:@"timeout"] &&
              ![state[@"active"] boolValue],@"Incorrect deadline result");
        Check([self.beforePreview isEqual:Saved()],@"Timeout changed saved switches");
        [self.tab removeFromSuperview];
        [self.bar removeFromSuperview];
        [self.unapproved removeFromSuperview];
    }];
}

- (void)planSettings {
    [self add:@"plugin home navigation" delay:0.05 check:^{
        self.window.overrideUserInterfaceStyle=UIUserInterfaceStyleLight;
        NMEnhanceSettingsController *home=[[NMEnhanceSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        self.navigation=[[UINavigationController alloc] initWithRootViewController:home];
        self.window.rootViewController=self.navigation;
        [self.window makeKeyAndVisible];
    }];
    [self add:@"open interface from the real table delegate" delay:0.4 check:^{
        NMEnhanceSettingsController *home=(id)self.navigation.topViewController;
        VerifyRows(home,3);
        NSIndexPath *path=[NSIndexPath indexPathForRow:1 inSection:0];
        Check([[home.tableView cellForRowAtIndexPath:path].textLabel.text isEqual:@"界面功能"],@"Missing interface category");
        [home.tableView.delegate tableView:home.tableView didSelectRowAtIndexPath:path];
    }];
    [self add:@"light layout, real switch and saved state" delay:0.65 check:^{
        Check(self.navigation.viewControllers.count==2,@"Interface navigation failed");
        NMEnhanceSettingsController *panel=(id)self.navigation.topViewController;
        VerifyRows(panel,4);
        NSIndexPath *path=[NSIndexPath indexPathForRow:0 inSection:0];
        Check([[panel.tableView cellForRowAtIndexPath:path].textLabel.text containsString:@"视觉预览"],@"Missing preview entry");
        Capture(self.window,@"interface-light.png");
        UISwitch *toggle=nil;
        for (UITableViewCell *cell in panel.tableView.visibleCells) {
            if ([cell.accessoryView.accessibilityIdentifier isEqual:NMTabGlassID]) {
                toggle=(UISwitch *)cell.accessoryView;
                break;
            }
        }
        Check(toggle && !toggle.on,@"Expected an initially disabled tab switch");
        toggle.on=YES;
        [toggle sendActionsForControlEvents:UIControlEventValueChanged];
        Check(NMFeatureIsEnabled(NMFeatureWithIdentifier(NMTabGlassID)),@"UI event did not save the correct switch");
        toggle.on=NO;
        [toggle sendActionsForControlEvents:UIControlEventValueChanged];
        Check([self.beforePreview isEqual:Saved()],@"UI switch round trip changed another feature");
        self.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    }];
    [self add:@"dark layout and preview navigation" delay:0.3 check:^{
        NMEnhanceSettingsController *panel=(id)self.navigation.topViewController;
        Check(panel.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark,@"Dark appearance did not propagate");
        VerifyRows(panel,4);
        Capture(self.window,@"interface-dark.png");
        NSIndexPath *path=[NSIndexPath indexPathForRow:0 inSection:0];
        [panel.tableView.delegate tableView:panel.tableView didSelectRowAtIndexPath:path];
    }];
    [self add:@"six preview rows and retained result" delay:0.65 check:^{
        NMVisualPreviewViewController *controller=(id)self.navigation.topViewController;
        Check([controller isKindOfClass:NMVisualPreviewViewController.class],@"Preview action opened the wrong controller");
        VerifyRows(controller,3);
        Check(controller.tableView.numberOfSections==2 && [controller.tableView numberOfRowsInSection:1]==6,
              @"Expected the latest result and six visual choices");
        Capture(self.window,@"preview-options.png");
        [self.navigation popToRootViewControllerAnimated:NO];
    }];
    [self add:@"return without stale navigation or preference writes" delay:0.25 check:^{
        Check(self.navigation.viewControllers.count==1 && [self.beforePreview isEqual:Saved()],
              @"Leaving settings leaked a controller or changed switches");
        VerifyRows((UITableViewController *)self.navigation.topViewController,3);
    }];
}
@end

int main(int argc,char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc,argv,nil,NSStringFromClass(NMVisualTestApp.class));
    }
}
