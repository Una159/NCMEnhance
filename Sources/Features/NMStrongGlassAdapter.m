#import "NMStrongGlassAdapter.h"
#import "NMInterfaceVisualAdapter.h"
#import "NMInterfaceHierarchyObserver.h"
#import "../Core/NMStrongGlassPolicy.h"
#import "../Core/NMVisualSession.h"
#import "../Core/NMInterfaceVerificationStore.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static const NSUInteger NMStrongNodeBudget=360;
static const NSUInteger NMStrongMaterialBudget=12;
static const NSTimeInterval NMStrongInterval=0.75;

@interface NMStrongCandidate : NSObject
@property(nonatomic,strong) UIView *view;
@property(nonatomic,copy) NSString *role;
@property(nonatomic,assign) NSUInteger rank;
@property(nonatomic,assign) BOOL retainsStableMaterial;
@property(nonatomic,assign) CGRect rect;
@end
@implementation NMStrongCandidate @end

@interface NMStrongMount : NSObject
@property(nonatomic,weak) UIView *view;
@property(nonatomic,weak) UIWindow *window;
@property(nonatomic,strong) UIVisualEffectView *material;
@property(nonatomic,strong) UIColor *originalFill;
@property(nonatomic,weak) UIView *backing;
@property(nonatomic,strong) UIColor *originalBacking;
@property(nonatomic,copy) NSString *role;
@property(nonatomic,assign) BOOL reducedTransparency;
@property(nonatomic,assign) CGRect frame;
@property(nonatomic,assign) NMBarMaterialMode mode;
@property(nonatomic,assign) NMBarRenderer renderer;
@property(nonatomic,copy) NSString *materialReason;
@end
@implementation NMStrongMount @end

static NSMapTable<UIView *,NMStrongMount *> *mounts;
static NSHashTable<UIView *> *conflicts;
static NSMutableDictionary<NSString *,NSNumber *> *applied, *restored, *restoreReasons;
static NSUInteger staleCandidates, unchangedGeometry, unchangedRims;
static NSMutableDictionary<NSString *,NSString *> *lastTarget;
static NSDictionary *lastPass, *lastHostPass;
static __weak UIWindow *preferredWindow;
static NSTimer *reconcileTimer;
static BOOL pending, reconciling;
static NSUInteger passes, budgetHits, conflictCount;
static double lastMilliseconds, maxMilliseconds;
static double lastScanMilliseconds, lastRenderMilliseconds;
static NSUInteger clippedBranches, rescuedStableCandidates;
static NSUInteger reusedMounts, deferredTimerPasses;
static NSUInteger timeBudgetHits, prunedBeforeEnqueue;
static const CFTimeInterval NMStrongScanBudgetSeconds=0.008;
static CFTimeInterval lastCompletedPass;
static NSMutableDictionary<NSString *,NSDictionary *> *lastHostRolePass;
static NSMutableDictionary<NSString *,NSDictionary *> *lastRoleEvidence;

static NSString *NMStrongName(id object) {
    return object ? NSStringFromClass(object_getClass(object)) : @"";
}

static BOOL NMStrongContains(NSString *name, NSArray<NSString *> *tokens) {
    NSString *lower=name.lowercaseString;
    for (NSString *token in tokens) if ([lower containsString:token]) return YES;
    return NO;
}

static BOOL NMStrongSensitiveName(NSString *name) {
    return NMStrongContains(name,@[@"advertisement",@"promotion",@"launchad",@"paywall",
        @"purchase",@"payment",@"checkout",@"login",@"password",@"permission",@"authentication",
        @"subscribe",@"vip",@"security",@"captcha",@"verificationcode"]);
}

static NSDictionary<NSString *,NSNumber *> *NMStrongRequested(void) {
    NSMutableDictionary *result=[NSMutableDictionary dictionary];
    BOOL strategy=NMPreferenceBool(NMStrongGlassPreferenceKey(@"strategy"),NO);
    // The home switch owns its adapter directly; the advanced strategy is
    // not a second master switch for home navigation.
    if (NMPreferenceBool(NMPreferenceInterfaceTabGlass,NO)) result[@"tab"]=@YES;
    if (strategy && NMPreferenceBool(NMPreferenceInterfacePlaybarGlass,NO)) result[@"playbar"]=@YES;
    if (strategy && NMPreferenceBool(NMPreferenceInterfacePlayerSoftening,NO)) result[@"player"]=@YES;
    if (NMPreferenceBool(NMStrongGlassPreferenceKey(@"player"),NO)) result[@"player"]=@YES;
    return result;
}

static void NMStrongCount(NSMutableDictionary *counts, NSString *role) {
    counts[role]=@([counts[role] unsignedIntegerValue]+1);
}

static void NMStrongInitialize(void) {
    if (mounts) return;
    mounts=[NSMapTable mapTableWithKeyOptions:NSPointerFunctionsWeakMemory |
        NSPointerFunctionsObjectPointerPersonality valueOptions:NSPointerFunctionsStrongMemory];
    conflicts=NMVisualWeakIndex();
    applied=[NSMutableDictionary dictionary];
    restored=[NSMutableDictionary dictionary];
    restoreReasons=[NSMutableDictionary dictionary];
    lastTarget=[NSMutableDictionary dictionary];
    lastPass=@{}; lastHostPass=@{}; lastRoleEvidence=[NSMutableDictionary dictionary];
    lastHostRolePass=[NSMutableDictionary dictionary];
}

static BOOL NMStrongHasAncestor(UIView *view, NSString *name) {
    for (UIView *node=view; node && node!=view.window; node=node.superview)
        if ([NMStrongName(node) isEqual:name]) return YES;
    return NO;
}

static BOOL NMStrongOwner(UIView *view, NSString *name) {
    UIResponder *r=view;
    for (NSUInteger i=0; r && i<40; i++,r=r.nextResponder) {
        if (![r isKindOfClass:UIViewController.class]) continue;
        for (UIViewController *owner=(id)r; owner; owner=owner.parentViewController) {
            if ([NMStrongName(owner) isEqual:name]) return YES;
            if ([owner isKindOfClass:UINavigationController.class] &&
                [NMStrongName(((UINavigationController *)owner).topViewController) isEqual:name]) return YES;
        }
    }
    return NO;
}

