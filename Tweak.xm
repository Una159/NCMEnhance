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

static void NMQueueLaunchSkip(UIView *view) {
    if (![NSThread isMainThread] || !NMAutoSkipEnabled() || !view.window ||
        objc_getAssociatedObject(view, &NMSkipStateKey)) return;
    objc_setAssociatedObject(view, &NMSkipStateKey, @1, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weakView = view;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *strongView = weakView;
        if (!strongView) return;
        // Clear pending state. A later layout can retry if the skip button isn't ready.
        objc_setAssociatedObject(strongView, &NMSkipStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!NMAutoSkipEnabled() || !strongView.window || strongView.hidden ||
            UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;
        SEL buttonSEL = NSSelectorFromString(@"topRightSkipBtn");
        SEL delegateSEL = NSSelectorFromString(@"delegate");
        SEL skipSEL = NSSelectorFromString(@"skipAction");
        Class cls = object_getClass(strongView);
        if (!NMMethodMatches(cls, buttonSEL, "@", 2) ||
            !NMMethodMatches(cls, delegateSEL, "@", 2) ||
            !NMMethodMatches(cls, skipSEL, "v", 2)) return;
        id (*getObject)(id, SEL) = (id (*)(id, SEL))objc_msgSend;
        id button = getObject(strongView, buttonSEL);
        if (![button isKindOfClass:UIControl.class] || !NMSkipControlVisible(button) ||
            !getObject(strongView, delegateSEL)) return;
        // Mark before invoking the native action to prevent re-entrant layout.
        objc_setAssociatedObject(strongView, &NMSkipStateKey, @2, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ((void (*)(id, SEL))objc_msgSend)(strongView, skipSEL);
        NMDiagnosticLog(@"native launch skip invoked (%@)", NSStringFromClass(cls));
    });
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

static void NMTryInstallMenuEntry(UIViewController *controller) {
    UIView *root = controller.view;
    if (!root.window || objc_getAssociatedObject(root, &NMMenuEntryKey)) return;
    BOOL menuLike = NMViewContainsText(root, @"经典模式") && NMViewContainsText(root, @"设置");
    NSString *className = NSStringFromClass(controller.class).lowercaseString;
    BOOL classLike = [className containsString:@"setting"] || [className containsString:@"drawer"] ||
                     [className containsString:@"sidebar"] || [className containsString:@"menu"] ||
                     [className containsString:@"menavibar"] || [className containsString:@"bnuser"];
    if (!menuLike && !classLike) {
        if ([className containsString:@"setting"] || [className containsString:@"menu"]) {
            NMDiagnosticLog(@"sidebar candidate rejected class=%@ subviews=%lu", NSStringFromClass(controller.class), (unsigned long)root.subviews.count);
        }
        return;
    }
    NMDiagnosticLog(@"sidebar candidate accepted class=%@ menuLike=%d classLike=%d", NSStringFromClass(controller.class), menuLike, classLike);

    UIButton *entry = [UIButton buttonWithType:UIButtonTypeSystem];
    entry.translatesAutoresizingMaskIntoConstraints = NO;
    entry.layer.cornerRadius = 12.0;
    entry.backgroundColor = [UIColor secondarySystemBackgroundColor];
    [entry setTitle:@"NCMEnhance" forState:UIControlStateNormal];
    [entry setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    entry.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [entry addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        NMShowSettings(controller);
    }] forControlEvents:UIControlEventTouchUpInside];

    [root addSubview:entry];
    [NSLayoutConstraint activateConstraints:@[
        [entry.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:30],
        [entry.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-30],
        [entry.bottomAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.bottomAnchor constant:-64],
        [entry.heightAnchor constraintEqualToConstant:48]
    ]];
    objc_setAssociatedObject(root, &NMMenuEntryKey, entry, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NMDiagnosticLog(@"sidebar entry installed in %@", NSStringFromClass(controller.class));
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
