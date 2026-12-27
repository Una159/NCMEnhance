#import "NMInterfaceVisualAdapter.h"
#import "NMStrongGlassAdapter.h"
#import "../Core/NMStrongGlassPolicy.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMVisualSession.h"
#import "../Core/NMFeatureStatus.h"
#import "../Core/NMFeatureRegistry.h"
#import "../Core/NMVisualPreview.h"
#import "NMInterfaceHierarchyObserver.h"
#import "../Core/NMInterfaceVerificationStore.h"
#import <objc/runtime.h>
#import <Metal/Metal.h>

@interface NMInterfaceVisualState : NSObject
@property(nonatomic,copy) NSString *role;
@property(nonatomic,assign) NMVisualEffects active;
@property(nonatomic,assign) BOOL updating;
@property(nonatomic,strong) UIVisualEffectView *overlay;
@property(nonatomic,assign) CGRect appliedOverlayFrame;
@property(nonatomic,strong) UIColor *barBackground;
@property(nonatomic,weak) UIView *barBacking;
@property(nonatomic,strong) UIColor *backingBackground;
@property(nonatomic,assign) BOOL nativeGlass;
@property(nonatomic,assign) NSUInteger materialRevision;
@property(nonatomic,assign) NMBarMaterialMode materialMode;
@property(nonatomic,assign) NMBarRenderer renderer;
@property(nonatomic,copy) NSString *materialReason;
@property(nonatomic,assign) BOOL hostContainer;
@property(nonatomic,assign) BOOL automatic;
@property(nonatomic,assign) BOOL hostFits;
@property(nonatomic,assign) CGFloat cornerRadius;
@property(nonatomic,copy) CALayerCornerCurve cornerCurve;
@property(nonatomic,assign) CGRect lastBounds;
@property(nonatomic,assign) Class checkedClass;
@property(nonatomic,assign) CGRect checkedBounds;
@property(nonatomic,assign) NSUInteger checkedEpoch;
@property(nonatomic,assign) NSUInteger previewGeneration;
@property(nonatomic,assign) NMVisualEffects paused;
@property(nonatomic,assign) CGFloat appliedCornerRadius;
@property(nonatomic,assign) float shadowOpacity;
@property(nonatomic,assign) CGFloat shadowRadius;
@property(nonatomic,assign) CGSize shadowOffset;
@property(nonatomic,strong) UIColor *shadowColor;
@end
@implementation NMInterfaceVisualState @end

static const void *NMVisualStateKey=&NMVisualStateKey;
static NSUInteger appliedCount, restoredCount, refreshedCount, stablePasses, conflictPauses;
static NSUInteger cornerAttachDeferred, cornerAttachCancelled, cornerAttachBatches, cornerAttachOverflow;
static NSHashTable<UIView *> *pendingCornerAttachments;
static BOOL cornerBatchScheduled;
static NSMutableDictionary<NSString *,NSNumber *> *restoreReasons, *restoreClasses;
static NSHashTable<UIView *> *trackedViews;
static const NSUInteger NMStandbyLimit=128;
static NSHashTable<UIView *> *standbyViews;
static NSUInteger standbyLimitHits;
static NSDictionary<NSString *,NSString *> *approvedRoles;
static NSDictionary *verificationRecords;
static BOOL refreshScheduled, includeObservedSamples, rescanHost, revisitContainers;
static __weak UIWindow *hostWindow;
static NSUInteger hostPasses, hostNodes, hostLimitHits;
static NSUInteger tabGlassCount, playbarGlassCount, tabShadowCount, playbarShadowCount;
static NSUInteger cornerCount, softeningCount;
static NSUInteger layoutEpoch=1, reusedLayouts, policyChecks;
static BOOL expiryQueued;
static NSUInteger materialRevision=1;
static BOOL homeStyleLoaded;
static NMHomeBarStyle homeStyle;

NSNotificationName const NMVisualPreviewDidChangeNotification=@"NCMEnhance.VisualPreviewDidChange";
static NMVisualPreviewSession *preview;
static NSTimer *previewTimeout;
static id previewBackgroundObserver;
static void NMScheduleVisualRefresh(void);
static NMVisualEffects NMInstalledEffects(UIView *view, NMInterfaceVisualState *state);

static NSTimeInterval NMPreviewNow(void) {
    return NSProcessInfo.processInfo.systemUptime;
}

static void NMPostPreviewChange(void) {
    // Let the coalesced appearance pass run first. Consumers pull the latest
    // snapshot, so a queued notification from an earlier test is harmless.
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:NMVisualPreviewDidChangeNotification object:nil];
    });
}

static BOOL NMFinishPreview(NSUInteger generation, NMVisualPreviewEnd reason) {
    if (!preview.running || preview.generation!=generation) return NO;
    NSTimeInterval now=NMPreviewNow();
    if (reason==NMVisualPreviewEndTimeout && ![preview mustExpireAtUptime:now]) return NO;

    // A page can remove a material just before stop/background without
    // issuing another layout pass. Inspect only our still-attached ownership
    // set, never the entire window. Normal navigation/detach is not a loss.
    NMVisualEffects effect=preview.activeEffect;
    for (UIView *view in trackedViews.allObjects) {
        NMInterfaceVisualState *state=objc_getAssociatedObject(view,NMVisualStateKey);
        if (state.previewGeneration!=generation || !(state.active & effect) || state.updating || !view.window) continue;
        NSString *name=NSStringFromClass(view.class);
        if (![preview includesClass:name]) continue;
        if (!(NMInstalledEffects(view,state) & effect)) {
            [preview recordInterruptionForClass:name effects:effect];
            break;
        }
    }
    if (![preview endGeneration:generation reason:reason uptime:now]) return NO;
    [previewTimeout invalidate];
    previewTimeout=nil;
    if (previewBackgroundObserver) {
        [NSNotificationCenter.defaultCenter removeObserver:previewBackgroundObserver];
        previewBackgroundObserver=nil;
    }
    // Do not replay a saved copy: a real preference or verification edit may
    // have ended the preview. Reconcile against the latest saved values.
    NMScheduleVisualRefresh();
    NMPostPreviewChange();
    return YES;
}

static void NMExpirePreviewIfNeeded(void) {
    if (preview.running && [preview mustExpireAtUptime:NMPreviewNow()])
        NMFinishPreview(preview.generation,NMVisualPreviewEndTimeout);
}

static void NMArmPreviewTimeout(NSUInteger generation, NSTimeInterval delay) {
    [previewTimeout invalidate];
    previewTimeout=[NSTimer timerWithTimeInterval:delay repeats:NO block:^(NSTimer *timer) {
        if (timer!=previewTimeout || !preview.running || preview.generation!=generation) return;
        if (!NMFinishPreview(generation,NMVisualPreviewEndTimeout)) {
            // The monotonic deadline wins over an early wall-clock timer.
            NSDictionary *state=[preview snapshotAtUptime:NMPreviewNow()];
            NMArmPreviewTimeout(generation,MAX(0.05,[state[@"remainingSeconds"] doubleValue]));
        }
    }];
    [NSRunLoop.mainRunLoop addTimer:previewTimeout forMode:NSRunLoopCommonModes];
}

static BOOL NMStartPreview(NSString *identifier, NSUInteger generation,
                           NMVisualPreviewSelection *selection, NSString *targetClass) {
    if (!NSThread.isMainThread || UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)
        return NO;
    NMFeatureDescriptor *feature=NMFeatureWithIdentifier(identifier);
    if (!feature || feature.availability!=NMFeatureAvailabilityReady) return NO;
    NMExpirePreviewIfNeeded();
    NSDictionary *records=NMInterfaceVerificationSnapshot();
    if (!preview) preview=[NMVisualPreviewSession new];
    if (selection && (![selection offersClass:targetClass] ||
        ![selection isCurrentForReview:preview.reviewSnapshot verificationRecords:records])) return NO;
    if (![preview beginIdentifier:identifier targetClass:targetClass expectedGeneration:generation
              verificationRecords:records uptime:NMPreviewNow()]) return NO;
    NSUInteger token=preview.generation;
    previewBackgroundObserver=[NSNotificationCenter.defaultCenter
        addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            NMFinishPreview(token,NMVisualPreviewEndBackground);
        }];
    NMArmPreviewTimeout(token,NMVisualPreviewDuration);
    NMScheduleVisualRefresh();
    NMPostPreviewChange();
    return YES;
}

