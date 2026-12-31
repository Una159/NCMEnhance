#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "Sources/Core/NMDiagnostics.h"
#import "Sources/Core/NMRuntimeScanner.h"
#import "Sources/Core/NMHostEnvironment.h"
#import "Sources/Core/NMCompatibility.h"
#import "Sources/Core/NMCompatibilityMatrix.h"
#import "Sources/Features/NMLaunchAd.h"
#import "Sources/Features/NMInternalAdFilter.h"
#import "Sources/Features/NMSettingsEntry.h"
#import "Sources/Features/NMSettingsHostAdapter.h"
#import "Sources/Features/NMUniversalSettingsGesture.h"
#import "Sources/Features/NMNativeSettingsBridge.h"
#import "Sources/Features/NMPopupSuppression.h"
#import "Sources/Features/NMExperienceFastPath.h"
#include <stdlib.h>


%group NMInternalAdFilter
%hook UIView
- (void)didMoveToWindow {
    %orig;
    NMExperienceFastHandleView(self);
}
- (void)layoutSubviews {
    %orig;
    NMExperienceFastReassertView(self);
}
%end
%end

%group NMNativeSettingsEntry
%hook BNUser_SettingViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    UIViewController *host=(UIViewController *)self;
    NMSettingsEntryAttach(host);
}
%end
%end


%group NMTabSettingsEntry
%hook NMSettingTabViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    // This also handles a host which omits the superclass callback.
    UIViewController *host=(UIViewController *)self;
    NMUniversalSettingsGestureInstall(host);
    NMSettingsEntryAttach(host);
}
- (void)viewDidLayoutSubviews {
    %orig;
    NMSettingsInlineScheduleLayout((UIViewController *)self);
}
%end
%end

%group NMReactSettingsEntry
%hook NMRCTPageViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (NMSettingsIsTabHost((UIViewController *)self)) NMSettingsEntryAttach((UIViewController *)self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    NMSettingsInlineScheduleLayout((UIViewController *)self);
}
%end
%end

%group NMSettingsDiscovery
%hook UIViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    UIViewController *host=(UIViewController *)self;
    NMUniversalSettingsGestureInstall(host);
    if(NMSettingsIsTabHost(host) || NMSettingsHostLooksLikeSettings(host)) {
        NMSettingsEntryAttach(host);
    }
}
%end
%end

%group NMLaunchSkip
%hook NMLaunchAdSubBaseView
- (void)didMoveToWindow {
    %orig;
    NMLaunchAdHandleView((UIView *)self);
}
- (void)layoutSubviews {
    %orig;
    NMLaunchAdHandleView((UIView *)self);
}
%end
%end

%ctor {
    @autoreleasepool {
        if (!NMHostIsSupported()) return;
        NMDiagnosticLog(@"diagnostic log=%@", [NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-diagnostic.log"]);
        NMLogHostEnvironment();
        NMCompatibilityLogSnapshot();
        %init(NMInternalAdFilter);
        %init(NMSettingsDiscovery);
        NMDiagnosticLog(@"settings discovery hook installed");
        Class tabSettings=NSClassFromString(@"NMSettingTabViewController");
        if ([tabSettings isSubclassOfClass:UIViewController.class]) {
            %init(NMTabSettingsEntry, NMSettingTabViewController = tabSettings);
        }
        Class reactSettings=NSClassFromString(@"NMRCTPageViewController");
        if ([reactSettings isSubclassOfClass:UIViewController.class]) {
            %init(NMReactSettingsEntry, NMRCTPageViewController=reactSettings);
            NMDiagnosticLog(@"RN settings candidate lifecycle installed");
        }
        Class settingsClass = NSClassFromString(@"BNUser.SettingViewController");
        if (!settingsClass) settingsClass = NSClassFromString(@"_TtC6BNUser21SettingViewController");
        if (settingsClass) {
            %init(NMNativeSettingsEntry, BNUser_SettingViewController = settingsClass);
            NMDiagnosticLog(@"native settings host hook installed");
        }
        if (NMLaunchAdCanInstall()) {
            %init(NMLaunchSkip);
            NMDiagnosticLog(@"verified launch skip hook installed");
        } else {
            NMDiagnosticLog(@"launch skip unavailable; diagnostic fallback");
        }
    }
}
