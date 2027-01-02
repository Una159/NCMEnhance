#import "NMExperienceSuppressionEngine.h"
#import "NMExperienceSurfacePolicy.h"
#import "NMExperienceSuppressionStats.h"
#import "NMEventStore.h"
#import <objc/runtime.h>

@interface NMExperienceSuppressionState:NSObject
@property(nonatomic,assign) BOOL hidden;
@property(nonatomic,assign) BOOL userInteractionEnabled;
@property(nonatomic,assign) CGFloat alpha;
@property(nonatomic,copy) NSString *module;
@end
@implementation NMExperienceSuppressionState @end

static const void *NMSuppressionStateKey=&NMSuppressionStateKey;

// UIStackView owns arranged-view spacing. Invalidate its layout after a
// visibility change; never zero arbitrary host constraints or cell heights.
static void NMInvalidateArrangedVisibility(UIView *view) {
    UIStackView *stack=[view.superview isKindOfClass:UIStackView.class] ? (UIStackView *)view.superview : nil;
    if (!stack || ![stack.arrangedSubviews containsObject:view]) return;
    [stack setNeedsLayout];
    [stack.superview setNeedsLayout];
}

@interface NMExperienceSuppressionEngine()
@property(nonatomic,strong) dispatch_queue_t queue;
@property(nonatomic,strong) NSMutableDictionary *phaseCounts;
@property(nonatomic,strong) NSHashTable<UIView *> *suppressedViews;
@property(nonatomic,assign) NSUInteger duplicateSkips;
@property(nonatomic,assign) NSUInteger protectedSkips;
@property(nonatomic,assign) NSUInteger reassertions;
@property(nonatomic,assign) NSUInteger restorations;
@end

