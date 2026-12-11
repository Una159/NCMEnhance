#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdlib.h>

static void NMDiagnosticLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSLog(@"[NCMEnhance] %@", message);
    NSString *line = [NSString stringWithFormat:@"[%@] %@\n", [NSDate date], message];
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-diagnostic.log"];
    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        [data writeToFile:path atomically:YES];
    } else {
        NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
        [handle seekToEndOfFile];
        [handle writeData:data];
        [handle closeFile];
    }
}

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

// Verified against the supplied arm64 Mach-O (UUID FAF2B095-7FB6-3390-88E4-4CBAC3BA2CAE).
// Use the host's own skip action only when its normal skip control is visible.
static char NMSkipStateKey;
static BOOL NMMethodMatches(Class cls, SEL sel, const char *ret, unsigned int arguments) {
    Method method = class_getInstanceMethod(cls, sel);
    if (!method || method_getNumberOfArguments(method) != arguments) return NO;
    char type[32] = {0};
    method_getReturnType(method, type, sizeof(type));
    return strcmp(type, ret) == 0;
}

static BOOL NMSkipControlVisible(UIControl *button) {
    if (!button || !button.enabled || !button.window || CGRectIsEmpty(button.bounds)) return NO;
    for (UIView *view = button; view; view = view.superview) {
        if (view.hidden || view.alpha < 0.01 || !view.userInteractionEnabled) return NO;
    }
    return CGRectIntersectsRect([button convertRect:button.bounds toView:button.window], button.window.bounds);
}

static BOOL NMAutoSkipEnabled(void) {
    NSNumber *value = [NSUserDefaults.standardUserDefaults objectForKey:@"UNA.AutoSkipLaunchAd"];
    return !value || value.boolValue;
}

static void NMTryLaunchSkip(UIView *view, NSUInteger retry) {
    if (![NSThread isMainThread] || !NMAutoSkipEnabled() || !view.window ||
        [objc_getAssociatedObject(view, &NMSkipStateKey) isEqual:@2]) return;
    SEL buttonSEL = NSSelectorFromString(@"topRightSkipBtn");
    SEL delegateSEL = NSSelectorFromString(@"delegate");
    SEL skipSEL = NSSelectorFromString(@"skipAction");
    Class cls = object_getClass(view);
    id (*getObject)(id, SEL) = (id (*)(id, SEL))objc_msgSend;
    id button = NMMethodMatches(cls, buttonSEL, "@", 2) ? getObject(view, buttonSEL) : nil;
    id delegate = NMMethodMatches(cls, delegateSEL, "@", 2) ? getObject(view, delegateSEL) : nil;
    if (NMMethodMatches(cls, skipSEL, "v", 2) && [button isKindOfClass:UIControl.class] &&
        NMSkipControlVisible(button) && delegate) {
        objc_setAssociatedObject(view, &NMSkipStateKey, @2, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ((void (*)(id, SEL))objc_msgSend)(view, skipSEL);
        NMDiagnosticLog(@"native launch skip invoked immediately (%@ retry=%lu)", NSStringFromClass(cls), (unsigned long)retry);
        return;
    }
    if (retry < 6) {
        __weak UIView *weakView = view;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.025 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *strongView = weakView;
            if (strongView) NMTryLaunchSkip(strongView, retry + 1);
        });
    }
}

static void NMQueueLaunchSkip(UIView *view) {
    NMTryLaunchSkip(view, 0);
}

static char NMMenuEntryKey;

static BOOL NMViewContainsText(UIView *view, NSString *text) {
    if ([view isKindOfClass:UILabel.class] && [((UILabel *)view).text isEqualToString:text]) return YES;
    if ([view isKindOfClass:UIButton.class]) {
        UIButton *button = (UIButton *)view;
        if ([button.currentTitle isEqualToString:text] || [button.titleLabel.text isEqualToString:text]) return YES;
    }
    for (UIView *subview in view.subviews) if (NMViewContainsText(subview, text)) return YES;
    return NO;
}

static void NMShowSettings(UIViewController *host) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"NCMEnhance"
        message:@"插件已加载\n开屏体验优化：已启用"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [host presentViewController:alert animated:YES completion:nil];
}

static UIView *NMFindSettingsAnchor(UIView *view) {
    if (NMViewContainsText(view, @"设置") && view.superview && view.bounds.size.height > 30 && view.bounds.size.height < 100) return view;
    for (UIView *subview in view.subviews) {
        UIView *found = NMFindSettingsAnchor(subview);
        if (found) return found;
    }
    return nil;
}

static void NMTryInstallMenuEntry(UIViewController *controller) {
    UIView *root = controller.view;
    if (!root.window || objc_getAssociatedObject(root, &NMMenuEntryKey)) return;
    if (!NMViewContainsText(root, @"经典模式") || !NMViewContainsText(root, @"设置")) return;
    UIView *anchor = NMFindSettingsAnchor(root);
    if (!anchor || !anchor.superview) return;

    UIView *container = anchor.superview;
    UIButton *entry = [UIButton buttonWithType:UIButtonTypeSystem];
    entry.translatesAutoresizingMaskIntoConstraints = NO;
    entry.layer.cornerRadius = anchor.layer.cornerRadius ?: 12.0;
    entry.backgroundColor = anchor.backgroundColor ?: UIColor.secondarySystemBackgroundColor;
    [entry setTitle:@"NCMEnhance" forState:UIControlStateNormal];
    [entry setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
    entry.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [entry addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        NMShowSettings(controller);
    }] forControlEvents:UIControlEventTouchUpInside];
    [container addSubview:entry];

    CGFloat width = MAX(96.0, MIN(150.0, anchor.bounds.size.width));
    [NSLayoutConstraint activateConstraints:@[
        [entry.centerYAnchor constraintEqualToAnchor:anchor.centerYAnchor],
        [entry.trailingAnchor constraintEqualToAnchor:anchor.leadingAnchor constant:-8],
        [entry.widthAnchor constraintEqualToConstant:width],
        [entry.heightAnchor constraintEqualToAnchor:anchor.heightAnchor]
    ]];
    objc_setAssociatedObject(root, &NMMenuEntryKey, entry, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NMDiagnosticLog(@"sidebar native-row entry installed class=%@ anchor=%@", NSStringFromClass(controller.class), NSStringFromClass(anchor.class));
}

%group NMMenuEntry
%hook UIViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    NMTryInstallMenuEntry(self);
}
%end
%end

%group NMLaunchSkip
%hook NMLaunchAdSubBaseView
- (void)layoutSubviews {
    %orig;
    NMQueueLaunchSkip((UIView *)self);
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
        Class launchView = NSClassFromString(@"NMLaunchAdSubBaseView");
        if (launchView && [launchView isSubclassOfClass:UIView.class] &&
            NMMethodMatches(launchView, @selector(layoutSubviews), "v", 2) &&
            NMMethodMatches(launchView, NSSelectorFromString(@"skipAction"), "v", 2) &&
            NMMethodMatches(launchView, NSSelectorFromString(@"topRightSkipBtn"), "@", 2) &&
            NMMethodMatches(launchView, NSSelectorFromString(@"delegate"), "@", 2)) {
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
