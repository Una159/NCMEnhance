#import "NMExperienceFastPath.h"
#import "NMInternalAdFilter.h"
#import "NMPopupSuppression.h"
#import <objc/runtime.h>

static const void *NMFastSurfaceKindKey=&NMFastSurfaceKindKey;

NMExperienceFastSurfaceKind NMExperienceFastClassifyView(UIView *view){
    if(!view)return NMExperienceFastSurfaceKindNone;
    NSNumber *cached=objc_getAssociatedObject(view,NMFastSurfaceKindKey);
    if(cached)return (NMExperienceFastSurfaceKind)cached.unsignedIntegerValue;
    NMExperienceFastSurfaceKind kind=NMExperienceFastSurfaceKindNone;
    if(NMInternalAdFilterTracksView(view))kind=NMExperienceFastSurfaceKindInternalAd;
    else if(NMPopupSuppressionTracksView(view))kind=NMExperienceFastSurfaceKindPopup;
    objc_setAssociatedObject(view,NMFastSurfaceKindKey,@(kind),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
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