// A public tab bar must be the actual bar of the tab controller, not a
// similarly shaped nested UIKit surface or the player's own toolbar.
static BOOL NMStrongOwnsPublicTabBar(UIView *view) {
    UIResponder *r=view;
    for (NSUInteger i=0; r && i<40; i++,r=r.nextResponder) {
        if (![r isKindOfClass:UITabBarController.class] ||
            ![NMStrongName(r) isEqual:@"NMTabBarController"]) continue;
        UITabBarController *controller=(UITabBarController *)r;
        return controller.isViewLoaded && controller.tabBar==view;
    }
    return NO;
}

static BOOL NMStrongSensitive(UIView *view) {
    UIResponder *r=view;
    for (NSUInteger i=0; r && i<40; i++,r=r.nextResponder) {
        if ([r isKindOfClass:UIAlertController.class] || [r isKindOfClass:UIInputView.class] ||
            NMStrongSensitiveName(NMStrongName(r))) return YES;
    }
    return NO;
}

// Coordinates are window-relative, including actual clipping by scroll or
// presentation ancestors. An offscreen floating bar is never eligible.
static BOOL NMStrongVisibleRect(UIView *view, UIWindow *window, CGRect *rect) {
    if (view.window!=window || window.hidden || window.alpha<0.05) return NO;
    CGRect frame=[view convertRect:view.bounds toView:window];
    if (!isfinite(frame.origin.x) || !isfinite(frame.origin.y) ||
        !isfinite(frame.size.width) || !isfinite(frame.size.height) ||
        frame.size.width<24 || frame.size.height<22) return NO;
    CGRect clipped=CGRectIntersection(window.bounds,frame);
    for (UIView *node=view; node && node!=window; node=node.superview) {
        if (node.hidden || node.alpha<0.05) return NO;
        if (node!=view && node.clipsToBounds)
            clipped=CGRectIntersection(clipped,[node convertRect:node.bounds toView:window]);
    }
    if (CGRectIsEmpty(clipped) || clipped.size.width<frame.size.width*0.7 ||
        clipped.size.height<frame.size.height*0.75) return NO;
    if (rect) *rect=frame;
    return YES;
}

static BOOL NMStrongBottomFits(CGRect rect, UIWindow *window, BOOL mini) {
    CGFloat width=window.bounds.size.width, height=window.bounds.size.height;
    CGFloat gap=CGRectGetMaxY(window.bounds)-CGRectGetMaxY(rect);
    return rect.size.width>=width*0.57 && rect.size.width<=width*1.05 &&
        rect.size.height>=34 && rect.size.height<=(mini ? 124 : 162) &&
        gap>=-2 && gap<=(mini ? MIN(height*.32,window.safeAreaInsets.bottom+166) :
                         MAX(65,window.safeAreaInsets.bottom+36));
}

static BOOL NMStrongPlainSurface(UIView *view) {
    return ![view isKindOfClass:UIControl.class] && ![view isKindOfClass:UILabel.class] &&
        ![view isKindOfClass:UIImageView.class] && ![view isKindOfClass:UIScrollView.class] &&
        ![view isKindOfClass:UIVisualEffectView.class] &&
        ![view isKindOfClass:UIStackView.class] && !view.layer.mask && !view.layer.contents;
}

static BOOL NMStrongHasDockEvidence(UIView *view) {
    NSMutableArray *queue=[NSMutableArray arrayWithObject:view];
    for (NSUInteger i=0; i<queue.count; i++) {
        UIView *child=queue[i];
        NSString *name=NMStrongName(child);
        if (child!=view && !child.hidden && child.alpha>0.05 &&
            ([child isKindOfClass:UITabBar.class] || [name isEqual:@"_UIBottomTabBarGroupView"] ||
             [name containsString:@"_UITabBarPlatterView"] ||
             [name isEqual:@"NMTabBar"] || [name isEqual:@"NMHomeTabbarView"])) return YES;
        if (child.hidden || child.alpha<0.05) continue;
        for (UIView *node in child.subviews) {
            if (queue.count>=48) break;
            [queue addObject:node];
        }
    }
    return NO;
}

static BOOL NMStrongRejected(NSSet<NSString *> *refused, UIView *view) {
    // Refusals survive a renderer change, including a previous mistaken role.
    for (UIView *node=view; node && node!=view.window; node=node.superview) {
        if ([refused containsObject:NMStrongName(node)]) return YES;
    }
    return NO;
}

static BOOL NMStrongPlaceholder(NSString *name) {
    return NMStrongContains(name,@[@"loading",@"skeleton",@"placeholder",@"spinner",@"shimmer",
                                   @"progresscell",@"emptycell",@"errorcell"]);
}

// Only active home and playback surfaces are observed by this renderer.
// The separate host diagnostics still owns general observe-only evidence.
static NSString *NMStrongObservedRole(UIView *view, NSString *name, NSDictionary *requested) {
    if (requested[@"tab"] && ([name isEqual:@"NMHomeTabbarView"] ||
        [name isEqual:@"NMFlatTabBarHostView"] || [view isKindOfClass:UITabBar.class] ||
        [name isEqual:@"_UIBottomTabBarGroupView"] || [name containsString:@"_UITabBarPlatterView"]))
        return @"tab";
    if (requested[@"playbar"] && ([name isEqual:@"NMTabBarPlayingMediaFloatingView"] ||
        [name isEqual:@"NMTabBarPlayingMediaView"])) return @"playbar";
    if (requested[@"player"] && [name isEqual:@"NMPlayView"]) return @"player";
    return nil;
}

static void NMStrongRecordRole(NSMutableDictionary *evidence, NSString *role, NSString *name, NSString *reason) {
    if (!role || !name.length) return;
    NSMutableDictionary *classes=evidence[role];
    if (!classes) { classes=[NSMutableDictionary dictionary]; evidence[role]=classes; }
    NSMutableDictionary *reasons=classes[name];
    if (!reasons) {
        if (classes.count>=12) return;
        reasons=[NSMutableDictionary dictionary]; classes[name]=reasons;
    }
    NMStrongCount(reasons,reason);
}

