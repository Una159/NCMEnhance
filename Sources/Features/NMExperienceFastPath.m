#import "NMExperienceFastPath.h"
#import "NMInternalAdFilter.h"
#import "NMPopupSuppression.h"
#import <objc/runtime.h>

static const void *NMFastSurfaceKindKey=&NMFastSurfaceKindKey;
static NSUInteger classifiedCount,cachedCount,bypassCount,internalAdCount,popupCount;

NMExperienceFastSurfaceKind NMExperienceFastClassifyView(UIView *view){
    if(!view)return NMExperienceFastSurfaceKindNone;
    NSNumber *cached=objc_getAssociatedObject(view,NMFastSurfaceKindKey);
    if(cached){cachedCount++;return (NMExperienceFastSurfaceKind)cached.unsignedIntegerValue;}
    classifiedCount++;
    NMExperienceFastSurfaceKind kind=NMExperienceFastSurfaceKindNone;
    if(NMInternalAdFilterTracksView(view))kind=NMExperienceFastSurfaceKindInternalAd;
    else if(NMPopupSuppressionTracksView(view))kind=NMExperienceFastSurfaceKindPopup;
    objc_setAssociatedObject(view,NMFastSurfaceKindKey,@(kind),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if(kind==NMExperienceFastSurfaceKindInternalAd)internalAdCount++;
    else if(kind==NMExperienceFastSurfaceKindPopup)popupCount++;
    else bypassCount++;
    return kind;
}

void NMExperienceFastHandleView(UIView *view){
    switch(NMExperienceFastClassifyView(view)){
        case NMExperienceFastSurfaceKindInternalAd: NMInternalAdFilterHandleView(view); break;
        case NMExperienceFastSurfaceKindPopup: NMPopupSuppressionHandleView(view); break;
        default: break;
    }
}

void NMExperienceFastReassertView(UIView *view){
    switch(NMExperienceFastClassifyView(view)){
        case NMExperienceFastSurfaceKindInternalAd: NMInternalAdFilterReassertView(view); break;
        case NMExperienceFastSurfaceKindPopup: NMPopupSuppressionReassertView(view); break;
        default: break;
    }
}

NSDictionary *NMExperienceFastPathSnapshot(void){return @{@"classified":@(classifiedCount),@"cached":@(cachedCount),@"bypass":@(bypassCount),@"internalAds":@(internalAdCount),@"popups":@(popupCount),@"policy":@"instance-cached-classification"};}