BOOL NMInterfaceVisualPreviewStart(NSString *identifier, NSUInteger generation) {
    return NMStartPreview(identifier,generation,nil,nil);
}

BOOL NMInterfaceVisualPreviewStartChoice(NMVisualPreviewSelection *selection, NSString *targetClass) {
    if (!selection || !NSThread.isMainThread) return NO;
    return NMStartPreview(selection.identifier,selection.generation,selection,targetClass);
}

BOOL NMInterfaceVisualPreviewChoicesCurrent(NMVisualPreviewSelection *selection) {
    if (!selection || !NSThread.isMainThread) return NO;
    return [selection isCurrentForReview:NMInterfaceVisualReviewSnapshot()
                    verificationRecords:NMInterfaceVerificationSnapshot()];
}

BOOL NMInterfaceVisualPreviewStop(NSUInteger generation) {
    return NSThread.isMainThread && NMFinishPreview(generation,NMVisualPreviewEndManual);
}

NSDictionary *NMInterfaceVisualPreviewSnapshot(void) {
    if (!NSThread.isMainThread || !preview) return @{};
    NMExpirePreviewIfNeeded();
    return [preview snapshotAtUptime:NMPreviewNow()];
}

NSDictionary *NMInterfaceVisualReviewSnapshot(void) {
    if (!NSThread.isMainThread) return @{};
    NMExpirePreviewIfNeeded();
    return [preview reviewSnapshot] ?: @{@"revision":@0,@"generation":@0,@"running":@NO,@"records":@{}};
}

BOOL NMInterfaceVisualRecordFinding(NSString *finding, NSString *identifier,
                                    NSUInteger generation, NSUInteger revision) {
    if (!NSThread.isMainThread || ![preview recordFinding:finding forIdentifier:identifier
                                              generation:generation revision:revision]) return NO;
    NMPostPreviewChange();
    return YES;
}

BOOL NMInterfaceVisualClearReviews(NSUInteger revision) {
    if (!NSThread.isMainThread || ![preview clearReviewsAtRevision:revision]) return NO;
    NMPostPreviewChange();
    return YES;
}

// A negative lookup on attach must not allocate a visual state or perform
// per-view preference reads. Rebuild the index after every policy change.
static NSDictionary<NSString *,NSString *> *NMApprovedRoles(void) {
    if (!approvedRoles) {
        verificationRecords=NMInterfaceVerificationSnapshot();
        approvedRoles=NMVisualApprovedRoles(verificationRecords);
    }
    return approvedRoles;
}

static NMVisualEffects NMRequestedEffects(NSString *role) {
    NMVisualEffects scope=NMVisualScope(role);
    if (!scope) return NMVisualNone;
    NMVisualEffects flags=NMVisualNone;
    if (NMPreferenceBool(NMPreferenceInterfaceVerifiedVisualAdapter,NO)) flags|=NMVisualCorners;
    if ((scope & NMVisualTabGlass) && NMPreferenceBool(NMPreferenceInterfaceTabGlass,NO)) flags|=NMVisualTabGlass;
    if ((scope & NMVisualPlaybarGlass) && NMPreferenceBool(NMPreferenceInterfacePlaybarGlass,NO)) flags|=NMVisualPlaybarGlass;
    if ((scope & NMVisualTabShadow) && NMPreferenceBool(NMPreferenceInterfaceTabShadow,NO)) flags|=NMVisualTabShadow;
    if ((scope & NMVisualPlaybarShadow) && NMPreferenceBool(NMPreferenceInterfacePlaybarShadow,NO)) flags|=NMVisualPlaybarShadow;
    if ((scope & NMVisualSoftening) && NMPreferenceBool(NMPreferenceInterfacePlayerSoftening,NO)) flags|=NMVisualSoftening;
    // Strong compatibility owns saved bar glass only. Timed trials retain
    // their existing independent, verified renderer and finish normally.
    if (NMPreferenceBool(NMStrongGlassPreferenceKey(@"strategy"),NO)) flags &= ~(NMVisualGlassMask|NMVisualSoftening);
    if (NMPreferenceBool(NMStrongGlassPreferenceKey(@"player"),NO)) flags &= ~NMVisualSoftening;
    return flags;
}

static BOOL NMHostEffectsEnabled(void) {
    return NMRequestedEffects(@"tab") || NMRequestedEffects(@"playbar") || NMRequestedEffects(@"player");
}

// Run only after a page appears or a switch changes, never from layout.
// Visit shallow, frontmost siblings first. Lists, materials and the plugin
// sheet are not search roots. The queue itself is bounded, not just visits.
static void NMDiscoverHostContainers(void) {
    UIWindow *window=hostWindow;
    UIView *root=window.rootViewController.viewIfLoaded;
    if (!root || root.window!=window || !NMHostEffectsEnabled()) return;
    const NSUInteger limit=384;
    NSMutableArray<UIView *> *queue=[NSMutableArray arrayWithObject:root];
    BOOL limited=NO;
    for (NSUInteger i=0; i<queue.count; ++i) {
        UIView *view=queue[i];
        if (view.window!=window || NMInterfaceHierarchyIsSettingsView(view)) continue;
        NMHostTrackContainer(view);
        if (view.hidden || view.alpha<=0.01 || [view isKindOfClass:UITableView.class] ||
            [view isKindOfClass:UICollectionView.class] || [view isKindOfClass:UIVisualEffectView.class])
            continue;
        for (UIView *child in view.subviews.reverseObjectEnumerator) {
            if (queue.count>=limit) { limited=YES; break; }
            [queue addObject:child];
        }
    }
    hostPasses++;
    hostNodes=queue.count;
    if (limited) hostLimitHits++;
}

void NMInterfaceVisualAdapterHostAppeared(UIViewController *host) {
    if (!host || !NSThread.isMainThread) return;
    NMStrongGlassHostAppeared(host);
    UIView *view=host.viewIfLoaded;
    if (!view.window || view.window.windowLevel!=UIWindowLevelNormal ||
        NMInterfaceHierarchyIsSettingsView(view)) return;
    hostWindow=view.window;
    if (!NMHostEffectsEnabled()) return;
    rescanHost=YES;
    NMScheduleVisualRefresh();
}

static CGFloat NMCornerTarget(NSString *role, CGFloat height) {
    if ([role isEqualToString:@"tab"] || [role isEqualToString:@"playbar"])
        return MIN(20.0,MAX(12.0,height*0.24));
    if ([role isEqualToString:@"search"]) return MIN(16.0,MAX(10.0,height*0.28));
    if ([role isEqualToString:@"navigation"]) return MIN(14.0,MAX(8.0,height*0.10));
    return MIN(18.0,MAX(12.0,height*0.10));
}

// Acquire each family of layer properties only when its effect starts. A
// glass-only pass must never reset an unrelated radius, clip or shadow.
static BOOL NMUpdateCorners(UIView *view, NMInterfaceVisualState *state, BOOL enabled) {
    BOOL had=(state.active & NMVisualCorners)!=0;
    CALayer *layer=view.layer;
    if (!enabled) {
        if (!had) return NO;
        if (fabs(layer.cornerRadius-state.appliedCornerRadius)<0.01) layer.cornerRadius=state.cornerRadius;
        if ([layer.cornerCurve isEqualToString:kCACornerCurveContinuous]) layer.cornerCurve=state.cornerCurve;
        return YES;
    }
    if (!had) {
        state.cornerRadius=layer.cornerRadius;
        state.cornerCurve=layer.cornerCurve;
    }
    BOOL changed=NO;
    if (![layer.cornerCurve isEqualToString:kCACornerCurveContinuous]) {
        layer.cornerCurve=kCACornerCurveContinuous;
        changed=YES;
    }
    // Clipping belongs to the page. Disabling it can expose offscreen content.
    CGFloat target=NMCornerTarget(state.role,CGRectGetHeight(view.bounds));
    if (fabs(layer.cornerRadius-target)>0.01) {
        layer.cornerRadius=target;
        changed=YES;
    }
    state.appliedCornerRadius=layer.cornerRadius;
    return changed;
}

static const float NMShadowOpacity=0.12f;
static const CGFloat NMShadowRadius=12.0;
static const CGSize NMShadowOffset={0,5.0};