static BOOL NMStrongPotential(UIView *view, NSString *name) {
    if (NMStrongPlaceholder(name)) return NO;
    if ([view isKindOfClass:UITabBar.class] || [view isKindOfClass:UIToolbar.class]) return YES;
    if ([name isEqual:@"_UIBottomTabBarGroupView"] || [name containsString:@"_UITabBarPlatterView"]) return YES;
    return [name hasPrefix:@"NM"] && NMStrongContains(name,@[@"tabbar",@"playview",
        @"control",@"toolbar",@"actionbar",@"operationbar",@"buttonbar",@"bottomview",@"toolview",@"toolpanel"]);
}

static BOOL NMStrongCombinedTab(UIView *view) {
    NSString *name=NMStrongName(view);
    return [name isEqual:@"NMFlatTabBarHostView"] ||
        ([name isEqual:@"NMHomeTabbarView"] && CGRectGetHeight(view.bounds)>96);
}
static CGRect NMStrongTabBounds(UIView *view);

static NSString *NMStrongRole(UIView *view, NSString *name, CGRect rect,
                              NSDictionary *requested, BOOL plugin, NSUInteger *rank) {
    *rank=20;
    if (plugin || NMStrongOwner(view,@"NMSettingTabViewController")) return nil;
    if (!NMStrongPlainSurface(view) && ![view isKindOfClass:UITabBar.class]) return nil;
    BOOL mini=[name isEqual:@"NMTabBarPlayingMediaFloatingView"] || [name isEqual:@"NMTabBarPlayingMediaView"];
    if (mini) {
        *rank=[name isEqual:@"NMTabBarPlayingMediaFloatingView"] ? 110 : 100;
        return requested[@"playbar"] && NMStrongBottomFits(rect,view.window,YES) ? @"playbar" : nil;
    }
    if ([name isEqual:@"NMHomeTabbarView"] || [view isKindOfClass:UITabBar.class] ||
        [name isEqual:@"NMFlatTabBarHostView"]) {
        if (!requested[@"tab"] || !NMStrongBottomFits(rect,view.window,NO)) return nil;
        BOOL publicTab=[view isKindOfClass:UITabBar.class];
        BOOL home=[name isEqual:@"NMHomeTabbarView"];
        BOOL shell=[name isEqual:@"NMFlatTabBarHostView"];
        if (NMStrongOwner(view,@"NMPlayViewController")) return nil;
        if (!home && !NMStrongOwner(view,@"NMTabBarController") &&
            !NMStrongHasAncestor(view,@"NMFlatTabBarHostView")) return nil;
        if (publicTab && (!NMStrongOwnsPublicTabBar(view) ||
                          ((UITabBar *)view).items.count!=3)) return nil;
        if (shell && (!NMStrongHasDockEvidence(view) || !NMStrongOwner(view,@"NMTabBarController"))) return nil;
        NSUInteger captions=0;
        NSUInteger slots=NMHomeBarLiveControlCount(view,NMStrongTabBounds(view),&captions);
        // A wrapper that includes a mini player needs the three specific
        // navigation captions, not merely three arbitrary touch surfaces.
        if (slots!=3 || (NMStrongCombinedTab(view) && captions!=3)) return nil;
        *rank=home ? 140 : publicTab ? 130 : 65;
        return @"tab";
    }
    // UIKit's internal floating/platter decoration is observation evidence
    // only. It may represent a different bar or a partial native lens.
    if ([name isEqual:@"_UIBottomTabBarGroupView"] || [name containsString:@"_UITabBarPlatterView"])
        return nil;
    BOOL host=[name hasPrefix:@"NM"];
    BOOL playRoot=[name isEqual:@"NMPlayView"];
    // Full player is a background-only surface. Prefer its visible controls.
    if (playRoot && requested[@"player"] && NMStrongOwner(view,@"NMPlayViewController") &&
        rect.size.width>=view.window.bounds.size.width*.80 &&
        rect.size.height>=view.window.bounds.size.height*.55) {
        *rank=9; return @"player";
    }
    BOOL compact=rect.size.height>=28 && rect.size.height<=180 &&
        rect.size.width>=88 && view.subviews.count>0;
    BOOL tool=NMStrongContains(name,@[@"toolbar",@"controlview",@"controlsview",@"actionbar",
        @"inputbar",@"inputview",@"operateview",@"operationbar",@"buttonbar",@"bottomview",
        @"toolview",@"toolpanel",@"controlcontainer",@"actioncontainer",@"inputcontainer"]);
    if (compact && (host || [view isKindOfClass:UIToolbar.class])) {
        // Lyrics, comments, navigation and search remain untouched.
        if (tool && NMStrongContains(name,@[@"lyric",@"lyrics",@"lrc",@"comment",@"reply"])) return nil;
        if (requested[@"player"] && (tool || [view isKindOfClass:UIToolbar.class]) &&
            NMStrongOwner(view,@"NMPlayViewController")) {
            *rank=60; return @"player";
        }
    }
    return nil;
}

static BOOL NMStrongNear(CGRect a, CGRect b) {
    return fabs(a.origin.x-b.origin.x)<1 && fabs(a.origin.y-b.origin.y)<1 &&
        fabs(a.size.width-b.size.width)<1 && fabs(a.size.height-b.size.height)<1;
}

static void NMStrongRestore(UIView *view, NMStrongMount *state, NSString *reason) {
    if (!state || [mounts objectForKey:view]!=state) return;
    // Unregister first: removing a material can synchronously invoke the
    // existing UIView attachment hook. Never restore the same mount twice.
    [mounts removeObjectForKey:view];
    [state.material.layer removeAllAnimations];
    [state.material removeFromSuperview];
    if (state.originalFill && [view.backgroundColor isEqual:UIColor.clearColor])
        view.backgroundColor=state.originalFill;
    UIView *backing=state.backing;
    if (state.originalBacking && backing.superview==view &&
        [backing.backgroundColor isEqual:UIColor.clearColor])
        backing.backgroundColor=state.originalBacking;
    NMStrongCount(restored,state.role);
    NMStrongCount(restoreReasons,reason);
}

