#import "NMUniversalSettingsGesture.h"
#import "NMSettingsEntry.h"
#import "../Core/NMEventStore.h"
#import <objc/runtime.h>

static const void *NMUniversalGestureKey=&NMUniversalGestureKey;
static NSUInteger NMGestureInstallCount=0;
static NSUInteger NMGestureOpenCount=0;

static UIViewController *NMTopController(UIViewController *controller){
    if(!controller)return nil;
    if(controller.presentedViewController)return NMTopController(controller.presentedViewController);
    if([controller isKindOfClass:UINavigationController.class])return NMTopController(((UINavigationController *)controller).visibleViewController);
    if([controller isKindOfClass:UITabBarController.class])return NMTopController(((UITabBarController *)controller).selectedViewController);
    return controller;
}

@interface NMUniversalSettingsGestureTarget : NSObject
@property(nonatomic,weak) UIWindow *window;
- (void)handle:(UILongPressGestureRecognizer *)gesture;
@end

@implementation NMUniversalSettingsGestureTarget
- (void)handle:(UILongPressGestureRecognizer *)gesture {
    if(gesture.state!=UIGestureRecognizerStateBegan)return;
    UIWindow *window=self.window;
    UIViewController *host=NMTopController(window.rootViewController);
    if(!window || !host || !host.view.window)return;
    NMGestureOpenCount++;
    NMEventRecord(NMEventLevelInfo,@"settings.entry",@"universal two-finger entry opened",
                  @{@"host":NSStringFromClass(host.class)?:@""});
    NMSettingsEntryOpen(host);
}
@end

void NMUniversalSettingsGestureInstallWindow(UIWindow *window){
    if(!window || objc_getAssociatedObject(window,NMUniversalGestureKey))return;
    NMUniversalSettingsGestureTarget *target=[NMUniversalSettingsGestureTarget new];
    target.window=window;
    UILongPressGestureRecognizer *gesture=[[UILongPressGestureRecognizer alloc] initWithTarget:target action:@selector(handle:)];
    gesture.numberOfTouchesRequired=2;
    gesture.minimumPressDuration=0.65;
    gesture.cancelsTouchesInView=NO;
    [window addGestureRecognizer:gesture];
    objc_setAssociatedObject(window,NMUniversalGestureKey,target,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NMGestureInstallCount++;
}

void NMUniversalSettingsGestureInstall(UIViewController *host) {
    if(!host || !host.viewIfLoaded.window)return;
    NMUniversalSettingsGestureInstallWindow(host.viewIfLoaded.window);
}

NSDictionary *NMUniversalSettingsGestureSnapshot(void) {
    return @{@"installed":@(NMGestureInstallCount),@"opened":@(NMGestureOpenCount),
             @"scope":@"window",@"gesture":@"two-finger-long-press",@"minimumPressDuration":@0.65};
}
