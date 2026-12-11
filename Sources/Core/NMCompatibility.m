#import "NMCompatibility.h"
#import "NMDiagnostics.h"

static NSSet<NSString *> *NMVerifiedClasses(void) {
    static NSSet<NSString *> *classes;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        classes = [NSSet setWithArray:@[@"NMLaunchAdSubBaseView"]];
    });
    return classes;
}

BOOL NMCompatibilityClassAvailable(NSString *className) {
    return className.length > 0 && NSClassFromString(className) != Nil;
}

NMCompatibilityState NMCompatibilityStateForClass(NSString *className) {
    if (!NMCompatibilityClassAvailable(className)) return NMCompatibilityStateUnavailable;
    return [NMVerifiedClasses() containsObject:className] ? NMCompatibilityStateVerified : NMCompatibilityStateObserved;
}

void NMCompatibilityLogSnapshot(void) {
    NSArray<NSString *> *classes = @[
        @"NMLaunchAdSubBaseView",
        @"NMSettingTabViewController",
        @"NMRCTPageViewController",
        @"NMTabBarController",
        @"NMMainViewController",
        @"NMHomeTabbarView",
        @"NMAppDelegate"
    ];
    for (NSString *name in classes) {
        NMCompatibilityState state = NMCompatibilityStateForClass(name);
        NSString *label = state == NMCompatibilityStateVerified ? @"verified" :
                          state == NMCompatibilityStateObserved ? @"observed" : @"unavailable";
        NMDiagnosticLog(@"compatibility class=%@ state=%@", name, label);
    }
}
