#import <UIKit/UIKit.h>
#ifdef __cplusplus
extern "C" {
#endif
NSString *NMAdSurfacePreferenceForClass(NSString *name);
void NMInternalAdFilterHandleView(UIView *view);
void NMInternalAdFilterReassertView(UIView *view);
BOOL NMInternalAdFilterTracksView(UIView *view);
#ifdef __cplusplus
}
#endif
