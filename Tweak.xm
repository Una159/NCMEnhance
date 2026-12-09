#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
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
    NSLog(@"[NeteaseCloudMusicTweak] %@ ad candidate classes: %lu/%lu", phase,
          (unsigned long)limit, (unsigned long)found.count);
    for (NSUInteger i = 0; i < limit; i++) {
        NSLog(@"[NeteaseCloudMusicTweak] candidate: %@", found[i]);
    }
}

// This reconstruction deliberately performs diagnostics only.
// Hooks stay disabled until each target selector and type encoding is verified.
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

        NSLog(@"[NeteaseCloudMusicTweak] loaded in %@ %@ (%@)", bundleIdentifier, shortVersion, buildVersion);
        NSLog(@"[NeteaseCloudMusicTweak] host class probe present=%@ missing=%@", present, missing);
        NSLog(@"[NeteaseCloudMusicTweak] diagnostic-only build; no host methods have been replaced");
        NMScanAdClasses(@"startup");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            @autoreleasepool { NMScanAdClasses(@"delayed"); }
        });
    }
}