static BOOL NMUpdateShadow(UIView *view, NMInterfaceVisualState *state, BOOL enabled) {
    BOOL had=(state.active & NMVisualShadowMask)!=0;
    if (!enabled && !had) return NO;
    CALayer *layer=view.layer;
    CGColorRef black=UIColor.blackColor.CGColor;
    BOOL hasBlack=layer.shadowColor && CGColorEqualToColor(layer.shadowColor,black);
    if (!enabled) {
        if (hasBlack) layer.shadowColor=state.shadowColor.CGColor;
        if (layer.shadowOpacity==NMShadowOpacity) layer.shadowOpacity=state.shadowOpacity;
        if (layer.shadowRadius==NMShadowRadius) layer.shadowRadius=state.shadowRadius;
        if (CGSizeEqualToSize(layer.shadowOffset,NMShadowOffset)) layer.shadowOffset=state.shadowOffset;
        state.shadowColor=nil;
        return YES;
    }
    if (!had) {
        state.shadowOpacity=layer.shadowOpacity;
        state.shadowRadius=layer.shadowRadius;
        state.shadowOffset=layer.shadowOffset;
        state.shadowColor=layer.shadowColor ? [UIColor colorWithCGColor:layer.shadowColor] : nil;
    }
    BOOL changed=NO;
    if (!hasBlack) { layer.shadowColor=black; changed=YES; }
    if (layer.shadowOpacity!=NMShadowOpacity) { layer.shadowOpacity=NMShadowOpacity; changed=YES; }
    if (layer.shadowRadius!=NMShadowRadius) { layer.shadowRadius=NMShadowRadius; changed=YES; }
    if (!CGSizeEqualToSize(layer.shadowOffset,NMShadowOffset)) { layer.shadowOffset=NMShadowOffset; changed=YES; }
    return changed;
}

// UIKit can round an autoresized frame to physical pixels. A sub-point
// rounding difference is not a reason to write another frame on every pass.
static BOOL NMOverlayFrameMatches(CGRect frame, CGRect bounds) {
    return fabs(frame.origin.x-bounds.origin.x)<=0.5 && fabs(frame.origin.y-bounds.origin.y)<=0.5 &&
           fabs(frame.size.width-bounds.size.width)<=0.5 && fabs(frame.size.height-bounds.size.height)<=0.5;
}

// Keep the iOS 15 deployment target and allow builds with a pre-26 SDK.
// The public UIGlassEffectStyleRegular value is zero.
@protocol NMGlassEffectFactory <NSObject>
+ (UIVisualEffect *)effectWithStyle:(NSInteger)style;
@end

BOOL NMIsLiquidGlass(UIVisualEffect *effect) {
    static Class glass;
    static dispatch_once_t once;
    dispatch_once(&once,^{ glass=NSClassFromString(@"UIGlassEffect"); });
    return glass && [effect isKindOfClass:glass];
}

// Only called when actually constructing automatic glass on a supported
// OS. Avoid allocating a device during launch or on repeated layout.
static NSString *NMAutomaticBarFallback(void) {
    static NSString *fallback;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        id optOut=[NSBundle.mainBundle objectForInfoDictionaryKey:@"UIDesignRequiresCompatibility"];
        NSInteger sdk=NMBarHostSDKMajor([NSBundle.mainBundle objectForInfoDictionaryKey:@"DTSDKName"]);
        if ([optOut respondsToSelector:@selector(boolValue)] && [optOut boolValue])
            fallback=@"host-compatibility";
        else if (!MTLCreateSystemDefaultDevice())
            fallback=@"no-metal";
        // A Metal device and a live UIGlassEffect did not guarantee
        // transparency in the older-linked test app. Prefer a thin material
        // in this case. Native remains selectable for each bar separately.
        else if (sdk>0 && sdk<26)
            fallback=@"legacy-host-sdk";
    });
    return fallback;
}

static NSString *NMBarFallbackReason(NMBarMaterialMode mode, NMBarRenderer renderer) {
    if (UIAccessibilityIsReduceTransparencyEnabled()) return @"reduced-transparency";
    if (mode==NMBarMaterialBlur) return @"requested-blur";
    if (renderer==NMBarRendererCompatible) return @"manual-compatibility";
    if (@available(iOS 26.0, *)) {
        if (renderer==NMBarRendererAutomatic) return NMAutomaticBarFallback();
        return nil;
    }
    return @"legacy-ios";
}

UIVisualEffect *NMCreateBarMaterial(NMBarMaterialMode mode, NMBarRenderer renderer, NSString **reason) {
    NSString *fallback=NMBarFallbackReason(mode,renderer);
    if (@available(iOS 26.0, *)) {
        Class<NMGlassEffectFactory> factory=(Class<NMGlassEffectFactory>)NSClassFromString(@"UIGlassEffect");
        if (!fallback && [factory respondsToSelector:NSSelectorFromString(@"effectWithStyle:")]) {
            UIVisualEffect *glass=[factory effectWithStyle:mode==NMBarMaterialClear ? 1 : 0];
            if ([glass isKindOfClass:UIVisualEffect.class] && NMIsLiquidGlass(glass)) {
                if (reason) *reason=@"native";
                return glass;
            }
        }
    }
    if (reason) *reason=fallback ?: @"factory-unavailable";
    UIBlurEffectStyle style=UIBlurEffectStyleSystemMaterial;
    if (mode!=NMBarMaterialBlur && !UIAccessibilityIsReduceTransparencyEnabled())
        style=mode==NMBarMaterialClear ? UIBlurEffectStyleSystemUltraThinMaterial : UIBlurEffectStyleSystemThinMaterial;
    return [UIBlurEffect effectWithStyle:style];
}

static void NMWatchBarAccessibility(void) {
    static dispatch_once_t once;
    dispatch_once(&once,^{
        [NSNotificationCenter.defaultCenter addObserverForName:UIAccessibilityReduceTransparencyStatusDidChangeNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
                materialRevision++;
                NMScheduleVisualRefresh();
            }];
    });
}

void NMInterfaceHomeBarStyleChanged(void) {
    if (!NSThread.isMainThread) return;
    homeStyleLoaded=NO;
    // Refresh the owned overlay only. Do not approve a component, write
    // any switch, or interrupt an unrelated timed preview.
    NMScheduleVisualRefresh();
}

static NMHomeBarStyle NMCurrentHomeStyle(void) {
    if (!homeStyleLoaded) {
        homeStyle=NMHomeBarSavedStyle();
        homeStyleLoaded=YES;
    }
    return homeStyle;
}

// Inset only the material. Original labels, touch targets and the bottom
// system gesture area stay in the host's coordinate system.
NMHomeBarLayout NMHomeBarLayoutForBounds(CGRect bounds, CGFloat safeBottom, NMHomeBarStyle style) {
    CGFloat height=bounds.size.height, width=bounds.size.width;
    if (!isfinite(width) || !isfinite(height) || !isfinite(bounds.origin.x) || !isfinite(bounds.origin.y) ||
        width<=0 || height<=0) return (NMHomeBarLayout){CGRectZero,0};
    CGFloat bottom=MIN(MAX(0,isfinite(safeBottom) ? safeBottom : 0),MAX(0,height-50));
    CGFloat padding=MIN(MAX(0,MIN(style.verticalInset,10)),MAX(0,(height-bottom-36)*0.5));
    CGFloat side=MIN(MAX(0,MIN(style.sideInset,24)),MIN(width*0.09,MAX(0,(width-120)*0.5)));
    CGRect frame=UIEdgeInsetsInsetRect(bounds,UIEdgeInsetsMake(padding,side,bottom+padding,side));
    CGFloat rounding=MAX(25,MIN(100,style.roundness))/100.0;
    return (NMHomeBarLayout){frame,MIN(frame.size.width,frame.size.height)*0.5*rounding};
}

