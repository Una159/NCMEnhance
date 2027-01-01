#import "Sources/Core/NMNativeDock.h"
#import "Sources/Core/NMOptionalUpdate.h"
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

// Scope auto-dismissal to optional prompts over the home screen.
static BOOL NMIsOptionalHomeUpdate(UIAlertController *alert) {
    if (!NMOptionalUpdateEnabled() || alert.preferredStyle!=UIAlertControllerStyleAlert ||
        alert.textFields.count || alert.actions.count!=2 || !alert.title.length) return NO;
    NSString *body=[NSString stringWithFormat:@"%@ %@",alert.title,alert.message ?: @""];
    for (NSString *word in @[@"强制",@"必须",@"安全更新",@"停止服务",@"无法继续",@"固件",@"耳机",@"插件",@"资源包"])
        if ([body containsString:word]) return NO;
    if (![body containsString:@"网易云音乐"] &&
        ![@[@"发现新版本",@"有新版本",@"版本更新",@"新版本提示"] containsObject:alert.title]) return NO;
    BOOL later=NO, update=NO;
    for (UIAlertAction *action in alert.actions) {
        if (!action.enabled || !action.title.length || action.style==UIAlertActionStyleDestructive) return NO;
        if ([@[@"稍后再说",@"以后再说",@"暂不更新",@"暂不升级",@"下次再说",@"以后再提醒",@"稍后提醒"] containsObject:action.title]) later=YES;
        if ([@[@"立即更新",@"立即升级",@"去更新",@"去升级",@"马上更新",@"前往更新"] containsObject:action.title]) update=YES;
    }
    if (!later || !update) return NO;
    UIViewController *host=alert.presentingViewController;
    for (NSUInteger i=0;host && i<8;i++) {
        UIViewController *next=nil;
        if ([host isKindOfClass:UINavigationController.class])
            next=((UINavigationController *)host).topViewController;
        else if ([host isKindOfClass:UITabBarController.class])
            next=((UITabBarController *)host).selectedViewController;
        if (!next || next==host) break;
        host=next;
    }
    if (!host || NMSettingsIsTabHost(host) || NMSettingsHostLooksLikeSettings(host)) return NO;
    return [@[@"NMMainViewController",@"NMRcmdHomeViewController",@"NMCombineHomeViewController"]
        containsObject:NSStringFromClass(host.class)];
}

%group NMSettingsDiscovery
%hook UIViewController
- (void)viewIsAppearing:(BOOL)animated {
    %orig;
    UIViewController *host=(UIViewController *)self;
    if (([host isKindOfClass:UITabBarController.class] ||
         host == host.viewIfLoaded.window.rootViewController ||
         [NSStringFromClass(host.class) isEqualToString:@"NMMainViewController"] ||
         [NSStringFromClass(host.class) isEqualToString:@"NMTabBarController"]) &&
        NMNativeDockEnabled()) NMRefreshNativeDock();
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    UIViewController *host=(UIViewController *)self;
    if ([host isKindOfClass:UIAlertController.class]) {
        UIAlertController *alert=(UIAlertController *)host;
        if (NMIsOptionalHomeUpdate(alert) && !alert.isBeingDismissed && !alert.presentedViewController) {
            [alert dismissViewControllerAnimated:NO completion:nil];
            return;
        }
    }
    if (NMNativeDockEnabled()) NMRefreshNativeDock();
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
