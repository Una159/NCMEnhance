#import "NMSettingsHostAdapter.h"
#import "NMSettingsEntry.h"
#import "../Core/NMDiagnostics.h"
#import <objc/runtime.h>

static char kNMHostAdapterAttachedKey;

@interface NMSettingsHostAdapter ()
@property(nonatomic,weak,readwrite) UIViewController *host;
@property(nonatomic,assign,readwrite) NMSettingsHostKind kind;
@property(nonatomic,copy,readwrite) NSString *runtimeClassName;
@end

@implementation NMSettingsHostAdapter

+ (NSArray<NSString *> *)knownSettingsControllerClassNames {
    return @[
        @"BNUser.SettingViewController",
        @"_TtC6BNUser21SettingViewController",
        @"SettingViewController",
        @"NMSettingTabViewController"
    ];
}

+ (Class)preferredSettingsControllerClass {
    for (NSString *name in [self knownSettingsControllerClassNames]) {
        Class cls = NSClassFromString(name);
        if (cls) return cls;
    }
    return Nil;
}

+ (instancetype)adapterForHost:(UIViewController *)host {
    NMSettingsHostAdapter *adapter = [NMSettingsHostAdapter new];
    adapter.host = host;
    adapter.runtimeClassName = host ? NSStringFromClass(host.class) : @"";
    if ([adapter.runtimeClassName containsString:@"BNUser"] ||
        [adapter.runtimeClassName isEqualToString:@"SettingViewController"]) {
        adapter.kind = NMSettingsHostKindBNUser;
    } else if ([adapter.runtimeClassName isEqualToString:@"NMSettingTabViewController"]) {
        adapter.kind = NMSettingsHostKindLegacy;
    } else {
        adapter.kind = NMSettingsHostKindUnknown;
    }
    return adapter;
}

- (BOOL)isSupportedHost {
    if (!self.host) return NO;
    Class preferred = [NMSettingsHostAdapter preferredSettingsControllerClass];
    if (preferred && [self.host isKindOfClass:preferred]) return YES;
    return self.kind != NMSettingsHostKindUnknown;
}

- (void)markAttached {
    if (!self.host) return;
    objc_setAssociatedObject(self.host,
                             &kNMHostAdapterAttachedKey,
                             @YES,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL)isAttached {
    return [objc_getAssociatedObject(self.host, &kNMHostAdapterAttachedKey) boolValue];
}

- (void)openEnhanceSettings {
    if (!self.host) return;
    NMSettingsEntryOpen(self.host);
}

- (NSDictionary<NSString *,id> *)diagnosticDictionary {
    UIViewController *host = self.host;
    return @{
        @"runtimeClass": self.runtimeClassName ?: @"",
        @"kind": @(self.kind),
        @"supported": @([self isSupportedHost]),
        @"attached": @([self isAttached]),
        @"hasNavigationController": @(host.navigationController != nil),
        @"visible": @(host.viewIfLoaded.window != nil)
    };
}
@end