// Do not shrink hit targets or reposition native buttons to fit a capsule.
// Only widen its inert background within the available non-gesture area.
NMHomeBarLayout NMHomeBarLayoutIncludingVisualBounds(CGRect bounds, CGFloat safeBottom,
    NMHomeBarStyle style, CGRect visuals) {
    NMHomeBarLayout base=NMHomeBarLayoutForBounds(bounds,safeBottom,style);
    if (CGRectIsEmpty(base.frame) || CGRectIsNull(visuals) || CGRectIsEmpty(visuals) ||
        !isfinite(visuals.origin.x) || !isfinite(visuals.origin.y) ||
        !isfinite(visuals.size.width) || !isfinite(visuals.size.height)) return base;
    CGFloat bottom=MIN(MAX(0,isfinite(safeBottom) ? safeBottom : 0),MAX(0,bounds.size.height-50));
    CGRect usable=UIEdgeInsetsInsetRect(bounds,UIEdgeInsetsMake(0,0,bottom,0));
    CGRect ink=CGRectIntersection(usable,visuals);
    if (CGRectIsEmpty(ink)) return base;
    CGRect padded=CGRectIntersection(usable,CGRectInset(ink,-3,-3));
    CGRect frame=CGRectUnion(base.frame,padded);
    CGFloat rounding=MAX(25,MIN(100,style.roundness))/100.0;
    return (NMHomeBarLayout){frame,MIN(frame.size.width,frame.size.height)*.5*rounding};
}

// Inspect only an already identified dock, not the entire screen. Native
// versions can nest their tab labels in controls or UIKit hosting wrappers.
// Recognize the three navigation captions without retaining/exporting text.
static NSUInteger NMHomeBarCaptionBit(NSString *caption) {
    if ([caption isEqualToString:@"首页"] || [caption isEqualToString:@"首頁"] ||
        (caption.length && [caption caseInsensitiveCompare:@"Home"]==NSOrderedSame)) return 1;
    if ([caption isEqualToString:@"关注"] || [caption isEqualToString:@"關注"] ||
        (caption.length && [caption caseInsensitiveCompare:@"Following"]==NSOrderedSame)) return 2;
    if ([caption isEqualToString:@"我的"] ||
        (caption.length && [caption caseInsensitiveCompare:@"Me"]==NSOrderedSame)) return 4;
    return 0;
}

static CGRect NMHomeBarPartRect(UIView *part, UIView *bar, CGRect bounds) {
    if (!part || part.hidden || part.alpha<.05 || CGRectIsEmpty(part.bounds)) return CGRectNull;
    CGRect rect=[part convertRect:part.bounds toView:bar];
    if (!isfinite(rect.origin.x) || !isfinite(rect.origin.y) ||
        !isfinite(rect.size.width) || !isfinite(rect.size.height)) return CGRectNull;
    CGRect visible=CGRectIntersection(rect,bounds);
    for (UIView *parent=part.superview; parent && parent!=bar; parent=parent.superview) {
        if (parent.hidden || parent.alpha<.05) return CGRectNull;
        if (parent.clipsToBounds)
            visible=CGRectIntersection(visible,[parent convertRect:parent.bounds toView:bar]);
    }
    return CGRectIsEmpty(visible) ? CGRectNull : visible;
}

static NSUInteger NMHomeBarBitCount(NSUInteger mask) {
    return (mask&1 ? 1 : 0)+(mask&2 ? 1 : 0)+(mask&4 ? 1 : 0);
}

static CGRect NMHomeBarVisualBounds(UIView *bar, CGRect bounds, NSUInteger *buttons,
                                     NSUInteger *pieces, NSUInteger *homeCaptions) {
    CGRect ink=CGRectNull;
    NSUInteger slots=0,captions=0,visuals=0;
    NSMutableArray<UIView *> *queue=[NSMutableArray array];
    const NSUInteger limit=72;
    for (UIView *child in bar.subviews) {
        if (queue.count>=limit) break;
        [queue addObject:child];
    }
    for (NSUInteger i=0; i<queue.count; i++) {
        UIView *child=queue[i];
        if (child.hidden || child.alpha<.05 || [child isKindOfClass:UIScrollView.class]) continue;
        if ([child isKindOfClass:UIVisualEffectView.class]) {
            // Real UIKit content, not the effect's private backdrop tree.
            UIView *content=((UIVisualEffectView *)child).contentView;
            if (!content.hidden && content.alpha>=.05) for (UIView *node in content.subviews) {
                if (queue.count>=limit) break;
                [queue addObject:node];
            }
            continue;
        }
        NSString *name=NSStringFromClass(object_getClass(child));
        if ([name hasPrefix:@"NMTabBarPlaying"] || [name hasPrefix:@"_NMTabBarMedia"] ||
            [name hasPrefix:@"NMTabBarMedia"]) continue;
        CGRect rect=NMHomeBarPartRect(child,bar,bounds);
        NSUInteger caption=0;
        if ([child isKindOfClass:UILabel.class]) caption=NMHomeBarCaptionBit(((UILabel *)child).text);
        if (!caption && child.isAccessibilityElement) caption=NMHomeBarCaptionBit(child.accessibilityLabel);
        BOOL control=[child isKindOfClass:UIControl.class] &&
            ((UIControl *)child).enabled && child.userInteractionEnabled;
        // Only small, row-sized native controls or known captions count.
        // Full-width wrapper controls cannot certify an actual navigation row.
        BOOL rowPiece=!CGRectIsNull(rect) && CGRectGetWidth(bounds)>0 &&
            CGRectGetWidth(rect)>=10 && CGRectGetWidth(rect)<=CGRectGetWidth(bounds)*.48 &&
            CGRectGetHeight(rect)>=10 && CGRectGetHeight(rect)<=96;
        if (rowPiece && (control || caption)) {
            CGFloat fraction=(CGRectGetMidX(rect)-CGRectGetMinX(bounds))/CGRectGetWidth(bounds);
            NSUInteger column=(NSUInteger)MAX(0,MIN(2,floor(fraction*3)));
            slots|=(1UL<<column);
            captions|=caption;
            if (caption) { ink=CGRectUnion(ink,rect); visuals++; }
            if ([child isKindOfClass:UIButton.class]) {
                UIButton *button=(UIButton *)child;
                for (id candidate in @[(id)button.imageView ?: NSNull.null,
                                       (id)button.titleLabel ?: NSNull.null]) {
                    if (![candidate isKindOfClass:UIView.class] ||
                        ![(UIView *)candidate isDescendantOfView:button]) continue;
                    CGRect part=NMHomeBarPartRect(candidate,bar,bounds);
                    if (!CGRectIsNull(part)) { ink=CGRectUnion(ink,part); visuals++; }
                }
            }
        }
        if ([child isKindOfClass:UILabel.class] || [child isKindOfClass:UIImageView.class]) continue;
        for (UIView *node in child.subviews) {
            if (queue.count>=limit) break;
            [queue addObject:node];
        }
    }
    if (buttons) *buttons=NMHomeBarBitCount(slots);
    if (pieces) *pieces=visuals;
    if (homeCaptions) *homeCaptions=NMHomeBarBitCount(captions);
    return ink;
}

NSUInteger NMHomeBarLiveControlCount(UIView *bar, CGRect bounds, NSUInteger *homeCaptions) {
    NSUInteger buttons=0;
    NMHomeBarVisualBounds(bar,bounds,&buttons,NULL,homeCaptions);
    return buttons;
}

NMHomeBarLayout NMHomeBarLayoutForLiveControls(UIView *bar, CGRect bounds, NMHomeBarStyle style) {
    return NMHomeBarLayoutIncludingVisualBounds(bounds,bar.safeAreaInsets.bottom,style,
        NMHomeBarVisualBounds(bar,bounds,NULL,NULL,NULL));
}

static NSDictionary *lastHomeBarGeometry;
void NMHomeBarRecordGeometry(UIView *bar, CGRect bounds, NMHomeBarStyle style,
    UIVisualEffectView *material, NSString *rendererReason) {
    if (!NSThread.isMainThread || !bar.window || material.superview!=bar || !material.effect) return;
    NSUInteger buttons=0,pieces=0,captions=0;
    CGRect ink=NMHomeBarVisualBounds(bar,bounds,&buttons,&pieces,&captions);
    NMHomeBarLayout base=NMHomeBarLayoutForBounds(bounds,bar.safeAreaInsets.bottom,style);
    lastHomeBarGeometry=@{@"uptime":@(NSProcessInfo.processInfo.systemUptime),
        @"bounds":NSStringFromCGRect(bounds),@"requestedFrame":NSStringFromCGRect(base.frame),
        @"installedFrame":NSStringFromCGRect(material.frame),
        @"visualBounds":pieces ? NSStringFromCGRect(ink) : @"unobserved",
        @"targetClass":NSStringFromClass(object_getClass(bar)),
        @"buttons":@(buttons),@"homeCaptions":@(captions),@"visualPieces":@(pieces),
        @"expanded":@(!NMOverlayFrameMatches(base.frame,material.frame)),
        @"coversObservedInk":@(pieces>0 && CGRectContainsRect(material.frame,ink)),
        @"material":rendererReason ?: @"unknown",@"native":@(NMIsLiquidGlass(material.effect)),
        @"interactiveOverlay":@(material.userInteractionEnabled)};
}

