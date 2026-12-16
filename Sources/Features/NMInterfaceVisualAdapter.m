#import "NMInterfaceVisualAdapter.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMVisualPolicy.h"
#import "../Core/NMInterfaceVerificationStore.h"
#import <objc/runtime.h>

@interface NMInterfaceVisualState : NSObject
@property(nonatomic,weak) UIView *view;
@property(nonatomic,copy) NSString *role;
@property(nonatomic,assign) NMVisualEffects active;
@property(nonatomic,assign) BOOL updating;
@property(nonatomic,strong) UIVisualEffectView *overlay;
@property(nonatomic,assign) CGFloat cornerRadius;
@property(nonatomic,copy) CALayerCornerCurve cornerCurve;
@property(nonatomic,assign) BOOL masksToBounds;
@property(nonatomic,assign) CGFloat appliedCornerRadius;
@property(nonatomic,assign) float shadowOpacity;
@property(nonatomic,assign) CGFloat shadowRadius;
@property(nonatomic,assign) CGSize shadowOffset;
@property(nonatomic,strong) UIColor *shadowColor;
@end
@implementation NMInterfaceVisualState @end

static const void *NMVisualStateKey=&NMVisualStateKey;
static NSUInteger appliedCount, restoredCount, refreshedCount;
static NSHashTable<NMInterfaceVisualState *> *trackedStates;
static BOOL refreshScheduled;
static NSUInteger tabGlassCount, playbarGlassCount, tabShadowCount, playbarShadowCount;
static NSUInteger cornerCount, softeningCount;

static NSString *NMRole(NSString *name) {
    NSString *value=name.lowercaseString;
    if([value containsString:@"tabbar"]) return @"tab";
    if([value containsString:@"navigation"]) return @"navigation";
    if([value containsString:@"search"]) return @"search";
    if([value containsString:@"playbar"]) return @"playbar";
    if([value containsString:@"player"]) return @"player";
    if([value containsString:@"playback"]) return @"playback";
    return nil;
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
    return flags;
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
        if (!layer.masksToBounds) layer.masksToBounds=state.masksToBounds;
        return YES;
    }
    if (!had) {
        state.cornerRadius=layer.cornerRadius;
        state.cornerCurve=layer.cornerCurve;
        state.masksToBounds=layer.masksToBounds;
    }
    BOOL changed=NO;
    if (![layer.cornerCurve isEqualToString:kCACornerCurveContinuous]) {
        layer.cornerCurve=kCACornerCurveContinuous;
        changed=YES;
    }
    if (layer.masksToBounds) { layer.masksToBounds=NO; changed=YES; }
    CGFloat target=NMCornerTarget(state.role,CGRectGetHeight(view.bounds));
    if (fabs(layer.cornerRadius-target)>0.01) {
        layer.cornerRadius=target;
        changed=YES;
    }
    state.appliedCornerRadius=layer.cornerRadius;
    return changed;
}

static BOOL NMUpdateShadow(UIView *view, NMInterfaceVisualState *state, BOOL enabled) {
    BOOL had=(state.active & NMVisualShadowMask)!=0;
    if (!enabled && !had) return NO;
    CALayer *layer=view.layer;
    CGColorRef black=UIColor.blackColor.CGColor;
    BOOL hasBlack=layer.shadowColor && CGColorEqualToColor(layer.shadowColor,black);
    CGSize offset=CGSizeMake(0,5.0);
    if (!enabled) {
        if (hasBlack) layer.shadowColor=state.shadowColor.CGColor;
        if (layer.shadowOpacity==0.12f) layer.shadowOpacity=state.shadowOpacity;
        if (layer.shadowRadius==12.0) layer.shadowRadius=state.shadowRadius;
        if (CGSizeEqualToSize(layer.shadowOffset,offset)) layer.shadowOffset=state.shadowOffset;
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
    if (layer.shadowOpacity!=0.12f) { layer.shadowOpacity=0.12f; changed=YES; }
    if (layer.shadowRadius!=12.0) { layer.shadowRadius=12.0; changed=YES; }
    if (!CGSizeEqualToSize(layer.shadowOffset,offset)) { layer.shadowOffset=offset; changed=YES; }
    return changed;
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
        state.overlay=nil;
        overlay=nil;
        changed=YES;
    }
    if (!material) return changed;
    if (!overlay) {
        BOOL soft=(material & NMVisualSoftening)!=0;
        UIBlurEffectStyle style=soft ? UIBlurEffectStyleSystemChromeMaterial : UIBlurEffectStyleSystemMaterial;
        overlay=[[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:style]];
        overlay.userInteractionEnabled=NO;
        overlay.accessibilityElementsHidden=YES;
        overlay.autoresizingMask=UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        overlay.layer.cornerCurve=kCACornerCurveContinuous;
        overlay.clipsToBounds=YES;
        if (soft) overlay.alpha=0.18;
        overlay.frame=view.bounds;
        state.overlay=overlay;
        [view insertSubview:overlay atIndex:0];
        changed=YES;
    }
    if (!CGRectEqualToRect(overlay.frame,view.bounds)) { overlay.frame=view.bounds; changed=YES; }
    if (overlay.layer.cornerRadius!=view.layer.cornerRadius) {
        overlay.layer.cornerRadius=view.layer.cornerRadius;
        changed=YES;
    }
    return changed;
}

