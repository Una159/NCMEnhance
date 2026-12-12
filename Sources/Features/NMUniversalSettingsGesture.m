#import "NMUniversalSettingsGesture.h"
#import "NMSettingsEntry.h"
#import "../Core/NMEventStore.h"
#import <objc/runtime.h>

static const void *NMUniversalGestureKey=&NMUniversalGestureKey;
static NSUInteger NMGestureInstallCount=0;
static NSUInteger NMGestureOpenCount=0;

@interface NMUniversalSettingsGestureTarget : NSObject
@property(nonatomic,weak) UIViewController *host;
- (void)handle:(UILongPressGestureRecognizer *)gesture;
@end

@implementation NMUniversalSettingsGestureTarget
- (void)handle:(UILongPressGestureRecognizer *)gesture {
    if(gesture.state!=UIGestureRecognizerStateBegan)return;
    UIViewController *host=self.host;
    if(!host || !host.view.window)return;
    NMGestureOpenCount++;
    NMEventRecord(NMEventLevelInfo,@"settings.entry",@"universal two-finger entry opened",
                  @{@"host":NSStringFromClass(host.class)?:@""});
    NMSettingsEntryOpen(host);
}
@end

void NMUniversalSettingsGestureInstall(UIViewController *host) {
    if(!host || !host.viewIfLoaded.window)return;
    UIView *view=host.view;
    if(objc_getAssociatedObject(view,NMUniversalGestureKey))return;

    NMUniversalSettingsGestureTarget *target=[NMUniversalSettingsGestureTarget new];
    target.host=host;
    UILongPressGestureRecognizer *gesture=[[UILongPressGestureRecognizer alloc] initWithTarget:target action:@selector(handle:)];
    gesture.minimumNumberOfTouches=2;
    gesture.maximumNumberOfTouches=2;
    gesture.minimumPressDuration=0.65;
    gesture.cancelsTouchesInView=NO;
    [view addGestureRecognizer:gesture];

    objc_setAssociatedObject(view,NMUniversalGestureKey,target,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NMGestureInstallCount++;
}

NSDictionary *NMUniversalSettingsGestureSnapshot(void) {
    return @{@"installed":@(NMGestureInstallCount),@"opened":@(NMGestureOpenCount),
             @"gesture":@"two-finger-long-press",@"minimumPressDuration":@0.65};
}
