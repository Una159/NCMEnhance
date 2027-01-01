#import "NMUniversalSettingsGesture.h"

// The legacy two-finger long-press entry is retired. Keep the existing
// symbols as inert compatibility shims, so no other navigation entry changes.
void NMUniversalSettingsGestureInstallWindow(__unused UIWindow *window) {}
void NMUniversalSettingsGestureInstall(__unused UIViewController *host) {}

NSDictionary *NMUniversalSettingsGestureSnapshot(void) {
    return @{@"installed":@0, @"opened":@0, @"scope":@"none",
             @"gesture":@"disabled", @"minimumPressDuration":@0};
}
