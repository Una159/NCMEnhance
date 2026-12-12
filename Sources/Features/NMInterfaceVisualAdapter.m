#import "NMInterfaceVisualAdapter.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMInterfaceVerificationStore.h"
#import <objc/runtime.h>
static const void *NMVisualMarker=&NMVisualMarker;static NSUInteger appliedCount;
static NSString *NMRole(NSString *n){NSString *s=n.lowercaseString;if([s containsString:@"tab"])return @"tab";if([s containsString:@"navigation"])return @"navigation";if([s containsString:@"search"])return @"search";if([s containsString:@"playbar"])return @"playbar";if([s containsString:@"player"])return @"player";return nil;}
void NMInterfaceVisualAdapterApply(UIView *view){if(!view||!view.window||!NMPreferenceBool(NMPreferenceInterfaceVerifiedVisualAdapter,NO))return;NSString *name=NSStringFromClass(view.class),*role=NMRole(name);if(!role||!NMInterfaceVerificationIsApproved(name,role))return;if([objc_getAssociatedObject(view,NMVisualMarker) boolValue])return;objc_setAssociatedObject(view,NMVisualMarker,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);view.layer.cornerCurve=kCACornerCurveContinuous;view.layer.masksToBounds=NO;if([role isEqualToString:@"tab"]||[role isEqualToString:@"playbar"]){view.layer.cornerRadius=MIN(18.0,MAX(10.0,CGRectGetHeight(view.bounds)*0.22));}appliedCount++;}
NSDictionary *NMInterfaceVisualAdapterSnapshot(void){return @{@"applied":@(appliedCount),@"enabled":@(NMPreferenceBool(NMPreferenceInterfaceVerifiedVisualAdapter,NO)),@"policy":@"approved-components-only"};}