static void NMStrongRestoreAll(NSString *reason) {
    for (UIView *view in mounts.keyEnumerator.allObjects)
        NMStrongRestore(view,[mounts objectForKey:view],reason);
}

void NMStrongGlassViewMoved(UIView *view) {
    // Called only by the existing attachment hook, not by layoutSubviews.
    // With every effect disabled there is no map lookup or window traversal.
    if (!view || !NSThread.isMainThread || !mounts.count || reconciling) return;
    NMStrongMount *mount=[mounts objectForKey:view];
    if (!mount) return;
    UIWindow *window=view.window;
    if (!window || mount.window!=window)
        NMStrongRestore(view,mount,window ? @"window-changed" : @"detached");
}

static NSUInteger NMStrongBackdropIndex(UIView *view, NMStrongMount *state) {
    // Keep all controls and content in their original positions. A material
    // can sit above a known stock backdrop or an inert full-size flat fill.
    NSUInteger index=0;
    for (UIView *child in view.subviews) {
        NSString *name=NMStrongName(child);
        BOOL stock=[view isKindOfClass:UITabBar.class] && [name isEqual:@"_UIBarBackground"];
        BOOL tabBackdrop=[state.role isEqual:@"tab"] && [child isMemberOfClass:UIView.class] &&
            !child.subviews.count && !child.layer.mask && !child.layer.contents;
        if ((!stock && !tabBackdrop && child.userInteractionEnabled) ||
            child.isAccessibilityElement || child.gestureRecognizers.count ||
            !CGRectContainsRect(child.frame,state.frame)) break;
        BOOL emptyBlur=[child isKindOfClass:UIVisualEffectView.class] &&
            !((UIVisualEffectView *)child).contentView.subviews.count;
        BOOL plain=[child isMemberOfClass:UIView.class] && !child.subviews.count &&
            !child.layer.sublayers.count && !child.layer.contents && !child.layer.mask;
        if (!plain && !emptyBlur && !stock && !tabBackdrop) break;
        // Strip only an inert flat color, never an image, gradient or label.
        if (!state.backing && plain && !([state.role isEqual:@"tab"] && NMStrongCombinedTab(view)) && child.backgroundColor &&
            ![child.backgroundColor isEqual:UIColor.clearColor]) {
            state.backing=child;
            state.originalBacking=child.backgroundColor;
            child.backgroundColor=UIColor.clearColor;
        }
        index++;
    }
    return index;
}

static BOOL NMStrongIntact(UIView *view, NMStrongMount *state) {
    return state && state.window && view.window==state.window &&
        state.material.superview==view && state.material.effect &&
        !state.material.hidden && state.material.alpha>0.01 && !state.material.userInteractionEnabled &&
        (!state.originalFill || [view.backgroundColor isEqual:UIColor.clearColor]) &&
        (!state.originalBacking || (state.backing.superview==view &&
         [state.backing.backgroundColor isEqual:UIColor.clearColor]));
}

static CGRect NMStrongTabBounds(UIView *view) {
    CGRect frame=view.bounds;
    if (NMStrongCombinedTab(view) && frame.size.height>96) {
        CGFloat height=MIN(frame.size.height,64+view.safeAreaInsets.bottom);
        frame.origin.y=CGRectGetMaxY(frame)-height;
        frame.size.height=height;
    }
    return frame;
}

static CGRect NMStrongFrame(UIView *view, NSString *role, CGFloat *radius, NMBarMaterialMode *mode) {
    CGRect frame=view.bounds;
    NMHomeBarStyle style=NMHomeBarSavedStyle();
    *mode=NMBarMaterialStandard;
    if ([role isEqual:@"tab"]) {
        NMHomeBarLayout geometry=NMHomeBarLayoutForLiveControls(view,NMStrongTabBounds(view),style);
        *radius=geometry.radius;
        *mode=style.mode;
        return geometry.frame;
    }
    if ([role isEqual:@"playbar"]) *mode=style.playbarMode;
    else if ([role isEqual:@"player"]) *mode=NMBarMaterialClear;
    *radius=MIN(26,MAX(10,MIN(frame.size.width,frame.size.height)*.5));
    if ([role isEqual:@"player"]) {
        // Quiet, compact playback material rather than a bordered group capsule.
        *radius=MIN(16,MIN(frame.size.width,frame.size.height)*.5);
        if (frame.size.width>24 && frame.size.height>24) frame=CGRectInset(frame,3,2);
    }
    return frame;
}

