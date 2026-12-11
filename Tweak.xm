#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "Sources/Core/NMDiagnostics.h"
#import "Sources/Core/NMRuntimeScanner.h"
#import "Sources/Features/NMLaunchAd.h"
#import "Sources/Features/NMSidebarEntry.h"
#include <stdlib.h>


%group NMMenuEntry
%hook UIViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    NMSidebarInspectController(self);
}
%end
%end

%group NMLaunchSkip
%hook NMLaunchAdSubBaseView
- (void)layoutSubviews {
    %orig;
    NMLaunchAdHandleView((UIView *)self);
}
%end
%end

%ctor {
    @autoreleasepool {
        NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier;
        if (![bundleIdentifier isEqualToString:@"com.netease.cloudmusic"]) {
            return;
        }

        NSDictionary *info = NSBundle.mainBundle.infoDictionary ?: @{};
        NSString *shortVersion = [info[@"CFBundleShortVersionString"] description] ?: @"unknown";
        NSString *buildVersion = [info[@"CFBundleVersion"] description] ?: @"unknown";

        NSArray<NSString *> *candidateClasses = @[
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

        NSMutableArray<NSString *> *present = [NSMutableArray array];
        NSMutableArray<NSString *> *missing = [NSMutableArray array];
        for (NSString *name in candidateClasses) {
            [(NSClassFromString(name) ? present : missing) addObject:name];
        }

        NMDiagnosticLog(@"diagnostic log=%@", [NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-diagnostic.log"]);
        NMDiagnosticLog(@"loaded in %@ %@ (%@)", bundleIdentifier, shortVersion, buildVersion);
        NMDiagnosticLog(@"host class probe present=%@ missing=%@", present, missing);
        %init(NMMenuEntry);
        if (NMLaunchAdCanInstall()) {
            %init(NMLaunchSkip);
            NMDiagnosticLog(@"verified launch skip hook installed");
        } else {
            NMDiagnosticLog(@"launch skip unavailable; diagnostic fallback");
        }
        NMScanAdClasses(@"startup");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            @autoreleasepool { NMScanAdClasses(@"delayed"); }
        });
    }
}
