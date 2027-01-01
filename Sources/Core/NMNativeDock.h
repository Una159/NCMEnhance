#pragma once
#import <UIKit/UIKit.h>
#import <objc/message.h>

static NSString *const NMNativeDockKey=@"NCMEnhance.NativeHomeDock.v1";
static inline BOOL NMNativeDockEnabled(void) {
    return [NSUserDefaults.standardUserDefaults boolForKey:NMNativeDockKey];
}
static inline BOOL NMNativeDockAvailable(void) {
    if (@available(iOS 26.0, *)) {
        return [NSClassFromString(@"NMSystemDock") respondsToSelector:NSSelectorFromString(@"refresh")];
    }
    return NO;
}
static inline void NMRefreshNativeDock(void) {
    if (NMNativeDockAvailable()) {
        ((void (*)(id, SEL))objc_msgSend)((id)NSClassFromString(@"NMSystemDock"),NSSelectorFromString(@"refresh"));
    }
}