NSDictionary *NMHomeBarLastGeometryReport(void) {
    return NSThread.isMainThread ? (lastHomeBarGeometry ?: @{}) : @{};
}

static BOOL NMUseHomeLayout(UIView *view) {
    return [NMHostRoleForView(view) isEqual:@"tab"];
}

static NMHomeBarLayout NMBarLayout(UIView *view) {
    if (NMUseHomeLayout(view))
        return NMHomeBarLayoutForLiveControls(view,view.bounds,NMCurrentHomeStyle());
    return (NMHomeBarLayout){view.bounds,view.layer.cornerRadius};
}

static void NMSelectedBarMaterial(UIView *view, NMInterfaceVisualState *state,
                                  NMBarMaterialMode *mode, NMBarRenderer *renderer) {
    NMHomeBarStyle style=NMCurrentHomeStyle();
    if ([state.role isEqualToString:@"playbar"]) {
        *mode=style.playbarMode;
        *renderer=style.playbarRenderer;
    } else {
        *mode=NMUseHomeLayout(view) ? style.mode : NMBarMaterialStandard;
        *renderer=style.renderer;
    }
}

static BOOL NMBarNeedsMaterialRefresh(UIView *view, NMInterfaceVisualState *state) {
    NMBarMaterialMode mode;
    NMBarRenderer renderer;
    NMSelectedBarMaterial(view,state,&mode,&renderer);
    return state.materialRevision!=materialRevision || state.materialMode!=mode || state.renderer!=renderer;
}

static UIVisualEffect *NMEffectForBar(UIView *view, NMInterfaceVisualState *state) {
    NMBarMaterialMode mode;
    NMBarRenderer renderer;
    NMSelectedBarMaterial(view,state,&mode,&renderer);
    state.materialMode=mode;
    state.renderer=renderer;
    NSString *reason=nil;
    UIVisualEffect *effect=NMCreateBarMaterial(state.materialMode,state.renderer,&reason);
    state.materialRevision=materialRevision;
    state.materialReason=reason;
    state.nativeGlass=NMIsLiquidGlass(effect);
    return effect;
}

// A solid fill on the bar or an empty decoration can hide all of the
// scenery behind it. Only take ownership during a confirmed glass effect.
// Never clear artwork, controls, custom containers or an interactive view.
static BOOL NMPlainBarBacking(UIView *child, UIView *bar) {
    return [child isMemberOfClass:UIView.class] && child.superview==bar &&
        !child.userInteractionEnabled && !child.isAccessibilityElement &&
        !child.hidden && child.alpha>=0.99 && !child.gestureRecognizers.count &&
        !child.subviews.count && !child.layer.sublayers.count && !child.layer.contents &&
        !child.layer.mask && CGAffineTransformIsIdentity(child.transform) &&
        NMOverlayFrameMatches(child.frame,bar.bounds);
}

static void NMReleaseBarBackground(UIView *view, NMInterfaceVisualState *state) {
    UIView *backing=state.barBacking;
    if (state.backingBackground && (!backing.superview || backing.superview==view) &&
        [backing.backgroundColor isEqual:UIColor.clearColor])
        backing.backgroundColor=state.backingBackground;
    state.barBacking=nil;
    state.backingBackground=nil;
    if (state.barBackground && [view.backgroundColor isEqual:UIColor.clearColor])
        view.backgroundColor=state.barBackground;
    state.barBackground=nil;
}

static BOOL NMBarBackgroundIntact(UIView *view, NMInterfaceVisualState *state) {
    if (state.barBackground && ![view.backgroundColor isEqual:UIColor.clearColor]) return NO;
    if (!state.backingBackground) return YES;
    UIView *backing=state.barBacking;
    return backing.superview==view && !backing.userInteractionEnabled && !backing.isAccessibilityElement &&
        !backing.gestureRecognizers.count && !backing.layer.contents && !backing.layer.sublayers.count &&
        [backing.backgroundColor isEqual:UIColor.clearColor];
}

static NSUInteger NMPrepareBarBackground(UIView *view, NMInterfaceVisualState *state, CGRect frame) {
    BOOL mini=[state.role isEqualToString:@"playbar"];
    if (!NMUseHomeLayout(view) && !mini) return 0;
    if (view.backgroundColor && ![view.backgroundColor isEqual:UIColor.clearColor]) {
        state.barBackground=view.backgroundColor;
        view.backgroundColor=UIColor.clearColor;
    }
    // Pass only recognizable, inert, full-coverage backdrop siblings. A
    // custom container, label, control or accessibility element is a stop.
    NSUInteger index=0;
    for (UIView *child in view.subviews) {
        // Keep a system bar's existing appearance and selection layers.
        // Place the material just above the inert system backdrop when present.
        if ([view isKindOfClass:UITabBar.class] && !child.userInteractionEnabled &&
            [NSStringFromClass(object_getClass(child)) isEqual:@"_UIBarBackground"] &&
            !child.isAccessibilityElement && !child.gestureRecognizers.count) {
            index++;
            continue;
        }
        if (child.userInteractionEnabled || child.isAccessibilityElement || child.gestureRecognizers.count ||
            !CGRectContainsRect(child.frame,frame)) break;
        BOOL plain=NMPlainBarBacking(child,view);
        // A full-width player image can itself contain artwork. Preserve
        // its foreground position and stop at the first non-plain view.
        BOOL emptyMaterial=[child isKindOfClass:UIVisualEffectView.class] &&
            !((UIVisualEffectView *)child).contentView.subviews.count;
        if (mini && !plain && !(emptyMaterial && [NMHostRoleForView(view) isEqual:@"playbar"])) break;
        BOOL backdrop=([child isKindOfClass:UIVisualEffectView.class] &&
                        !((UIVisualEffectView *)child).contentView.subviews.count) ||
            ((!child.subviews.count) && ([child isMemberOfClass:UIView.class] ||
                                         [child isMemberOfClass:UIImageView.class]));
        if (!backdrop) break;
        if (index==0 && plain && child.backgroundColor &&
            CGColorGetAlpha([child.backgroundColor resolvedColorWithTraitCollection:view.traitCollection].CGColor)>=0.99) {
            state.barBacking=child;
            state.backingBackground=child.backgroundColor;
            child.backgroundColor=UIColor.clearColor;
        }
        index++;
        if (mini) break;
    }
    return index;
}

// Only one plugin-owned material can exist on a view. Bar glass and full
// player softening are disjoint and cannot cover one another.
static BOOL NMUpdateOverlay(UIView *view, NMInterfaceVisualState *state, NMVisualEffects next) {
    NMVisualEffects mask=NMVisualGlassMask | NMVisualSoftening;
    NMVisualEffects material=next & mask;
    UIVisualEffectView *overlay=state.overlay;
    BOOL changed=NO;
    if (overlay && (!material || (state.active & mask)!=material || overlay.superview!=view)) {
        [overlay removeFromSuperview];
        NMReleaseBarBackground(view,state);
        state.nativeGlass=NO;
        state.materialReason=nil;
        state.overlay=nil;
        overlay=nil;
        changed=YES;
    }
    if (!material) return changed;
    NMHomeBarLayout layout=NMBarLayout(view);
    CGRect frame=layout.frame;
    if (!overlay) {
        BOOL soft=(material & NMVisualSoftening)!=0;
        if (!soft) NMWatchBarAccessibility();
        UIVisualEffect *effect=soft ? [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial] :
            NMEffectForBar(view,state);
        overlay=[[UIVisualEffectView alloc] initWithEffect:effect];
        overlay.userInteractionEnabled=NO;
        overlay.accessibilityElementsHidden=YES;
        overlay.autoresizingMask=UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        overlay.layer.cornerCurve=kCACornerCurveContinuous;
        overlay.clipsToBounds=YES;
        if (soft) overlay.alpha=0.18;
        overlay.frame=frame;
        state.overlay=overlay;
        NSUInteger index=soft ? 0 : NMPrepareBarBackground(view,state,frame);
        [view insertSubview:overlay atIndex:index];
        changed=YES;
    } else if ((material & NMVisualGlassMask) && NMBarNeedsMaterialRefresh(view,state)) {
        overlay.effect=NMEffectForBar(view,state);
        changed=YES;
    }
    if (!NMOverlayFrameMatches(overlay.frame,frame)) { overlay.frame=frame; changed=YES; }
    state.appliedOverlayFrame=frame;
    CGFloat radius=layout.radius;
    if (fabs(overlay.layer.cornerRadius-radius)>0.01) {
        overlay.layer.cornerRadius=radius;
        changed=YES;
    }
    if ((material & NMVisualTabGlass) && NMUseHomeLayout(view))
        NMHomeBarRecordGeometry(view,view.bounds,NMCurrentHomeStyle(),overlay,state.materialReason);
    return changed;
}

