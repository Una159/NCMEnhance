#import "../Core/NMExperienceSuppressionStats.h"
#import "NMLaunchAd.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMPreferences.h"
#import <objc/runtime.h>
#import <objc/message.h>
#include <string.h>

static char kLaunchState;
static char kLaunchRetryPending;
static char kOriginalHidden;
static char kOriginalAlpha;
static char kOriginalInteraction;

typedef NS_ENUM(NSUInteger,NMLaunchAdState){NMLaunchAdStateNone=0,NMLaunchAdStateVisuallySuppressed=1,NMLaunchAdStateCompleted=2};

static BOOL Match(Class c,SEL s,const char*r,unsigned int n){
    Method m=class_getInstanceMethod(c,s);
    if(!m||method_getNumberOfArguments(m)!=n)return NO;
    char t[32]={0}; method_getReturnType(m,t,sizeof(t));
    return strcmp(t,r)==0;
}
static BOOL Enabled(void){return NMPreferenceBool(NMPreferenceAutoSkipLaunchAd,YES);}
static NMLaunchAdState State(UIView *v){return (NMLaunchAdState)[objc_getAssociatedObject(v,&kLaunchState) unsignedIntegerValue];}
static void SetState(UIView *v,NMLaunchAdState state){objc_setAssociatedObject(v,&kLaunchState,@(state),OBJC_ASSOCIATION_RETAIN_NONATOMIC);}

static void SuppressVisualImmediately(UIView *v){
    if(!v||!Enabled()||State(v)>=NMLaunchAdStateVisuallySuppressed)return;
    objc_setAssociatedObject(v,&kOriginalHidden,@(v.hidden),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(v,&kOriginalAlpha,@(v.alpha),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(v,&kOriginalInteraction,@(v.userInteractionEnabled),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    v.hidden=YES;
    v.alpha=0.0;
    v.userInteractionEnabled=NO;
    SetState(v,NMLaunchAdStateVisuallySuppressed);
    NMCountAdOutcome(@"launch_ad",@"launch",v.hidden && v.alpha==0.0 && !v.userInteractionEnabled ?
        @"hidden" : @"failed");
    NMDiagnosticLog(@"launch ad hidden immediately %@",NSStringFromClass(object_getClass(v)));
}

static void TryCompleteSkip(UIView *v,NSUInteger retry){
    if(!v)return;
    if(!NSThread.isMainThread){
        __weak UIView *weakView=v;
        dispatch_async(dispatch_get_main_queue(),^{if(weakView)TryCompleteSkip(weakView,retry);});
        return;
    }
    if (!Enabled()) {
        if (State(v)==NMLaunchAdStateVisuallySuppressed) {
            v.hidden=[objc_getAssociatedObject(v,&kOriginalHidden) boolValue];
            v.alpha=[objc_getAssociatedObject(v,&kOriginalAlpha) doubleValue];
            v.userInteractionEnabled=[objc_getAssociatedObject(v,&kOriginalInteraction) boolValue];
            SetState(v,NMLaunchAdStateNone);
        }
        return;
    }
    if (State(v)==NMLaunchAdStateCompleted)return;
    SuppressVisualImmediately(v);
    Class c=object_getClass(v);
    SEL buttonSelector=NSSelectorFromString(@"topRightSkipBtn");
    SEL delegateSelector=NSSelectorFromString(@"delegate");
    SEL skipSelector=NSSelectorFromString(@"skipAction");
    id(*get)(id,SEL)=(id(*)(id,SEL))objc_msgSend;
    id button=Match(c,buttonSelector,"@",2)?get(v,buttonSelector):nil;
    id delegate=Match(c,delegateSelector,"@",2)?get(v,delegateSelector):nil;
    if(Match(c,skipSelector,"v",2)&&[button isKindOfClass:UIControl.class]&&delegate){
        SetState(v,NMLaunchAdStateCompleted);
        ((void(*)(id,SEL))objc_msgSend)(v,skipSelector);
        NMCountAdOutcome(@"launch_ad",@"launch",@"skip");
        NMDiagnosticLog(@"launch skip invoked %@ retry=%lu",NSStringFromClass(c),(unsigned long)retry);
        return;
    }
    if(retry<32){
        // Multiple layout callbacks may arrive before a retry executes.
        if ([objc_getAssociatedObject(v,&kLaunchRetryPending) boolValue]) return;
        objc_setAssociatedObject(v,&kLaunchRetryPending,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIView *weakView=v;
        NSTimeInterval delay=retry<12?0.004:0.012;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            UIView *strongView=weakView;
            if (!strongView) return;
            objc_setAssociatedObject(strongView,&kLaunchRetryPending,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            TryCompleteSkip(strongView,retry+1);
        });
    }else{
        NMDiagnosticLog(@"launch ad remains visually suppressed; callback unavailable %@",NSStringFromClass(c));
    }
}

BOOL NMLaunchAdCanInstall(void){
    Class c=NSClassFromString(@"NMLaunchAdSubBaseView");
    return c&&[c isSubclassOfClass:UIView.class]&&
        Match(c,@selector(layoutSubviews),"v",2)&&
        Match(c,NSSelectorFromString(@"skipAction"),"v",2)&&
        Match(c,NSSelectorFromString(@"topRightSkipBtn"),"@",2)&&
        Match(c,NSSelectorFromString(@"delegate"),"@",2);
}

void NMLaunchAdHandleView(UIView *v){
    if(!v)return;
    if(NSThread.isMainThread){TryCompleteSkip(v,0);}
    else{__weak UIView *weakView=v;dispatch_async(dispatch_get_main_queue(),^{if(weakView)TryCompleteSkip(weakView,0);});}
}