static void NMStrongMountCandidate(NMStrongCandidate *candidate, UIWindow *window, UIView *root) {
    UIView *view=candidate.view;
    NMStrongMount *state=[mounts objectForKey:view];
    // Mounting an earlier candidate may synchronously change the hierarchy.
    // A scan result is evidence, not a lease on the original view/window.
    if (view.window!=window || (view!=root && ![view isDescendantOfView:root]) ||
        !NMStrongVisibleRect(view,window,NULL)) {
        staleCandidates++;
        NMStrongRestore(view,state,@"stale-candidate");
        return;
    }
    if ([candidate.role isEqual:@"tab"]) {
        NSUInteger captions=0;
        NSUInteger slots=NMHomeBarLiveControlCount(view,NMStrongTabBounds(view),&captions);
        if (slots!=3 || (NMStrongCombinedTab(view) && captions!=3)) {
            NMStrongRestore(view,state,@"tab-controls-missing");
            return;
        }
    }
    if (state && state.window!=window) {
        NMStrongRestore(view,state,@"window-changed");
        state=nil;
    }
    if (state && !NMStrongIntact(view,state)) {
        conflictCount++;
        NMStrongRestore(view,state,@"ownership-lost");
        NMVisualRemember(conflicts,view,128);
        return;
    }
    if ([conflicts containsObject:view]) return;
    CGFloat radius=0;
    NMBarMaterialMode mode;
    CGRect frame=NMStrongFrame(view,candidate.role,&radius,&mode);
    BOOL player=[candidate.role isEqual:@"player"];
    // Do not add material over broad playback backgrounds or control groups.
    // Leave unsupported or unverified surfaces native rather than expanding scope.
    if (player && (CGRectGetWidth(view.bounds)>180 || CGRectGetHeight(view.bounds)>96)) {
        NMStrongRestore(view,state,@"player-broad-surface");
        return;
    }
    BOOL reduce=UIAccessibilityIsReduceTransparencyEnabled();
    NMHomeBarStyle savedStyle=NMHomeBarSavedStyle();
    NMBarRenderer renderer=[candidate.role isEqual:@"tab"] ? savedStyle.renderer :
        [candidate.role isEqual:@"playbar"] ? savedStyle.playbarRenderer : NMBarRendererAutomatic;
    if (state && ![state.role isEqual:candidate.role]) {
        NMStrongRestore(view,state,@"role-changed");
        state=nil;
    }
    if (!state) {
        state=[NMStrongMount new];
        state.view=view;
        state.window=window;
        state.role=candidate.role;
        state.frame=frame;
        state.mode=mode;
        state.reducedTransparency=reduce;
        state.renderer=renderer;
        NSString *reason=nil;
        UIVisualEffect *effect=NMCreateBarMaterial(mode,renderer,&reason);
        state.materialReason=reason;
        state.material=[[UIVisualEffectView alloc] initWithEffect:effect];
        state.material.userInteractionEnabled=NO;
        state.material.accessibilityElementsHidden=YES;
        state.material.clipsToBounds=YES;
        state.material.layer.cornerCurve=kCACornerCurveContinuous;
        state.material.frame=frame;
        state.material.layer.cornerRadius=radius;
        // A local rim gives the blur a distinguishable rounded glass edge
        // without replacing any host tint, icon, label or selection lens.
        state.material.layer.borderWidth=player ? 0 : 1.0/MAX(1,view.window.screen.scale);
        BOOL combinedTab=[candidate.role isEqual:@"tab"] && NMStrongCombinedTab(view);
        if (!player && !combinedTab && view.backgroundColor && ![view.backgroundColor isEqual:UIColor.clearColor]) {
            state.originalFill=view.backgroundColor;
            view.backgroundColor=UIColor.clearColor;
        }
        NSUInteger index=player ? 0 : NMStrongBackdropIndex(view,state);
        [mounts setObject:state forKey:view];
        [view insertSubview:state.material atIndex:index];
        if (!NMStrongIntact(view,state)) {
            BOOL detached=view.window!=window;
            NMStrongRestore(view,state,detached ? @"stale-candidate" : @"mount-rejected");
            if (detached) staleCandidates++;
            else { conflictCount++; NMVisualRemember(conflicts,view,128); }
            return;
        }
        NMStrongCount(applied,state.role);
        lastTarget[state.role]=NMStrongName(view);
    } else {
        reusedMounts++;
        if (state.mode!=mode || state.renderer!=renderer || state.reducedTransparency!=reduce) {
            NSString *reason=nil;
            state.material.effect=NMCreateBarMaterial(mode,renderer,&reason);
            state.materialReason=reason;
            state.renderer=renderer;
            state.mode=mode;
            state.reducedTransparency=reduce;
        }
        if (!NMStrongNear(frame,state.material.frame)) state.material.frame=frame;
        else unchangedGeometry++;
        if (fabs(state.material.layer.cornerRadius-radius)>.1) state.material.layer.cornerRadius=radius;
        state.frame=frame;
    }
    UIColor *rim=view.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark ?
        [UIColor colorWithWhite:1 alpha:.18] : [UIColor colorWithWhite:1 alpha:.48];
    CGColorRef currentRim=state.material.layer.borderColor;
    if (!currentRim || !CGColorEqualToColor(currentRim,rim.CGColor))
        state.material.layer.borderColor=rim.CGColor;
    else unchangedRims++;
    if ([candidate.role isEqual:@"tab"])
        NMHomeBarRecordGeometry(view,NMStrongTabBounds(view),savedStyle,state.material,state.materialReason);
}

static BOOL NMStrongClippedBranch(UIView *view, UIWindow *window) {
    if (!view.clipsToBounds || view==window || !view.subviews.count) return NO;
    CGRect frame=[view convertRect:view.bounds toView:window];
    return !CGRectIntersectsRect(frame,window.bounds);
}

static UIView *NMStrongRoot(UIWindow *window) {
    UIViewController *controller=window.rootViewController;
    if (!controller) return nil;
    for (NSUInteger depth=0; depth<12 && controller.presentedViewController; depth++) {
        UIViewController *presented=controller.presentedViewController;
        if (!presented.viewIfLoaded.window || presented.isBeingDismissed) break;
        controller=presented;
    }
    if ([controller isKindOfClass:UIAlertController.class] || NMStrongSensitiveName(NMStrongName(controller))) return nil;
    return controller.viewIfLoaded;
}

static UIWindow *NMStrongWindow(void) {
    if (preferredWindow && preferredWindow.windowLevel==UIWindowLevelNormal &&
        !preferredWindow.hidden && preferredWindow.isKeyWindow) return preferredWindow;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState!=UISceneActivationStateForegroundActive) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows)
            if (window.isKeyWindow && window.windowLevel==UIWindowLevelNormal && !window.hidden) return window;
    }
    return nil;
}