static void NMPauseEffects(NMInterfaceVisualState *state, NMVisualEffects effects) {
    if (!effects) return;
    if (effects & ~state.paused) conflictPauses++;
    state.paused |= effects;
}

static void NMRecordVisualRestore(UIView *view, NSString *reason) {
    if (!restoreReasons) restoreReasons=[NSMutableDictionary dictionary];
    if (!restoreClasses) restoreClasses=[NSMutableDictionary dictionary];
    NSString *key=reason ?: @"unknown";
    restoreReasons[key]=@([restoreReasons[key] unsignedIntegerValue]+1);
    NSString *name=NSStringFromClass(view.class);
    if (restoreClasses[name] || restoreClasses.count<40)
        restoreClasses[name]=@([restoreClasses[name] unsignedIntegerValue]+1);
}

static void NMUpdateEffects(UIView *view, NMInterfaceVisualState *state, NMVisualEffects next, NSString *reason) {
    if (state.updating || (!state.active && !next)) return;
    state.updating=YES;
    @try {
        NMVisualEffects previous=state.active;
        BOOL changed=NMUpdateCorners(view,state,(next & NMVisualCorners)!=0);
        changed|=NMUpdateShadow(view,state,(next & NMVisualShadowMask)!=0);
        changed|=NMUpdateOverlay(view,state,next);
        state.lastBounds=view.bounds;
        state.active=next;

        // A component can synchronously reject an insertion or a property
        // change. Drop only the rejected effects before recording success.
        // This is cleanup, not a second attempt to install the material.
        NMVisualEffects retained=NMInstalledEffects(view,state);
        NMVisualEffects rejected=next & ~retained;
        if (rejected) {
            NMPauseEffects(state,rejected);
            if (rejected & NMVisualCorners) NMUpdateCorners(view,state,NO);
            if (rejected & NMVisualShadowMask) NMUpdateShadow(view,state,NO);
            if (rejected & (NMVisualGlassMask | NMVisualSoftening)) NMUpdateOverlay(view,state,NMVisualNone);
            next=retained;
            state.active=retained;
        }
        NMVisualEffects started=next & ~previous;
        if (started & NMVisualTabGlass) tabGlassCount++;
        if (started & NMVisualPlaybarGlass) playbarGlassCount++;
        if (started & NMVisualTabShadow) tabShadowCount++;
        if (started & NMVisualPlaybarShadow) playbarShadowCount++;
        if (started & NMVisualCorners) cornerCount++;
        if (started & NMVisualSoftening) softeningCount++;
        if (!previous && next) appliedCount++;
        else if (previous && !next) {
            restoredCount++;
            NMRecordVisualRestore(view,reason);
        }
        else if (changed || previous!=next) refreshedCount++;
    } @finally {
        state.updating=NO;
    }
}

static void NMRestoreVisualForReason(UIView *view, NSString *reason) {
    if (!view || !NSThread.isMainThread) return;
    if ([pendingCornerAttachments containsObject:view]) {
        [pendingCornerAttachments removeObject:view];
        cornerAttachCancelled++;
    }
    NMInterfaceVisualState *state=objc_getAssociatedObject(view,NMVisualStateKey);
    if (state.updating) return;
    NMVisualPlace(trackedViews,standbyViews,view,NMVisualForget,NMStandbyLimit);
    if (!state) return;
    NMUpdateEffects(view,state,NMVisualNone,reason);
    objc_setAssociatedObject(view,NMVisualStateKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
void NMInterfaceVisualAdapterRestore(UIView *view) {
    NMRestoreVisualForReason(view,@"explicit");
}

// UIKit often lays out a bar several times synchronously. Remember a
// successful validation only until the main queue can next run this block.
// One expiration for all views; it never retains a view or its controller.
static void NMRememberLayoutCheck(NMInterfaceVisualState *state, NSUInteger epoch,
                                  Class checkedClass, CGRect bounds) {
    if (epoch!=layoutEpoch) return;
    state.checkedClass=checkedClass;
    state.checkedBounds=bounds;
    state.checkedEpoch=epoch;
    if (expiryQueued) return;
    expiryQueued=YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        layoutEpoch++;
        expiryQueued=NO;
    });
}

static BOOL NMMaterialGeometryMatches(UIView *view, NMInterfaceVisualState *state) {
    if (!state.overlay) return YES;
    if ((state.active & NMVisualGlassMask) && NMBarNeedsMaterialRefresh(view,state)) return NO;
    NMHomeBarLayout layout=NMBarLayout(view);
    return NMOverlayFrameMatches(state.overlay.frame,layout.frame) &&
        fabs(state.overlay.layer.cornerRadius-layout.radius)<0.01;
}

// This shortcut cannot apply, reinstall or restore anything. The moment an
// actual write might be necessary, take the full approval and preference path.
// Always inspect live ownership: unchanged bounds do not imply intact glass.
static BOOL NMCanReuseLayoutCheck(UIView *view, NMInterfaceVisualState *state) {
    if (state.checkedEpoch!=layoutEpoch || !view.window ||
        state.checkedClass!=view.class || !CGRectEqualToRect(state.checkedBounds,view.bounds))
        return NO;
    if (preview.running && [preview mustExpireAtUptime:NMPreviewNow()]) return NO;
    // Position may change even with identical bounds.
    if (state.hostContainer && state.hostFits!=[NMHostContainerStatus(view) isEqual:@"ready"]) return NO;
    return NMInstalledEffects(view,state)==state.active && NMMaterialGeometryMatches(view,state) &&
           state.checkedEpoch==layoutEpoch;
}

