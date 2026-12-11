#import "NMHostEnvironment.h"
#import "NMDiagnostics.h"

BOOL NMHostIsSupported(void) {
    return [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.netease.cloudmusic"];
}

void NMLogHostEnvironment(void) {
    NSDictionary *info = NSBundle.mainBundle.infoDictionary ?: @{};
    NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"unknown";
    NSString *version = [info[@"CFBundleShortVersionString"] description] ?: @"unknown";
    NSString *build = [info[@"CFBundleVersion"] description] ?: @"unknown";
    NSArray<NSString *> *candidates = @[
        @"NMSettingTabViewController",
        @"_TtC6BNUser16SettingFrameView",
        @"_TtC6BNUser18BNSettingFrameView",
        @"_TtC6BNUser16SettingArrowCell",
        @"_TtC6BNUser21SettingViewController",
        @"_TtC6BNUser9MeNaviBar",
        @"NMRCTPageViewController",
        @"NMTabBarController",
        @"NMMainViewController",
        @"NMHomeTabbarView",
        @"NMAppDelegate"
    ];
    NSMutableArray *present = [NSMutableArray array];
    NSMutableArray *missing = [NSMutableArray array];
    for (NSString *name in candidates) [(NSClassFromString(name) ? present : missing) addObject:name];
    NMDiagnosticLog(@"loaded in %@ %@ (%@)", bundleID, version, build);
    NMDiagnosticLog(@"host class probe present=%@ missing=%@", present, missing);
}