void NMStrongGlassReconcileWindow(UIWindow *window) {
    if (!NSThread.isMainThread || reconciling) return;
    NMStrongInitialize();
    reconciling=YES;
    @try {
        NSDictionary *requested=NMStrongRequested();
        BOOL preview=[NMInterfaceVisualPreviewSnapshot()[@"active"] boolValue];
        BOOL background=UIApplication.sharedApplication.applicationState==UIApplicationStateBackground;
        if (!requested.count || preview || !window || window.windowLevel!=UIWindowLevelNormal || background) {
            NMStrongRestoreAll(!requested.count ? @"disabled" : preview ? @"preview" :
                               background ? @"background" : @"inactive-window");
            lastPass=@{};
            return;
        }
        CFTimeInterval start=CACurrentMediaTime();
        UIView *root=NMStrongRoot(window);
        if (!root || root.window!=window) { NMStrongRestoreAll(@"inactive-root"); lastPass=@{}; return; }
        BOOL pluginRoot=NMInterfaceHierarchyIsSettingsView(root);
        // Plugin settings must remain native even with old visual preferences.
        if (pluginRoot) {
            NMStrongRestoreAll(@"plugin-settings");
            lastPass=@{@"scene":@"plugin-settings",@"nodes":@0,@"limited":@NO,
                       @"uptime":@(NSProcessInfo.processInfo.systemUptime)};
            return;
        }
        NSDictionary *records=NMInterfaceVerificationSnapshot();
        NSMutableSet *refused=[NSMutableSet set];
        for (id record in records.allValues) {
            if ([record isKindOfClass:NSDictionary.class] && [record[@"approved"] isEqual:@NO] &&
                [record[@"class"] isKindOfClass:NSString.class]) [refused addObject:record[@"class"]];
        }
        NSMutableArray<NMStrongCandidate *> *candidates=[NSMutableArray array];
        NSMutableArray<UIView *> *queue=[NSMutableArray arrayWithObject:root];
        NSMutableDictionary *matched=[NSMutableDictionary dictionary];
        NSMutableDictionary *roleEvidence=[NSMutableDictionary dictionary];
        NSUInteger clipped=0;
        NSUInteger visited=0;
        BOOL limited=NO, timedOut=NO;
        NSUInteger childChecks=0;
        for (NSUInteger i=0; i<queue.count; i++) {
            // Soft wall-clock ceiling: never interpret a partial traversal
            // as proof that an existing stable surface vanished.
            if (i>=180 && (i%12)==0 && CACurrentMediaTime()-start>=NMStrongScanBudgetSeconds) {
                limited=YES; timedOut=YES; break;
            }
            UIView *view=queue[i];
            visited++;
            NSString *name=NMStrongName(view);
            if (view.window!=window || view.hidden || view.alpha<0.05 ||
                [view isKindOfClass:UIVisualEffectView.class] || NMStrongSensitiveName(name) ||
                NMStrongPlaceholder(name)) continue;
            if (NMStrongClippedBranch(view,window)) { clipped++; continue; }
            CGRect rect;
            NSUInteger rank=0;
            NSString *observed=pluginRoot ? nil : NMStrongObservedRole(view,name,requested);
            BOOL potential=NMStrongPotential(view,name);
            if (potential && NMStrongVisibleRect(view,window,&rect)) {
                BOOL plugin=pluginRoot || NMInterfaceHierarchyIsSettingsView(view);
                NSString *role=NMStrongRole(view,name,rect,requested,plugin,&rank);
                BOOL rejected=role && NMStrongRejected(refused,view);
                BOOL sensitive=role && !rejected && NMStrongSensitive(view);
                BOOL eligible=role && !rejected && !sensitive;
                if (!plugin && observed)
                    NMStrongRecordRole(roleEvidence,observed,name,rejected ? @"refused" : sensitive ? @"protected" :
                        [role isEqual:observed] ? @"eligible" : @"shapeOrOwner");
                if (eligible) {
                    NMStrongCandidate *candidate=[NMStrongCandidate new];
                    candidate.view=view; candidate.role=role; candidate.rank=rank; candidate.rect=rect;
                    if ([role isEqual:@"tab"] && NMStrongCombinedTab(view)) {
                        CGFloat radius; NMBarMaterialMode mode;
                        candidate.rect=[view convertRect:NMStrongFrame(view,role,&radius,&mode) toView:window];
                    }
                    [candidates addObject:candidate];
                    NMStrongCount(matched,role);
                }
            } else if (observed) {
                NMStrongRecordRole(roleEvidence,observed,name,potential ? @"notVisible" : @"observeOnly");
            }
            if ([view isKindOfClass:UITextField.class] || [view isKindOfClass:UITextView.class] ||
                [view isKindOfClass:UIImageView.class] || [view isKindOfClass:UILabel.class]) continue;
            // Public visibleCells avoids walking offscreen reuse pools.
            NSArray<UIView *> *children=view.subviews;
            if ([view isKindOfClass:UITableView.class]) children=((UITableView *)view).visibleCells;
            else if ([view isKindOfClass:UICollectionView.class]) children=((UICollectionView *)view).visibleCells;
            for (UIView *child in children.reverseObjectEnumerator) {
                if (queue.count>=NMStrongNodeBudget || childChecks>=NMStrongNodeBudget*2) {
                    limited=YES; break;
                }
                childChecks++;
                // Hidden/dead children and our inert overlays cannot yield
                // visible candidates. Do not let them use the queue budget.
                if (child.window!=window || child.hidden || child.alpha<0.05 ||
                    [child isKindOfClass:UIVisualEffectView.class]) {
                    prunedBeforeEnqueue++;
                    continue;
                }
                [queue addObject:child];
            }
        }
        // The #346 device report hit the breadth limit frequently.
        // Do not equate a truncated search with a target disappearing.
        // Revalidate only a small set of already tracked or previously
        // mounted stable host containers. Never retain a recycled row or
        // arbitrary button on the strength of historical identity.
        NSUInteger rescued=0;
        if (!pluginRoot) {
            NSHashTable<UIView *> *included=[NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
            for (NMStrongCandidate *candidate in candidates) [included addObject:candidate.view];
            NSMutableArray<UIView *> *fallback=[NSMutableArray array];
            if (limited) {
                for (UIView *view in mounts.keyEnumerator.allObjects) {
                    NSString *role=[mounts objectForKey:view].role;
                    if ([@[@"tab",@"playbar",@"player"]
                         containsObject:role]) [fallback addObject:view];
                }
            }
            if ((requested[@"tab"] && !matched[@"tab"]) || (requested[@"playbar"] && !matched[@"playbar"])) {
                // This index is populated by attachment hooks, not by a new
                // unbounded scan. Candidates still pass ordinary geometry,
                // owner, refusal, visibility, and material-budget rules.
                for (UIView *view in NMHostAttachedContainers()) {
                    NSString *role=NMHostRoleForView(view);
                    if ([role isEqual:@"tab"] || [role isEqual:@"playbar"]) {
                        if (fallback.count>=24) break;
                        if (![fallback containsObject:view]) [fallback addObject:view];
                    }
                }
            }
            for (UIView *view in fallback) {
                if (rescued>=NMStrongMaterialBudget || [included containsObject:view] ||
                    (view!=root && ![view isDescendantOfView:root]) ||
                    NMInterfaceHierarchyIsSettingsView(view)) continue;
                CGRect rect;
                if (!NMStrongVisibleRect(view,window,&rect) || NMStrongRejected(refused,view) ||
                    NMStrongSensitive(view)) continue;
                NSString *name=NMStrongName(view);
                NSUInteger rank=0;
                NSString *role=NMStrongRole(view,name,rect,requested,NO,&rank);
                if (!role || ![@[@"tab",@"playbar",@"player"]
                               containsObject:role]) continue;
                NMStrongMount *mount=[mounts objectForKey:view];
                if (mount && ![mount.role isEqual:role]) continue;
                NMStrongCandidate *candidate=[NMStrongCandidate new];
                candidate.view=view; candidate.role=role; candidate.rank=rank; candidate.rect=rect;
                if ([role isEqual:@"tab"] && NMStrongCombinedTab(view)) {
                    CGFloat radius; NMBarMaterialMode mode;
                    candidate.rect=[view convertRect:NMStrongFrame(view,role,&radius,&mode) toView:window];
                }
                [candidates addObject:candidate];
                [included addObject:view];
                NMStrongCount(matched,role);
                rescued++;
            }
        }
        rescuedStableCandidates=rescued;
        lastScanMilliseconds=(CACurrentMediaTime()-start)*1000;
        CFTimeInterval renderStart=CACurrentMediaTime();
        clippedBranches=clipped;
        // Compute the existing-material tie breaker once per candidate,
        // rather than walking native material ownership inside every sort comparison.
        NSArray *stableRoles=@[@"tab",@"playbar",@"player"];
        for (NMStrongCandidate *candidate in candidates) {
            NMStrongMount *mount=[mounts objectForKey:candidate.view];
            candidate.retainsStableMaterial=[stableRoles containsObject:candidate.role] &&
                [mount.role isEqual:candidate.role] && NMStrongIntact(candidate.view,mount);
        }
        [candidates sortUsingComparator:^NSComparisonResult(NMStrongCandidate *a,NMStrongCandidate *b) {
            if (a.rank!=b.rank) return a.rank>b.rank ? NSOrderedAscending : NSOrderedDescending;
            if (a.retainsStableMaterial!=b.retainsStableMaterial)
                return a.retainsStableMaterial ? NSOrderedAscending : NSOrderedDescending;
            CGFloat aa=a.rect.size.width*a.rect.size.height, bb=b.rect.size.width*b.rect.size.height;
            return aa>bb ? NSOrderedAscending : aa<bb ? NSOrderedDescending : NSOrderedSame;
        }];
        NSMutableArray<NMStrongCandidate *> *selected=[NSMutableArray array];
        NSMutableDictionary *selectedRoles=[NSMutableDictionary dictionary];
        for (NMStrongCandidate *candidate in candidates) {
            if (selected.count>=NMStrongMaterialBudget) break;
            if ([conflicts containsObject:candidate.view]) continue;
            if (selectedRoles[candidate.role]) continue;
            BOOL overlap=NO;
            for (NMStrongCandidate *prior in selected) {
                if ([candidate.view isDescendantOfView:prior.view] || [prior.view isDescendantOfView:candidate.view]) {
                    // A combined dock may own the separate mini player.
                    // Its bottom-only strip is safe if the rectangles do not overlap.
                    BOOL dockPair=([candidate.role isEqual:@"tab"] && [prior.role isEqual:@"playbar"]) ||
                        ([candidate.role isEqual:@"playbar"] && [prior.role isEqual:@"tab"]);
                    if (!dockPair || !CGRectIsEmpty(CGRectIntersection(candidate.rect,prior.rect))) {
                        overlap=YES; break;
                    }
                }
            }
            if (overlap) continue;
            [selected addObject:candidate];
            NMStrongCount(selectedRoles,candidate.role);
        }
        NSHashTable *keep=[NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
        for (NMStrongCandidate *candidate in selected) [keep addObject:candidate.view];
        for (UIView *view in mounts.keyEnumerator.allObjects) {
            if ([keep containsObject:view]) continue;
            NMStrongMount *mount=[mounts objectForKey:view];
            if (!mount) continue;
            NSString *reason=!requested[mount.role] ? @"disabled" : !view.window ? @"detached" :
                view.window!=window ? @"window-changed" :
                (view!=root && ![view isDescendantOfView:root]) ? @"inactive-root" : @"not-selected";
            // A host may remove a material and change geometry in the same
            // pass. Do not evade the conflict pause merely because the old
            // candidate was no longer selected by the ranking step.
            if ([reason isEqual:@"not-selected"] && NMStrongVisibleRect(view,window,NULL) &&
                !NMStrongIntact(view,mount)) {
                reason=@"ownership-lost";
                conflictCount++;
                NMVisualRemember(conflicts,view,128);
            }
            NMStrongRestore(view,mount,reason);
        }
        for (NMStrongCandidate *candidate in selected) NMStrongMountCandidate(candidate,window,root);
        passes++;
        if (limited) budgetHits++;
        if (timedOut) timeBudgetHits++;
        lastRenderMilliseconds=(CACurrentMediaTime()-renderStart)*1000;
        lastCompletedPass=CACurrentMediaTime();
        lastMilliseconds=(lastCompletedPass-start)*1000;
        maxMilliseconds=MAX(lastMilliseconds,maxMilliseconds);
        NSMutableDictionary *live=[NSMutableDictionary dictionary], *native=[NSMutableDictionary dictionary];
        for (UIView *view in mounts.keyEnumerator.allObjects) {
            NMStrongMount *mount=[mounts objectForKey:view];
            if (!view.window || !NMStrongIntact(view,mount)) continue;
            NMStrongCount(live,mount.role);
            if (NMIsLiquidGlass(mount.material.effect)) NMStrongCount(native,mount.role);
        }
        BOOL plugin=pluginRoot;
        lastPass=@{@"matched":[matched copy],@"mounted":[live copy],@"native":[native copy],
            @"nodes":@(visited),@"limited":@(limited),@"timeLimited":@(timedOut),@"buttons":@{},
            @"scene":plugin ? @"plugin-settings" : @"host",
            @"uptime":@(NSProcessInfo.processInfo.systemUptime)};
        // Opening a diagnostic sheet changes the visible root. Keep the last
        // host observation without alleging that its materials are still live.
        if (!plugin) {
            lastHostPass=lastPass;
            // A small transitional or unrelated page may have zero matches.
            // Preserve the independently timestamped most recent positive
            // sample for each role, while retaining the honest raw last pass.
            for (NSString *role in matched) {
                lastHostRolePass[role]=@{@"matched":matched[role],@"mounted":live[role] ?: @0,
                    @"native":native[role] ?: @0,@"uptime":lastPass[@"uptime"],
                    @"limited":@(limited),@"nodes":@(visited)};
            }
            for (NSString *role in roleEvidence)
                lastRoleEvidence[role]=@{@"classes":[roleEvidence[role] copy],
                    @"uptime":lastPass[@"uptime"],@"limited":@(limited)};
        }
    } @finally { reconciling=NO; }
}

void NMStrongGlassPrepareLegacyRefresh(void) {
    if (!NSThread.isMainThread || !mounts) return;
    NSDictionary *requested=NMStrongRequested();
    BOOL preview=[NMInterfaceVisualPreviewSnapshot()[@"active"] boolValue];
    for (UIView *view in mounts.keyEnumerator.allObjects) {
        NMStrongMount *mount=[mounts objectForKey:view];
        if (!mount) continue;
        if (preview || !requested[mount.role]) NMStrongRestore(view,mount,preview ? @"preview" : @"disabled");
    }
}

static void NMStrongStop(NSString *reason) {
    [reconcileTimer invalidate]; reconcileTimer=nil;
    NMStrongRestoreAll(reason);
    lastPass=@{};
    lastCompletedPass=0;
}

void NMStrongGlassRefresh(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(),^{ NMStrongGlassRefresh(); }); return; }
    NSDictionary *requested=NMStrongRequested();
    if (!requested.count) { if (mounts) { NMStrongStop(@"disabled"); [conflicts removeAllObjects]; } return; }
    NMStrongInitialize();
    static dispatch_once_t once;
    dispatch_once(&once,^{
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note){ NMStrongStop(@"background"); }];
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note){ NMStrongGlassRefresh(); }];
        [NSNotificationCenter.defaultCenter addObserverForName:UIAccessibilityReduceTransparencyStatusDidChangeNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note){ NMStrongGlassRefresh(); }];
    });
    if (UIApplication.sharedApplication.applicationState==UIApplicationStateBackground) return;
    if (!reconcileTimer) {
        reconcileTimer=[NSTimer timerWithTimeInterval:NMStrongInterval repeats:YES block:^(__unused NSTimer *timer) {
            // Back off only periodic work after an expensive/truncated
            // traversal. Explicit page-appearance/preference refreshes
            // still reconcile without this timer gate.
            BOOL costly=[lastPass[@"limited"] boolValue] || lastMilliseconds>8.0;
            if (costly && lastCompletedPass>0 && CACurrentMediaTime()-lastCompletedPass<1.45) {
                deferredTimerPasses++;
                return;
            }
            NMStrongGlassReconcileWindow(NMStrongWindow());
        }];
        reconcileTimer.tolerance=.15;
        // Default mode intentionally avoids work during touch tracking.
        [NSRunLoop.mainRunLoop addTimer:reconcileTimer forMode:NSDefaultRunLoopMode];
    }
    if (pending) return;
    pending=YES;
    dispatch_async(dispatch_get_main_queue(),^{
        pending=NO;
        NMStrongGlassReconcileWindow(NMStrongWindow());
    });
}