static void NMReconcileVisualState(UIView *view, NMInterfaceVisualState *state) {
    if (state.updating) return;
    if (state) state.checkedEpoch=0;
    BOOL attached=view.window!=nil;
    if (!attached) {
        NMRestoreVisualForReason(view,@"detached");
        return;
    }
    NSDictionary *roles=NMApprovedRoles();
    NSString *hostRole=NMHostRoleForView(view);
    if (!roles.count && !state && !hostRole && !standbyViews.count) return;
    Class checkedClass=view.class;
    NSString *name=NSStringFromClass(checkedClass);
    NSString *role=roles[name];
    // Resolve only saved, explicitly requested effects on this instance.
    // No evidence, verification records or preview targets are manufactured.
    BOOL automatic=!role && hostRole && object_getClass(view)==checkedClass &&
        NMHostContainerCanMatch(verificationRecords,name,hostRole) && NMRequestedEffects(hostRole);
    if (automatic) role=hostRole;
    if (!role && !state) {
        [standbyViews removeObject:view];
        return;
    }
    // A plugin-owned sheet can contain exactly the same UIKit classes as
    // approved surfaces. Never place them in standby or style them here.
    if (NMInterfaceHierarchyIsSettingsView(view)) {
        NMRestoreVisualForReason(view,@"plugin-settings");
        return;
    }
    if (preview.running) NMExpirePreviewIfNeeded();
    NSUInteger epoch=layoutEpoch;
    policyChecks++;
    NMVisualEffects saved=NMRequestedEffects(role);
    NMVisualEffects temporary=preview.activeEffect;
    BOOL targeted=!automatic && temporary && (NMVisualScope(role) & temporary) && [preview includesClass:name];
    // A masked sibling still needs its saved bits for reversible tracking,
    // but has no preview bit of its own, even if both have the same role.
    NMVisualEffects requested=saved | (targeted ? temporary : NMVisualNone);
    // Even when all saved flags are off, the preview requires a fresh match.
    BOOL approved=role && (automatic || !requested || NMInterfaceVerificationIsApproved(name,role));
    CGRect bounds=requested ? view.bounds : CGRectZero;
    CGSize size=bounds.size;
    NMVisualDecision decision=NMVisualResolveForPreviewTarget(role,state.role,attached,approved,
                                                               saved,temporary,targeted,size.width,size.height);
    NSUInteger trial=targeted ? preview.generation : 0;
    if (decision.disposition!=NMVisualTrack) {
        if (state) NMRestoreVisualForReason(view,decision.disposition==NMVisualStandby ? @"disabled" : @"approval-or-role");
        if (decision.disposition==NMVisualStandby) {
            if (!standbyViews) standbyViews=NMVisualWeakIndex();
            if (!NMVisualPlace(trackedViews,standbyViews,view,NMVisualStandby,NMStandbyLimit))
                standbyLimitHits++;
        } else if (!state) {
            [standbyViews removeObject:view];
        }
        return;
    }

    if (!state) {
        if (!trackedViews) trackedViews=NMVisualWeakIndex();
        NMVisualPlace(trackedViews,standbyViews,view,NMVisualTrack,NMStandbyLimit);
        state=[NMInterfaceVisualState new];
        state.role=role;
        objc_setAssociatedObject(view,NMVisualStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    state.automatic=automatic;
    state.hostContainer=hostRole!=nil;
    if (state.hostContainer) {
        BOOL ready=[NMHostContainerStatus(view) isEqual:@"ready"];
        if (ready!=state.hostFits && NMHostAttachedContainers().count>1) {
            // Bring a sibling out of standby after a transition, or withdraw
            // both when a duplicate becomes visible with unchanged bounds.
            revisitContainers=YES;
            NMScheduleVisualRefresh();
        }
        state.hostFits=ready;
        if (!ready) decision.effects=NMVisualNone;
    }
    // First observe what the page left in place. Never repeatedly insert a
    // removed overlay or fight a layout routine resetting a layer property.
    NMVisualEffects installed=NMInstalledEffects(view,state);
    NMVisualOwnership ownership=NMVisualResolveOwnership(requested,decision.effects,
                                                         state.active,installed,state.paused);
    NMPauseEffects(state,ownership.newlyPaused);
    state.paused=ownership.paused;
    BOOL sameGeometry=CGRectEqualToRect(view.bounds,state.lastBounds);
    if (state.active==ownership.applicable && sameGeometry && NMMaterialGeometryMatches(view,state)) {
        stablePasses++;
    } else {
        NSString *reason=state.paused & state.active ? @"ownership-lost" :
            (state.hostContainer && !state.hostFits) ? @"host-geometry" :
            preview.running ? @"preview" : !requested ? @"disabled" : @"geometry-or-policy";
        NMUpdateEffects(view,state,ownership.applicable,reason);
    }
    state.previewGeneration=trial;
    // An insertion can synchronously end the preview. Only attribute
    // ownership and evidence to the trial which actually planned this view.
    if (trial && preview.generation==trial && preview.running) {
        if (state.paused & temporary) [preview recordInterruptionForClass:name effects:state.paused];
        else if (!preview.allTargetsMounted)
            [preview observeClass:name role:role decision:decision installed:state.active];
    }
    if (CGRectEqualToRect(view.bounds,bounds))
        NMRememberLayoutCheck(state,epoch,checkedClass,bounds);
}

// The second #350 report showed many short-lived corner mounts. Delay
// only first-time, manually approved, corners-only attachments in a
// bounded weak batch. Never delay restoring a detached/reused view,
// a bar/player, an active effect, or an explicit timed preview.
static BOOL NMEnqueueCornerAttachment(UIView *view, NMInterfaceVisualState *state) {
    if (state || !view.window || preview.running || NMHostRoleForView(view)) return NO;
    NSString *role=NMApprovedRoles()[NSStringFromClass(view.class)];
    if (!role || NMRequestedEffects(role)!=NMVisualCorners ||
        NMInterfaceHierarchyIsSettingsView(view)) return NO;
    if (!pendingCornerAttachments) pendingCornerAttachments=NMVisualWeakIndex();
    if ([pendingCornerAttachments containsObject:view]) return YES;
    if (!NMVisualRemember(pendingCornerAttachments,view,128)) {
        cornerAttachOverflow++;
        return NO;
    }
    cornerAttachDeferred++;
    if (!cornerBatchScheduled) {
        cornerBatchScheduled=YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,40*NSEC_PER_MSEC),dispatch_get_main_queue(), ^{
            cornerBatchScheduled=NO;
            cornerAttachBatches++;
            NSArray *batch=pendingCornerAttachments.allObjects;
            [pendingCornerAttachments removeAllObjects];
            for (UIView *member in batch) {
                if (!member.window) { cornerAttachCancelled++; continue; }
                // Re-read approval, live role, preference, ownership and
                // preview. Do not use the values at enqueue time.
                NMReconcileVisualState(member,objc_getAssociatedObject(member,NMVisualStateKey));
            }
        });
    }
    return YES;
}

void NMInterfaceVisualAdapterApply(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    BOOL changed=NMHostTrackContainer(view);
    NMInterfaceVisualState *state=objc_getAssociatedObject(view,NMVisualStateKey);
    if (changed && (state || NMRequestedEffects(NMHostRoleForView(view)))) {
        revisitContainers=YES;
        NMScheduleVisualRefresh();
        // Let a newly attached component finish constructing its controls.
        if (view.window && !state) return;
    }
    if (NMEnqueueCornerAttachment(view,state)) return;
    NMReconcileVisualState(view,state);
}

void NMInterfaceVisualAdapterRefresh(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    NMInterfaceVisualState *state=objc_getAssociatedObject(view,NMVisualStateKey);
    // Idle views have no associated state. Layout remains a single lookup.
    if (!state || state.updating) return;
    if (NMCanReuseLayoutCheck(view,state)) {
        stablePasses++;
        reusedLayouts++;
        return;
    }
    NMReconcileVisualState(view,state);
}

void NMInterfaceVisualAdapterSettingsChanged(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ NMInterfaceVisualAdapterSettingsChanged(); });
        return;
    }
    revisitContainers=YES;
    rescanHost=hostWindow && NMHostEffectsEnabled();
    if (!NMFinishPreview(preview.generation,NMVisualPreviewEndSettings)) NMScheduleVisualRefresh();
}

static void NMScheduleVisualRefresh(void) {
    // Invalidate synchronously, before the coalescing guard: every settings
    // edit, approval/revocation, preview start and stop is a new policy.
    layoutEpoch++;
    approvedRoles=nil;
    if (refreshScheduled) return;
    refreshScheduled=YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        refreshScheduled=NO;
        BOOL revisitSamples=includeObservedSamples;
        includeObservedSamples=NO;

        BOOL scan=rescanHost, containers=revisitContainers || scan || revisitSamples;
        rescanHost=NO;
        revisitContainers=NO;
        if (scan) NMDiscoverHostContainers();
        NSMutableArray *confirmed=containers ? [NSMutableArray arrayWithArray:NMHostAttachedContainers()] : nil;
        // Only a verification edit can revisit previous opt-in samples.
        if (revisitSamples) {
            NSDictionary *roles=NMApprovedRoles();
            for (UIView *view in NMInterfaceHierarchyLiveSamples()) {
                if (view.window && roles[NSStringFromClass(view.class)] && !NMIsHomeTabBar(view)) [confirmed addObject:view];
            }
        }
        NMStrongGlassPrepareLegacyRefresh();
        for (UIView *view in NMVisualRefreshOrder(trackedViews,standbyViews,confirmed))
            NMInterfaceVisualAdapterApply(view);
        NMStrongGlassRefresh();
    });
}

void NMInterfaceVisualAdapterApprovalsChanged(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ NMInterfaceVisualAdapterApprovalsChanged(); });
        return;
    }
    includeObservedSamples=YES;
    if (!NMFinishPreview(preview.generation,NMVisualPreviewEndVerification)) NMScheduleVisualRefresh();
}

