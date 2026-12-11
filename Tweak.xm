#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "Sources/Core/NMDiagnostics.h"
#import "Sources/Features/NMLaunchAd.h"
#import "Sources/Features/NMSidebarEntry.h"
#include <stdlib.h>


// Adapted from the supplied NeteaseObserver.m. Inspect class metadata only.
// Avoid the old substring "ad" matching unrelated classes such as Upload.
static BOOL NMAdCandidate(NSString *name) {
    NSString *lower = name.lowercaseString;
    for (NSString *term in @[@"splash", @"banner", @"advert", @"commercial", @"launch", @"adview", @"admanager", @"adservice", @"admodel", @"adloader", @"adrequest", @"adcontroller"]) {
        if ([lower containsString:term]) return YES;
    }
    return [name hasSuffix:@"Ad"] || [name containsString:@"ADView"] ||
           [name containsString:@"AdConfig"] || [name containsString:@"AdSDK"];
}

static void NMScanAdClasses(NSString *phase) {
    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    if (!classes) return;
    NSString *prefix = [NSBundle.mainBundle.bundlePath stringByAppendingString:@"/"];
    NSMutableArray<NSString *> *found = [NSMutableArray array];
    for (unsigned int i = 0; i < count; i++) {
        Class cls = classes[i];
        const char *image = class_getImageName(cls);
        const char *raw = class_getName(cls);
        if (!image || !raw) continue;
        NSString *path = [NSString stringWithUTF8String:image];
        // Host executable and embedded frameworks only; no system-wide class dump.
        if (![path hasPrefix:prefix]) continue;
        NSString *name = [NSString stringWithUTF8String:raw];
        if (NMAdCandidate(name)) [found addObject:name];
    }
    free(classes);
    [found sortUsingSelector:@selector(compare:)];
    NSUInteger limit = MIN((NSUInteger)100, found.count);
    NMDiagnosticLog(@"%@ ad candidate classes: %lu/%lu", phase,
          (unsigned long)limit, (unsigned long)found.count);
    for (NSUInteger i = 0; i < limit; i++) {
        NMDiagnosticLog(@"candidate: %@", found[i]);
    }
}


#import <objc/message.h>
#include <string.h>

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