void NMStrongGlassHostAppeared(UIViewController *host) {
    if (!NSThread.isMainThread) return;
    UIWindow *window=host.viewIfLoaded.window;
    if (window.windowLevel==UIWindowLevelNormal && window) preferredWindow=window;
    if (reconcileTimer || NMStrongRequested().count) NMStrongGlassRefresh();
}

NSDictionary *NMStrongGlassSnapshot(void) {
    if (!NSThread.isMainThread) return @{};
    NSMutableDictionary *live=[NSMutableDictionary dictionary];
    for (UIView *view in mounts.keyEnumerator.allObjects) {
        NMStrongMount *mount=[mounts objectForKey:view];
        if (view.window && NMStrongIntact(view,mount)) NMStrongCount(live,mount.role);
    }
    return @{@"strategy":@(NMPreferenceBool(NMStrongGlassPreferenceKey(@"strategy"),NO)),
        @"requested":NMStrongRequested(),@"active":[live copy],@"applied":[applied copy] ?: @{},
        @"restored":[restored copy] ?: @{},@"lastTarget":[lastTarget copy] ?: @{},
        @"restoreReasons":[restoreReasons copy] ?: @{},@"staleCandidates":@(staleCandidates),
        @"unchangedGeometry":@(unchangedGeometry),@"unchangedRims":@(unchangedRims),
        @"lastPass":lastPass ?: @{},@"passes":@(passes),@"budgetHits":@(budgetHits),@"conflicts":@(conflictCount),
        @"lastMilliseconds":@(lastMilliseconds),@"maxMilliseconds":@(maxMilliseconds),
        @"lastScanMilliseconds":@(lastScanMilliseconds),@"lastRenderMilliseconds":@(lastRenderMilliseconds),
        @"clippedBranches":@(clippedBranches),@"rescuedStableCandidates":@(rescuedStableCandidates),
        @"reusedMounts":@(reusedMounts),@"deferredTimerPasses":@(deferredTimerPasses),
        @"timeBudgetHits":@(timeBudgetHits),@"prunedBeforeEnqueue":@(prunedBeforeEnqueue),
        @"lastHostRolePass":[lastHostRolePass copy] ?: @{},@"lastRoleEvidence":[lastRoleEvidence copy] ?: @{},
        @"renderer":@"per-surface-selection",@"lastHostPass":lastHostPass ?: @{},
        @"timerActive":@(reconcileTimer!=nil)};
}