static NMVisualEffects NMInstalledEffects(UIView *view, NMInterfaceVisualState *state) {
    if (!state.active) return NMVisualNone;
    NMVisualEffects installed=state.active;
    CALayer *layer=view.layer;
    if ((installed & NMVisualCorners) &&
        (![layer.cornerCurve isEqualToString:kCACornerCurveContinuous] ||
         fabs(layer.cornerRadius-state.appliedCornerRadius)>=0.01)) installed &= ~NMVisualCorners;
    if ((installed & NMVisualShadowMask) &&
        (!layer.shadowColor || !CGColorEqualToColor(layer.shadowColor,UIColor.blackColor.CGColor) ||
         layer.shadowOpacity!=NMShadowOpacity || layer.shadowRadius!=NMShadowRadius ||
         !CGSizeEqualToSize(layer.shadowOffset,NMShadowOffset))) installed &= ~NMVisualShadowMask;
    UIVisualEffectView *overlay=state.overlay;
    // Bounds changes (rotation, safe areas, compact player expansion) are
    // ordinary resizes. A moved material inside unchanged bounds is not.
    BOOL displaced=overlay && CGRectEqualToRect(view.bounds,state.lastBounds) &&
        !NMOverlayFrameMatches(overlay.frame,state.appliedOverlayFrame);
    if (overlay.superview!=view || !overlay.effect || overlay.hidden || overlay.alpha<=0 ||
        ((installed & NMVisualGlassMask) && (state.nativeGlass!=NMIsLiquidGlass(overlay.effect) ||
          !NMBarBackgroundIntact(view,state))) ||
        overlay.userInteractionEnabled || displaced)
        installed &= ~(NMVisualGlassMask | NMVisualSoftening);
    return installed;
}

static void NMCaptureVisualSample(NSMutableArray *samples, UIView *view, NMInterfaceVisualState *state) {
    if (!view.window || state.updating || objc_getAssociatedObject(view,NMVisualStateKey)!=state ||
        NMInterfaceHierarchyIsSettingsView(view)) return;
    if (state.automatic && (!state.hostFits || ![NMHostContainerStatus(view) isEqual:@"ready"])) return;
    CGSize size=view.bounds.size;
    [samples addObject:@{@"class":NSStringFromClass(view.class),
                         @"automaticRole":state.automatic ? state.role : @"",
                         @"width":@(size.width), @"height":@(size.height),
                         @"nativeGlass":@(state.nativeGlass),
                         @"materialReason":state.materialReason ?: @"",
                         @"mode":@(state.materialMode),@"renderer":@(state.renderer),
                         @"barFill":@(state.barBackground!=nil),@"backingFill":@(state.backingBackground!=nil),
                         @"installed":@(NMInstalledEffects(view,state)), @"paused":@(state.paused)}];
}

static NSArray<NSDictionary *> *NMCurrentVisualSamples(void) {
    NSMutableArray *samples=[NSMutableArray array];
    for (UIView *view in trackedViews.allObjects)
        NMCaptureVisualSample(samples,view,objc_getAssociatedObject(view,NMVisualStateKey));
    for (UIView *view in standbyViews.allObjects)
        NMCaptureVisualSample(samples,view,nil);
    return [samples copy];
}

NMVisualPreviewSelection *NMInterfaceVisualPreviewChoices(NSString *identifier) {
    if (!NSThread.isMainThread || ![identifier isKindOfClass:NSString.class] ||
        !NMVisualFeatureBits()[identifier]) return nil;
    NMFeatureDescriptor *feature=NMFeatureWithIdentifier(identifier);
    if (!feature || feature.availability!=NMFeatureAvailabilityReady) return nil;
    NSDictionary *review=NMInterfaceVisualReviewSnapshot();
    if ([review[@"running"] boolValue]) return nil;
    return [[NMVisualPreviewSelection alloc] initWithIdentifier:identifier review:review
        verificationRecords:NMInterfaceVerificationSnapshot() observations:NMCurrentVisualSamples()];
}

NSDictionary *NMInterfaceVisualAdapterSnapshot(void) {
    if (!NSThread.isMainThread) return @{@"liveAvailable":@NO};
    NSDictionary *previewState=NMInterfaceVisualPreviewSnapshot();
    NSArray<NSDictionary *> *samples=NMCurrentVisualSamples();
    NSUInteger glass=0, blur=0;
    NSCountedSet *reasons=[NSCountedSet set];
    NSMutableSet *details=[NSMutableSet set];
    for (NSDictionary *sample in samples) {
        NMVisualEffects installed=[sample[@"installed"] unsignedIntegerValue];
        if (!(installed & NMVisualGlassMask)) continue;
        [reasons addObject:sample[@"materialReason"]];
        NSString *role=(installed & NMVisualPlaybarGlass) ? @"playbar" : @"tab";
        NSString *mode=(@[@"standard",@"clear",@"blur"])[[sample[@"mode"] unsignedIntegerValue]];
        NSString *renderer=(@[@"auto",@"native",@"compatible"])[[sample[@"renderer"] unsignedIntegerValue]];
        [details addObject:[NSString stringWithFormat:
            @"%@ mode=%@ renderer=%@ material=%@ barFill=%@ backingFill=%@",
            role,mode,renderer,sample[@"materialReason"],sample[@"barFill"],sample[@"backingFill"]]];
        if ([sample[@"nativeGlass"] boolValue]) glass++;
        else blur++;
    }
    NSMutableArray *summary=[NSMutableArray array];
    for (NSString *key in [reasons.allObjects sortedArrayUsingSelector:@selector(compare:)])
        [summary addObject:[NSString stringWithFormat:@"%@=%lu",key,(unsigned long)[reasons countForObject:key]]];
    NSDictionary *live=NMVisualLiveMetricsForPreview(NMApprovedRoles(),samples,
        preview.running ? previewState[@"identifier"] : nil,preview.running ? preview.targetClass : nil);
    NSDictionary *hostReport=NMHostContainerReport(verificationRecords);
    BOOL tabGlass=NMPreferenceBool(NMPreferenceInterfaceTabGlass,NO);
    BOOL playbarGlass=NMPreferenceBool(NMPreferenceInterfacePlaybarGlass,NO);
    BOOL tabShadow=NMPreferenceBool(NMPreferenceInterfaceTabShadow,NO);
    BOOL playbarShadow=NMPreferenceBool(NMPreferenceInterfacePlaybarShadow,NO);
    return @{
        @"liveAvailable":@YES, @"refreshPending":@(refreshScheduled), @"preview":previewState,
        @"strongGlass":NMStrongGlassSnapshot(),
        @"hostContainers":hostReport,@"hostPasses":@(hostPasses),
        @"lastHomeBarGeometry":NMHomeBarLastGeometryReport(),@"hostNodes":@(hostNodes),
        @"hostLimitHits":@(hostLimitHits),
        @"homeBarReady":@([hostReport[@"byRole"][@"tab"] isEqual:@"ready"]), @"nativeGlassMounted":@(glass), @"blurMounted":@(blur),
        @"barMaterials":[summary componentsJoinedByString:@","],
        @"barMaterialDetails":[details.allObjects sortedArrayUsingSelector:@selector(compare:)],
        @"liveByFeature":live, @"standbyLimitHits":@(standbyLimitHits),
        @"stablePasses":@(stablePasses), @"conflictPauses":@(conflictPauses),
        @"reusedLayouts":@(reusedLayouts), @"policyChecks":@(policyChecks),
        @"applied":@(appliedCount), @"restored":@(restoredCount), @"refreshed":@(refreshedCount),
        @"restoreReasons":[restoreReasons copy] ?: @{}, @"restoreClasses":[restoreClasses copy] ?: @{},
        @"cornerAttachDeferred":@(cornerAttachDeferred), @"cornerAttachCancelled":@(cornerAttachCancelled),
        @"cornerAttachBatches":@(cornerAttachBatches), @"cornerAttachOverflow":@(cornerAttachOverflow),
        @"enabled":@(NMPreferenceBool(NMPreferenceInterfaceVerifiedVisualAdapter,NO)),
        @"policy":@"verified-or-exact-live-host",
        @"glassEnabled":@(tabGlass || playbarGlass),
        @"floatingShadowEnabled":@(tabShadow || playbarShadow),
        @"playerSofteningEnabled":@(NMPreferenceBool(NMPreferenceInterfacePlayerSoftening,NO)),
        @"applicationsByFeature":@{
            NMTabGlassID:@(tabGlassCount), NMPlaybarGlassID:@(playbarGlassCount),
            NMTabShadowID:@(tabShadowCount), NMPlaybarShadowID:@(playbarShadowCount),
            @"interface.player_softening":@(softeningCount),
            @"interface.verified_visual_adapter":@(cornerCount)
        },
        @"reversible":@YES
    };
}
