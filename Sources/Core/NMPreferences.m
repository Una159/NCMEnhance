#import "NMPreferences.h"
NSString * const NMPreferenceAutoSkipLaunchAd = @"UNA.AutoSkipLaunchAd";
NSString * const NMPreferenceInternalAdFilter = @"NCMEnhance.InternalAdFilter";
NSString * const NMPreferencePopupSuppression = @"NCMEnhance.PopupSuppression";
NSString * const NMPreferenceAdaptiveSettingsAppearance = @"NCMEnhance.AdaptiveSettingsAppearance";
NSString * const NMPreferenceInterfaceHierarchyObserver = @"NCMEnhance.InterfaceHierarchyObserver";
NSString * const NMPreferenceInterfaceVerifiedVisualAdapter = @"NCMEnhance.InterfaceVerifiedVisualAdapter";
NSString * const NMPreferenceInterfaceTabGlass = @"NCMEnhance.InterfaceTabGlass";
NSString * const NMPreferenceInterfacePlaybarGlass = @"NCMEnhance.InterfacePlaybarGlass";
NSString * const NMPreferenceInterfaceTabShadow = @"NCMEnhance.InterfaceTabShadow";
NSString * const NMPreferenceInterfacePlaybarShadow = @"NCMEnhance.InterfacePlaybarShadow";
NSString * const NMPreferenceInterfaceGlassSurface = @"NCMEnhance.InterfaceGlassSurface";
NSString * const NMPreferenceInterfaceFloatingShadow = @"NCMEnhance.InterfaceFloatingShadow";
NSString * const NMPreferenceInterfacePlayerSoftening = @"NCMEnhance.InterfacePlayerSoftening";
NSString * const NMPreferenceHostNavigationDiagnostics = @"NCMEnhance.HostNavigationDiagnostics";
NSString * const NMPreferencePlaybackSurfaceDiagnostics = @"NCMEnhance.PlaybackSurfaceDiagnostics";

// Feature preferences default to disabled even when an older call site
// requests a different fallback. Keep that policy in a single place.
static NSSet<NSString *> *NMOptInPreferenceKeys(void) {
    static NSSet<NSString *> *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys=[NSSet setWithArray:@[
            NMPreferenceAutoSkipLaunchAd,
            NMPreferenceInternalAdFilter,
            NMPreferencePopupSuppression,
            NMPreferenceAdaptiveSettingsAppearance,
            NMPreferenceInterfaceHierarchyObserver,
            NMPreferenceInterfaceVerifiedVisualAdapter,
            NMPreferenceInterfaceTabGlass,
            NMPreferenceInterfacePlaybarGlass,
            NMPreferenceInterfaceTabShadow,
            NMPreferenceInterfacePlaybarShadow,
            NMPreferenceInterfaceGlassSurface,
            NMPreferenceInterfaceFloatingShadow,
            NMPreferenceInterfacePlayerSoftening,
            NMPreferenceHostNavigationDiagnostics,
            NMPreferencePlaybackSurfaceDiagnostics
        ]];
    });
    return keys;
}

BOOL NMPreferenceBool(NSString *key, BOOL defaultValue) {
    if (!key.length) return defaultValue;
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    id value=[defaults objectForKey:key];
    // Read-through only; never mutate defaults during layout. After a user
    // explicitly sets either new switch it no longer inherits its old value.
    if (!value) {
        if ([key isEqualToString:NMPreferenceInterfaceTabGlass] ||
            [key isEqualToString:NMPreferenceInterfacePlaybarGlass])
            value=[defaults objectForKey:NMPreferenceInterfaceGlassSurface];
        else if ([key isEqualToString:NMPreferenceInterfaceTabShadow] ||
                 [key isEqualToString:NMPreferenceInterfacePlaybarShadow])
            value=[defaults objectForKey:NMPreferenceInterfaceFloatingShadow];
    }
    // Preferences can survive upgrades or contain values written by older
    // versions. Never send boolValue to an arbitrary stored object.
    if ([value isKindOfClass:NSNumber.class]) {
        if ([NMOptInPreferenceKeys() containsObject:key]) return [value isEqualToNumber:@1];
        return [value boolValue];
    }
    if ([value isKindOfClass:NSString.class]) {
        NSString *text=[[value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
        if ([text isEqualToString:@"yes"] || [text isEqualToString:@"true"] || [text isEqualToString:@"1"]) return YES;
        if ([text isEqualToString:@"no"] || [text isEqualToString:@"false"] || [text isEqualToString:@"0"]) return NO;
    }
    return [NMOptInPreferenceKeys() containsObject:key] ? NO : defaultValue;
}

void NMSetPreferenceBool(NSString *key, BOOL value) {
    if (key.length) [NSUserDefaults.standardUserDefaults setBool:value forKey:key];
}
