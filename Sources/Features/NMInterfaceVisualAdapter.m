#import "NMInterfaceVisualAdapter.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMInterfaceVerificationStore.h"
#import <objc/runtime.h>

@interface NMInterfaceVisualState : NSObject
@property(nonatomic,assign) CGFloat cornerRadius;
@property(nonatomic,copy) CALayerCornerCurve cornerCurve;
@property(nonatomic,assign) BOOL masksToBounds;
@property(nonatomic,copy) NSString *role;
@property(nonatomic,copy) NSString *runtimeClass;
@property(nonatomic,assign) CGFloat lastHeight;
@property(nonatomic,assign) CGFloat appliedCornerRadius;
@property(nonatomic,assign) float shadowOpacity;
@property(nonatomic,assign) CGFloat shadowRadius;
@property(nonatomic,assign) CGSize shadowOffset;
@property(nonatomic,strong) UIColor *shadowColor;
@end
@implementation NMInterfaceVisualState @end

static const void *NMVisualStateKey=&NMVisualStateKey;
static const void *NMGlassViewKey=&NMGlassViewKey;
static const void *NMPlayerSofteningViewKey=&NMPlayerSofteningViewKey;
static NSUInteger appliedCount, restoredCount, refreshedCount;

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

static BOOL NMVisualAdapterApproved(UIView *view, NSString **roleOut) {
    if(!view || !view.window) return NO;
    if(!NMPreferenceBool(NMPreferenceInterfaceVerifiedVisualAdapter,NO) &&
       !NMPreferenceBool(NMPreferenceInterfaceGlassSurface,NO) &&
       !NMPreferenceBool(NMPreferenceInterfaceFloatingShadow,NO) &&
       !NMPreferenceBool(NMPreferenceInterfacePlayerSoftening,NO)) return NO;
    NSString *name=NSStringFromClass(view.class);
    NSString *role=NMRole(name);
    if(!role || !NMInterfaceVerificationIsApproved(name,role)) return NO;
    if(roleOut) *roleOut=role;
    return YES;
}