@implementation NMExperienceSuppressionEngine
+ (instancetype)sharedEngine {
    static NMExperienceSuppressionEngine *engine;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        engine=[self new];
        engine.queue=dispatch_queue_create("com.una159.ncmenhance.suppression",DISPATCH_QUEUE_SERIAL);
        engine.phaseCounts=[NSMutableDictionary dictionary];
        engine.suppressedViews=[NSHashTable weakObjectsHashTable];
    });
    return engine;
}
- (BOOL)isSuppressedView:(UIView *)view {
    return view && objc_getAssociatedObject(view,NMSuppressionStateKey)!=nil;
}
- (BOOL)suppressKnownAdView:(UIView *)view module:(NSString *)module allowlist:(NSSet *)allowlist phase:(NMSuppressionLifecyclePhase)phase {
    if(!view)return NO;
    NSString *name=NSStringFromClass(view.class);
    if(![allowlist containsObject:name])return NO;
    NMExperienceSuppressionState *state=objc_getAssociatedObject(view,NMSuppressionStateKey);
    BOOL firstApplication=(state==nil);
    if(!state){
        state=[NMExperienceSuppressionState new]; state.hidden=view.hidden; state.userInteractionEnabled=view.userInteractionEnabled; state.alpha=view.alpha; state.module=module?:@"unknown";
        objc_setAssociatedObject(view,NMSuppressionStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self.suppressedViews addObject:view];
        NMRecordExperienceSuppression(module,name);
    }
    if (!view.hidden) { view.hidden=YES; NMInvalidateArrangedVisibility(view); }
    if (view.userInteractionEnabled) view.userInteractionEnabled=NO;
    if (view.alpha!=0.0) view.alpha=0.0;
    if (firstApplication) {
        BOOL confirmed=view.hidden && view.alpha==0.0 && !view.userInteractionEnabled;
        NMCountAdOutcome(module,name,!confirmed ? @"failed" :
            (state.hidden || state.alpha==0.0) ? @"already" : @"hidden");
    }
    NSString *key=[NSString stringWithFormat:@"%@:zero:%lu",module?:@"unknown",(unsigned long)phase];
    dispatch_async(self.queue,^{self.phaseCounts[key]=@([self.phaseCounts[key] unsignedIntegerValue]+1);});
    return YES;
}
- (BOOL)suppressView:(UIView *)view module:(NSString *)module allowlist:(NSSet *)allowlist phase:(NMSuppressionLifecyclePhase)phase {
    if(!view||!view.window)return NO;
    NSString *name=NSStringFromClass(view.class);
    if(![allowlist containsObject:name])return NO;
    NMExperienceSurfaceDecision *decision=NMEvaluateExperienceSurfaceClass(name);
    if(!decision.suppress){
        dispatch_async(self.queue,^{self.protectedSkips++;});
        NMRecordExperienceSurfaceDecision(decision);
        return NO;
    }
    NMExperienceSuppressionState *state=objc_getAssociatedObject(view,NMSuppressionStateKey);
    if(state){
        dispatch_async(self.queue,^{self.duplicateSkips++;});
        return YES;
    }
    state=[NMExperienceSuppressionState new];
    state.hidden=view.hidden;
    state.userInteractionEnabled=view.userInteractionEnabled;
    state.alpha=view.alpha;
    state.module=module?:@"unknown";
    objc_setAssociatedObject(view,NMSuppressionStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self.suppressedViews addObject:view];
    view.hidden=YES;
    NMInvalidateArrangedVisibility(view);
    view.userInteractionEnabled=NO;
    view.alpha=0.0;
    NMRecordExperienceSuppression(module,name);
    NMRecordExperienceSurfaceDecision(decision);
    NSString *key=[NSString stringWithFormat:@"%@:%lu",module?:@"unknown",(unsigned long)phase];
    dispatch_async(self.queue,^{self.phaseCounts[key]=@([self.phaseCounts[key] unsignedIntegerValue]+1);});
    NMEventRecord(NMEventLevelInfo,@"experience.lifecycle",@"surface suppression applied",@{@"module":module?:@"",@"class":name?:@"",@"phase":@(phase)});
    return YES;
}
- (void)reassertKnownAdSuppressionForView:(UIView *)view module:(NSString *)module allowlist:(NSSet *)allowlist phase:(NMSuppressionLifecyclePhase)phase {
    if(!view)return;
    NSString *name=NSStringFromClass(view.class);
    if(![allowlist containsObject:name])return;
    NMExperienceSuppressionState *state=objc_getAssociatedObject(view,NMSuppressionStateKey);
    if(!state){[self suppressKnownAdView:view module:module allowlist:allowlist phase:phase];return;}
    BOOL changed=!view.hidden || view.userInteractionEnabled || view.alpha!=0.0;
    if (!view.hidden) { view.hidden=YES; NMInvalidateArrangedVisibility(view); }
    if (view.userInteractionEnabled) view.userInteractionEnabled=NO;
    if (view.alpha!=0.0) view.alpha=0.0;
    if(changed)dispatch_async(self.queue,^{self.reassertions++;});
}
- (void)reassertSuppressionForView:(UIView *)view module:(NSString *)module allowlist:(NSSet *)allowlist phase:(NMSuppressionLifecyclePhase)phase {
    if(!view||!view.window)return;
    NMExperienceSuppressionState *state=objc_getAssociatedObject(view,NMSuppressionStateKey);
    if(state){
        if (!view.hidden) { view.hidden=YES; NMInvalidateArrangedVisibility(view); }
        view.userInteractionEnabled=NO;
        view.alpha=0.0;
        dispatch_async(self.queue,^{self.reassertions++;});
        return;
    }
    NSString *name=NSStringFromClass(view.class);
    if([allowlist containsObject:name])[self suppressView:view module:module allowlist:allowlist phase:phase];
}
- (void)restoreViewIfSuppressed:(UIView *)view {
    if(!view)return;
    NMExperienceSuppressionState *state=objc_getAssociatedObject(view,NMSuppressionStateKey);
    if(!state)return;
    // Clear tracking first so callbacks triggered by restoring properties
    // cannot re-enter restoration for the same view.
    objc_setAssociatedObject(view,NMSuppressionStateKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self.suppressedViews removeObject:view];
    if (view.hidden!=state.hidden) { view.hidden=state.hidden; NMInvalidateArrangedVisibility(view); }
    view.userInteractionEnabled=state.userInteractionEnabled;
    view.alpha=state.alpha;
    dispatch_async(self.queue,^{self.restorations++;});
}
- (void)restoreViewsForModule:(NSString *)module {
    if (!module.length) return;
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self restoreViewsForModule:module]; });
        return;
    }
    // Copy the weak table before restoration removes entries.
    for (UIView *view in self.suppressedViews.allObjects) {
        NMExperienceSuppressionState *state=objc_getAssociatedObject(view,NMSuppressionStateKey);
        if ([state.module isEqualToString:module]) [self restoreViewIfSuppressed:view];
    }
}
- (NSDictionary *)snapshot {
    __block NSDictionary *snapshot;
    dispatch_sync(self.queue,^{
        snapshot=@{
            @"phaseCounts":[self.phaseCounts copy],
            @"duplicateSkips":@(self.duplicateSkips),
            @"protectedSkips":@(self.protectedSkips),
            @"reassertions":@(self.reassertions),
            @"restorations":@(self.restorations),
            @"reversible":@YES
        };
    });
    return snapshot;
}
@end