static void NMUpdateEffects(UIView *view, NMInterfaceVisualState *state, NMVisualEffects next) {
    if (state.updating) return;
    state.updating=YES;
    @try {
        NMVisualEffects previous=state.active;
        BOOL changed=NMUpdateCorners(view,state,(next & NMVisualCorners)!=0);
        changed|=NMUpdateShadow(view,state,(next & NMVisualShadowMask)!=0);
        changed|=NMUpdateOverlay(view,state,next);
        NMVisualEffects started=next & ~previous;
        if (started & NMVisualTabGlass) tabGlassCount++;
        if (started & NMVisualPlaybarGlass) playbarGlassCount++;
        if (started & NMVisualTabShadow) tabShadowCount++;
        if (started & NMVisualPlaybarShadow) playbarShadowCount++;
        if (started & NMVisualCorners) cornerCount++;
        if (started & NMVisualSoftening) softeningCount++;
        if (!previous && next) appliedCount++;
        else if (previous && !next) restoredCount++;
        else if (changed || previous!=next) refreshedCount++;
        state.active=next;
    } @finally {
        state.updating=NO;
    }
}

void NMInterfaceVisualAdapterRestore(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    NMInterfaceVisualState *state=objc_getAssociatedObject(view,NMVisualStateKey);
    if (!state || state.updating) return;
    NMUpdateEffects(view,state,NMVisualNone);
    [trackedStates removeObject:state];
    objc_setAssociatedObject(view,NMVisualStateKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void NMReconcileVisualState(UIView *view, NMInterfaceVisualState *state) {
    if (state.updating) return;
    NSString *name=NSStringFromClass(view.class);
    NSString *role=view.window ? NMRole(name) : nil;
    NMVisualEffects requested=NMRequestedEffects(role);
    BOOL approved=requested!=NMVisualNone && NMInterfaceVerificationIsApproved(name,role);
    if (!approved || (state && ![state.role isEqualToString:role])) {
        if (state) NMInterfaceVisualAdapterRestore(view);
        return;
    }
    if (!state) {
        state=[NMInterfaceVisualState new];
        state.role=role;
        state.view=view;
        objc_setAssociatedObject(view,NMVisualStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!trackedStates) trackedStates=[NSHashTable weakObjectsHashTable];
        [trackedStates addObject:state];
    }
    CGRect bounds=view.bounds;
    NMVisualEffects plan=NMVisualPlan(role,requested,approved,bounds.size.width,bounds.size.height);
    NMUpdateEffects(view,state,plan);
}

void NMInterfaceVisualAdapterApply(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    NMReconcileVisualState(view,objc_getAssociatedObject(view,NMVisualStateKey));
}

void NMInterfaceVisualAdapterRefresh(UIView *view) {
    if (!view || !NSThread.isMainThread) return;
    NMInterfaceVisualState *state=objc_getAssociatedObject(view,NMVisualStateKey);
    if (state) NMReconcileVisualState(view,state);
}

void NMInterfaceVisualAdapterSettingsChanged(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ NMInterfaceVisualAdapterSettingsChanged(); });
        return;
    }
    if (refreshScheduled || !trackedStates.count) return;
    refreshScheduled=YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        refreshScheduled=NO;
        // A test switch, import or rollback may edit many values in one turn.
        // Use final preferences, and never enumerate unrelated UI.
        for (NMInterfaceVisualState *state in trackedStates.allObjects) {
            UIView *view=state.view;
            if (view && objc_getAssociatedObject(view,NMVisualStateKey)==state)
                NMInterfaceVisualAdapterRefresh(view);
        }
    });
}

NSDictionary *NMInterfaceVisualAdapterSnapshot(void) {
    BOOL tabGlass=NMPreferenceBool(NMPreferenceInterfaceTabGlass,NO);
    BOOL playbarGlass=NMPreferenceBool(NMPreferenceInterfacePlaybarGlass,NO);
    BOOL tabShadow=NMPreferenceBool(NMPreferenceInterfaceTabShadow,NO);
    BOOL playbarShadow=NMPreferenceBool(NMPreferenceInterfacePlaybarShadow,NO);
    return @{
        @"applied":@(appliedCount), @"restored":@(restoredCount), @"refreshed":@(refreshedCount),
        @"enabled":@(NMPreferenceBool(NMPreferenceInterfaceVerifiedVisualAdapter,NO)),
        @"policy":@"approved-role-isolated",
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
