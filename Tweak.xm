#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "Sources/Core/NMDiagnostics.h"
#import "Sources/Core/NMRuntimeScanner.h"
#import "Sources/Core/NMHostEnvironment.h"
#import "Sources/Core/NMCompatibility.h"
#import "Sources/Features/NMLaunchAd.h"
#import "Sources/Features/NMInternalAdFilter.h"
#import "Sources/Features/NMSettingsEntry.h"
#import "Sources/Features/NMPopupSuppression.h"
#include <stdlib.h>


%group NMInternalAdFilter
%hook UIView
- (void)didMoveToWindow {
    %orig;
    NMInternalAdFilterHandleView(self);
    NMPopupSuppressionHandleView(self);
}
%end
%end

%group NMNativeSettingsEntry
%hook BNUser_SettingViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    NMSettingsEntryAttach((UIViewController *)self);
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
        if (!NMHostIsSupported()) return;
        NMDiagnosticLog(@"diagnostic log=%@", [NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-diagnostic.log"]);
        NMLogHostEnvironment();
        NMCompatibilityLogSnapshot();
        %init(NMInternalAdFilter);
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
        NMScanAdClasses(@"startup");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            @autoreleasepool { NMScanAdClasses(@"delayed"); }
        });
    }
}
