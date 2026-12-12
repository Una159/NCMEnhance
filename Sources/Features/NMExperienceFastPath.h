#import <UIKit/UIKit.h>
typedef NS_ENUM(NSUInteger,NMExperienceFastSurfaceKind){
    NMExperienceFastSurfaceKindNone=0,
    NMExperienceFastSurfaceKindInternalAd,
    NMExperienceFastSurfaceKindPopup
};
#ifdef __cplusplus
extern "C" {
#endif
NMExperienceFastSurfaceKind NMExperienceFastClassifyView(UIView *view);
void NMExperienceFastHandleView(UIView *view);
void NMExperienceFastReassertView(UIView *view);
NSDictionary *NMExperienceFastPathSnapshot(void);
#ifdef __cplusplus
}
#endif