static void NMApplyGlassIfNeeded(UIView *view, NSString *role) {
    BOOL eligible=[role isEqualToString:@"tab"] || [role isEqualToString:@"playbar"] || [role isEqualToString:@"search"] || [role isEqualToString:@"navigation"] || [role isEqualToString:@"player"] || [role isEqualToString:@"playback"];
    BOOL enabled=NMPreferenceBool(NMPreferenceInterfaceGlassSurface,YES);
    UIVisualEffectView *glass=objc_getAssociatedObject(view,NMGlassViewKey);
    CGFloat minHeight=[role isEqualToString:@"search"]?32.0:([role isEqualToString:@"navigation"]?40.0:(([role isEqualToString:@"player"]||[role isEqualToString:@"playback"])?140.0:36.0));
    CGFloat minWidth=[role isEqualToString:@"search"]?180.0:([role isEqualToString:@"navigation"]?220.0:(([role isEqualToString:@"player"]||[role isEqualToString:@"playback"])?220.0:120.0));
    if(!eligible || !enabled || CGRectGetHeight(view.bounds)<minHeight || CGRectGetWidth(view.bounds)<minWidth){
        if(glass){[glass removeFromSuperview];objc_setAssociatedObject(view,NMGlassViewKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
        return;
    }
    if(!glass){
        UIBlurEffectStyle style=([role isEqualToString:@"search"]||[role isEqualToString:@"navigation"])?UIBlurEffectStyleSystemThinMaterial:(([role isEqualToString:@"player"]||[role isEqualToString:@"playback"])?UIBlurEffectStyleSystemUltraThinMaterial:UIBlurEffectStyleSystemMaterial);
        UIBlurEffect *effect=[UIBlurEffect effectWithStyle:style];
        glass=[[UIVisualEffectView alloc] initWithEffect:effect];
        glass.userInteractionEnabled=NO;
        glass.frame=view.bounds;
        glass.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        glass.layer.cornerCurve=kCACornerCurveContinuous;
        glass.clipsToBounds=YES;
        [view insertSubview:glass atIndex:0];
        objc_setAssociatedObject(view,NMGlassViewKey,glass,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    glass.frame=view.bounds;
    glass.layer.cornerRadius=view.layer.cornerRadius;
}

static void NMApplyPlayerSofteningIfNeeded(UIView *view, NSString *role) {
    BOOL eligible=[role isEqualToString:@"player"] || [role isEqualToString:@"playback"];
    BOOL enabled=NMPreferenceBool(NMPreferenceInterfacePlayerSoftening,YES);
    UIVisualEffectView *soft=objc_getAssociatedObject(view,NMPlayerSofteningViewKey);
    if(!eligible || !enabled || objc_getAssociatedObject(view,NMGlassViewKey)!=nil || CGRectGetWidth(view.bounds)<220.0 || CGRectGetHeight(view.bounds)<140.0){
        if(soft){[soft removeFromSuperview];objc_setAssociatedObject(view,NMPlayerSofteningViewKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
        return;
    }
    if(!soft){
        UIBlurEffect *effect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
        soft=[[UIVisualEffectView alloc] initWithEffect:effect];
        soft.userInteractionEnabled=NO;
        soft.alpha=0.18;
        soft.frame=view.bounds;
        soft.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        [view insertSubview:soft atIndex:0];
        objc_setAssociatedObject(view,NMPlayerSofteningViewKey,soft,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    soft.frame=view.bounds;
    soft.layer.cornerRadius=view.layer.cornerRadius;
    soft.layer.cornerCurve=kCACornerCurveContinuous;
    soft.clipsToBounds=YES;
}

static void NMApplyFloatingShadowIfNeeded(UIView *view, NSString *role) {
    BOOL eligible=[role isEqualToString:@"tab"] || [role isEqualToString:@"playbar"];
    BOOL enabled=NMPreferenceBool(NMPreferenceInterfaceFloatingShadow,YES);
    if(!eligible || !enabled){
        NMInterfaceVisualState *state=objc_getAssociatedObject(view,NMVisualStateKey);
        if(state){
            view.layer.shadowOpacity=state.shadowOpacity;
            view.layer.shadowRadius=state.shadowRadius;
            view.layer.shadowOffset=state.shadowOffset;
            view.layer.shadowColor=state.shadowColor.CGColor;
        }
        return;
    }
    view.layer.shadowColor=UIColor.blackColor.CGColor;
    view.layer.shadowOpacity=0.12f;
    view.layer.shadowRadius=12.0;
    view.layer.shadowOffset=CGSizeMake(0,5.0);
}

static BOOL NMApplyApprovedStyleIfNeeded(UIView *view, NMInterfaceVisualState *state) {
    BOOL changed=NO;
    if(NMPreferenceBool(NMPreferenceInterfaceVerifiedVisualAdapter,NO)) {
    if(![view.layer.cornerCurve isEqualToString:kCACornerCurveContinuous]){view.layer.cornerCurve=kCACornerCurveContinuous;changed=YES;}
    if(view.layer.masksToBounds){view.layer.masksToBounds=NO;changed=YES;}
    CGFloat height=CGRectGetHeight(view.bounds);
    CGFloat target=0.0;
    if([state.role isEqualToString:@"tab"] || [state.role isEqualToString:@"playbar"]) target=MIN(20.0,MAX(12.0,height*0.24));
    else if([state.role isEqualToString:@"search"]) target=MIN(16.0,MAX(10.0,height*0.28));
    else if([state.role isEqualToString:@"player"] || [state.role isEqualToString:@"playback"]) target=MIN(18.0,MAX(12.0,height*0.10));
    else if([state.role isEqualToString:@"navigation"]) target=MIN(14.0,MAX(8.0,height*0.10));
    if(target>0.0 && fabs(view.layer.cornerRadius-target)>0.01){view.layer.cornerRadius=target;changed=YES;}
    state.lastHeight=height; state.appliedCornerRadius=target;
    } else {
        view.layer.cornerRadius=state.cornerRadius;
        view.layer.cornerCurve=state.cornerCurve;
        view.layer.masksToBounds=state.masksToBounds;
    }
    NMApplyGlassIfNeeded(view,state.role);
    NMApplyPlayerSofteningIfNeeded(view,state.role);
    NMApplyFloatingShadowIfNeeded(view,state.role);
    return changed;
}

void NMInterfaceVisualAdapterRestore(UIView *view) {
    if(!view) return;
    NMInterfaceVisualState *state=objc_getAssociatedObject(view,NMVisualStateKey);
    if(!state) return;
    view.layer.cornerRadius=state.cornerRadius;
    view.layer.cornerCurve=state.cornerCurve;
    view.layer.masksToBounds=state.masksToBounds;
    view.layer.shadowOpacity=state.shadowOpacity;
    view.layer.shadowRadius=state.shadowRadius;
    view.layer.shadowOffset=state.shadowOffset;
    view.layer.shadowColor=state.shadowColor.CGColor;
    UIVisualEffectView *glass=objc_getAssociatedObject(view,NMGlassViewKey);
    if(glass){[glass removeFromSuperview];objc_setAssociatedObject(view,NMGlassViewKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
    UIVisualEffectView *soft=objc_getAssociatedObject(view,NMPlayerSofteningViewKey);
    if(soft){[soft removeFromSuperview];objc_setAssociatedObject(view,NMPlayerSofteningViewKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
    objc_setAssociatedObject(view,NMVisualStateKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    restoredCount++;
}

void NMInterfaceVisualAdapterApply(UIView *view) {
    NSString *role=nil;
    if(!NMVisualAdapterApproved(view,&role)) {
        NMInterfaceVisualAdapterRestore(view);
        return;
    }
    NMInterfaceVisualState *state=objc_getAssociatedObject(view,NMVisualStateKey);
    if(!state) {
        state=[NMInterfaceVisualState new];
        state.cornerRadius=view.layer.cornerRadius;
        state.cornerCurve=view.layer.cornerCurve;
        state.masksToBounds=view.layer.masksToBounds;
        state.shadowOpacity=view.layer.shadowOpacity;
        state.shadowRadius=view.layer.shadowRadius;
        state.shadowOffset=view.layer.shadowOffset;
        state.shadowColor=view.layer.shadowColor ? [UIColor colorWithCGColor:view.layer.shadowColor] : nil;
        state.role=role;
        state.runtimeClass=NSStringFromClass(view.class);
        objc_setAssociatedObject(view,NMVisualStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        appliedCount++;
    }
    NMApplyApprovedStyleIfNeeded(view,state);
}

void NMInterfaceVisualAdapterRefresh(UIView *view) {
    if(!view) return;
    NMInterfaceVisualState *state=objc_getAssociatedObject(view,NMVisualStateKey);
    if(!state) return;
    NSString *role=nil;
    if(!NMVisualAdapterApproved(view,&role)) {
        NMInterfaceVisualAdapterRestore(view);
        return;
    }
    if(NMApplyApprovedStyleIfNeeded(view,state))refreshedCount++;
}

NSDictionary *NMInterfaceVisualAdapterSnapshot(void) {
    return @{
        @"applied":@(appliedCount),
        @"restored":@(restoredCount),
        @"refreshed":@(refreshedCount),
        @"enabled":@(NMPreferenceBool(NMPreferenceInterfaceVerifiedVisualAdapter,YES)),
        @"policy":@"role-matched-reversible",
        @"glassEnabled":@(NMPreferenceBool(NMPreferenceInterfaceGlassSurface,YES)),
        @"floatingShadowEnabled":@(NMPreferenceBool(NMPreferenceInterfaceFloatingShadow,YES)),
        @"playerSofteningEnabled":@(NMPreferenceBool(NMPreferenceInterfacePlayerSoftening,YES)),
        @"reversible":@YES
    };
}
